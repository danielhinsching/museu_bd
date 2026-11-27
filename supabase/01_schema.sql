-- =====================================================================
-- Projeto Banco de Dados II - Fluxo de um Museu
-- Versao PostgreSQL (Supabase) - adaptada do script original em MySQL
-- (mysql/db_museu_mysql.sql). Mesmas tabelas, colunas, chaves e dados.
--
-- Principais adaptacoes MySQL -> PostgreSQL:
--   * AUTO_INCREMENT              -> GENERATED ALWAYS AS IDENTITY
--   * ENUM(...) na coluna         -> CREATE TYPE ... AS ENUM (tipo reutilizavel)
--   * REGEXP                      -> operador ~
--   * CREATE SCHEMA / USE         -> schema public (padrao do Supabase)
--   * Trigger XOR da Restauracao  -> CHECK constraint (o Postgres permite CHECK
--                                    em coluna com FK ON DELETE SET NULL; o
--                                    MariaDB nao permitia)
--   * BOOLEAN 1/0 nos INSERTs     -> true/false
--   * Nomes de tabela             -> minusculos (Postgres converte nomes sem aspas)
-- =====================================================================

-- Permite rodar o script de novo do zero
DROP TABLE IF EXISTS ingresso, uso_material_restauracao, restauracao,
    alocacao_equipamento, alocacao_obra_exposicao, alocacao_sala_exposicao,
    emprestimo_acervo, equipamento_expositivo, material_insumo, fornecedor,
    exposicao, sala_exposicao, obra_arte, funcionario, cargo, artista, tema,
    categoria CASCADE;
DROP TYPE IF EXISTS status_conservacao_obra, tipo_posse_obra, situacao_obra,
    tipo_exposicao, tipo_equipamento, estado_equipamento, tipo_movimento_emprestimo,
    tipo_ingresso CASCADE;

-- ------------------------------------------------------------------
-- Tipos enumerados (no MySQL eram ENUM declarados dentro da coluna)
-- ------------------------------------------------------------------
CREATE TYPE status_conservacao_obra AS ENUM ('Excelente','Bom','Regular','Ruim','Em Restauro');
CREATE TYPE tipo_posse_obra         AS ENUM ('Proprio','Comodato','Deposito');
CREATE TYPE situacao_obra           AS ENUM ('Acervo/Reserva Tecnica','Em Exposicao','Emprestada','Em Restauracao');
CREATE TYPE tipo_exposicao          AS ENUM ('Temporaria','Permanente','Itinerante');
CREATE TYPE tipo_equipamento        AS ENUM ('Vitrine','Pedestal','Painel Informativo','Sistema de Iluminacao',
                                             'Sensor Climatico','Cordao de Isolamento','Suporte de Parede','Base Giratoria');
CREATE TYPE estado_equipamento      AS ENUM ('Excelente','Bom','Regular','Necessita Reparo');
CREATE TYPE tipo_movimento_emprestimo AS ENUM ('Envio','Recebimento');
CREATE TYPE tipo_ingresso           AS ENUM ('Inteira','Meia','Gratuita','Estudante','Idoso');

-- 1. Categoria
CREATE TABLE categoria (
    id_categoria INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome VARCHAR(50) NOT NULL UNIQUE,
    descricao TEXT
);

-- 2. Tema
CREATE TABLE tema (
    id_tema INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome VARCHAR(80) NOT NULL UNIQUE,
    descricao TEXT
);

-- 3. Artista
CREATE TABLE artista (
    id_artista INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome VARCHAR(100) NOT NULL,
    nacionalidade VARCHAR(50),
    data_nascimento DATE,
    data_falecimento DATE,
    CHECK (data_falecimento IS NULL OR data_nascimento IS NULL OR data_falecimento > data_nascimento)
);

-- 4. Cargo
CREATE TABLE cargo (
    id_cargo INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome_cargo VARCHAR(60) NOT NULL UNIQUE,
    salario_base DECIMAL(10,2) CHECK (salario_base >= 0)
);

-- 5. Funcionario
CREATE TABLE funcionario (
    id_funcionario INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_cargo INT NOT NULL,
    nome VARCHAR(100) NOT NULL,
    cpf CHAR(11) NOT NULL UNIQUE,
    data_admissao DATE NOT NULL,
    data_demissao DATE,
    ativo BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_funcionario_cargo FOREIGN KEY (id_cargo) REFERENCES cargo(id_cargo)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CHECK (cpf ~ '^[0-9]{11}$'),
    CHECK (data_demissao IS NULL OR data_demissao >= data_admissao)
);

-- 6. Obra_Arte (acervo)
CREATE TABLE obra_arte (
    id_obra INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_categoria INT NOT NULL,
    id_artista INT,
    titulo VARCHAR(150) NOT NULL,
    ano_criacao INT,
    tecnica_material VARCHAR(100),
    status_conservacao status_conservacao_obra NOT NULL DEFAULT 'Bom',
    tipo_posse tipo_posse_obra NOT NULL DEFAULT 'Proprio',
    situacao_atual situacao_obra NOT NULL DEFAULT 'Acervo/Reserva Tecnica',
    CONSTRAINT fk_obra_categoria FOREIGN KEY (id_categoria) REFERENCES categoria(id_categoria)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_obra_artista FOREIGN KEY (id_artista) REFERENCES artista(id_artista)
        ON DELETE SET NULL ON UPDATE CASCADE
);

-- 7. Sala_Exposicao
CREATE TABLE sala_exposicao (
    id_sala INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome VARCHAR(50) NOT NULL UNIQUE,
    andar INT NOT NULL,
    capacidade_pessoas INT CHECK (capacidade_pessoas > 0)
);

-- 8. Exposicao
CREATE TABLE exposicao (
    id_exposicao INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_tema INT NOT NULL,
    titulo VARCHAR(150) NOT NULL,
    data_inicio DATE NOT NULL,
    data_fim DATE,
    tipo tipo_exposicao NOT NULL DEFAULT 'Temporaria',
    id_curador INT,
    CONSTRAINT fk_exposicao_tema FOREIGN KEY (id_tema) REFERENCES tema(id_tema)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_exposicao_curador FOREIGN KEY (id_curador) REFERENCES funcionario(id_funcionario)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CHECK (data_fim IS NULL OR data_fim >= data_inicio)
);

-- 9. Fornecedor
CREATE TABLE fornecedor (
    id_fornecedor INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome VARCHAR(100) NOT NULL,
    cnpj CHAR(14) NOT NULL UNIQUE,
    contato VARCHAR(100),
    tipo_servico VARCHAR(80),
    CHECK (cnpj ~ '^[0-9]{14}$')
);

-- 10. Material_Insumo (ESTOQUE de materiais de restauracao)
CREATE TABLE material_insumo (
    id_material INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_fornecedor INT,
    nome VARCHAR(100) NOT NULL,
    unidade_medida VARCHAR(20) NOT NULL,
    quantidade_estoque DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (quantidade_estoque >= 0),
    quantidade_minima DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (quantidade_minima >= 0),
    CONSTRAINT fk_material_fornecedor FOREIGN KEY (id_fornecedor) REFERENCES fornecedor(id_fornecedor)
        ON DELETE SET NULL ON UPDATE CASCADE
);

-- 11. Equipamento_Expositivo (ESTOQUE de expositores)
CREATE TABLE equipamento_expositivo (
    id_equipamento INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_fornecedor INT,
    tipo tipo_equipamento NOT NULL,
    descricao VARCHAR(150),
    estado_conservacao estado_equipamento NOT NULL DEFAULT 'Bom',
    quantidade_estoque INT NOT NULL DEFAULT 0 CHECK (quantidade_estoque >= 0),
    CONSTRAINT fk_equipamento_fornecedor FOREIGN KEY (id_fornecedor) REFERENCES fornecedor(id_fornecedor)
        ON DELETE SET NULL ON UPDATE CASCADE
);

-- 12. Emprestimo_Acervo
CREATE TABLE emprestimo_acervo (
    id_emprestimo INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_obra INT NOT NULL,
    instituicao_origem_destino VARCHAR(100) NOT NULL,
    data_inicio DATE NOT NULL,
    data_fim DATE NOT NULL,
    tipo_movimento tipo_movimento_emprestimo NOT NULL,
    CONSTRAINT fk_emprestimo_obra FOREIGN KEY (id_obra) REFERENCES obra_arte(id_obra)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CHECK (data_fim >= data_inicio)
);

-- 13. Alocacao_Sala_Exposicao
CREATE TABLE alocacao_sala_exposicao (
    id_exposicao INT NOT NULL,
    id_sala INT NOT NULL,
    PRIMARY KEY (id_exposicao, id_sala),
    CONSTRAINT fk_alocsala_exposicao FOREIGN KEY (id_exposicao) REFERENCES exposicao(id_exposicao)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_alocsala_sala FOREIGN KEY (id_sala) REFERENCES sala_exposicao(id_sala)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

-- 14. Alocacao_Obra_Exposicao
CREATE TABLE alocacao_obra_exposicao (
    id_alocacao INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_obra INT NOT NULL,
    id_exposicao INT NOT NULL,
    data_entrada DATE NOT NULL,
    data_saida DATE,
    CONSTRAINT fk_alocobra_obra FOREIGN KEY (id_obra) REFERENCES obra_arte(id_obra)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_alocobra_exposicao FOREIGN KEY (id_exposicao) REFERENCES exposicao(id_exposicao)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CHECK (data_saida IS NULL OR data_saida >= data_entrada),
    CONSTRAINT uq_obra_exposicao_entrada UNIQUE (id_obra, id_exposicao, data_entrada)
);

-- 15. Alocacao_Equipamento
CREATE TABLE alocacao_equipamento (
    id_alocacao_equip INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_equipamento INT NOT NULL,
    id_exposicao INT NOT NULL,
    id_sala INT NOT NULL,
    data_alocacao DATE NOT NULL,
    quantidade_alocada INT NOT NULL CHECK (quantidade_alocada > 0),
    CONSTRAINT fk_alocequip_equipamento FOREIGN KEY (id_equipamento) REFERENCES equipamento_expositivo(id_equipamento)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_alocequip_exposicao FOREIGN KEY (id_exposicao) REFERENCES exposicao(id_exposicao)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_alocequip_sala FOREIGN KEY (id_sala) REFERENCES sala_exposicao(id_sala)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

-- 16. Restauracao (MANUTENCAO da obra)
-- No MySQL/MariaDB a regra "id_funcionario XOR entidade_externa" precisou de
-- dois triggers. No Postgres ela vira um CHECK comum.
CREATE TABLE restauracao (
    id_restauracao INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_obra INT NOT NULL,
    id_funcionario INT,
    entidade_externa VARCHAR(100),
    data_inicio DATE NOT NULL,
    data_conclusao DATE,
    descricao_procedimento TEXT,
    CONSTRAINT fk_restauracao_obra FOREIGN KEY (id_obra) REFERENCES obra_arte(id_obra)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_restauracao_funcionario FOREIGN KEY (id_funcionario) REFERENCES funcionario(id_funcionario)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CHECK (data_conclusao IS NULL OR data_conclusao >= data_inicio),
    CONSTRAINT ck_restauracao_xor CHECK (
        (id_funcionario IS NOT NULL AND entidade_externa IS NULL) OR
        (id_funcionario IS NULL AND entidade_externa IS NOT NULL)
    )
);

-- 17. Uso_Material_Restauracao (baixa de estoque consumido na manutencao)
CREATE TABLE uso_material_restauracao (
    id_uso INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_restauracao INT NOT NULL,
    id_material INT NOT NULL,
    quantidade_utilizada DECIMAL(10,2) NOT NULL CHECK (quantidade_utilizada > 0),
    CONSTRAINT fk_uso_restauracao FOREIGN KEY (id_restauracao) REFERENCES restauracao(id_restauracao)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_uso_material FOREIGN KEY (id_material) REFERENCES material_insumo(id_material)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT uq_restauracao_material UNIQUE (id_restauracao, id_material)
);

-- 18. Ingresso
CREATE TABLE ingresso (
    id_ingresso INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_exposicao INT,
    data_hora_visita TIMESTAMP NOT NULL,
    tipo tipo_ingresso NOT NULL,
    valor DECIMAL(6,2) NOT NULL CHECK (valor >= 0),
    CONSTRAINT fk_ingresso_exposicao FOREIGN KEY (id_exposicao) REFERENCES exposicao(id_exposicao)
        ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE INDEX idx_obra_titulo       ON obra_arte(titulo);
CREATE INDEX idx_exposicao_datas   ON exposicao(data_inicio, data_fim);
CREATE INDEX idx_emprestimo_datas  ON emprestimo_acervo(data_inicio, data_fim);
CREATE INDEX idx_material_nome     ON material_insumo(nome);
CREATE INDEX idx_equipamento_tipo  ON equipamento_expositivo(tipo);
