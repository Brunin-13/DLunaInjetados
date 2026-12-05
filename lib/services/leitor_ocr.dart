import 'leitor_ocr_stub.dart'
    if (dart.library.io) 'leitor_ocr_native.dart'
    as implementation;

Future<String> reconhecerTextoDaImagem(String caminho) {
  return implementation.reconhecerTextoDaImagem(caminho);
}

/// Libera o reconhecedor do ML Kit depois de uma leitura.
Future<void> liberarReconhecedor() {
  return implementation.liberarReconhecedor();
}
