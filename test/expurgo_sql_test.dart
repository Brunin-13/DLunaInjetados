import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guarda as regras que precisam existir no servidor.
///
/// Não substitui um teste com Supabase real, mas impede que uma edição futura
/// devolva a limpeza em lote pelo cliente, a retenção de 5 anos ou a autoria
/// "adivinhada" pelo nome.
void main() {
  final expurgo = File(
    'supabase/migrations/20261216_expurgo_seguro.sql',
  ).readAsStringSync();
  final autoria = File(
    'supabase/migrations/20261216_autoria_historico.sql',
  ).readAsStringSync();
  final logAdmin = File(
    'supabase/migrations/20261216_log_admin.sql',
  ).readAsStringSync();

  test('a limpeza definitiva é uma função do banco, só para administrador', () {
    expect(
      expurgo,
      contains(
        'CREATE OR REPLACE FUNCTION public.limpar_exclusoes_confirmadas()',
      ),
    );
    expect(expurgo, contains('IF NOT public.eh_admin() THEN'));
    expect(
      expurgo,
      contains(
        'GRANT EXECUTE ON FUNCTION public.limpar_exclusoes_confirmadas()',
      ),
    );
    expect(expurgo, contains('TO authenticated'));
  });

  test(
    'a rotina apaga sem depender do autor e sem derrubar as outras tabelas',
    () {
      expect(expurgo, contains("set_config('request.jwt.claims', '{}', true)"));
      expect(expurgo, contains('EXCEPTION WHEN others THEN'));
      expect(expurgo, contains('RAISE WARNING'));
      expect(expurgo, contains('public.expurgar_tabela('));
      expect(expurgo, contains('INSERT INTO public.expurgo_log'));
    },
  );

  test('o histórico fica 24 meses no servidor', () {
    expect(expurgo, contains('730::bigint'));
    expect(expurgo, isNot(contains('5::bigint * 365')));
  });

  test('as rotinas internas não ficam expostas ao aplicativo', () {
    for (final funcao in [
      'public.expurgar_tabela(text, bigint, text, uuid)',
      'public.executar_expurgo(bigint, bigint, text, uuid)',
      'public.expurgar_dados_antigos()',
    ]) {
      expect(
        expurgo,
        contains('REVOKE EXECUTE ON FUNCTION $funcao'),
        reason: 'revogação ausente para $funcao',
      );
    }
    expect(
      expurgo,
      isNot(contains('GRANT EXECUTE ON FUNCTION public.executar_expurgo')),
    );
  });

  test('a autoria antiga é preenchida uma vez e o nome deixa de valer', () {
    expect(autoria, contains('UPDATE public.historico h'));
    expect(autoria, contains('SET usuario_id = n.id'));
    expect(autoria, contains('n.total = 1'));
    expect(autoria, contains('h.usuario_id = p_user'));
    expect(autoria, isNot(contains('h.nome_usuario = p.nome')));
    expect(autoria, contains('h.usuario_id = m.user_id'));
  });

  test('ações administrativas ficam registradas e só o admin lê', () {
    expect(logAdmin, contains('CREATE TABLE IF NOT EXISTS public.log_admin'));
    expect(
      logAdmin,
      contains('FOR SELECT TO authenticated USING (public.eh_admin())'),
    );
    expect(logAdmin, contains("'papel_alterado'"));
    expect(logAdmin, contains("'membro_removido'"));
    expect(logAdmin, contains("'aparelho_revogado'"));
    expect(logAdmin, contains("'aparelho_autorizado'"));
    expect(logAdmin, contains('SECURITY DEFINER'));
  });
}
