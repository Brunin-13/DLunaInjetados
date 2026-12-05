import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/utils/numeracoes_faltando.dart';

void main() {
  test('aponta as numerações que faltam na sequência', () {
    expect(numeracoesFaltando(['33', '34', '36', '40']), [35, 37, 38, 39]);
  });

  test('não aponta nada quando a sequência está completa', () {
    expect(numeracoesFaltando(['33', '34', '35', '36']), isEmpty);
  });

  test('respeita tabelas só de números pares', () {
    expect(numeracoesFaltando(['34', '36', '38', '40']), isEmpty);
  });

  test('considera R1 como a mesma numeração', () {
    expect(numeracoesFaltando(['34', '34 R1', '35']), isEmpty);
  });

  test('não avisa com uma numeração só', () {
    expect(numeracoesFaltando(['34']), isEmpty);
    expect(numeracoesFaltando(const []), isEmpty);
  });

  test('ignora números fora da faixa de calçado', () {
    expect(numeracoesFaltando(['9', '34', '35', '100']), isEmpty);
  });
}
