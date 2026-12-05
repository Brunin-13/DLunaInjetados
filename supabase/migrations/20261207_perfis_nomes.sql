-- Perfis: nome de exibição de cada conta.
--
-- O app usa o nome daqui para carimbar anotações, votos e registros. O e-mail
-- do login continua sendo o identificador da conta, mas o nome mostrado é o
-- campo `nome` desta tabela.
--
-- Para trocar um nome, use o SQL Editor:
--   SELECT p.id, u.email, p.nome
--     FROM public.perfis p
--     JOIN auth.users u ON u.id = p.id
--    ORDER BY p.nome;
--
--   UPDATE public.perfis SET nome = 'Bruno' WHERE id = '<id-do-usuario>';

CREATE TABLE IF NOT EXISTS public.perfis (
    id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    nome text NOT NULL DEFAULT '',
    criado_em timestamptz NOT NULL DEFAULT now(),
    atualizado_em timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.perfis ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE ON public.perfis TO authenticated;

DROP POLICY IF EXISTS perfis_select ON public.perfis;
CREATE POLICY perfis_select ON public.perfis
    FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS perfis_insert ON public.perfis;
CREATE POLICY perfis_insert ON public.perfis
    FOR INSERT TO authenticated WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS perfis_update ON public.perfis;
CREATE POLICY perfis_update ON public.perfis
    FOR UPDATE TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

-- Mantém a data de atualização em dia, inclusive nas edições feitas por SQL.
CREATE OR REPLACE FUNCTION public.atualizar_perfil_timestamp()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.atualizado_em := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_atualizar_perfil_timestamp ON public.perfis;
CREATE TRIGGER trg_atualizar_perfil_timestamp
BEFORE UPDATE ON public.perfis
FOR EACH ROW
EXECUTE FUNCTION public.atualizar_perfil_timestamp();

-- Cria o perfil assim que uma conta é registrada. Usa o nome enviado no
-- cadastro (`raw_user_meta_data.nome`); se não vier, cai no prefixo do e-mail,
-- que o administrador pode corrigir depois na tabela.
CREATE OR REPLACE FUNCTION public.criar_perfil_para_novo_usuario()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.perfis (id, nome)
    VALUES (
        NEW.id,
        COALESCE(
            NULLIF(trim(NEW.raw_user_meta_data ->> 'nome'), ''),
            split_part(COALESCE(NEW.email, ''), '@', 1)
        )
    )
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_criar_perfil_novo_usuario ON auth.users;
CREATE TRIGGER trg_criar_perfil_novo_usuario
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.criar_perfil_para_novo_usuario();

-- Contas que já existiam ganham um perfil com o prefixo do e-mail.
INSERT INTO public.perfis (id, nome)
SELECT u.id, split_part(COALESCE(u.email, ''), '@', 1)
  FROM auth.users u
ON CONFLICT (id) DO NOTHING;
