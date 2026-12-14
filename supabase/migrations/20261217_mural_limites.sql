-- Limites do mural no banco.
--
-- O aplicativo limita o texto a 2.000 caracteres e a tag a uma lista fixa, mas
-- a API aceita qualquer coisa. Uma chamada direta podia gravar um texto de
-- megabytes ou uma tag inventada (que o app não sabe colorir).
--
-- As duas restrições entram como NOT VALID: valem para tudo o que for criado ou
-- editado a partir de agora, sem travar a migration se já existir um registro
-- antigo fora do padrão. Para conferir e validar depois:
--
--   SELECT id, char_length(texto) AS tamanho, tag
--     FROM public.observacoes
--    WHERE char_length(texto) > 2000
--       OR tag NOT IN ('Geral','Produção','Qualidade','Manutenção',
--                      'Segurança','Ideia','Urgente');
--
--   ALTER TABLE public.observacoes VALIDATE CONSTRAINT observacoes_texto_tamanho;
--   ALTER TABLE public.observacoes VALIDATE CONSTRAINT observacoes_tag_valida;
--
-- Pode rodar mais de uma vez.

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.observacoes'::regclass
          AND conname = 'observacoes_texto_tamanho'
    ) THEN
        ALTER TABLE public.observacoes
            ADD CONSTRAINT observacoes_texto_tamanho
            CHECK (char_length(texto) BETWEEN 1 AND 2000) NOT VALID;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.observacoes'::regclass
          AND conname = 'observacoes_tag_valida'
    ) THEN
        ALTER TABLE public.observacoes
            ADD CONSTRAINT observacoes_tag_valida
            CHECK (tag IN (
                'Geral', 'Produção', 'Qualidade', 'Manutenção',
                'Segurança', 'Ideia', 'Urgente'
            )) NOT VALID;
    END IF;
END $$;
