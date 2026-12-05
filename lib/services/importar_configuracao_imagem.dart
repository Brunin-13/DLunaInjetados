import 'dart:io';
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

/// Lê a foto tentando as quatro orientações possíveis e devolve a que o
/// reconhecedor conseguiu interpretar melhor.
///
/// Isso resolve o caso mais comum de caderno fotografado deitado, em que o
/// ML Kit praticamente não reconhece o texto.
Future<LeituraConfiguracaoImagem> lerConfiguracaoDaImagem(
  String caminho,
) async {
  final bytes = await File(caminho).readAsBytes();
  final original = img.decodeImage(bytes);
  if (original == null) {
    throw const FormatException('Não foi possível abrir a imagem escolhida.');
  }

  // O realce é feito uma vez só; girar a imagem já realçada é bem mais rápido.
  final base = _realcar(_redimensionar(img.bakeOrientation(original)));
  final pasta = await getTemporaryDirectory();
  final arquivos = <File>[];

  LeituraConfiguracaoImagem? melhor;
  var melhorPontuacao = -1;

  try {
    for (final angulo in const [0, 90, 180, 270]) {
      final girada = img.copyRotate(base, angle: angulo);
      final bytesJpeg = img.encodeJpg(girada, quality: 92);
      final arquivo = File(
        p.join(
          pasta.path,
          'configuracao_${DateTime.now().microsecondsSinceEpoch}_$angulo.jpg',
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
    }
  } finally {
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

img.Image _redimensionar(img.Image imagem) {
  final maiorLado = imagem.width > imagem.height ? imagem.width : imagem.height;
  if (maiorLado <= 2400) return imagem;
  final escala = 2400 / maiorLado;
  return img.copyResize(
    imagem,
    width: (imagem.width * escala).round(),
    height: (imagem.height * escala).round(),
    interpolation: img.Interpolation.average,
  );
}

img.Image _realcar(img.Image imagem) {
  final cinza = img.grayscale(imagem);
  return img.adjustColor(cinza, contrast: 1.18, brightness: 1.03);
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
