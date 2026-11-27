-- =====================================================================
-- PARTE 5 DE 5 - PAGINA "TRIGGERS AO VIVO"
-- Projeto BD Museu (PostgreSQL / Supabase)
--
-- Function fn_situacao_estoque e sp_materiais_fornecedor (Seminario 1),
-- e as funcoes que o site chama para disparar os triggers.
-- O site usa a chave publica, que so le; estas funcoes fazem o INSERT,
-- UPDATE e DELETE em uso_material_restauracao, sempre e somente na
-- restauracao 3 (a mesma do roteiro). Os triggers disparam normalmente.
-- Rodar depois das partes 3 e 4. Pode rodar de novo sem apagar nada.
-- =====================================================================

-- ------------------------------------------------------------------
-- Function do Seminario 1: situacao do estoque de um material
-- ------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_situacao_estoque(p_estoque DECIMAL, p_minimo DECIMAL)
RETURNS VARCHAR LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
             WHEN p_estoque < p_minimo       THEN 'CRITICO'
             WHEN p_estoque < p_minimo * 1.5 THEN 'ATENCAO'
             ELSE 'OK'
           END;
$$;

-- Procedure do Seminario 1: materiais de um fornecedor com folga e situacao.
-- No PostgreSQL uma procedure nao devolve tabela, entao virou uma funcao:
--   SELECT * FROM sp_materiais_fornecedor(39);
CREATE OR REPLACE FUNCTION sp_materiais_fornecedor(p_id_fornecedor INT)
RETURNS TABLE (id_material INT, nome VARCHAR, quantidade_estoque DECIMAL,
               quantidade_minima DECIMAL, folga DECIMAL, situacao VARCHAR)
LANGUAGE sql STABLE AS $$
    SELECT m.id_material, m.nome, m.quantidade_estoque, m.quantidade_minima,
           m.quantidade_estoque - m.quantidade_minima,
           fn_situacao_estoque(m.quantidade_estoque, m.quantidade_minima)
      FROM material_insumo m
     WHERE m.id_fornecedor = p_id_fornecedor
     ORDER BY m.id_material;
$$;

-- ------------------------------------------------------------------
-- Operacoes da demonstracao (chamadas pelo site via supabase.rpc)
-- SECURITY DEFINER: rodam com permissao de escrita, mas so fazem o que
-- esta escrito aqui, e so na restauracao 3.
-- ------------------------------------------------------------------

-- INSERT: dispara o Trigger 1 (BEFORE INSERT) e o Trigger 2 (AFTER INSERT)
CREATE OR REPLACE FUNCTION demo_inserir_uso(p_id_material INT, p_quantidade DECIMAL)
RETURNS INT LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada)
    VALUES (3, p_id_material, p_quantidade);
    RETURN 1;
END;
$$;

-- UPDATE: dispara o Trigger 3 (AFTER UPDATE). Devolve as linhas afetadas.
CREATE OR REPLACE FUNCTION demo_alterar_uso(p_id_material INT, p_quantidade DECIMAL DEFAULT NULL,
                                            p_novo_material INT DEFAULT NULL)
RETURNS INT LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE n INT;
BEGIN
    UPDATE uso_material_restauracao
       SET quantidade_utilizada = COALESCE(p_quantidade, quantidade_utilizada),
           id_material          = COALESCE(p_novo_material, id_material)
     WHERE id_restauracao = 3 AND id_material = p_id_material;
    GET DIAGNOSTICS n = ROW_COUNT;
    RETURN n;
END;
$$;

-- DELETE: dispara o Trigger 4 (AFTER DELETE). Devolve as linhas afetadas.
CREATE OR REPLACE FUNCTION demo_excluir_uso(p_id_material INT)
RETURNS INT LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE n INT;
BEGIN
    DELETE FROM uso_material_restauracao
     WHERE id_restauracao = 3 AND id_material = p_id_material;
    GET DIAGNOSTICS n = ROW_COUNT;
    RETURN n;
END;
$$;

-- RESET: igual ao 00_preparacao.sql / RESET do roteiro
-- (sem usos na restauracao 3 e material 8 com 163.98).
-- O DELETE dispara o Trigger 4, que devolve ao estoque o que estava em uso.
CREATE OR REPLACE FUNCTION demo_resetar()
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    DELETE FROM uso_material_restauracao WHERE id_restauracao = 3;
    UPDATE material_insumo SET quantidade_estoque = 163.98 WHERE id_material = 8;
END;
$$;

REVOKE ALL ON FUNCTION demo_inserir_uso(INT, DECIMAL), demo_alterar_uso(INT, DECIMAL, INT),
                       demo_excluir_uso(INT), demo_resetar() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION demo_inserir_uso(INT, DECIMAL), demo_alterar_uso(INT, DECIMAL, INT),
                          demo_excluir_uso(INT), demo_resetar() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION fn_situacao_estoque(DECIMAL, DECIMAL), sp_materiais_fornecedor(INT)
   TO anon, authenticated;

-- Lista dos triggers, para a pagina mostrar que eles existem no banco.
-- (information_schema.triggers esconde os triggers de quem so tem SELECT,
--  por isso uma funcao SECURITY DEFINER que le so os metadados.)
DROP VIEW IF EXISTS vw_triggers;
CREATE OR REPLACE FUNCTION demo_listar_triggers()
RETURNS TABLE (trigger_name TEXT, momento TEXT, evento TEXT)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT t.trigger_name::text, t.action_timing::text, t.event_manipulation::text
      FROM information_schema.triggers t
     WHERE t.trigger_schema = 'public'
       AND t.event_object_table = 'uso_material_restauracao'
     ORDER BY t.trigger_name;
$$;
REVOKE ALL ON FUNCTION demo_listar_triggers() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION demo_listar_triggers() TO anon, authenticated;
