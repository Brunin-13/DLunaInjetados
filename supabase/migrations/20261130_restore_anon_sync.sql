-- Reabilita a sincronizacao anonima para a versao do app sem login.
-- Qualquer pessoa com a chave publicavel do projeto pode acessar esses dados.

GRANT USAGE ON SCHEMA public TO anon;
GRANT SELECT, INSERT, UPDATE ON
    injetoras,
    modelos_sapato,
    calcados,
    injetora_modelos,
    parametros,
    matriz_qualidade,
    historico
TO anon;

DROP POLICY IF EXISTS "anon_select_injetoras" ON injetoras;
DROP POLICY IF EXISTS "anon_insert_injetoras" ON injetoras;
DROP POLICY IF EXISTS "anon_update_injetoras" ON injetoras;
CREATE POLICY "anon_select_injetoras" ON injetoras FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_injetoras" ON injetoras FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_injetoras" ON injetoras FOR UPDATE TO anon USING (true);

DROP POLICY IF EXISTS "anon_select_modelos_sapato" ON modelos_sapato;
DROP POLICY IF EXISTS "anon_insert_modelos_sapato" ON modelos_sapato;
DROP POLICY IF EXISTS "anon_update_modelos_sapato" ON modelos_sapato;
CREATE POLICY "anon_select_modelos_sapato" ON modelos_sapato FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_modelos_sapato" ON modelos_sapato FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_modelos_sapato" ON modelos_sapato FOR UPDATE TO anon USING (true);

DROP POLICY IF EXISTS "anon_select_calcados" ON calcados;
DROP POLICY IF EXISTS "anon_insert_calcados" ON calcados;
DROP POLICY IF EXISTS "anon_update_calcados" ON calcados;
CREATE POLICY "anon_select_calcados" ON calcados FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_calcados" ON calcados FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_calcados" ON calcados FOR UPDATE TO anon USING (true);

DROP POLICY IF EXISTS "anon_select_injetora_modelos" ON injetora_modelos;
DROP POLICY IF EXISTS "anon_insert_injetora_modelos" ON injetora_modelos;
DROP POLICY IF EXISTS "anon_update_injetora_modelos" ON injetora_modelos;
CREATE POLICY "anon_select_injetora_modelos" ON injetora_modelos FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_injetora_modelos" ON injetora_modelos FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_injetora_modelos" ON injetora_modelos FOR UPDATE TO anon USING (true);

DROP POLICY IF EXISTS "anon_select_parametros" ON parametros;
DROP POLICY IF EXISTS "anon_insert_parametros" ON parametros;
DROP POLICY IF EXISTS "anon_update_parametros" ON parametros;
CREATE POLICY "anon_select_parametros" ON parametros FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_parametros" ON parametros FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_parametros" ON parametros FOR UPDATE TO anon USING (true);

DROP POLICY IF EXISTS "anon_select_matriz_qualidade" ON matriz_qualidade;
DROP POLICY IF EXISTS "anon_insert_matriz_qualidade" ON matriz_qualidade;
DROP POLICY IF EXISTS "anon_update_matriz_qualidade" ON matriz_qualidade;
CREATE POLICY "anon_select_matriz_qualidade" ON matriz_qualidade FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_matriz_qualidade" ON matriz_qualidade FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_matriz_qualidade" ON matriz_qualidade FOR UPDATE TO anon USING (true);

DROP POLICY IF EXISTS "anon_select_historico" ON historico;
DROP POLICY IF EXISTS "anon_insert_historico" ON historico;
DROP POLICY IF EXISTS "anon_update_historico" ON historico;
CREATE POLICY "anon_select_historico" ON historico FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_historico" ON historico FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_historico" ON historico FOR UPDATE TO anon USING (true);
