-- Reaplica a trava de acesso da fábrica (pode rodar quantas vezes quiser).
--
-- Serve de rede de segurança: se alguém rodar `supabase/schema.sql` de uma
-- versão antiga, ou a `20261130_restore_anon_sync.sql` (removida do
-- repositório), o banco volta a aceitar o papel `anon` com a chave publicável
-- que fica dentro do APK. Esta migration fecha isso de novo:
--   1. revoga todo acesso do papel `anon`;
--   2. apaga QUALQUER policy permissiva que tenha sobrado;
--   3. recria a policy única por membro da fábrica;
--   4. garante RLS ligado nas tabelas de controle.
--
-- Sem a migration 20261208_fabrica_acesso.sql (tabelas `acesso_fabrica`,
-- `membros` e a função `tem_acesso()`), esta migration não faz nada e avisa.
--
-- Resultado esperado depois de rodar: com a chave publicável, direto na API,
-- qualquer tabela responde `401 permission denied for table ...`.

DO $$
DECLARE
    tabela text;
    politica record;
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
    -- Sem a base do 20261208 não há como montar a policy por membro.
    IF to_regclass('public.acesso_fabrica') IS NULL
       OR to_regclass('public.membros') IS NULL
       OR to_regprocedure('public.tem_acesso()') IS NULL THEN
        RAISE NOTICE
            'Trava ignorada: rode antes a 20261208_fabrica_acesso.sql.';
        RETURN;
    END IF;

    -- Ninguém anônimo enxerga dados. (O USAGE no schema permanece: sem
    -- privilégio de tabela e sem policy, ele não dá acesso a nada e é o que
    -- mantém o RPC de keepalive funcionando.)

    FOREACH tabela IN ARRAY tabelas LOOP
        IF to_regclass('public.' || tabela) IS NULL THEN
            CONTINUE;
        END IF;

        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tabela);
        EXECUTE format('REVOKE ALL ON public.%I FROM anon', tabela);

        -- Policies permissivas se somam (OR). Uma `USING (true)` esquecida
        -- anula a trava, então todas são removidas antes de recriar.
        FOR politica IN
            SELECT policyname
            FROM pg_policies
            WHERE schemaname = 'public' AND tablename = tabela
        LOOP
            EXECUTE format('DROP POLICY %I ON public.%I', politica.policyname, tabela);
        END LOOP;

        -- O histórico é append-only: leitura e inserção, sem edição nem
        -- exclusão. Recriar uma policy FOR ALL aqui desfaria a auditoria.
        IF tabela = 'historico' THEN
            EXECUTE format(
                'REVOKE UPDATE, DELETE, TRUNCATE ON public.%I '
                'FROM anon, authenticated',
                tabela
            );
            EXECUTE format(
                'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated '
                'USING (public.tem_acesso())',
                'acesso_fabrica_historico_select', tabela
            );
            EXECUTE format(
                'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated '
                'WITH CHECK (public.tem_acesso())',
                'acesso_fabrica_historico_insert', tabela
            );
            CONTINUE;
        END IF;

        EXECUTE format(
            'CREATE POLICY %I ON public.%I FOR ALL TO authenticated '
            'USING (public.tem_acesso()) WITH CHECK (public.tem_acesso())',
            'acesso_fabrica_' || tabela, tabela
        );
    END LOOP;

    -- Tabelas de controle continuam invisíveis para quem não é membro.
    EXECUTE 'ALTER TABLE public.acesso_fabrica ENABLE ROW LEVEL SECURITY';
    EXECUTE 'ALTER TABLE public.membros ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON public.acesso_fabrica FROM anon, authenticated';
    EXECUTE 'REVOKE ALL ON public.membros FROM anon';

    -- O código da fábrica não pode ser lido nem com login válido.
    IF EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'public' AND tablename = 'acesso_fabrica'
    ) THEN
        FOR politica IN
            SELECT policyname FROM pg_policies
            WHERE schemaname = 'public' AND tablename = 'acesso_fabrica'
        LOOP
            EXECUTE format(
                'DROP POLICY %I ON public.acesso_fabrica',
                politica.policyname
            );
        END LOOP;
    END IF;

    -- Entrar na fábrica exige login; ninguém anônimo chama o RPC.
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.entrar_fabrica(text) FROM anon, public';
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.sair_fabrica() FROM anon, public';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.entrar_fabrica(text) TO authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.sair_fabrica() TO authenticated';
END $$;
