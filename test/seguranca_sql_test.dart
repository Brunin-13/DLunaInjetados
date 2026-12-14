import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regras que precisam valer no servidor e no build.
///
/// Não substitui um teste com Supabase real, mas impede que uma edição futura
/// devolva a policy `FOR ALL` do histórico, o nome de autor enviado pelo
/// cliente ou o backup do Android ligado.
void main() {
  String ler(String caminho) => File(caminho).readAsStringSync();

  final historico = ler(
    'supabase/migrations/20261217_historico_append_only.sql',
  );
  final trava = ler('supabase/migrations/20261214_trava_acesso_fabrica.sql');
  final mural = ler('supabase/migrations/20261217_autoria_mural.sql');
  final limites = ler('supabase/migrations/20261217_mural_limites.sql');
  final revogacao = ler('supabase/migrations/20261217_revogacao_aparelho.sql');
  final votos = ler('supabase/migrations/20261218_votos_comentarios.sql');
  final funcao = ler('supabase/migrations/20261219_funcao_membros.sql');
  final manifesto = ler('android/app/src/main/AndroidManifest.xml');

  test('o histórico é append-only no banco', () {
    expect(
      historico,
      contains('REVOKE UPDATE, DELETE, TRUNCATE ON public.historico'),
    );
    expect(historico, contains('FOR SELECT TO authenticated'));
    expect(historico, contains('FOR INSERT TO authenticated'));
    expect(historico, isNot(contains('FOR ALL TO authenticated')));
    expect(historico, contains('NEW.deletado_em := NULL'));
  });

  test('o autor do histórico vem do perfil, não do cliente', () {
    expect(historico, contains('NEW.usuario_id := auth.uid()'));
    expect(historico, contains('NEW.nome_usuario := v_nome'));
    expect(historico, contains('FROM public.perfis p'));
  });

  test('a trava não devolve policy FOR ALL para o histórico', () {
    expect(trava, contains("IF tabela = 'historico' THEN"));
    expect(trava, contains('acesso_fabrica_historico_select'));
    expect(trava, contains('acesso_fabrica_historico_insert'));
  });

  test('o autor do mural é carimbado e imutável', () {
    expect(mural, contains('BEFORE INSERT OR UPDATE'));
    expect(mural, contains('NEW.nome_usuario := OLD.nome_usuario'));
    expect(mural, contains('NEW.nome_usuario := v_nome'));
    for (final tabela in ['observacoes', 'matriz_qualidade']) {
      expect(mural, contains(tabela));
    }
  });

  test('o mural tem limite de texto e lista fechada de tags', () {
    expect(limites, contains('observacoes_texto_tamanho'));
    expect(limites, contains('BETWEEN 1 AND 2000'));
    expect(limites, contains('observacoes_tag_valida'));
    for (final tag in [
      'Geral',
      'Produção',
      'Qualidade',
      'Manutenção',
      'Segurança',
      'Ideia',
      'Urgente',
    ]) {
      expect(limites, contains("'$tag'"), reason: 'tag ausente: $tag');
    }
  });

  test('a tag de função é fechada e só o administrador altera', () {
    expect(funcao, contains('membros_funcao_check'));
    for (final tag in ['chefe', 'misturador', 'auxiliar']) {
      expect(funcao, contains("'$tag'"), reason: 'tag ausente: $tag');
    }
    expect(funcao, contains('funcao IS NULL'));
    expect(
      funcao,
      contains('CREATE OR REPLACE FUNCTION public.definir_funcao'),
    );
    expect(funcao, contains('IF NOT public.eh_admin()'));
    expect(funcao, contains('FROM anon, public'));
  });

  test('o backup do Android está desligado e com regras explícitas', () {
    expect(manifesto, contains('android:allowBackup="false"'));
    expect(
      manifesto,
      contains('android:fullBackupContent="@xml/backup_rules"'),
    );
    expect(
      manifesto,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    expect(
      File('android/app/src/main/res/xml/backup_rules.xml').existsSync(),
      isTrue,
    );
    expect(
      File(
        'android/app/src/main/res/xml/data_extraction_rules.xml',
      ).existsSync(),
      isTrue,
    );
  });

  test('a revogação de aparelho vale na API, não só na tela', () {
    expect(revogacao, contains('ADD COLUMN IF NOT EXISTS session_id uuid'));
    expect(revogacao, contains("auth.jwt() ->> 'session_id'"));
    expect(revogacao, contains('d.revogado_em IS NOT NULL'));
    expect(revogacao, contains('DELETE FROM auth.sessions'));
    expect(
      revogacao,
      contains('Você não pode revogar o aparelho que está usando'),
    );
    expect(
      revogacao,
      contains('CREATE OR REPLACE FUNCTION public.tem_acesso()'),
    );
    expect(
      revogacao,
      contains('CREATE OR REPLACE FUNCTION public.autorizar_dispositivo'),
    );
  });

  test('voto e comentário têm tabela própria e autor do servidor', () {
    expect(
      votos,
      contains('CREATE TABLE IF NOT EXISTS public.observacao_votos'),
    );
    expect(
      votos,
      contains('CREATE TABLE IF NOT EXISTS public.observacao_comentarios'),
    );
    expect(votos, contains('user_id = auth.uid()'));
    expect(votos, contains('NEW.user_id := auth.uid()'));
    expect(votos, contains('NEW.user_id := OLD.user_id'));
    expect(votos, contains('CREATE OR REPLACE FUNCTION public.projetar_mural'));
    expect(
      votos,
      contains('CREATE OR REPLACE FUNCTION public.votar_observacao'),
    );
    expect(
      votos,
      contains('CREATE OR REPLACE FUNCTION public.comentar_observacao'),
    );
    expect(
      votos,
      contains('CREATE OR REPLACE FUNCTION public.excluir_comentario'),
    );
  });

  test('o JSON de votos/comentários é somente leitura na prática', () {
    expect(
      votos,
      contains('CREATE OR REPLACE FUNCTION public.congela_json_mural'),
    );
    expect(votos, contains('BEFORE INSERT OR UPDATE ON public.observacoes'));
    expect(votos, contains('NEW.votos_usuarios'));
    expect(votos, contains('NEW.comentarios'));
    expect(votos, contains('FROM public.observacao_votos'));
    expect(votos, contains('FROM public.observacao_comentarios'));
    expect(votos, isNot(contains('REVOKE UPDATE ON public.observacoes')));
  });
}
