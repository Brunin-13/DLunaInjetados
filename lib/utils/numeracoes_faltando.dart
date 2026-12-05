/// Numerações que ficaram no meio de uma sequência reconhecida.
///
/// O passo entre as numerações existentes é respeitado (o máximo divisor comum
/// das diferenças), então uma tabela só de números pares, como 34, 36 e 38,
/// não gera aviso. Só considera numerações de calçado (10 a 70).
List<int> numeracoesFaltando(Iterable<String> numeracoes) {
  final numeros = <int>{};
  for (final numeracao in numeracoes) {
    final encontrado = RegExp(r'\d+').firstMatch(numeracao);
    final numero = int.tryParse(encontrado?.group(0) ?? '');
    if (numero != null && numero >= 10 && numero <= 70) numeros.add(numero);
  }
  if (numeros.length < 2) return const [];

  final ordenados = numeros.toList()..sort();
  var passo = 0;
  for (var indice = 1; indice < ordenados.length; indice++) {
    passo = _mdc(passo, ordenados[indice] - ordenados[indice - 1]);
  }
  if (passo <= 0) return const [];

  final faltando = <int>[];
  for (
    var numero = ordenados.first;
    numero <= ordenados.last;
    numero += passo
  ) {
    if (!numeros.contains(numero)) faltando.add(numero);
  }
  return faltando;
}

int _mdc(int a, int b) => b == 0 ? a : _mdc(b, a % b);
