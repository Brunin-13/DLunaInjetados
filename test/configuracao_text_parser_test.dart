import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/services/configuracao_text_parser.dart';

void main() {
  test('reads model and size dosages and sorts R1 after its number', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota 42
35 170g
34 r1: 168,5 g
34 | 165 g
''');

    expect(resultado.nomeModelo, 'Bota 42');
    expect(
      resultado.dosagens
          .map((linha) => '${linha.numeracao}:${linha.dosagemGramas}'),
      ['34:165.0', '34 R1:168.5', '35:170.0'],
    );
  });

  test('ignores rows without a positive dosage', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Sandalia
34
35: 0
36: 140 g
''');

    expect(resultado.dosagens.length, 1);
    expect(resultado.dosagens.single.numeracao, '36');
    expect(resultado.dosagens.single.dosagemGramas, 140);
  });
}
