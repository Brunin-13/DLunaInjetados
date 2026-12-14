import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guarda as regras que precisam valer no servidor.
///
/// Não substitui um teste com Supabase real, mas impede que uma edição futura
/// remova a policy ou devolva o status real de quem escolheu "Invisível".
void main() {
  final sql = File(
    'supabase/migrations/20261215_presenca_usuarios.sql',
  ).readAsStringSync();

  test('cada membro altera somente a própria linha de presença', () {
    expect(
      sql,
      contains('CREATE POLICY presenca_propria_update ON public.presenca'),
    );
    expect(sql, contains('USING (user_id = auth.uid())'));
    expect(sql, contains('WITH CHECK (user_id = auth.uid())'));
    expect(
      sql,
      contains('GRANT UPDATE (status_escolhido) ON public.presenca'),
    );
  });

  test('o status efetivo esconde o invisível e expira em 10 minutos', () {
    expect(sql, contains('interval \'10 minutes\''));
    expect(sql, contains("WHEN pr.status_escolhido = 'invisivel'"));
    expect(sql, contains('THEN \'offline\''));
    expect(sql, contains('THEN \'invisivel\''));
  });

  test('a atividade devolve só ação e contexto, com autor', () {
    expect(sql, contains('ALTER TABLE public.historico ADD COLUMN IF NOT EXISTS usuario_id uuid'));
    expect(sql, contains('CREATE OR REPLACE FUNCTION public.atividade_usuario'));
    expect(sql, contains('h.usuario_id = p_user'));
    expect(sql, contains('h.contexto'));
    expect(sql, isNot(contains('valor_antigo')));
    expect(sql, isNot(contains('valor_novo')));
  });

  test('ninguém revoga acesso pela aba de usuários', () {
    expect(sql, isNot(contains('DELETE FROM public.membros')));
    expect(sql, isNot(contains('revogar_dispositivo')));
  });
}
