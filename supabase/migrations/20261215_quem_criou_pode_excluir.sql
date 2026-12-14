-- Quem adicionou pode excluir; os outros só podem ler e editar.
--
-- A regra vale no aparelho (botão de excluir) e aqui no banco. Sem esta trava,
-- qualquer membro poderia apagar o trabalho de outro chamando a API direto.
--
-- Como funciona:
--   * cada linha guarda o `criado_por` (uuid de quem inseriu);
--   * ninguém consegue trocar esse dono depois;
--   * mudar `deletado_em` de vazio para preenchido (a exclusão usada pelo app)
--     só é aceito para o próprio criador;
--   * DELETE de verdade também só para o criador.
--
-- Registros antigos ficam com `criado_por` vazio. Eles continuam editáveis e
-- podem ser excluídos pelo administrador do app até serem substituídos.
--
-- Pode rodar mais de uma vez: colunas e gatilhos são idempotentes.

-- ---------------------------------------------------------------------------
-- 1. Função que aplica a regra
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.protege_criador_registro()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_papel text := coalesce(auth.role(), '');
    v_uid uuid := auth.uid();
BEGIN
    -- Rotinas administrativas (SQL Editor, backups, service_role) não passam
    -- pelo aplicativo e precisam continuar podendo limpar dados.
    IF v_papel = 'service_role' OR v_uid IS NULL THEN
        IF TG_OP = 'DELETE' THEN
            RETURN OLD;
        END IF;
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        -- O dono é sempre a conta autenticada. Ignora o que o cliente mandou.
        NEW.criado_por := v_uid;
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        -- Trocar o dono de um registro nunca é permitido.
        NEW.criado_por := OLD.criado_por;

        IF NEW.deletado_em IS NOT NULL
           AND OLD.deletado_em IS NULL
           AND OLD.criado_por IS NOT NULL
           AND OLD.criado_por IS DISTINCT FROM v_uid THEN
            RAISE EXCEPTION
                'Só quem adicionou este registro pode excluí-lo.'
                USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
    END IF;

    -- DELETE de verdade: mesma regra.
    IF OLD.criado_por IS NOT NULL
       AND OLD.criado_por IS DISTINCT FROM v_uid THEN
        RAISE EXCEPTION
            'Só quem adicionou este registro pode excluí-lo.'
            USING ERRCODE = '42501';
    END IF;
    RETURN OLD;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Colunas e gatilhos em cada tabela de dados
-- ---------------------------------------------------------------------------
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
        'configuracao_geral'
    ];
BEGIN
    FOREACH tabela IN ARRAY tabelas LOOP
        IF to_regclass('public.' || tabela) IS NULL THEN
            CONTINUE;
        END IF;

        -- Sem default na criação: as linhas que já existem ficam sem dono em
        -- vez de serem atribuídas a quem rodou a migration.
        EXECUTE format(
            'ALTER TABLE public.%I ADD COLUMN IF NOT EXISTS criado_por uuid',
            tabela
        );
        EXECUTE format(
            'ALTER TABLE public.%I ALTER COLUMN criado_por SET DEFAULT auth.uid()',
            tabela
        );

        EXECUTE format(
            'DROP TRIGGER IF EXISTS protege_criador ON public.%I',
            tabela
        );
        EXECUTE format(
            'CREATE TRIGGER protege_criador '
            'BEFORE INSERT OR UPDATE OR DELETE ON public.%I '
            'FOR EACH ROW EXECUTE FUNCTION public.protege_criador_registro()',
            tabela
        );
    END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- 3. Conferência rápida
-- ---------------------------------------------------------------------------
-- SELECT criado_por, count(*) FROM public.injetoras GROUP BY criado_por;
-- SELECT tgname, relname
--   FROM pg_trigger t
--   JOIN pg_class c ON c.oid = t.tgrelid
--  WHERE NOT t.tgisinternal AND t.tgname = 'protege_criador';
