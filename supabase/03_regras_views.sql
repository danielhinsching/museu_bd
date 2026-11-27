-- =====================================================================
-- Regras de estoque, views para o site e permissoes (RLS)
-- Rodar DEPOIS de 01_schema.sql e 02_dados.sql.
-- =====================================================================

-- ------------------------------------------------------------------
-- 1. Triggers do Seminario 2 ("Restauro Automatico")
--    Os mesmos 4 triggers apresentados em MySQL, com os mesmos nomes,
--    regras e mensagens. No PostgreSQL cada trigger chama uma funcao
--    plpgsql (RETURNS trigger) em vez de ter o corpo BEGIN...END direto.
--
--    1. trg_uso_bi_validar_estoque  BEFORE INSERT  valida o consumo
--    2. trg_uso_ai_baixar_estoque   AFTER INSERT   baixa o estoque
--    3. trg_uso_au_ajustar_estoque  AFTER UPDATE   ajusta pela diferenca
--    4. trg_uso_ad_repor_estoque    AFTER DELETE   repoe o material
--
--    Criados depois da carga de dados: os 55 usos ja cadastrados nao
--    sao descontados do estoque (igual ao MySQL).
-- ------------------------------------------------------------------

-- versao antiga (um trigger so), caso o script ja tenha rodado antes
DROP TRIGGER IF EXISTS trg_baixa_estoque_material ON uso_material_restauracao;
DROP FUNCTION IF EXISTS fn_baixa_estoque_material();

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

-- ------------------------------------------------------------------
-- 2. Views usadas pelo site
--    security_invoker = true: a view respeita o RLS de quem consulta.
-- ------------------------------------------------------------------

-- Obras com categoria e artista
CREATE OR REPLACE VIEW vw_obras WITH (security_invoker = true) AS
SELECT o.id_obra, o.titulo, o.ano_criacao, o.tecnica_material,
       o.status_conservacao, o.tipo_posse, o.situacao_atual,
       c.id_categoria, c.nome AS categoria,
       a.id_artista, a.nome AS artista, a.nacionalidade,
       a.data_nascimento AS artista_nascimento, a.data_falecimento AS artista_falecimento
  FROM obra_arte o
  JOIN categoria c ON c.id_categoria = o.id_categoria
  LEFT JOIN artista a ON a.id_artista = o.id_artista;

-- Estoque de materiais de restauro x quantidade minima
CREATE OR REPLACE VIEW vw_estoque_materiais WITH (security_invoker = true) AS
SELECT m.id_material, m.nome, m.unidade_medida,
       f.nome AS fornecedor,
       m.quantidade_estoque, m.quantidade_minima,
       COALESCE(u.total_consumido, 0) AS total_consumido,
       COALESCE(u.qtd_restauracoes, 0) AS qtd_restauracoes,
       CASE
         WHEN m.quantidade_estoque < m.quantidade_minima       THEN 'Critico'
         WHEN m.quantidade_estoque < m.quantidade_minima * 1.5 THEN 'Atencao'
         ELSE 'OK'
       END AS nivel
  FROM material_insumo m
  LEFT JOIN fornecedor f ON f.id_fornecedor = m.id_fornecedor
  LEFT JOIN (
        SELECT id_material, SUM(quantidade_utilizada) AS total_consumido,
               COUNT(*) AS qtd_restauracoes
          FROM uso_material_restauracao GROUP BY id_material
  ) u ON u.id_material = m.id_material;

-- Estoque de equipamentos expositivos x o que esta alocado em exposicoes em cartaz
CREATE OR REPLACE VIEW vw_estoque_equipamentos WITH (security_invoker = true) AS
SELECT e.id_equipamento, e.tipo, e.descricao, e.estado_conservacao,
       f.nome AS fornecedor,
       e.quantidade_estoque,
       COALESCE(a.alocado_em_cartaz, 0) AS alocado_em_cartaz,
       e.quantidade_estoque - COALESCE(a.alocado_em_cartaz, 0) AS disponivel,
       COALESCE(a.qtd_alocacoes, 0) AS qtd_alocacoes,
       CASE
         WHEN e.quantidade_estoque - COALESCE(a.alocado_em_cartaz, 0) < 0 THEN 'Superalocado'
         WHEN e.quantidade_estoque - COALESCE(a.alocado_em_cartaz, 0) = 0 THEN 'Esgotado'
         WHEN e.estado_conservacao = 'Necessita Reparo'                   THEN 'Reparo'
         ELSE 'Disponivel'
       END AS situacao
  FROM equipamento_expositivo e
  LEFT JOIN fornecedor f ON f.id_fornecedor = e.id_fornecedor
  LEFT JOIN (
        SELECT ae.id_equipamento,
               SUM(ae.quantidade_alocada) FILTER (
                   WHERE x.data_inicio <= CURRENT_DATE
                     AND (x.data_fim IS NULL OR x.data_fim >= CURRENT_DATE)
               ) AS alocado_em_cartaz,
               COUNT(*) AS qtd_alocacoes
          FROM alocacao_equipamento ae
          JOIN exposicao x ON x.id_exposicao = ae.id_exposicao
         GROUP BY ae.id_equipamento
  ) a ON a.id_equipamento = e.id_equipamento;

-- Exposicoes com tema, curador, salas, obras e ingressos
CREATE OR REPLACE VIEW vw_exposicoes WITH (security_invoker = true) AS
SELECT x.id_exposicao, x.titulo, x.tipo, x.data_inicio, x.data_fim,
       t.nome AS tema,
       fu.nome AS curador,
       CASE
         WHEN x.data_inicio > CURRENT_DATE                         THEN 'Agendada'
         WHEN x.data_fim IS NULL OR x.data_fim >= CURRENT_DATE     THEN 'Em cartaz'
         ELSE 'Encerrada'
       END AS situacao,
       (SELECT string_agg(s.nome, ', ' ORDER BY s.nome)
          FROM alocacao_sala_exposicao asx JOIN sala_exposicao s ON s.id_sala = asx.id_sala
         WHERE asx.id_exposicao = x.id_exposicao) AS salas,
       (SELECT COUNT(*) FROM alocacao_obra_exposicao ao WHERE ao.id_exposicao = x.id_exposicao) AS qtd_obras,
       (SELECT COALESCE(SUM(ae.quantidade_alocada), 0) FROM alocacao_equipamento ae
         WHERE ae.id_exposicao = x.id_exposicao) AS qtd_equipamentos,
       (SELECT COUNT(*) FROM ingresso i WHERE i.id_exposicao = x.id_exposicao) AS qtd_ingressos,
       (SELECT COALESCE(SUM(i.valor), 0) FROM ingresso i WHERE i.id_exposicao = x.id_exposicao) AS receita
  FROM exposicao x
  JOIN tema t ON t.id_tema = x.id_tema
  LEFT JOIN funcionario fu ON fu.id_funcionario = x.id_curador;

-- Restauracoes com obra e responsavel (funcionario OU entidade externa)
CREATE OR REPLACE VIEW vw_restauracoes WITH (security_invoker = true) AS
SELECT r.id_restauracao, r.id_obra, o.titulo AS obra,
       r.data_inicio, r.data_conclusao, r.descricao_procedimento,
       COALESCE(fu.nome, r.entidade_externa) AS responsavel,
       CASE WHEN r.id_funcionario IS NOT NULL THEN 'Interno' ELSE 'Externo' END AS tipo_responsavel,
       CASE WHEN r.data_conclusao IS NULL THEN 'Em andamento' ELSE 'Concluida' END AS situacao,
       (SELECT COALESCE(SUM(u.quantidade_utilizada), 0) FROM uso_material_restauracao u
         WHERE u.id_restauracao = r.id_restauracao) AS material_utilizado
  FROM restauracao r
  JOIN obra_arte o ON o.id_obra = r.id_obra
  LEFT JOIN funcionario fu ON fu.id_funcionario = r.id_funcionario;

-- Alertas: o que precisa de atencao no estoque e nos dados
CREATE OR REPLACE VIEW vw_alertas WITH (security_invoker = true) AS
SELECT 'Estoque'::text AS area, 'Alta'::text AS gravidade,
       'Material abaixo do mínimo'::text AS tipo,
       m.nome AS item,
       format('Estoque %s %s, mínimo %s', m.quantidade_estoque, m.unidade_medida, m.quantidade_minima) AS detalhe
  FROM material_insumo m
 WHERE m.quantidade_estoque < m.quantidade_minima
UNION ALL
SELECT 'Estoque', 'Alta', 'Equipamento superalocado',
       v.descricao, format('Estoque %s, alocado em exposições em cartaz %s', v.quantidade_estoque, v.alocado_em_cartaz)
  FROM vw_estoque_equipamentos v
 WHERE v.disponivel < 0
UNION ALL
SELECT 'Estoque', 'Media', 'Alocação maior que o estoque total',
       e.descricao, format('Alocadas %s unidades na exposição %s, mas o estoque total é %s',
                           ae.quantidade_alocada, ae.id_exposicao, e.quantidade_estoque)
  FROM alocacao_equipamento ae
  JOIN equipamento_expositivo e ON e.id_equipamento = ae.id_equipamento
 WHERE ae.quantidade_alocada > e.quantidade_estoque
UNION ALL
SELECT 'Estoque', 'Baixa', 'Equipamento precisa de reparo',
       e.descricao, format('%s unidades em estoque', e.quantidade_estoque)
  FROM equipamento_expositivo e
 WHERE e.estado_conservacao = 'Necessita Reparo'
UNION ALL
SELECT 'Acervo', 'Media', 'Status contraditório',
       o.titulo, format('Conservação "%s", mas situação "%s"', o.status_conservacao, o.situacao_atual)
  FROM obra_arte o
 WHERE o.status_conservacao = 'Em Restauro' AND o.situacao_atual <> 'Em Restauracao'
UNION ALL
SELECT 'Acervo', 'Alta', 'Data impossível',
       o.titulo, format('Obra de %s, artista %s nasceu em %s', o.ano_criacao, a.nome,
                        EXTRACT(YEAR FROM a.data_nascimento)::int)
  FROM obra_arte o JOIN artista a ON a.id_artista = o.id_artista
 WHERE o.ano_criacao < EXTRACT(YEAR FROM a.data_nascimento)
UNION ALL
SELECT 'Acervo', 'Alta', 'Data impossível',
       o.titulo, format('Obra de %s, artista %s faleceu em %s', o.ano_criacao, a.nome,
                        EXTRACT(YEAR FROM a.data_falecimento)::int)
  FROM obra_arte o JOIN artista a ON a.id_artista = o.id_artista
 WHERE o.ano_criacao > EXTRACT(YEAR FROM a.data_falecimento);

-- Numeros do painel (uma linha)
CREATE OR REPLACE VIEW vw_resumo WITH (security_invoker = true) AS
SELECT
  (SELECT COUNT(*) FROM obra_arte)                                               AS total_obras,
  (SELECT COUNT(*) FROM obra_arte WHERE situacao_atual = 'Acervo/Reserva Tecnica') AS obras_reserva,
  (SELECT COUNT(*) FROM obra_arte WHERE situacao_atual = 'Em Exposicao')          AS obras_exposicao,
  (SELECT COUNT(*) FROM obra_arte WHERE situacao_atual = 'Emprestada')            AS obras_emprestadas,
  (SELECT COUNT(*) FROM obra_arte WHERE situacao_atual = 'Em Restauracao')        AS obras_restauracao,
  (SELECT COUNT(*) FROM material_insumo)                                         AS total_materiais,
  (SELECT COUNT(*) FROM material_insumo WHERE quantidade_estoque < quantidade_minima) AS materiais_criticos,
  (SELECT COUNT(*) FROM equipamento_expositivo)                                  AS tipos_equipamento,
  (SELECT COALESCE(SUM(quantidade_estoque), 0) FROM equipamento_expositivo)      AS unidades_equipamento,
  (SELECT COUNT(*) FROM equipamento_expositivo WHERE estado_conservacao = 'Necessita Reparo') AS equipamentos_reparo,
  (SELECT COUNT(*) FROM vw_exposicoes WHERE situacao = 'Em cartaz')              AS exposicoes_em_cartaz,
  (SELECT COUNT(*) FROM restauracao WHERE data_conclusao IS NULL)                AS restauracoes_andamento,
  (SELECT COUNT(*) FROM ingresso)                                                AS total_ingressos,
  (SELECT COALESCE(SUM(valor), 0) FROM ingresso)                                 AS receita_ingressos;

-- ------------------------------------------------------------------
-- 3. Seguranca: RLS ligado, com leitura publica e nenhuma escrita.
--    O site usa a chave publica (anon) do Supabase, entao ele so
--    consegue ler. Escrita fica para o SQL Editor / service role.
-- ------------------------------------------------------------------
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['categoria','tema','artista','cargo','funcionario','obra_arte',
      'sala_exposicao','exposicao','fornecedor','material_insumo','equipamento_expositivo',
      'emprestimo_acervo','alocacao_sala_exposicao','alocacao_obra_exposicao',
      'alocacao_equipamento','restauracao','uso_material_restauracao','ingresso']
  LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('DROP POLICY IF EXISTS leitura_publica ON %I', t);
    EXECUTE format('CREATE POLICY leitura_publica ON %I FOR SELECT TO anon, authenticated USING (true)', t);
    EXECUTE format('GRANT SELECT ON %I TO anon, authenticated', t);
  END LOOP;
END $$;

-- CPF e dado pessoal: o site nao precisa dele, entao a chave publica nao le essa coluna.
REVOKE SELECT ON funcionario FROM anon, authenticated;
GRANT SELECT (id_funcionario, id_cargo, nome, data_admissao, data_demissao, ativo)
   ON funcionario TO anon, authenticated;

GRANT SELECT ON vw_obras, vw_estoque_materiais, vw_estoque_equipamentos, vw_exposicoes,
                vw_restauracoes, vw_alertas, vw_resumo TO anon, authenticated;
