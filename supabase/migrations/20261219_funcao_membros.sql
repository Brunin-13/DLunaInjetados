-- Tags de função dos membros: Chefe, Misturador e Auxiliar.
--
-- A tag é separada do papel de permissão (`admin`/`operador`). Ela identifica
-- o que a pessoa faz na fábrica e aparece no Meu Perfil e na lista de membros.
-- A gravação passa por RPC: esconder o botão no aplicativo não bastaria.
--
-- Pode rodar mais de uma vez.

ALTER TABLE public.membros ADD COLUMN IF NOT EXISTS funcao text;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.membros'::regclass
          AND conname = 'membros_funcao_check'
    ) THEN
        ALTER TABLE public.membros
            ADD CONSTRAINT membros_funcao_check
            CHECK (
                funcao IS NULL
                OR funcao IN ('chefe', 'misturador', 'auxiliar')
            );
    END IF;
END $$;

-- Define ou remove a tag de um membro. `p_funcao` nulo (ou vazio) limpa.
CREATE OR REPLACE FUNCTION public.definir_funcao(p_user uuid, p_funcao text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_funcao text := nullif(lower(btrim(p_funcao)), '');
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Só o administrador pode alterar a tag de função.'
            USING ERRCODE = '42501';
    END IF;

    IF v_funcao IS NOT NULL
       AND v_funcao NOT IN ('chefe', 'misturador', 'auxiliar') THEN
        RAISE EXCEPTION 'Tag de função inválida: %', p_funcao
            USING ERRCODE = '22023';
    END IF;

    UPDATE public.membros SET funcao = v_funcao WHERE user_id = p_user;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Membro não encontrado.' USING ERRCODE = '22023';
    END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.definir_funcao(uuid, text) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.definir_funcao(uuid, text)
    FROM anon, public;

-- Conferência:
-- SELECT user_id, papel, funcao FROM public.membros ORDER BY criado_em;
