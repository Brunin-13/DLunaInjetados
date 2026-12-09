-- Código único de acesso à fábrica.
--
-- Um banco Supabase = uma fábrica. Quem tem conta E o código vira membro.
-- Sem ser membro, ninguém lê nem grava — nem usando a chave pública direto
-- na API. A trava fica no banco (RLS), não no aplicativo.
--
-- Como usar:
--   1. Rode este arquivo no SQL Editor.
--   2. Veja o código gerado:
--        SELECT codigo FROM public.acesso_fabrica;
--   3. Para escolher um código seu (ex.: Dluna242006$):
--        UPDATE public.acesso_fabrica SET codigo = 'Dluna242006$';
--
-- Pode rodar mais de uma vez sem perder os membros já cadastrados.

-- ---------------------------------------------------------------------------
-- 0. Compatibilidade com a versão anterior (que usava a tabela `fabricas`)
-- ---------------------------------------------------------------------------
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'membros'
          AND column_name = 'fabrica_id'
    ) THEN
        DROP TABLE public.membros CASCADE;
        DROP TABLE public.fabricas CASCADE;
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 1. Tabelas: o código e quem já entrou
-- ---------------------------------------------------------------------------

-- Uma linha só (id boolean + check). O código é o segredo da fábrica.
CREATE TABLE IF NOT EXISTS public.acesso_fabrica (
    id boolean PRIMARY KEY DEFAULT true CHECK (id),
    codigo text NOT NULL,
    criado_em timestamptz NOT NULL DEFAULT now(),
    atualizado_em timestamptz
);

-- Código aleatório de 12 caracteres, sem letras/números fáceis de confundir.
CREATE OR REPLACE FUNCTION public.gerar_codigo_fabrica()
RETURNS text
LANGUAGE sql
VOLATILE
AS $$
    SELECT string_agg(
        substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
               (floor(random() * 32) + 1)::int, 1),
        ''
    )
    FROM generate_series(1, 12);
$$;

INSERT INTO public.acesso_fabrica (codigo)
SELECT public.gerar_codigo_fabrica()
WHERE NOT EXISTS (SELECT 1 FROM public.acesso_fabrica);

CREATE TABLE IF NOT EXISTS public.membros (
    user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    criado_em timestamptz NOT NULL DEFAULT now()
);

-- Contas que já existiam passam a ser membros, para o aplicativo continuar
-- funcionando depois desta migration. Só roda se ninguém for membro ainda,
-- para uma segunda execução não readicionar quem foi removido.
INSERT INTO public.membros (user_id)
SELECT u.id FROM auth.users u
WHERE NOT EXISTS (SELECT 1 FROM public.membros)
ON CONFLICT (user_id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 2. Funções
-- ---------------------------------------------------------------------------

-- O usuário logado é membro da fábrica?
CREATE OR REPLACE FUNCTION public.tem_acesso()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.membros WHERE user_id = auth.uid()
    );
$$;

-- Confere o código e marca a conta como membro.
CREATE OR REPLACE FUNCTION public.entrar_fabrica(p_codigo text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_confere boolean;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Faça login antes de digitar o código.'
            USING ERRCODE = '28000';
    END IF;

    IF p_codigo IS NULL OR btrim(p_codigo) = '' THEN
        RAISE EXCEPTION 'Informe o código da fábrica.' USING ERRCODE = '22023';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.acesso_fabrica
        WHERE upper(codigo) = upper(btrim(p_codigo))
    ) INTO v_confere;

    IF NOT v_confere THEN
        RAISE EXCEPTION 'Código da fábrica inválido.' USING ERRCODE = '28P01';
    END IF;

    INSERT INTO public.membros (user_id) VALUES (v_uid)
    ON CONFLICT (user_id) DO NOTHING;

    RETURN true;
END;
$$;

-- Remove o vínculo desta conta com a fábrica.
CREATE OR REPLACE FUNCTION public.sair_fabrica()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN;
    END IF;
    DELETE FROM public.membros WHERE user_id = auth.uid();
END;
$$;

GRANT EXECUTE ON FUNCTION public.entrar_fabrica(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sair_fabrica() TO authenticated;
GRANT EXECUTE ON FUNCTION public.tem_acesso() TO authenticated;

REVOKE EXECUTE ON FUNCTION public.entrar_fabrica(text) FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.sair_fabrica() FROM anon, public;

-- ---------------------------------------------------------------------------
-- 3. RLS das tabelas de dados: só membros
-- ---------------------------------------------------------------------------

-- Necessário para o papel autenticado enxergar as tabelas do schema. É
-- idempotente e garante o acesso mesmo se a migration antiga não rodou.
GRANT USAGE ON SCHEMA public TO authenticated;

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
    FOREACH tabela IN ARRAY tabelas LOOP
        IF to_regclass('public.' || tabela) IS NULL THEN
            CONTINUE;
        END IF;

        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tabela);

        -- Tira o acesso anônimo (chave pública sem login).
        EXECUTE format('REVOKE ALL ON public.%I FROM anon', tabela);
        EXECUTE format(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON public.%I TO authenticated',
            tabela
        );

        -- Remove TODAS as policies antigas: como são permissivas, uma
        -- `USING (true)` esquecida anularia a trava nova.
        FOR politica IN
            SELECT policyname
            FROM pg_policies
            WHERE schemaname = 'public' AND tablename = tabela
        LOOP
            EXECUTE format(
                'DROP POLICY %I ON public.%I', politica.policyname, tabela
            );
        END LOOP;

        EXECUTE format(
            'CREATE POLICY %I ON public.%I FOR ALL TO authenticated '
            'USING (public.tem_acesso()) WITH CHECK (public.tem_acesso())',
            'acesso_fabrica_' || tabela, tabela
        );
    END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- 4. Tabelas de controle
-- ---------------------------------------------------------------------------

ALTER TABLE public.acesso_fabrica ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membros ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.acesso_fabrica FROM anon, authenticated;
REVOKE ALL ON public.membros FROM anon;

-- Cada pessoa vê só a própria linha de membro; ninguém escreve direto.
GRANT SELECT ON public.membros TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.membros FROM authenticated;

DROP POLICY IF EXISTS membros_proprio_select ON public.membros;
CREATE POLICY membros_proprio_select ON public.membros
    FOR SELECT TO authenticated USING (user_id = auth.uid());

-- Perfis: cada um lê/escreve o próprio nome; membros leem os nomes da equipe.
ALTER TABLE public.perfis ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.perfis FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.perfis TO authenticated;

DROP POLICY IF EXISTS perfis_select ON public.perfis;
CREATE POLICY perfis_select ON public.perfis
    FOR SELECT TO authenticated
    USING (id = auth.uid() OR public.tem_acesso());

DROP POLICY IF EXISTS perfis_insert ON public.perfis;
CREATE POLICY perfis_insert ON public.perfis
    FOR INSERT TO authenticated WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS perfis_update ON public.perfis;
CREATE POLICY perfis_update ON public.perfis
    FOR UPDATE TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

-- ---------------------------------------------------------------------------
-- 5. Conferência
-- ---------------------------------------------------------------------------
-- SELECT codigo FROM public.acesso_fabrica;
