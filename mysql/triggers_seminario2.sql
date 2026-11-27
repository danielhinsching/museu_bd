-- =====================================================================
-- Seminario 2 - Restauro Automatico (MySQL)
-- Triggers de consumo de material em Uso_Material_Restauracao.
-- Rodar depois de db_museu_mysql.sql.
--
-- 1. trg_uso_bi_validar_estoque  BEFORE INSERT  valida o consumo
-- 2. trg_uso_ai_baixar_estoque   AFTER INSERT   baixa o estoque
-- 3. trg_uso_au_ajustar_estoque  AFTER UPDATE   ajusta pela diferenca
-- 4. trg_uso_ad_repor_estoque    AFTER DELETE   repoe o material
-- =====================================================================
USE db_museu;

DROP TRIGGER IF EXISTS trg_uso_bi_validar_estoque;
DROP TRIGGER IF EXISTS trg_uso_ai_baixar_estoque;
DROP TRIGGER IF EXISTS trg_uso_au_ajustar_estoque;
DROP TRIGGER IF EXISTS trg_uso_ad_repor_estoque;

DELIMITER //

-- Trigger 1 - BEFORE INSERT: valida o consumo antes de gravar
CREATE TRIGGER trg_uso_bi_validar_estoque
BEFORE INSERT ON Uso_Material_Restauracao
FOR EACH ROW
BEGIN
    DECLARE v_estoque DECIMAL(10,2);
    DECLARE v_nome VARCHAR(100);
    DECLARE v_msg VARCHAR(200);

    IF NEW.quantidade_utilizada IS NULL
       OR NEW.quantidade_utilizada <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Quantidade utilizada deve ser maior que zero';
    END IF;

    SELECT quantidade_estoque, nome
    INTO v_estoque, v_nome
    FROM Material_Insumo
    WHERE id_material = NEW.id_material;

    IF v_estoque IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Material inexistente';
    END IF;

    IF v_estoque < NEW.quantidade_utilizada THEN
        SET v_msg = CONCAT('Estoque insuficiente de ', v_nome,
                           ': disponivel ', v_estoque,
                           ', solicitado ', NEW.quantidade_utilizada);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
END//

-- Trigger 2 - AFTER INSERT: baixa o estoque automaticamente
CREATE TRIGGER trg_uso_ai_baixar_estoque
AFTER INSERT ON Uso_Material_Restauracao
FOR EACH ROW
BEGIN
    UPDATE Material_Insumo
    SET quantidade_estoque = quantidade_estoque - NEW.quantidade_utilizada
    WHERE id_material = NEW.id_material;
END//

-- Trigger 3 - AFTER UPDATE: ajusta o estoque quando a quantidade muda
CREATE TRIGGER trg_uso_au_ajustar_estoque
AFTER UPDATE ON Uso_Material_Restauracao
FOR EACH ROW
BEGIN
    DECLARE v_estoque DECIMAL(10,2);
    DECLARE v_diferenca DECIMAL(10,2);

    IF NEW.id_material <> OLD.id_material THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nao e permitido trocar o material do registro';
    END IF;

    SET v_diferenca = NEW.quantidade_utilizada - OLD.quantidade_utilizada;

    SELECT quantidade_estoque
    INTO v_estoque
    FROM Material_Insumo
    WHERE id_material = NEW.id_material;

    IF v_diferenca > v_estoque THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estoque insuficiente para o aumento solicitado';
    END IF;

    UPDATE Material_Insumo
    SET quantidade_estoque = quantidade_estoque - v_diferenca
    WHERE id_material = NEW.id_material;
END//

-- Trigger 4 - AFTER DELETE: devolve o material ao excluir o uso
-- Limite no MySQL: apagar a Restauracao remove os usos via ON DELETE CASCADE,
-- mas acoes de FK em cascata NAO disparam triggers, entao o estoque nao volta.
CREATE TRIGGER trg_uso_ad_repor_estoque
AFTER DELETE ON Uso_Material_Restauracao
FOR EACH ROW
BEGIN
    UPDATE Material_Insumo
    SET quantidade_estoque = quantidade_estoque + OLD.quantidade_utilizada
    WHERE id_material = OLD.id_material;
END//

DELIMITER ;
