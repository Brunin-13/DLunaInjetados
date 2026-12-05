import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

TextRecognizer? _reconhecedor;

TextRecognizer _obterReconhecedor() =>
    _reconhecedor ??= TextRecognizer(script: TextRecognitionScript.latin);

Future<String> reconhecerTextoDaImagem(String caminho) async {
  final imagem = InputImage.fromFilePath(caminho);
  final resultado = await _obterReconhecedor().processImage(imagem);
  return resultado.text;
}

/// Fecha o reconhecedor para liberar memória depois de uma leitura.
Future<void> liberarReconhecedor() async {
  await _reconhecedor?.close();
  _reconhecedor = null;
}
