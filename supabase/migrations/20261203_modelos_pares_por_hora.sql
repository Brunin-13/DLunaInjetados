-- Adiciona a descrição de produção do modelo: pares por hora.
-- Aceita texto livre para permitir valores como "120", "100-130" ou "~95".
ALTER TABLE public.modelos_sapato
    ADD COLUMN IF NOT EXISTS pares_por_hora text;
