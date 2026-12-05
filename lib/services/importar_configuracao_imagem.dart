import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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

// Lado maior usado no pré-processamento. O ML Kit reduz a imagem de qualquer
// forma; perto de 1800 px o texto pequeno já fica legível e o processamento
// continua rápido no celular.
const _ladoMaior = 1800;
const _ladoMaiorMinimo = 1200;

// Pontuação a partir da qual a leitura é considerada boa o bastante para não
// testar as outras orientações (cada numeração plausível soma 10 pontos).
const _pontuacaoBoa = 30;

/// Lê a foto tentando as orientações possíveis e devolve a que o reconhecedor
/// interpretou melhor.
///
/// O primeiro teste usa a imagem realçada. Se mesmo assim nada de útil for
/// encontrado, tenta uma versão em preto e branco (limiar), que costuma ajudar
/// quando a foto está sem contraste ou com sombra.
Future<LeituraConfiguracaoImagem> lerConfiguracaoDaImagem(
  String caminho,
) async {
  final bytes = await File(caminho).readAsBytes();
  final original = img.decodeImage(bytes);
  if (original == null) {
    throw const FormatException('Não foi possível abrir a imagem escolhida.');
  }

  final preparada = _preparar(img.bakeOrientation(original));
  final variantes = <img.Image>[_realcar(preparada), _limiarizar(preparada)];

  final pasta = await getTemporaryDirectory();
  final arquivos = <File>[];

  LeituraConfiguracaoImagem? melhor;
  var melhorPontuacao = -1;

  try {
    for (var v = 0; v < variantes.length; v++) {
      final base = variantes[v];
      // A primeira tentativa testa as quatro rotações. As seguintes repetem
      // apenas a melhor rotação já encontrada.
      final angulos = v == 0
          ? const [0, 90, 270, 180]
          : [melhor?.rotacaoGraus ?? 0];

      for (final angulo in angulos) {
        final girada = angulo == 0 ? base : img.copyRotate(base, angle: angulo);
        final bytesJpeg = img.encodeJpg(girada, quality: 92);
        final arquivo = File(
          p.join(
            pasta.path,
            'configuracao_${DateTime.now().microsecondsSinceEpoch}_'
            '${angulo}_$v.jpg',
          ),
        );
        arquivos.add(arquivo);
        await arquivo.writeAsBytes(bytesJpeg);

        final texto = await reconhecerTextoDaImagem(arquivo.path);
        final leitura = analisarTextoConfiguracao(texto);
        final pontos = _pontuar(leitura);

        if (pontos > melhorPontuacao) {
          melhorPontuacao = pontos;
          melhor = LeituraConfiguracaoImagem(
            configuracao: leitura,
            imagemCorrigida: bytesJpeg,
            rotacaoGraus: angulo,
          );
        }
        if (melhorPontuacao >= _pontuacaoBoa) break;
      }
      if (melhorPontuacao >= _pontuacaoBoa) break;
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

  if (melhor == null) {
    throw const FormatException('Não foi possível ler o texto da imagem.');
  }
  return melhor;
}

/// Ajusta o tamanho: amplia fotos pequenas (texto borrado) e reduz as muito
/// grandes, que só deixariam a leitura mais lenta.
img.Image _preparar(img.Image imagem) {
  final maiorLado = math.max(imagem.width, imagem.height);
  if (maiorLado < _ladoMaiorMinimo) {
    final escala = _ladoMaior / maiorLado;
    return img.copyResize(
      imagem,
      width: (imagem.width * escala).round(),
      height: (imagem.height * escala).round(),
      interpolation: img.Interpolation.cubic,
    );
  }
  if (maiorLado > _ladoMaior) {
    final escala = _ladoMaior / maiorLado;
    return img.copyResize(
      imagem,
      width: (imagem.width * escala).round(),
      height: (imagem.height * escala).round(),
      interpolation: img.Interpolation.average,
    );
  }
  return imagem;
}

/// Realce para fotos de caderno: cinza, contraste esticado e leve nitidez.
img.Image _realcar(img.Image imagem) {
  var saida = img.grayscale(imagem);
  saida = img.normalize(saida, min: 0, max: 255);
  saida = img.adjustColor(saida, contrast: 1.22, brightness: 1.02);
  return img.convolution(
    saida,
    filter: const [0, -1, 0, -1, 5, -1, 0, -1, 0],
    amount: 0.6,
  );
}

/// Versão em preto e branco, usada como segunda tentativa.
img.Image _limiarizar(img.Image imagem) {
  final cinza = img.normalize(img.grayscale(imagem), min: 0, max: 255);
  return img.luminanceThreshold(cinza, threshold: 0.55);
}

/// Dá mais peso para leituras que produziram numerações e dosagens plausíveis.
int _pontuar(ConfiguracaoLida leitura) {
  var pontos = 0;
  for (final dosagem in leitura.dosagens) {
    final numeracao = RegExp(r'\d+').firstMatch(dosagem.numeracao)?.group(0);
    final numero = double.tryParse(numeracao ?? '');
    final numeracaoPlausivel = numero != null && numero >= 10 && numero <= 70;
    final dosagemPlausivel =
        dosagem.dosagemGramas >= 10 && dosagem.dosagemGramas <= 5000;
    pontos += numeracaoPlausivel && dosagemPlausivel ? 10 : 1;
  }
  if (leitura.nomeModelo != null) pontos += 4;
  if (leitura.fluxo != null) pontos += 2;
  if (leitura.pressao != null) pontos += 2;
  return pontos;
}
