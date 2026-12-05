-- Categorias de materiais, subcategorias (com percentual) e matérias disponíveis.
--
-- Execute este SQL no Editor SQL do Supabase. O aplicativo sincroniza estas
-- três tabelas como as demais (envio das pendências, download e tempo real).

-- ============================================================================
-- TABELAS
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.categorias_material (
    id text PRIMARY KEY,
    nome text NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_categorias_material_atualizado_em
    ON public.categorias_material(atualizado_em);

CREATE TABLE IF NOT EXISTS public.subcategorias_material (
    id text PRIMARY KEY,
    categoria_id text NOT NULL REFERENCES public.categorias_material(id),
    nome text NOT NULL,
    percentual double precision,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_subcategorias_material_categoria
    ON public.subcategorias_material(categoria_id);
CREATE INDEX IF NOT EXISTS idx_subcategorias_material_atualizado_em
    ON public.subcategorias_material(atualizado_em);

CREATE TABLE IF NOT EXISTS public.materias_disponiveis (
    id text PRIMARY KEY,
    nome text NOT NULL,
    observacao text,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_materias_disponiveis_atualizado_em
    ON public.materias_disponiveis(atualizado_em);

-- ============================================================================
-- RLS + POLICIES (anon e authenticated)
-- ============================================================================
ALTER TABLE public.categorias_material ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subcategorias_material ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.materias_disponiveis ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
    tabela text;
    papel text;
    tabelas text[] := ARRAY[
        'categorias_material',
        'subcategorias_material',
        'materias_disponiveis'
    ];
    papeis text[] := ARRAY['anon', 'authenticated'];
BEGIN
    FOREACH tabela IN ARRAY tabelas LOOP
        FOREACH papel IN ARRAY papeis LOOP
            EXECUTE format(
                'DROP POLICY IF EXISTS %I ON public.%I',
                papel || '_select_' || tabela, tabela
            );
            EXECUTE format(
                'CREATE POLICY %I ON public.%I FOR SELECT TO %I USING (true)',
                papel || '_select_' || tabela, tabela, papel
            );
            EXECUTE format(
                'DROP POLICY IF EXISTS %I ON public.%I',
                papel || '_insert_' || tabela, tabela
            );
            EXECUTE format(
                'CREATE POLICY %I ON public.%I FOR INSERT TO %I WITH CHECK (true)',
                papel || '_insert_' || tabela, tabela, papel
            );
            EXECUTE format(
                'DROP POLICY IF EXISTS %I ON public.%I',
                papel || '_update_' || tabela, tabela
            );
            EXECUTE format(
                'CREATE POLICY %I ON public.%I FOR UPDATE TO %I USING (true) WITH CHECK (true)',
                papel || '_update_' || tabela, tabela, papel
            );
            EXECUTE format(
                'DROP POLICY IF EXISTS %I ON public.%I',
                papel || '_delete_' || tabela, tabela
            );
            EXECUTE format(
                'CREATE POLICY %I ON public.%I FOR DELETE TO %I USING (true)',
                papel || '_delete_' || tabela, tabela, papel
            );
        END LOOP;
    END LOOP;
END $$;

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON
    public.categorias_material,
    public.subcategorias_material,
    public.materias_disponiveis
TO anon, authenticated;

-- ============================================================================
-- TEMPO REAL
-- ============================================================================
DO $$
DECLARE
    tabela text;
    tabelas text[] := ARRAY[
        'categorias_material',
        'subcategorias_material',
        'materias_disponiveis'
    ];
BEGIN
    FOREACH tabela IN ARRAY tabelas LOOP
        EXECUTE format(
            'ALTER TABLE public.%I REPLICA IDENTITY FULL',
            tabela
        );
        IF NOT EXISTS (
            SELECT 1
            FROM pg_publication_tables
            WHERE pubname = 'supabase_realtime'
              AND schemaname = 'public'
              AND tablename = tabela
        ) THEN
            EXECUTE format(
                'ALTER PUBLICATION supabase_realtime ADD TABLE public.%I',
                tabela
            );
        END IF;
    END LOOP;
END $$;
