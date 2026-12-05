-- Libera as tabelas sincronizadas para usuários logados (papel `authenticated`).
--
-- O aplicativo agora exige login (Supabase Auth, e-mail + senha). As policies
-- antigas eram só para `anon`; sem esta migration o login funcionaria, mas o
-- envio e o download dos dados seriam bloqueados pelo RLS.
--
-- Esta migration NÃO remove o acesso anônimo existente. Ela apenas acrescenta
-- as policies e permissões do papel `authenticated`, então pode ser aplicada
-- com segurança em um banco que ainda esteja em modo anônimo.
--
-- Tabelas que ainda não existirem são ignoradas, então a ordem de execução em
-- relação às demais migrations não importa.

GRANT USAGE ON SCHEMA public TO authenticated;

DO $$
DECLARE
    tabela text;
    tabelas text[] := ARRAY[
        'injetoras',
        'modelos_sapato',
        'materiais',
        'calcados',
        'injetora_modelos',
        'aquecimentos_modelo',
        'configuracoes_injecao',
        'parametros',
        'matriz_qualidade',
        'matrizes',
        'observacoes',
        'categorias_material',
        'subcategorias_material',
        'materias_disponiveis',
        'historico',
        'configuracao',
        'configuracao_geral',
        'conflitos'
    ];
BEGIN
    FOREACH tabela IN ARRAY tabelas LOOP
        IF to_regclass('public.' || tabela) IS NULL THEN
            CONTINUE;
        END IF;

        EXECUTE format(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON public.%I TO authenticated',
            tabela
        );
        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tabela);

        EXECUTE format(
            'DROP POLICY IF EXISTS %I ON public.%I',
            'authenticated_select_' || tabela, tabela
        );
        EXECUTE format(
            'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (true)',
            'authenticated_select_' || tabela, tabela
        );

        EXECUTE format(
            'DROP POLICY IF EXISTS %I ON public.%I',
            'authenticated_insert_' || tabela, tabela
        );
        EXECUTE format(
            'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (true)',
            'authenticated_insert_' || tabela, tabela
        );

        EXECUTE format(
            'DROP POLICY IF EXISTS %I ON public.%I',
            'authenticated_update_' || tabela, tabela
        );
        EXECUTE format(
            'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (true) WITH CHECK (true)',
            'authenticated_update_' || tabela, tabela
        );

        EXECUTE format(
            'DROP POLICY IF EXISTS %I ON public.%I',
            'authenticated_delete_' || tabela, tabela
        );
        EXECUTE format(
            'CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (true)',
            'authenticated_delete_' || tabela, tabela
        );
    END LOOP;
END $$;
