-- Contagem de votos feita no servidor.
--
-- O cliente envia o mapa `votos_usuarios` ({ "<id-do-usuario>": 1 | -1 }).
-- O gatilho recalcula os contadores da anotação a partir desse mapa, então dois
-- aparelhos não conseguem mais "somar" votos divergentes: o total sempre
-- corresponde a quem realmente votou.
ALTER TABLE public.observacoes
  ADD COLUMN IF NOT EXISTS votos_usuarios text NOT NULL DEFAULT '{}';

CREATE OR REPLACE FUNCTION public.recalcular_votos_observacao()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  positivos integer := 0;
  negativos integer := 0;
BEGIN
  BEGIN
    SELECT
      COUNT(*) FILTER (WHERE v.valor = 1),
      COUNT(*) FILTER (WHERE v.valor = -1)
    INTO positivos, negativos
    FROM (
      SELECT (value)::int AS valor
      FROM jsonb_each_text(
        COALESCE(NULLIF(NEW.votos_usuarios, ''), '{}')::jsonb
      )
    ) AS v;
  EXCEPTION WHEN others THEN
    -- JSON inválido não pode impedir o salvamento da anotação.
    positivos := 0;
    negativos := 0;
  END;

  NEW.votos_positivos := positivos;
  NEW.votos_negativos := negativos;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_recalcular_votos_observacao ON public.observacoes;
CREATE TRIGGER trg_recalcular_votos_observacao
BEFORE INSERT OR UPDATE OF votos_usuarios ON public.observacoes
FOR EACH ROW
EXECUTE FUNCTION public.recalcular_votos_observacao();

-- Recontagem única: votos antigos sem dono (contadores inflados) zeram.
UPDATE public.observacoes
SET votos_usuarios = COALESCE(votos_usuarios, '{}');
