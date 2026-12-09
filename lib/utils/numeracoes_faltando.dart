/// Numerações que ficaram no meio de uma sequência reconhecida.
///
/// Só avisa quando a sequência tem um passo regular (a diferença que mais se
/// repete) e falta exatamente uma numeração entre duas existentes. Saltos
/// maiores são tratados como faixas que o modelo realmente não tem — antes,
/// uma tabela 34, 36, 40 acusava "38" só porque o passo calculado era 2.
/// Só considera numerações de calçado (10 a 70).
List<int> numeracoesFaltando(Iterable<String> numeracoes) {
  final numeros = <int>{};
  for (final numeracao in numeracoes) {
    final encontrado = RegExp(r'\d+').firstMatch(numeracao);
    final numero = int.tryParse(encontrado?.group(0) ?? '');
    if (numero != null && numero >= 10 && numero <= 70) numeros.add(numero);
  }
  if (numeros.length < 3) return const [];

  final ordenados = numeros.toList()..sort();
  final diferencas = <int>[
    for (var indice = 1; indice < ordenados.length; indice++)
      ordenados[indice] - ordenados[indice - 1],
  ];

  // Passo = diferença mais comum. Sem repetição não há sequência confiável,
  // então é melhor não avisar do que inventar numeração faltando.
  final contagem = <int, int>{};
  for (final diferenca in diferencas) {
    contagem[diferenca] = (contagem[diferenca] ?? 0) + 1;
  }
  var passo = 0;
  var ocorrencias = 0;
  for (final entrada in contagem.entries) {
    final melhor =
        entrada.value > ocorrencias ||
        (entrada.value == ocorrencias && (passo == 0 || entrada.key < passo));
    if (melhor) {
      passo = entrada.key;
      ocorrencias = entrada.value;
    }
  }
  if (passo <= 0 || ocorrencias < 2) return const [];

  final faltando = <int>[];
  for (var indice = 1; indice < ordenados.length; indice++) {
    final anterior = ordenados[indice - 1];
    final atual = ordenados[indice];
    // Buraco de exatamente uma numeração dentro do passo reconhecido.
    if (atual - anterior == passo * 2) faltando.add(anterior + passo);
  }
  return faltando;
}
