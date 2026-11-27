-- =====================================================================
-- EXTRA - Consultas para demonstrar na apresentacao (SQL Editor)
-- NAO rodar o arquivo inteiro: selecione um bloco e clique em Run.
-- =====================================================================

-- 1. Materiais de restauro abaixo do estoque minimo (o que precisa comprar)
SELECT nome, unidade_medida, quantidade_estoque, quantidade_minima,
       quantidade_minima - quantidade_estoque AS falta
  FROM material_insumo
 WHERE quantidade_estoque < quantidade_minima
 ORDER BY falta DESC;

-- 2. Materiais mais consumidos nas restauracoes
SELECT m.nome, SUM(u.quantidade_utilizada) AS total_usado, COUNT(*) AS restauracoes
  FROM uso_material_restauracao u
  JOIN material_insumo m ON m.id_material = u.id_material
 GROUP BY m.nome
 ORDER BY total_usado DESC
 LIMIT 10;

-- 3. Equipamentos expositivos: estoque por tipo e quanto precisa de reparo
SELECT tipo,
       SUM(quantidade_estoque) AS unidades,
       SUM(quantidade_estoque) FILTER (WHERE estado_conservacao = 'Necessita Reparo') AS em_reparo
  FROM equipamento_expositivo
 GROUP BY tipo
 ORDER BY unidades DESC;

-- 4. Onde esta cada obra do acervo (situacao atual)
SELECT situacao_atual, COUNT(*) AS obras
  FROM obra_arte
 GROUP BY situacao_atual
 ORDER BY obras DESC;

-- 5. Restauracoes em andamento, com responsavel interno OU externo (regra XOR)
SELECT o.titulo, r.data_inicio, r.descricao_procedimento,
       COALESCE(f.nome, r.entidade_externa) AS responsavel
  FROM restauracao r
  JOIN obra_arte o ON o.id_obra = r.id_obra
  LEFT JOIN funcionario f ON f.id_funcionario = r.id_funcionario
 WHERE r.data_conclusao IS NULL
 ORDER BY r.data_inicio;

-- 6. Exposicoes em cartaz com salas e quantidade de obras
SELECT titulo, tema, curador, salas, qtd_obras, qtd_equipamentos
  FROM vw_exposicoes
 WHERE situacao = 'Em cartaz';

-- 7. Teste da regra XOR: deve FALHAR (tem funcionario E entidade externa)
-- INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio)
-- VALUES (1, 1, 'Atelier X', CURRENT_DATE);

-- =====================================================================
-- Roteiro dos 4 triggers (Seminario 2). Rodar um bloco por vez.
-- Material 1 = "Adesivo Reversivel 001", estoque inicial 268.35
-- =====================================================================

-- 8. Estoque antes
-- SELECT nome, quantidade_estoque FROM material_insumo WHERE id_material = 1;

-- 9. Trigger 1 (BEFORE INSERT) rejeita: estoque insuficiente (material 15 tem 9.47)
-- INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada)
-- VALUES (3, 15, 100);

-- 10. Trigger 1 rejeita: material inexistente
-- INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada)
-- VALUES (3, 999, 5);

-- 11. Trigger 2 (AFTER INSERT) baixa 20: estoque vai para 248.35
-- INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada)
-- VALUES (3, 1, 20);
-- SELECT quantidade_estoque FROM material_insumo WHERE id_material = 1;

-- 12. Trigger 3 (AFTER UPDATE) de 20 para 35: diferenca +15, estoque 233.35
-- UPDATE uso_material_restauracao SET quantidade_utilizada = 35
--  WHERE id_restauracao = 3 AND id_material = 1;
-- SELECT quantidade_estoque FROM material_insumo WHERE id_material = 1;

-- 13. Trigger 3 rejeita: trocar o material do registro
-- UPDATE uso_material_restauracao SET id_material = 2
--  WHERE id_restauracao = 3 AND id_material = 1;

-- 14. Trigger 4 (AFTER DELETE) devolve 35: estoque volta a 268.35
-- DELETE FROM uso_material_restauracao WHERE id_restauracao = 3 AND id_material = 1;
-- SELECT quantidade_estoque FROM material_insumo WHERE id_material = 1;

-- 15. Diferenca em relacao ao MySQL: exclusao em cascata dispara o Trigger 4
-- INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada)
-- VALUES (3, 1, 20);                                   -- estoque 248.35
-- DELETE FROM restauracao WHERE id_restauracao = 3;    -- cascata apaga o uso
-- SELECT quantidade_estoque FROM material_insumo WHERE id_material = 1;  -- 268.35
-- (Para desfazer tudo, rode db_museu_postgres.sql de novo.)
