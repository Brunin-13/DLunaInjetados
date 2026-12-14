-- Presença e atividade da equipe (aba Mais → Usuários).
--
-- O status escolhido fica em uma tabela separada (`presenca`) para que nem o
-- administrador consiga ler o valor real de quem escolheu "Invisível". A lista
-- da equipe usa uma função que devolve somente o status efetivo.
--
-- Regras:
--   * disponível + 10 min sem interação = ausente;
--   * 10 min sem sinal = offline;
--   * invisível aparece como offline para os outros (só o próprio vê);
--   * não perturbar é informativo;
--   * cada membro altera só o próprio status; ninguém altera o de outro.
--
-- Também grava o autor (`usuario_id`) no histórico para a atividade por pessoa.
--
-- Pode rodar mais de uma vez.

-- ---------------------------------------------------------------------------
-- 1. Tabela de presença
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.presenca (
    user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    status_escolhido text NOT NULL DEFAULT 'disponivel',
    ultimo_sinal timestamptz,
    ultimo_uso timestamptz,
    ultimo_sync timestamptz,
    atualizado_em timestamptz NOT NULL DEFAULT now()
);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.presenca'::regclass
          AND conname = 'presenca_status_check'
    ) THEN
        ALTER TABLE public.presenca
            ADD CONSTRAINT presenca_status_check
            CHECK (status_escolhido IN (
                'disponivel', 'ausente', 'nao_perturbar', 'invisivel'
            ));
    END IF;
END $$;

INSERT INTO public.presenca (user_id)
SELECT user_id FROM public.membros
ON CONFLICT (user_id) DO NOTHING;

ALTER TABLE public.presenca ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.presenca FROM anon, authenticated;
GRANT SELECT ON public.presenca TO authenticated;
GRANT UPDATE (status_escolhido) ON public.presenca TO authenticated;

DROP POLICY IF EXISTS presenca_propria_select ON public.presenca;
CREATE POLICY presenca_propria_select ON public.presenca
    FOR SELECT TO authenticated USING (user_id = auth.uid());

-- Permite alterar só a própria linha e só a coluna de status. As demais
-- colunas (sinal, uso, sincronismo) são atualizadas pelas funções abaixo.
DROP POLICY IF EXISTS presenca_propria_update ON public.presenca;
CREATE POLICY presenca_propria_update ON public.presenca
    FOR UPDATE TO authenticated
    USING (user_id = auth.uid())
    WITH CHECK (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- 2. Autor do histórico
-- ---------------------------------------------------------------------------
ALTER TABLE public.historico ADD COLUMN IF NOT EXISTS usuario_id uuid;
CREATE INDEX IF NOT EXISTS idx_historico_usuario_id
    ON public.historico(usuario_id);
CREATE INDEX IF NOT EXISTS idx_historico_usuario_data
    ON public.historico(usuario_id, data_hora DESC);

-- O autor não pode ser escolhido pelo cliente: quem grava o histórico é a
-- própria conta logada. Sem sessão (importação por SQL), o valor é mantido.
CREATE OR REPLACE FUNCTION public.carimba_autor_historico()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
    IF auth.uid() IS NOT NULL THEN
        NEW.usuario_id := auth.uid();
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS historico_autor ON public.historico;
CREATE TRIGGER historico_autor
    BEFORE INSERT ON public.historico
    FOR EACH ROW EXECUTE FUNCTION public.carimba_autor_historico();

-- ---------------------------------------------------------------------------
-- 3. Funções de presença
-- ---------------------------------------------------------------------------

-- Envia o sinal periódico (60 s) e, quando houver, o status pendente.
CREATE OR REPLACE FUNCTION public.registrar_presenca(
    p_interagiu boolean DEFAULT false,
    p_sincronizou boolean DEFAULT false
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
BEGIN
    IF v_uid IS NULL OR NOT public.tem_acesso() THEN
        RETURN;
    END IF;

    INSERT INTO public.presenca (
        user_id, status_escolhido, ultimo_sinal, ultimo_uso, ultimo_sync
    )
    VALUES (
        v_uid, 'disponivel', now(),
        CASE WHEN p_interagiu THEN now() ELSE NULL END,
        CASE WHEN p_sincronizou THEN now() ELSE NULL END
    )
    ON CONFLICT (user_id) DO UPDATE
        SET ultimo_sinal = now(),
            ultimo_uso = CASE
                WHEN p_interagiu THEN now()
                ELSE public.presenca.ultimo_uso
            END,
            ultimo_sync = CASE
                WHEN p_sincronizou THEN now()
                ELSE public.presenca.ultimo_sync
            END,
            atualizado_em = now();
END;
$$;

-- O membro escolhe o próprio status.
CREATE OR REPLACE FUNCTION public.definir_meu_status(p_status text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
BEGIN
    IF v_uid IS NULL OR NOT public.tem_acesso() THEN
        RAISE EXCEPTION 'Entre na fábrica antes de alterar o status.'
            USING ERRCODE = '28000';
    END IF;

    IF p_status NOT IN (
        'disponivel', 'ausente', 'nao_perturbar', 'invisivel'
    ) THEN
        RAISE EXCEPTION 'Status inválido.' USING ERRCODE = '22023';
    END IF;

    INSERT INTO public.presenca (user_id, status_escolhido, ultimo_sinal)
    VALUES (v_uid, p_status, now())
    ON CONFLICT (user_id) DO UPDATE
        SET status_escolhido = excluded.status_escolhido,
            atualizado_em = now();
END;
$$;

-- Lista a equipe com o status efetivo, sem revelar o status real de quem está
-- invisível (para os outros aparece "offline"; para ele mesmo, "invisivel").
CREATE OR REPLACE FUNCTION public.listar_usuarios()
RETURNS TABLE (
    user_id uuid,
    nome text,
    status text,
    ultimo_sinal timestamptz,
    ultimo_sync timestamptz,
    alteracoes_hoje bigint
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    WITH inicio_dia AS (
        SELECT (extract(epoch FROM (
            date_trunc('day', now() AT TIME ZONE 'America/Sao_Paulo')
            AT TIME ZONE 'America/Sao_Paulo'
        )) * 1000)::bigint AS marco
    )
    SELECT
        m.user_id,
        coalesce(nullif(btrim(p.nome), ''), 'Sem nome') AS nome,
        CASE
            WHEN pr.ultimo_sinal IS NULL
              OR pr.ultimo_sinal < now() - interval '10 minutes'
            THEN 'offline'
            WHEN pr.status_escolhido = 'invisivel'
             AND m.user_id <> auth.uid()
            THEN 'offline'
            WHEN pr.status_escolhido = 'invisivel'
            THEN 'invisivel'
            WHEN pr.status_escolhido = 'nao_perturbar'
            THEN 'nao_perturbar'
            WHEN pr.status_escolhido = 'ausente'
            THEN 'ausente'
            WHEN pr.ultimo_uso IS NULL
              OR pr.ultimo_uso < now() - interval '10 minutes'
            THEN 'ausente'
            ELSE 'disponivel'
        END AS status,
        pr.ultimo_sinal,
        pr.ultimo_sync,
        (
            SELECT count(*)
              FROM public.historico h, inicio_dia i
             WHERE h.data_hora >= i.marco
               AND h.deletado_em IS NULL
               AND (
                   h.usuario_id = m.user_id
                   OR (
                       h.usuario_id IS NULL
                       AND h.nome_usuario = p.nome
                   )
               )
        ) AS alteracoes_hoje
      FROM public.membros m
      LEFT JOIN public.perfis p ON p.id = m.user_id
      LEFT JOIN public.presenca pr ON pr.user_id = m.user_id
     WHERE public.tem_acesso()
     ORDER BY coalesce(p.nome, '') ASC;
$$;

-- Atividade recente de um membro. Só devolve ação e contexto; nunca valores
-- antigos/novos, tokens ou e-mail.
CREATE OR REPLACE FUNCTION public.atividade_usuario(
    p_user uuid,
    p_limite integer DEFAULT 20,
    p_antes_de bigint DEFAULT NULL
)
RETURNS TABLE (
    tipo text,
    tabela text,
    campo text,
    contexto text,
    data_hora bigint
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT
        h.tipo,
        h.tabela,
        h.campo,
        h.contexto,
        h.data_hora
      FROM public.historico h
      LEFT JOIN public.perfis p ON p.id = p_user
     WHERE public.tem_acesso()
       AND h.deletado_em IS NULL
       AND (h.usuario_id = p_user
            OR (h.usuario_id IS NULL AND h.nome_usuario = p.nome))
       AND (p_antes_de IS NULL OR h.data_hora < p_antes_de)
     ORDER BY h.data_hora DESC
     LIMIT least(greatest(coalesce(p_limite, 20), 1), 100);
$$;

GRANT EXECUTE ON FUNCTION public.registrar_presenca(boolean, boolean)
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.definir_meu_status(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.listar_usuarios() TO authenticated;
GRANT EXECUTE ON FUNCTION public.atividade_usuario(uuid, integer, bigint)
    TO authenticated;

REVOKE EXECUTE ON FUNCTION public.registrar_presenca(boolean, boolean)
    FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.definir_meu_status(text)
    FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.listar_usuarios() FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.atividade_usuario(uuid, integer, bigint)
    FROM anon, public;

-- Conferência:
-- SELECT * FROM public.listar_usuarios();
-- SELECT * FROM public.atividade_usuario('<id-do-membro>', 20);
