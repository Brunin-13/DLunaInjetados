-- Função mínima para o keepalive do Supabase (plano Free pausa por inatividade).
--
-- O workflow `.github/workflows/supabase-keepalive.yml` precisa fazer UMA
-- consulta real ao banco por dia. Como o acesso anônimo foi revogado com razão,
-- ele não consegue mais ler `materiais`. Esta função devolve só o horário do
-- servidor: conta como atividade no banco e não expõe nenhum dado.
--
-- Seguro para o papel `anon`: retorna apenas `extract(epoch from now())`.

CREATE OR REPLACE FUNCTION public.ping()
RETURNS bigint
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT extract(epoch FROM now())::bigint;
$$;

REVOKE ALL ON FUNCTION public.ping() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ping() TO anon;
