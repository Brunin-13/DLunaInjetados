-- Remove acesso anonimo aos dados operacionais.
-- Contas de operadores devem ser criadas pelo administrador no Supabase Auth.

REVOKE ALL ON TABLE
    public.injetoras,
    public.modelos_sapato,
    public.calcados,
    public.injetora_modelos,
    public.parametros,
    public.matriz_qualidade,
    public.historico,
    public.configuracao,
    public.conflitos
FROM anon;

GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE ON
    public.injetoras,
    public.modelos_sapato,
    public.calcados,
    public.injetora_modelos,
    public.parametros,
    public.matriz_qualidade,
    public.historico
TO authenticated;

DROP POLICY IF EXISTS anon_select_injetoras ON public.injetoras;
DROP POLICY IF EXISTS anon_insert_injetoras ON public.injetoras;
DROP POLICY IF EXISTS anon_update_injetoras ON public.injetoras;
DROP POLICY IF EXISTS anon_delete_injetoras ON public.injetoras;
DROP POLICY IF EXISTS anon_select_modelos_sapato ON public.modelos_sapato;
DROP POLICY IF EXISTS anon_insert_modelos_sapato ON public.modelos_sapato;
DROP POLICY IF EXISTS anon_update_modelos_sapato ON public.modelos_sapato;
DROP POLICY IF EXISTS anon_delete_modelos_sapato ON public.modelos_sapato;
DROP POLICY IF EXISTS anon_select_calcados ON public.calcados;
DROP POLICY IF EXISTS anon_insert_calcados ON public.calcados;
DROP POLICY IF EXISTS anon_update_calcados ON public.calcados;
DROP POLICY IF EXISTS anon_delete_calcados ON public.calcados;
DROP POLICY IF EXISTS anon_select_injetora_modelos ON public.injetora_modelos;
DROP POLICY IF EXISTS anon_insert_injetora_modelos ON public.injetora_modelos;
DROP POLICY IF EXISTS anon_update_injetora_modelos ON public.injetora_modelos;
DROP POLICY IF EXISTS anon_delete_injetora_modelos ON public.injetora_modelos;
DROP POLICY IF EXISTS anon_select_parametros ON public.parametros;
DROP POLICY IF EXISTS anon_insert_parametros ON public.parametros;
DROP POLICY IF EXISTS anon_update_parametros ON public.parametros;
DROP POLICY IF EXISTS anon_delete_parametros ON public.parametros;
DROP POLICY IF EXISTS anon_select_matriz_qualidade ON public.matriz_qualidade;
DROP POLICY IF EXISTS anon_insert_matriz_qualidade ON public.matriz_qualidade;
DROP POLICY IF EXISTS anon_update_matriz_qualidade ON public.matriz_qualidade;
DROP POLICY IF EXISTS anon_delete_matriz_qualidade ON public.matriz_qualidade;
DROP POLICY IF EXISTS anon_select_historico ON public.historico;
DROP POLICY IF EXISTS anon_insert_historico ON public.historico;
DROP POLICY IF EXISTS anon_update_historico ON public.historico;
DROP POLICY IF EXISTS anon_delete_historico ON public.historico;
DROP POLICY IF EXISTS anon_select_configuracao ON public.configuracao;
DROP POLICY IF EXISTS anon_insert_configuracao ON public.configuracao;
DROP POLICY IF EXISTS anon_update_configuracao ON public.configuracao;
DROP POLICY IF EXISTS anon_delete_configuracao ON public.configuracao;
DROP POLICY IF EXISTS anon_select_conflitos ON public.conflitos;
DROP POLICY IF EXISTS anon_insert_conflitos ON public.conflitos;
DROP POLICY IF EXISTS anon_update_conflitos ON public.conflitos;
DROP POLICY IF EXISTS anon_delete_conflitos ON public.conflitos;

DROP POLICY IF EXISTS authenticated_select_injetoras ON public.injetoras;
CREATE POLICY authenticated_select_injetoras
    ON public.injetoras FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS authenticated_insert_injetoras ON public.injetoras;
CREATE POLICY authenticated_insert_injetoras
    ON public.injetoras FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS authenticated_update_injetoras ON public.injetoras;
CREATE POLICY authenticated_update_injetoras
    ON public.injetoras FOR UPDATE TO authenticated
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS authenticated_select_modelos_sapato ON public.modelos_sapato;
CREATE POLICY authenticated_select_modelos_sapato
    ON public.modelos_sapato FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS authenticated_insert_modelos_sapato ON public.modelos_sapato;
CREATE POLICY authenticated_insert_modelos_sapato
    ON public.modelos_sapato FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS authenticated_update_modelos_sapato ON public.modelos_sapato;
CREATE POLICY authenticated_update_modelos_sapato
    ON public.modelos_sapato FOR UPDATE TO authenticated
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS authenticated_select_calcados ON public.calcados;
CREATE POLICY authenticated_select_calcados
    ON public.calcados FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS authenticated_insert_calcados ON public.calcados;
CREATE POLICY authenticated_insert_calcados
    ON public.calcados FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS authenticated_update_calcados ON public.calcados;
CREATE POLICY authenticated_update_calcados
    ON public.calcados FOR UPDATE TO authenticated
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS authenticated_select_injetora_modelos ON public.injetora_modelos;
CREATE POLICY authenticated_select_injetora_modelos
    ON public.injetora_modelos FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS authenticated_insert_injetora_modelos ON public.injetora_modelos;
CREATE POLICY authenticated_insert_injetora_modelos
    ON public.injetora_modelos FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS authenticated_update_injetora_modelos ON public.injetora_modelos;
CREATE POLICY authenticated_update_injetora_modelos
    ON public.injetora_modelos FOR UPDATE TO authenticated
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS authenticated_select_parametros ON public.parametros;
CREATE POLICY authenticated_select_parametros
    ON public.parametros FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS authenticated_insert_parametros ON public.parametros;
CREATE POLICY authenticated_insert_parametros
    ON public.parametros FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS authenticated_update_parametros ON public.parametros;
CREATE POLICY authenticated_update_parametros
    ON public.parametros FOR UPDATE TO authenticated
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS authenticated_select_matriz_qualidade ON public.matriz_qualidade;
CREATE POLICY authenticated_select_matriz_qualidade
    ON public.matriz_qualidade FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS authenticated_insert_matriz_qualidade ON public.matriz_qualidade;
CREATE POLICY authenticated_insert_matriz_qualidade
    ON public.matriz_qualidade FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS authenticated_update_matriz_qualidade ON public.matriz_qualidade;
CREATE POLICY authenticated_update_matriz_qualidade
    ON public.matriz_qualidade FOR UPDATE TO authenticated
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS authenticated_select_historico ON public.historico;
CREATE POLICY authenticated_select_historico
    ON public.historico FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS authenticated_insert_historico ON public.historico;
CREATE POLICY authenticated_insert_historico
    ON public.historico FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS authenticated_update_historico ON public.historico;
CREATE POLICY authenticated_update_historico
    ON public.historico FOR UPDATE TO authenticated
    USING (true) WITH CHECK (true);
