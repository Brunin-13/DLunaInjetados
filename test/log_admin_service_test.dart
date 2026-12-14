import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/services/log_admin_service.dart';

void main() {
  AcaoAdmin acao(String codigo) => AcaoAdmin(
    quando: DateTime(2026, 12, 18),
    autorId: 'admin',
    autorNome: 'Ana',
    acao: codigo,
    alvoId: 'membro',
    alvoNome: 'Bruno',
    detalhe: '',
  );

  test('as ações do log têm título legível', () {
    expect(acao('papel_alterado').titulo, 'Papel alterado');
    expect(acao('membro_removido').titulo, 'Membro removido');
    expect(acao('aparelho_revogado').titulo, 'Aparelho revogado');
    expect(acao('aparelho_autorizado').titulo, 'Aparelho autorizado');
  });

  test('ação desconhecida não aparece vazia', () {
    expect(acao('').titulo, 'Ação administrativa');
    expect(acao('outra_coisa').titulo, 'outra_coisa');
  });
}
