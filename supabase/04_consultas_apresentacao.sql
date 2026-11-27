-- =====================================================================
-- Consultas para demonstrar na apresentacao (rodar no SQL Editor)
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

-- 8. Teste da baixa de estoque: o estoque do material 1 diminui 10 unidades
-- SELECT quantidade_estoque FROM material_insumo WHERE id_material = 1;
-- INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada)
-- VALUES (3, 1, 10);
-- SELECT quantidade_estoque FROM material_insumo WHERE id_material = 1;

-- 9. Teste de estoque insuficiente: deve FALHAR (material 15 tem 9.47)
-- INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada)
-- VALUES (3, 15, 100);
