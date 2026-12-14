-- Autoria do histórico: parar de adivinhar pelo nome.
--
-- A aba Mais → Usuários conta "alterações hoje" e mostra a atividade de cada
-- membro. Quando o registro é antigo e não tem `usuario_id`, as funções caíam
-- no `nome_usuario` (texto livre). Como o nome de exibição é editável e não é
-- único, dava para herdar a atividade de um colega trocando o próprio nome.
--
-- Ordem do que esta migration faz:
--   1. preenche `usuario_id` dos registros antigos, mas só quando o nome é
--      exclusivo (nome repetido fica sem autor em vez de ganhar um errado);
--   2. recria `listar_usuarios()` e `atividade_usuario()` sem o fallback por
--      nome;
--   3. deixa uma consulta de conferência para os nomes ambíguos.
--
-- Depois desta migration, `usuario_id` passa a ser a única prova de autoria.
-- Se você rodar a 20261215_presenca_usuarios.sql de novo, ela recria o fallback
-- e desfaz o item 2 — rode esta em seguida se isso acontecer.
--
-- Pode rodar mais de uma vez.

-- ---------------------------------------------------------------------------
-- 1. Preencher o autor dos registros antigos
-- ---------------------------------------------------------------------------
WITH nomes AS (
    SELECT
        btrim(p.nome) AS nome,
        (array_agg(p.id))[1] AS id,
        count(*) AS total
      FROM public.perfis p
     WHERE btrim(coalesce(p.nome, '')) <> ''
     GROUP BY btrim(p.nome)
)
UPDATE public.historico h
   SET usuario_id = n.id
  FROM nomes n
 WHERE h.usuario_id IS NULL
   AND btrim(coalesce(h.nome_usuario, '')) = n.nome
   AND n.total = 1;

-- ---------------------------------------------------------------------------
-- 2. Lista da equipe: atividade contada só pelo id do autor
-- ---------------------------------------------------------------------------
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
               AND h.usuario_id = m.user_id
        ) AS alteracoes_hoje
      FROM public.membros m
      LEFT JOIN public.perfis p ON p.id = m.user_id
      LEFT JOIN public.presenca pr ON pr.user_id = m.user_id
     WHERE public.tem_acesso()
     ORDER BY coalesce(p.nome, '') ASC;
$$;

-- ---------------------------------------------------------------------------
-- 3. Atividade recente: mesmo filtro, só pelo id do autor
-- ---------------------------------------------------------------------------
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
     WHERE public.tem_acesso()
       AND h.deletado_em IS NULL
       AND h.usuario_id = p_user
       AND (p_antes_de IS NULL OR h.data_hora < p_antes_de)
     ORDER BY h.data_hora DESC
     LIMIT least(greatest(coalesce(p_limite, 20), 1), 100);
$$;

-- ---------------------------------------------------------------------------
-- 4. Permissões
-- ---------------------------------------------------------------------------
GRANT EXECUTE ON FUNCTION public.listar_usuarios() TO authenticated;
GRANT EXECUTE ON FUNCTION public.atividade_usuario(uuid, integer, bigint)
    TO authenticated;
REVOKE EXECUTE ON FUNCTION public.listar_usuarios() FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.atividade_usuario(uuid, integer, bigint)
    FROM anon, public;

-- Conferência:
--   Nomes repetidos (não receberam autor automaticamente):
--   SELECT btrim(nome) AS nome, count(*) AS contas
--     FROM public.perfis
--    WHERE btrim(coalesce(nome, '')) <> ''
--    GROUP BY btrim(nome) HAVING count(*) > 1;
--
--   Registros antigos que continuam sem autor:
--   SELECT nome_usuario, count(*)
--     FROM public.historico
--    WHERE usuario_id IS NULL
--    GROUP BY nome_usuario
--    ORDER BY count(*) DESC;
