-- Fabrica com codigo de acesso (ID da fabrica) + RLS por membro.
--
-- Modelo: UM banco Supabase = UMA fabrica.
--   * Toda pessoa com conta e com o codigo da fabrica vira "membro".
--   * Ninguem sem ser membro le ou grava dados, nem usando a chave publica
--     direto na API. A trava fica no banco, nao no aplicativo.
--
-- Como usar:
--   1. Rode esta migration no SQL Editor do projeto.
--   2. Veja o codigo gerado:
--        SELECT nome, codigo FROM public.fabricas;
--   3. Para escolher um codigo seu (ex.: Dluna242006$):
--        UPDATE public.fabricas SET codigo = 'Dluna242006$';
--
-- Pode rodar mais de uma vez sem perder dados.

-- ---------------------------------------------------------------------------
-- 1. Tabelas de fabrica e de membros
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.fabricas (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nome text NOT NULL DEFAULT 'Minha fábrica',
    codigo text NOT NULL UNIQUE,
    criado_em timestamptz NOT NULL DEFAULT now(),
    atualizado_em timestamptz
);

-- Uma fabrica por banco: o indice unico em (true) impede uma segunda linha.
CREATE UNIQUE INDEX IF NOT EXISTS fabricas_uma_por_banco
    ON public.fabricas ((true));

CREATE TABLE IF NOT EXISTS public.membros (
    user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    fabrica_id uuid NOT NULL REFERENCES public.fabricas(id) ON DELETE CASCADE,
    papel text NOT NULL DEFAULT 'operador'
        CHECK (papel IN ('admin', 'operador')),
    criado_em timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS membros_fabrica_idx ON public.membros (fabrica_id);

-- Codigo aleatorio de 12 caracteres, sem letras/numeros faceis de confundir.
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

-- Cria a fabrica do banco atual se ainda nao existir.
INSERT INTO public.fabricas (nome, codigo)
SELECT 'Fábrica principal', public.gerar_codigo_fabrica()
WHERE NOT EXISTS (SELECT 1 FROM public.fabricas);

-- Contas que ja existiam passam a ser membros (a mais antiga vira admin),
-- para o aplicativo continuar funcionando depois desta migration.
INSERT INTO public.membros (user_id, fabrica_id, papel)
SELECT
    u.id,
    (SELECT id FROM public.fabricas ORDER BY criado_em LIMIT 1),
    CASE WHEN row_number() OVER (ORDER BY u.created_at) = 1
         THEN 'admin' ELSE 'operador' END
FROM auth.users u
ON CONFLICT (user_id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 2. Funcoes de acesso
-- ---------------------------------------------------------------------------

-- Versao do schema: o aplicativo usa para conferir se o SQL foi aplicado.
CREATE OR REPLACE FUNCTION public.versao_fabrica()
RETURNS text
LANGUAGE sql
STABLE
AS $$ SELECT '20261208'::text $$;

-- O usuario logado e membro da fabrica?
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

CREATE OR REPLACE FUNCTION public.sou_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.membros
        WHERE user_id = auth.uid() AND papel = 'admin'
    );
$$;

-- Entra na fabrica com o codigo (ID). A primeira pessoa vira admin.
CREATE OR REPLACE FUNCTION public.entrar_fabrica(p_codigo text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_fabrica public.fabricas;
    v_uid uuid := auth.uid();
    v_papel text;
    v_ja_tem_membro boolean;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Faça login antes de entrar na fábrica.'
            USING ERRCODE = '28000';
    END IF;

    IF p_codigo IS NULL OR btrim(p_codigo) = '' THEN
        RAISE EXCEPTION 'Informe o ID da fábrica.' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_fabrica
    FROM public.fabricas
    WHERE upper(codigo) = upper(btrim(p_codigo))
    LIMIT 1;

    IF v_fabrica.id IS NULL THEN
        RAISE EXCEPTION 'ID da fábrica inválido.' USING ERRCODE = '28P01';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.membros WHERE fabrica_id = v_fabrica.id
    ) INTO v_ja_tem_membro;

    v_papel := CASE WHEN v_ja_tem_membro THEN 'operador' ELSE 'admin' END;

    INSERT INTO public.membros (user_id, fabrica_id, papel)
    VALUES (v_uid, v_fabrica.id, v_papel)
    ON CONFLICT (user_id) DO UPDATE
        SET fabrica_id = excluded.fabrica_id
    RETURNING papel INTO v_papel;

    RETURN jsonb_build_object(
        'fabrica_id', v_fabrica.id,
        'nome', v_fabrica.nome,
        'papel', v_papel
    );
END;
$$;

-- Sai da fabrica neste aparelho/conta.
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

-- Dados da fabrica do usuario logado (nome + papel). Nao expoe o codigo.
CREATE OR REPLACE FUNCTION public.minha_fabrica()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT jsonb_build_object(
        'nome', f.nome,
        'papel', m.papel
    )
    FROM public.membros m
    JOIN public.fabricas f ON f.id = m.fabrica_id
    WHERE m.user_id = auth.uid();
$$;

GRANT EXECUTE ON FUNCTION public.versao_fabrica() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.entrar_fabrica(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sair_fabrica() TO authenticated;
GRANT EXECUTE ON FUNCTION public.minha_fabrica() TO authenticated;
GRANT EXECUTE ON FUNCTION public.tem_acesso() TO authenticated;
GRANT EXECUTE ON FUNCTION public.sou_admin() TO authenticated;

REVOKE EXECUTE ON FUNCTION public.entrar_fabrica(text) FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.sair_fabrica() FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.minha_fabrica() FROM anon, public;

-- ---------------------------------------------------------------------------
-- 3. RLS das tabelas de dados: so membros da fabrica
-- ---------------------------------------------------------------------------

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

        -- Tira o acesso anonimo (chave publica sem login).
        EXECUTE format('REVOKE ALL ON public.%I FROM anon', tabela);
        EXECUTE format(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON public.%I TO authenticated',
            tabela
        );

        -- Remove TODAS as policies antigas: como sao permissivas, uma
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
-- 4. RLS das tabelas de controle
-- ---------------------------------------------------------------------------

ALTER TABLE public.fabricas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membros ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.fabricas FROM anon;
REVOKE ALL ON public.membros FROM anon;

-- Membro ve a propria fabrica; ninguem escreve direto (so pelas funcoes).
GRANT SELECT ON public.fabricas TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.fabricas FROM authenticated;

-- Cada pessoa ve so a propria linha de membro.
GRANT SELECT ON public.membros TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.membros FROM authenticated;

DROP POLICY IF EXISTS fabricas_membros_select ON public.fabricas;
CREATE POLICY fabricas_membros_select ON public.fabricas
    FOR SELECT TO authenticated USING (public.tem_acesso());

DROP POLICY IF EXISTS membros_proprio_select ON public.membros;
CREATE POLICY membros_proprio_select ON public.membros
    FOR SELECT TO authenticated USING (user_id = auth.uid());

-- Perfis: cada um le/escreve o proprio nome; membros leem os nomes da equipe.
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
-- 5. Conferencia rapida (deve mostrar o codigo da fabrica)
-- ---------------------------------------------------------------------------
-- SELECT nome, codigo FROM public.fabricas;
