import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/dosagem_importada.dart';
import '../utils/matriz_numeracao_sort.dart';
import 'configuracao_text_parser.dart';
import 'leitor_ocr.dart';

/// Resultado da leitura de uma foto de caderno/ficha.
class LeituraConfiguracaoImagem {
  final ConfiguracaoLida configuracao;
  final Uint8List imagemCorrigida;
  final int rotacaoGraus;

  const LeituraConfiguracaoImagem({
    required this.configuracao,
    required this.imagemCorrigida,
    required this.rotacaoGraus,
  });
}

// Lado maior usado no pré-processamento. O ML Kit perde números pequenos em
// fotos de celular, mas ampliar demais gasta memória e tempo. 1600 px com JPEG
// em 85% mantém a leitura boa e reduz o temporário criado a cada tentativa.
const _ladoAlvo = 1600;
const _fatorMaximoAmpliacao = 3.0;

// Pontuação a partir da qual a leitura é considerada boa o bastante para não
// continuar testando orientações e inclinações.
const _pontuacaoBoa = 30;

// Abaixo disso a leitura está tão fraca que vale tentar corrigir a inclinação.
const _pontuacaoFina = 10;

const _angulosOrientacao = [0, 90, 270, 180];

/// Lê a foto combinando várias tentativas de pré-processamento e orientação.
///
/// O processamento pesado das imagens roda em um isolate separado (via
/// [compute]) para a tela não travar. Cada tentativa pode reconhecer linhas
/// que as outras perderam; no fim os resultados são unidos por numeração,
/// ficando com a dosagem mais votada.
Future<LeituraConfiguracaoImagem> lerConfiguracaoDaImagem(
  String caminho,
) async {
  final bytes = await File(caminho).readAsBytes();
  final pasta = await getTemporaryDirectory();
  final arquivos = <File>[];
  final tentativas = <_Tentativa>[];

  Future<_Tentativa> reconhecer(Uint8List jpeg, double angulo) async {
    final arquivo = File(
      p.join(
        pasta.path,
        'configuracao_${DateTime.now().microsecondsSinceEpoch}_'
        '${angulo.round()}_${tentativas.length}.jpg',
      ),
    );
    arquivos.add(arquivo);
    await arquivo.writeAsBytes(jpeg, flush: false);

    final texto = await reconhecerTextoDaImagem(arquivo.path);
    final leitura = analisarTextoConfiguracao(texto);
    final tentativa = _Tentativa(
      leitura: leitura,
      pontos: _pontuar(leitura),
      imagem: jpeg,
      angulo: angulo,
    );
    tentativas.add(tentativa);
    return tentativa;
  }

  try {
    // 1) Descobre a orientação com a variante realçada.
    final orientacoes = await compute(_gerarOrientacoes, bytes);
    _Tentativa? melhorOrientacao;
    for (final angulo in _angulosOrientacao) {
      final tentativa = await reconhecer(
        orientacoes[angulo]!,
        angulo.toDouble(),
      );
      if (melhorOrientacao == null ||
          tentativa.pontos > melhorOrientacao.pontos) {
        melhorOrientacao = tentativa;
      }
      if (tentativa.pontos >= _pontuacaoBoa) break;
    }

    final anguloBase = melhorOrientacao!.angulo;
    var melhorPontos = tentativas
        .map((tentativa) => tentativa.pontos)
        .fold<int>(0, math.max);

    // 2) Se a leitura ainda não está boa, testa outros tratamentos na melhor
    //    orientação. As imagens são geradas em segundo plano.
    if (melhorPontos < _pontuacaoBoa) {
      final variantes = await compute(
        _gerarVariantes,
        _EntradaVariantes(
          original: bytes,
          realceBase: orientacoes[anguloBase.round()]!,
          angulo: anguloBase,
        ),
      );

      for (final chave in const ['adaptativo', 'global']) {
        final tentativa = await reconhecer(variantes[chave]!, anguloBase);
        melhorPontos = math.max(melhorPontos, tentativa.pontos);
        if (tentativa.pontos >= _pontuacaoBoa) break;
      }

      // 3) Se ainda estiver muito fraca, corrige pequenas inclinações.
      if (melhorPontos < _pontuacaoFina) {
        if (variantes['menos5'] != null) {
          await reconhecer(variantes['menos5']!, anguloBase - 5);
        }
        if (variantes['mais5'] != null) {
          await reconhecer(variantes['mais5']!, anguloBase + 5);
        }
      }
    }
  } finally {
    await liberarReconhecedor();
    for (final arquivo in arquivos) {
      try {
        if (await arquivo.exists()) await arquivo.delete();
      } catch (_) {
        // A pasta temporária é limpa pelo sistema; falhar aqui não impede a
        // leitura da imagem.
      }
    }
  }

  if (tentativas.isEmpty) {
    throw const FormatException('Não foi possível ler o texto da imagem.');
  }

  final melhor = tentativas.reduce((a, b) => b.pontos > a.pontos ? b : a);
  return LeituraConfiguracaoImagem(
    configuracao: _combinar(tentativas, melhor),
    imagemCorrigida: melhor.imagem,
    rotacaoGraus: melhor.angulo.round(),
  );
}

/// Gera a variante realçada nas quatro orientações, fora da thread da tela.
Map<int, Uint8List> _gerarOrientacoes(Uint8List bytes) {
  final original = img.decodeImage(bytes);
  if (original == null) {
    throw const FormatException('Não foi possível abrir a imagem escolhida.');
  }
  final preparada = _preparar(img.bakeOrientation(original));
  final realce = _realcar(preparada);

  return {
    for (final angulo in _angulosOrientacao)
      angulo: img.encodeJpg(
        _rotacionar(realce, angulo.toDouble()),
        quality: 85,
      ),
  };
}

class _EntradaVariantes {
  final Uint8List original;
  final Uint8List realceBase;
  final double angulo;

  const _EntradaVariantes({
    required this.original,
    required this.realceBase,
    required this.angulo,
  });
}

/// Gera os tratamentos alternativos e as pequenas inclinações em segundo plano.
Map<String, Uint8List> _gerarVariantes(_EntradaVariantes entrada) {
  final original = img.decodeImage(entrada.original);
  if (original == null) {
    throw const FormatException('Não foi possível abrir a imagem escolhida.');
  }
  final preparada = _preparar(img.bakeOrientation(original));

  final adaptativo = _rotacionar(
    _limiarizarAdaptativo(preparada),
    entrada.angulo,
  );
  final global = _rotacionar(_limiarizarGlobal(preparada), entrada.angulo);

  final base = img.decodeImage(entrada.realceBase);
  final menos5 = base == null
      ? null
      : img.copyRotate(base, angle: -5, interpolation: img.Interpolation.cubic);
  final mais5 = base == null
      ? null
      : img.copyRotate(base, angle: 5, interpolation: img.Interpolation.cubic);

  return {
    'adaptativo': img.encodeJpg(adaptativo, quality: 85),
    'global': img.encodeJpg(global, quality: 85),
    if (menos5 != null) 'menos5': img.encodeJpg(menos5, quality: 85),
    if (mais5 != null) 'mais5': img.encodeJpg(mais5, quality: 85),
  };
}

img.Image _rotacionar(img.Image imagem, double angulo) {
  if (angulo % 360 == 0) return imagem;
  return img.copyRotate(
    imagem,
    angle: angulo,
    interpolation: img.Interpolation.cubic,
  );
}

/// Junta o que cada tentativa conseguiu ler.
ConfiguracaoLida _combinar(List<_Tentativa> tentativas, _Tentativa melhor) {
  final ordenadas = [...tentativas]
    ..sort((a, b) => b.pontos.compareTo(a.pontos));

  final votos = <String, _VotosNumeracao>{};
  for (final tentativa in ordenadas) {
    for (final dosagem in tentativa.leitura.dosagens) {
      final chave = _chaveNumeracao(dosagem.numeracao);
      if (chave.isEmpty) continue;
      final voto = votos.putIfAbsent(chave, _VotosNumeracao.new);
      voto.adicionar(
        dosagem.numeracao,
        dosagem.dosagemGramas,
        tentativa.pontos,
      );
    }
  }

  final dosagens = <DosagemImportada>[];
  for (final voto in votos.values) {
    final escolhida = voto.escolher();
    if (escolhida == null) continue;
    dosagens.add(
      DosagemImportada(numeracao: voto.numeracao, dosagemGramas: escolhida),
    );
  }
  dosagens.sort((a, b) => compararNumeracaoMatriz(a.numeracao, b.numeracao));

  String? nome;
  for (final tentativa in ordenadas) {
    final candidato = tentativa.leitura.nomeModelo?.trim();
    if (candidato != null && candidato.isNotEmpty) {
      nome = candidato;
      break;
    }
  }

  double? fluxo;
  double? pressao;
  for (final tentativa in ordenadas) {
    fluxo ??= tentativa.leitura.fluxo;
    pressao ??= tentativa.leitura.pressao;
  }

  // O texto mostrado para revisão reúne as linhas de todas as tentativas para
  // o usuário aproveitar o que cada uma conseguiu enxergar.
  final linhas = <String>[];
  final vistos = <String>{};
  for (final tentativa in ordenadas) {
    for (final linha in tentativa.leitura.textoReconhecido.split(
      RegExp(r'\r?\n'),
    )) {
      final limpa = linha.trim();
      if (limpa.isEmpty) continue;
      if (vistos.add(limpa.toLowerCase())) linhas.add(limpa);
    }
  }

  return ConfiguracaoLida(
    nomeModelo: nome,
    dosagens: List.unmodifiable(dosagens),
    fluxo: fluxo,
    pressao: pressao,
    textoReconhecido: linhas.join('\n'),
  );
}

String _chaveNumeracao(String valor) {
  return valor.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
}

/// Ajusta o tamanho: amplia fotos pequenas (texto borrado) e reduz as muito
/// grandes, que só deixariam a leitura mais lenta.
img.Image _preparar(img.Image imagem) {
  final maiorLado = math.max(imagem.width, imagem.height);
  if (maiorLado == 0) return imagem;

  if (maiorLado < _ladoAlvo) {
    final escala = math.min(_ladoAlvo / maiorLado, _fatorMaximoAmpliacao);
    if (escala <= 1.05) return imagem;
    return img.copyResize(
      imagem,
      width: (imagem.width * escala).round(),
      height: (imagem.height * escala).round(),
      interpolation: img.Interpolation.cubic,
    );
  }
  if (maiorLado > _ladoAlvo) {
    final escala = _ladoAlvo / maiorLado;
    return img.copyResize(
      imagem,
      width: (imagem.width * escala).round(),
      height: (imagem.height * escala).round(),
      interpolation: img.Interpolation.average,
    );
  }
  return imagem;
}

/// Realce para fotos de caderno: cinza, contraste esticado e nitidez.
img.Image _realcar(img.Image imagem) {
  var saida = img.grayscale(imagem);
  saida = img.normalize(saida, min: 0, max: 255);
  saida = img.adjustColor(saida, contrast: 1.3, brightness: 1.02);
  return img.convolution(
    saida,
    filter: const [0, -1, 0, -1, 5, -1, 0, -1, 0],
    amount: 0.8,
  );
}

/// Versão em preto e branco com limiar local: cada pixel é comparado com a
/// média da região, o que funciona mesmo com sombra ou papel amarelado.
img.Image _limiarizarAdaptativo(img.Image imagem) {
  final cinza = img.normalize(img.grayscale(imagem), min: 0, max: 255);
  final fundo = img.gaussianBlur(cinza, radius: 12);
  final saida = img.Image(
    width: cinza.width,
    height: cinza.height,
    numChannels: 3,
  );

  for (final pixel in cinza) {
    final media = fundo.getPixel(pixel.x, pixel.y).luminanceNormalized;
    final tinta = pixel.luminanceNormalized < media * 0.8;
    final cor = tinta ? 0 : 255;
    saida.setPixelRgb(pixel.x, pixel.y, cor, cor, cor);
  }
  return saida;
}

/// Versão em preto e branco com limiar global, usada como última tentativa.
img.Image _limiarizarGlobal(img.Image imagem) {
  final cinza = img.normalize(img.grayscale(imagem), min: 0, max: 255);
  return img.luminanceThreshold(cinza, threshold: 0.6);
}

/// Dá mais peso para leituras que produziram numerações e dosagens plausíveis.
int _pontuar(ConfiguracaoLida leitura) {
  var pontos = 0;
  for (final dosagem in leitura.dosagens) {
    final numeracao = RegExp(r'\d+').firstMatch(dosagem.numeracao)?.group(0);
    final numero = double.tryParse(numeracao ?? '');
    final numeracaoPlausivel = numero != null && numero >= 10 && numero <= 70;
    final dosagemPlausivel =
        dosagem.dosagemGramas >= 30 && dosagem.dosagemGramas <= 5000;
    pontos += numeracaoPlausivel && dosagemPlausivel ? 10 : 1;
  }
  if (leitura.nomeModelo != null) pontos += 4;
  if (leitura.fluxo != null) pontos += 2;
  if (leitura.pressao != null) pontos += 2;
  return pontos;
}

class _Tentativa {
  final ConfiguracaoLida leitura;
  final int pontos;
  final Uint8List imagem;
  final double angulo;

  const _Tentativa({
    required this.leitura,
    required this.pontos,
    required this.imagem,
    required this.angulo,
  });
}

class _VotosNumeracao {
  String numeracao = '';
  int melhorPontos = -1;
  final Map<double, int> contagem = {};
  final Map<double, int> pontosPorValor = {};

  void adicionar(String valor, double dosagem, int pontos) {
    if (pontos > melhorPontos) {
      melhorPontos = pontos;
      numeracao = valor.trim();
    }
    contagem.update(dosagem, (atual) => atual + 1, ifAbsent: () => 1);
    pontosPorValor.update(
      dosagem,
      (atual) => math.max(atual, pontos),
      ifAbsent: () => pontos,
    );
  }

  double? escolher() {
    double? escolhida;
    var melhorContagem = -1;
    var melhorPonto = -1;
    for (final entrada in contagem.entries) {
      final pontos = pontosPorValor[entrada.key] ?? 0;
      if (entrada.value > melhorContagem ||
          (entrada.value == melhorContagem && pontos > melhorPonto)) {
        escolhida = entrada.key;
        melhorContagem = entrada.value;
        melhorPonto = pontos;
      }
    }
    return escolhida;
  }
}
