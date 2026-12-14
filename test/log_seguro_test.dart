import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/utils/log_seguro.dart';

void main() {
  test('esconde e-mail, token e senha do log', () {
    final limpo = LogSeguro.limpar(
      'Falha ao entrar para ana.silva@empresa.com.br '
      'token eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abcdefghijk '
      'Authorization: Bearer abc123456789 senha=SegredoForte1',
    );

    expect(limpo, isNot(contains('ana.silva')));
    expect(limpo, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    expect(limpo, isNot(contains('abc123456789')));
    expect(limpo, isNot(contains('SegredoForte1')));
    expect(limpo, contains('[email]'));
    expect(limpo, contains('[token]'));
  });

  test('encurta textos muito longos', () {
    final limpo = LogSeguro.limpar('x' * 1000);
    expect(limpo.length, lessThanOrEqualTo(403));
    expect(limpo, endsWith('...'));
  });
}
