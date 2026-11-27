-- =====================================================================
-- PARTE 3 DE 5 - TRIGGERS (Seminario 2 - Restauro Automatico)
-- Projeto BD Museu (PostgreSQL / Supabase)
--
-- Os 4 triggers de Uso_Material_Restauracao, com os mesmos nomes, regras
-- e mensagens da versao MySQL (mysql/triggers_seminario2.sql).
-- 
--   1. trg_uso_bi_validar_estoque  BEFORE INSERT  valida o consumo
--   2. trg_uso_ai_baixar_estoque   AFTER INSERT   baixa o estoque
--   3. trg_uso_au_ajustar_estoque  AFTER UPDATE   ajusta pela diferenca
--   4. trg_uso_ad_repor_estoque    AFTER DELETE   repoe o material
-- 
-- No PostgreSQL o corpo de cada trigger fica numa funcao plpgsql
-- (RETURNS trigger), e SIGNAL SQLSTATE vira RAISE EXCEPTION.
-- Rodar depois da parte 2: assim os 55 usos ja cadastrados nao sao
-- descontados do estoque (igual ao MySQL). Pode rodar de novo sem apagar nada.
-- =====================================================================

-- Trigger 1 - BEFORE INSERT: valida o consumo antes de gravar
CREATE OR REPLACE FUNCTION fn_uso_bi_validar_estoque()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
DECLARE
    v_estoque DECIMAL(10,2);
    v_nome    VARCHAR(100);
BEGIN
    IF NEW.quantidade_utilizada IS NULL OR NEW.quantidade_utilizada <= 0 THEN
        RAISE EXCEPTION 'Quantidade utilizada deve ser maior que zero';
    END IF;

    SELECT quantidade_estoque, nome
      INTO v_estoque, v_nome
      FROM material_insumo
     WHERE id_material = NEW.id_material;

    IF v_estoque IS NULL THEN
        RAISE EXCEPTION 'Material inexistente';
    END IF;

    IF v_estoque < NEW.quantidade_utilizada THEN
        RAISE EXCEPTION 'Estoque insuficiente de %: disponivel %, solicitado %',
            v_nome, v_estoque, NEW.quantidade_utilizada;
    END IF;

    RETURN NEW;  -- BEFORE: devolver NEW deixa a linha ser gravada
END;
$$;

DROP TRIGGER IF EXISTS trg_uso_bi_validar_estoque ON uso_material_restauracao;
CREATE TRIGGER trg_uso_bi_validar_estoque
BEFORE INSERT ON uso_material_restauracao
FOR EACH ROW EXECUTE FUNCTION fn_uso_bi_validar_estoque();

-- Trigger 2 - AFTER INSERT: baixa o estoque automaticamente
CREATE OR REPLACE FUNCTION fn_uso_ai_baixar_estoque()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
    UPDATE material_insumo
       SET quantidade_estoque = quantidade_estoque - NEW.quantidade_utilizada
     WHERE id_material = NEW.id_material;
    RETURN NULL;  -- em AFTER o retorno e ignorado
END;
$$;

DROP TRIGGER IF EXISTS trg_uso_ai_baixar_estoque ON uso_material_restauracao;
CREATE TRIGGER trg_uso_ai_baixar_estoque
AFTER INSERT ON uso_material_restauracao
FOR EACH ROW EXECUTE FUNCTION fn_uso_ai_baixar_estoque();

-- Trigger 3 - AFTER UPDATE: ajusta o estoque pela diferenca (OLD x NEW)
CREATE OR REPLACE FUNCTION fn_uso_au_ajustar_estoque()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
DECLARE
    v_estoque   DECIMAL(10,2);
    v_diferenca DECIMAL(10,2);
BEGIN
    IF NEW.id_material <> OLD.id_material THEN
        RAISE EXCEPTION 'Nao e permitido trocar o material do registro';
    END IF;

    v_diferenca := NEW.quantidade_utilizada - OLD.quantidade_utilizada;

    SELECT quantidade_estoque
      INTO v_estoque
      FROM material_insumo
     WHERE id_material = NEW.id_material;

    IF v_diferenca > v_estoque THEN
        RAISE EXCEPTION 'Estoque insuficiente para o aumento solicitado';
    END IF;

    UPDATE material_insumo
       SET quantidade_estoque = quantidade_estoque - v_diferenca
     WHERE id_material = NEW.id_material;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_uso_au_ajustar_estoque ON uso_material_restauracao;
CREATE TRIGGER trg_uso_au_ajustar_estoque
AFTER UPDATE ON uso_material_restauracao
FOR EACH ROW EXECUTE FUNCTION fn_uso_au_ajustar_estoque();

-- Trigger 4 - AFTER DELETE: devolve o material ao estoque
-- Diferenca do MySQL: no PostgreSQL a exclusao em cascata (apagar a
-- restauracao) TAMBEM dispara este trigger, entao o estoque volta certo.
CREATE OR REPLACE FUNCTION fn_uso_ad_repor_estoque()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
    UPDATE material_insumo
       SET quantidade_estoque = quantidade_estoque + OLD.quantidade_utilizada
     WHERE id_material = OLD.id_material;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_uso_ad_repor_estoque ON uso_material_restauracao;
CREATE TRIGGER trg_uso_ad_repor_estoque
AFTER DELETE ON uso_material_restauracao
FOR EACH ROW EXECUTE FUNCTION fn_uso_ad_repor_estoque();
