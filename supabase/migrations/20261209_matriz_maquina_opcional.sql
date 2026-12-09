-- Permite classificar uma peça sem vincular a produção a uma máquina.
-- A coluna continua aceitando os UUIDs existentes; apenas deixa de ser
-- obrigatória para novos registros.
ALTER TABLE public.matriz_qualidade
    ALTER COLUMN injetora_id DROP NOT NULL;
