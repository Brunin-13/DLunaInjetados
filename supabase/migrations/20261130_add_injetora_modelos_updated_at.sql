ALTER TABLE public.injetora_modelos
  ADD COLUMN IF NOT EXISTS atualizado_em bigint;

UPDATE public.injetora_modelos
SET atualizado_em = criado_em
WHERE atualizado_em IS NULL;

ALTER TABLE public.injetora_modelos
  ALTER COLUMN atualizado_em SET DEFAULT
    ((EXTRACT(EPOCH FROM clock_timestamp()) * 1000)::bigint),
  ALTER COLUMN atualizado_em SET NOT NULL;

CREATE INDEX IF NOT EXISTS idx_injetora_modelos_atualizado_em
  ON public.injetora_modelos(atualizado_em);

GRANT USAGE ON SCHEMA public TO anon;
GRANT SELECT, INSERT, UPDATE ON
  public.injetoras,
  public.modelos_sapato,
  public.calcados,
  public.injetora_modelos,
  public.parametros,
  public.historico
TO anon;
