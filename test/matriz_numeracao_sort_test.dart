import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/utils/matriz_numeracao_sort.dart';

void main() {
  test('orders R1 after its number regardless of insertion order or case', () {
    final numeracoes = ['35', '34 r1', '35 R1', '34'];

    numeracoes.sort(compararNumeracaoMatriz);

    expect(numeracoes, ['34', '34 r1', '35', '35 R1']);
  });
}
