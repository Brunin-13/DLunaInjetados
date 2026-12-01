import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

Future<String> reconhecerTextoDaImagem(String caminho) async {
  final reconhecedor = TextRecognizer(
    script: TextRecognitionScript.latin,
  );
  try {
    final imagem = InputImage.fromFilePath(caminho);
    final resultado = await reconhecedor.processImage(imagem);
    return resultado.text;
  } finally {
    await reconhecedor.close();
  }
}
