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
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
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

  test('reads flow and pressure to their own fields', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota 42
FLUXO: 55,5 L/min
PRESSÃO DE INJEÇÃO: 120 bar
35 170g
''');

    expect(resultado.nomeModelo, 'Bota 42');
    expect(resultado.fluxo, 55.5);
    expect(resultado.pressao, 120);
    expect(resultado.temConfiguracaoDeMaquina, isTrue);
    expect(resultado.dosagens.single.numeracao, '35');
    expect(resultado.dosagens.single.dosagemGramas, 170);
  });

  test('leaves flow and pressure empty when the sheet has no labels', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Sandalia
36: 140 g
''');

    expect(resultado.fluxo, isNull);
    expect(resultado.pressao, isNull);
    expect(resultado.temConfiguracaoDeMaquina, isFalse);
  });

  test('reads a notebook page with a model code and machine parameters', () {
    final resultado = analisarTextoConfiguracao('''
3120
Aquecimento
Dica 55
Zona 1: 115
Zona 2: 115
Dosagem: 160
33 - 140
34 - 145
35 - 151
36 - 160
''');

    expect(resultado.nomeModelo, '3120');
    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['33:140.0', '34:145.0', '35:151.0', '36:160.0'],
    );
  });

  test('accepts other separators used by handwritten notes', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota
34 > 165
35 ~ 170
36 => 175
''');

    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['34:165.0', '35:170.0', '36:175.0'],
    );
  });

  test('fixes common OCR letter/number confusions in dosages', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota
34 - I40
35 - 1O5
S0 - 16O
''');

    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['34:140.0', '35:105.0', '50:160.0'],
    );
  });

  test('expande numerações escritas em faixa', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota
33/34 140
35/36: 150 g
''');

    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['33:140.0', '34:140.0', '35:150.0', '36:150.0'],
    );
  });

  test('aceita seta como separador', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota
34 → 165
35 → 170
''');

    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['34:165.0', '35:170.0'],
    );
  });

  test('descarta números soltos que não são dosagem', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota
34 - 1,40
35 - 170
TOTAL 1000
''');

    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['35:170.0'],
    );
  });

  test('não repete a mesma numeração e dosagem', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota
34 140
34: 140 g
''');

    expect(resultado.dosagens.length, 1);
    expect(resultado.dosagens.single.numeracao, '34');
  });

  test('pairs sizes and dosages when OCR splits the table columns', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota
33
140
34
145
35
151
''');

    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['33:140.0', '34:145.0', '35:151.0'],
    );
  });

  test('ignora lixo do OCR e não inventa modelo', () {
    final resultado = analisarTextoConfiguracao('''
LanteyueSsAc
-DesagensL fesa
33
35i11
3524A
-37-135
3841
39 -&255
Aqeçimnta
Bica: 55
''');

    expect(resultado.nomeModelo, isNull);
    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['37:135.0'],
    );
  });

  test('usa o código no começo da linha e lê a tabela de três colunas', () {
    final resultado = analisarTextoConfiguracao('''
3120 Maq 6
Resfriamento
Fluxo: 45
Pressao: 85
Dosagens/Peso
33-108 190
34 - 111 200
36-129,5 219
40-151 262
Aquecimento
Bico: 55
''');

    expect(resultado.nomeModelo, '3120');
    expect(resultado.fluxo, 45);
    expect(resultado.pressao, 85);
    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['33:108.0', '34:111.0', '36:129.5', '40:151.0'],
    );
  });

  test('descarta dosagem pequena demais para sapato', () {
    final resultado = analisarTextoConfiguracao('''
MODELO: Bota
34 12
35 11
36 140
''');

    expect(
      resultado.dosagens.map(
        (linha) => '${linha.numeracao}:${linha.dosagemGramas}',
      ),
      ['36:140.0'],
    );
  });
}
