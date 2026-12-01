int compararNumeracaoMatriz(String esquerda, String direita) {
  final textoEsquerda = esquerda.trim();
  final textoDireita = direita.trim();
  final numeroEsquerda = _extrairNumero(textoEsquerda);
  final numeroDireita = _extrairNumero(textoDireita);

  if (numeroEsquerda != null && numeroDireita != null) {
    final comparacaoNumero = numeroEsquerda.compareTo(numeroDireita);
    if (comparacaoNumero != 0) return comparacaoNumero;

    final esquerdaR1 = _terminaComR1(textoEsquerda);
    final direitaR1 = _terminaComR1(textoDireita);
    if (esquerdaR1 != direitaR1) return esquerdaR1 ? 1 : -1;
  } else if (numeroEsquerda != null) {
    return -1;
  } else if (numeroDireita != null) {
    return 1;
  }

  return textoEsquerda.toLowerCase().compareTo(textoDireita.toLowerCase());
}

double? _extrairNumero(String texto) {
  final match = RegExp(r'^(\d+(?:[.,]\d+)?)').firstMatch(texto);
  return double.tryParse(match?.group(1)?.replaceAll(',', '.') ?? '');
}

bool _terminaComR1(String texto) {
  return RegExp(r'\bR\s*1$', caseSensitive: false).hasMatch(texto);
}
