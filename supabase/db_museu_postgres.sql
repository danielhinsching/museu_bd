-- ARQUIVO UNICO = partes 1 a 5 em sequencia. Use este OU as 5 partes separadas.
-- Rodar tudo de uma vez zera o banco e recria tudo.


-- >>>>>>>>>> 01_tabelas.sql
-- =====================================================================
-- PARTE 1 DE 5 - TABELAS
-- Projeto BD Museu (PostgreSQL / Supabase)
--
-- Cria os tipos ENUM e as 18 tabelas, com chaves e restricoes.
-- ATENCAO: apaga tudo antes de criar. Rodar a parte 1 de novo zera o banco,
-- e depois e preciso rodar as partes 2, 3, 4 e 5 de novo, nessa ordem.
-- 
-- Adaptacoes MySQL -> PostgreSQL:
--   AUTO_INCREMENT              -> GENERATED ALWAYS AS IDENTITY
--   ENUM(...) na coluna         -> CREATE TYPE ... AS ENUM
--   REGEXP                      -> operador ~
--   CREATE SCHEMA / USE         -> schema public (padrao do Supabase)
--   2 triggers XOR (Restauracao) -> CHECK ck_restauracao_xor
--   DATETIME                    -> TIMESTAMP
--   nomes de tabela             -> minusculos (Postgres converte nomes sem aspas)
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
DROP FUNCTION IF EXISTS fn_baixa_estoque_material();  -- versao antiga do trigger de estoque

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


-- >>>>>>>>>> 02_dados.sql
-- =====================================================================
-- PARTE 2 DE 5 - DADOS
-- Projeto BD Museu (PostgreSQL / Supabase)
--
-- Os mesmos 55 registros por tabela do script MySQL original (990 no total).
-- Unica mudanca: Funcionario.ativo 1/0 -> true/false.
-- Rodar depois da parte 1.
-- =====================================================================

BEGIN;

-- ================= Categoria =================
INSERT INTO categoria (nome, descricao) VALUES ('Pintura', 'Obras classificadas como Pintura.');
INSERT INTO categoria (nome, descricao) VALUES ('Escultura', 'Obras classificadas como Escultura.');
INSERT INTO categoria (nome, descricao) VALUES ('Fotografia', 'Obras classificadas como Fotografia.');
INSERT INTO categoria (nome, descricao) VALUES ('Gravura', 'Obras classificadas como Gravura.');
INSERT INTO categoria (nome, descricao) VALUES ('Desenho', 'Obras classificadas como Desenho.');
INSERT INTO categoria (nome, descricao) VALUES ('Ceramica', 'Obras classificadas como Ceramica.');
INSERT INTO categoria (nome, descricao) VALUES ('Textil', 'Obras classificadas como Textil.');
INSERT INTO categoria (nome, descricao) VALUES ('Instalacao', 'Obras classificadas como Instalacao.');
INSERT INTO categoria (nome, descricao) VALUES ('Video Arte', 'Obras classificadas como Video Arte.');
INSERT INTO categoria (nome, descricao) VALUES ('Arte Digital', 'Obras classificadas como Arte Digital.');
INSERT INTO categoria (nome, descricao) VALUES ('Numismatica', 'Obras classificadas como Numismatica.');
INSERT INTO categoria (nome, descricao) VALUES ('Arqueologia', 'Obras classificadas como Arqueologia.');
INSERT INTO categoria (nome, descricao) VALUES ('Etnografia', 'Obras classificadas como Etnografia.');
INSERT INTO categoria (nome, descricao) VALUES ('Mobiliario', 'Obras classificadas como Mobiliario.');
INSERT INTO categoria (nome, descricao) VALUES ('Joalheria', 'Obras classificadas como Joalheria.');
INSERT INTO categoria (nome, descricao) VALUES ('Vidro', 'Obras classificadas como Vidro.');
INSERT INTO categoria (nome, descricao) VALUES ('Metalurgia', 'Obras classificadas como Metalurgia.');
INSERT INTO categoria (nome, descricao) VALUES ('Tapecaria', 'Obras classificadas como Tapecaria.');
INSERT INTO categoria (nome, descricao) VALUES ('Xilogravura', 'Obras classificadas como Xilogravura.');
INSERT INTO categoria (nome, descricao) VALUES ('Litografia', 'Obras classificadas como Litografia.');
INSERT INTO categoria (nome, descricao) VALUES ('Aquarela', 'Obras classificadas como Aquarela.');
INSERT INTO categoria (nome, descricao) VALUES ('Oleo sobre Tela', 'Obras classificadas como Oleo sobre Tela.');
INSERT INTO categoria (nome, descricao) VALUES ('Colagem', 'Obras classificadas como Colagem.');
INSERT INTO categoria (nome, descricao) VALUES ('Arte Urbana', 'Obras classificadas como Arte Urbana.');
INSERT INTO categoria (nome, descricao) VALUES ('Grafite', 'Obras classificadas como Grafite.');
INSERT INTO categoria (nome, descricao) VALUES ('Arte Naif', 'Obras classificadas como Arte Naif.');
INSERT INTO categoria (nome, descricao) VALUES ('Barroco', 'Obras classificadas como Barroco.');
INSERT INTO categoria (nome, descricao) VALUES ('Renascentista', 'Obras classificadas como Renascentista.');
INSERT INTO categoria (nome, descricao) VALUES ('Moderno', 'Obras classificadas como Moderno.');
INSERT INTO categoria (nome, descricao) VALUES ('Contemporaneo', 'Obras classificadas como Contemporaneo.');
INSERT INTO categoria (nome, descricao) VALUES ('Impressionismo', 'Obras classificadas como Impressionismo.');
INSERT INTO categoria (nome, descricao) VALUES ('Expressionismo', 'Obras classificadas como Expressionismo.');
INSERT INTO categoria (nome, descricao) VALUES ('Cubismo', 'Obras classificadas como Cubismo.');
INSERT INTO categoria (nome, descricao) VALUES ('Surrealismo', 'Obras classificadas como Surrealismo.');
INSERT INTO categoria (nome, descricao) VALUES ('Abstracionismo', 'Obras classificadas como Abstracionismo.');
INSERT INTO categoria (nome, descricao) VALUES ('Pop Art', 'Obras classificadas como Pop Art.');
INSERT INTO categoria (nome, descricao) VALUES ('Minimalismo', 'Obras classificadas como Minimalismo.');
INSERT INTO categoria (nome, descricao) VALUES ('Op Art', 'Obras classificadas como Op Art.');
INSERT INTO categoria (nome, descricao) VALUES ('Land Art', 'Obras classificadas como Land Art.');
INSERT INTO categoria (nome, descricao) VALUES ('Performance', 'Obras classificadas como Performance.');
INSERT INTO categoria (nome, descricao) VALUES ('Instalacao Sonora', 'Obras classificadas como Instalacao Sonora.');
INSERT INTO categoria (nome, descricao) VALUES ('Arte Cinetica', 'Obras classificadas como Arte Cinetica.');
INSERT INTO categoria (nome, descricao) VALUES ('Manuscritos', 'Obras classificadas como Manuscritos.');
INSERT INTO categoria (nome, descricao) VALUES ('Documentos Historicos', 'Obras classificadas como Documentos Historicos.');
INSERT INTO categoria (nome, descricao) VALUES ('Indumentaria', 'Obras classificadas como Indumentaria.');
INSERT INTO categoria (nome, descricao) VALUES ('Armas Historicas', 'Obras classificadas como Armas Historicas.');
INSERT INTO categoria (nome, descricao) VALUES ('Mobiliario Colonial', 'Obras classificadas como Mobiliario Colonial.');
INSERT INTO categoria (nome, descricao) VALUES ('Arte Sacra', 'Obras classificadas como Arte Sacra.');
INSERT INTO categoria (nome, descricao) VALUES ('Arte Indigena', 'Obras classificadas como Arte Indigena.');
INSERT INTO categoria (nome, descricao) VALUES ('Arte Popular', 'Obras classificadas como Arte Popular.');
INSERT INTO categoria (nome, descricao) VALUES ('Design Grafico', 'Obras classificadas como Design Grafico.');
INSERT INTO categoria (nome, descricao) VALUES ('Ilustracao', 'Obras classificadas como Ilustracao.');
INSERT INTO categoria (nome, descricao) VALUES ('Mosaico', 'Obras classificadas como Mosaico.');
INSERT INTO categoria (nome, descricao) VALUES ('Tapecaria Contemporanea', 'Obras classificadas como Tapecaria Contemporanea.');
INSERT INTO categoria (nome, descricao) VALUES ('Caligrafia', 'Obras classificadas como Caligrafia.');

-- ================= Tema =================
INSERT INTO tema (nome, descricao) VALUES ('Memoria e Identidade', 'Eixo curatorial: Memoria e Identidade.');
INSERT INTO tema (nome, descricao) VALUES ('Natureza e Meio Ambiente', 'Eixo curatorial: Natureza e Meio Ambiente.');
INSERT INTO tema (nome, descricao) VALUES ('Arte e Tecnologia', 'Eixo curatorial: Arte e Tecnologia.');
INSERT INTO tema (nome, descricao) VALUES ('Corpo e Movimento', 'Eixo curatorial: Corpo e Movimento.');
INSERT INTO tema (nome, descricao) VALUES ('Migracoes e Fronteiras', 'Eixo curatorial: Migracoes e Fronteiras.');
INSERT INTO tema (nome, descricao) VALUES ('Historia do Brasil Colonial', 'Eixo curatorial: Historia do Brasil Colonial.');
INSERT INTO tema (nome, descricao) VALUES ('Modernismo Brasileiro', 'Eixo curatorial: Modernismo Brasileiro.');
INSERT INTO tema (nome, descricao) VALUES ('Cultura Afro-Brasileira', 'Eixo curatorial: Cultura Afro-Brasileira.');
INSERT INTO tema (nome, descricao) VALUES ('Povos Indigenas', 'Eixo curatorial: Povos Indigenas.');
INSERT INTO tema (nome, descricao) VALUES ('Ciencia e Museologia', 'Eixo curatorial: Ciencia e Museologia.');
INSERT INTO tema (nome, descricao) VALUES ('Arte Sacra Barroca', 'Eixo curatorial: Arte Sacra Barroca.');
INSERT INTO tema (nome, descricao) VALUES ('Revolucao Industrial', 'Eixo curatorial: Revolucao Industrial.');
INSERT INTO tema (nome, descricao) VALUES ('Vanguardas Europeias', 'Eixo curatorial: Vanguardas Europeias.');
INSERT INTO tema (nome, descricao) VALUES ('Cidade e Urbanismo', 'Eixo curatorial: Cidade e Urbanismo.');
INSERT INTO tema (nome, descricao) VALUES ('Guerra e Paz', 'Eixo curatorial: Guerra e Paz.');
INSERT INTO tema (nome, descricao) VALUES ('Feminismo na Arte', 'Eixo curatorial: Feminismo na Arte.');
INSERT INTO tema (nome, descricao) VALUES ('Infancia e Brincadeiras', 'Eixo curatorial: Infancia e Brincadeiras.');
INSERT INTO tema (nome, descricao) VALUES ('Musica e Artes Visuais', 'Eixo curatorial: Musica e Artes Visuais.');
INSERT INTO tema (nome, descricao) VALUES ('Sustentabilidade', 'Eixo curatorial: Sustentabilidade.');
INSERT INTO tema (nome, descricao) VALUES ('Espaco e Astronomia', 'Eixo curatorial: Espaco e Astronomia.');
INSERT INTO tema (nome, descricao) VALUES ('Mitologia e Folclore', 'Eixo curatorial: Mitologia e Folclore.');
INSERT INTO tema (nome, descricao) VALUES ('Trabalho e Industria', 'Eixo curatorial: Trabalho e Industria.');
INSERT INTO tema (nome, descricao) VALUES ('Religiosidade Popular', 'Eixo curatorial: Religiosidade Popular.');
INSERT INTO tema (nome, descricao) VALUES ('Arte e Politica', 'Eixo curatorial: Arte e Politica.');
INSERT INTO tema (nome, descricao) VALUES ('Diversidade Cultural', 'Eixo curatorial: Diversidade Cultural.');
INSERT INTO tema (nome, descricao) VALUES ('Retratos e Autorretratos', 'Eixo curatorial: Retratos e Autorretratos.');
INSERT INTO tema (nome, descricao) VALUES ('Paisagens Brasileiras', 'Eixo curatorial: Paisagens Brasileiras.');
INSERT INTO tema (nome, descricao) VALUES ('Arte Abstrata Latino-Americana', 'Eixo curatorial: Arte Abstrata Latino-Americana.');
INSERT INTO tema (nome, descricao) VALUES ('Design e Objetos Cotidianos', 'Eixo curatorial: Design e Objetos Cotidianos.');
INSERT INTO tema (nome, descricao) VALUES ('Arquitetura Moderna', 'Eixo curatorial: Arquitetura Moderna.');
INSERT INTO tema (nome, descricao) VALUES ('Fauna e Flora Brasileira', 'Eixo curatorial: Fauna e Flora Brasileira.');
INSERT INTO tema (nome, descricao) VALUES ('Rituais e Festas Populares', 'Eixo curatorial: Rituais e Festas Populares.');
INSERT INTO tema (nome, descricao) VALUES ('Colonizacao e Resistencia', 'Eixo curatorial: Colonizacao e Resistencia.');
INSERT INTO tema (nome, descricao) VALUES ('Arte Contemporanea Global', 'Eixo curatorial: Arte Contemporanea Global.');
INSERT INTO tema (nome, descricao) VALUES ('Ciencia Forense', 'Eixo curatorial: Ciencia Forense.');
INSERT INTO tema (nome, descricao) VALUES ('Historia da Navegacao', 'Eixo curatorial: Historia da Navegacao.');
INSERT INTO tema (nome, descricao) VALUES ('Literatura e Ilustracao', 'Eixo curatorial: Literatura e Ilustracao.');
INSERT INTO tema (nome, descricao) VALUES ('Fotografia Documental', 'Eixo curatorial: Fotografia Documental.');
INSERT INTO tema (nome, descricao) VALUES ('Arte Naif Brasileira', 'Eixo curatorial: Arte Naif Brasileira.');
INSERT INTO tema (nome, descricao) VALUES ('Ourivesaria Colonial', 'Eixo curatorial: Ourivesaria Colonial.');
INSERT INTO tema (nome, descricao) VALUES ('Ceramica Marajoara', 'Eixo curatorial: Ceramica Marajoara.');
INSERT INTO tema (nome, descricao) VALUES ('Escravidao e Memoria', 'Eixo curatorial: Escravidao e Memoria.');
INSERT INTO tema (nome, descricao) VALUES ('Imigracao Europeia no Sul', 'Eixo curatorial: Imigracao Europeia no Sul.');
INSERT INTO tema (nome, descricao) VALUES ('Vida Rural', 'Eixo curatorial: Vida Rural.');
INSERT INTO tema (nome, descricao) VALUES ('Arte Urbana Contemporanea', 'Eixo curatorial: Arte Urbana Contemporanea.');
INSERT INTO tema (nome, descricao) VALUES ('Cinema e Museu', 'Eixo curatorial: Cinema e Museu.');
INSERT INTO tema (nome, descricao) VALUES ('Patrimonio Industrial', 'Eixo curatorial: Patrimonio Industrial.');
INSERT INTO tema (nome, descricao) VALUES ('Toys e Cultura Pop', 'Eixo curatorial: Toys e Cultura Pop.');
INSERT INTO tema (nome, descricao) VALUES ('Grandes Navegacoes', 'Eixo curatorial: Grandes Navegacoes.');
INSERT INTO tema (nome, descricao) VALUES ('Arte Naval', 'Eixo curatorial: Arte Naval.');
INSERT INTO tema (nome, descricao) VALUES ('Astronomia Antiga', 'Eixo curatorial: Astronomia Antiga.');
INSERT INTO tema (nome, descricao) VALUES ('Ecologia Marinha', 'Eixo curatorial: Ecologia Marinha.');
INSERT INTO tema (nome, descricao) VALUES ('Historia da Moda', 'Eixo curatorial: Historia da Moda.');
INSERT INTO tema (nome, descricao) VALUES ('Games e Cultura Digital', 'Eixo curatorial: Games e Cultura Digital.');
INSERT INTO tema (nome, descricao) VALUES ('Bienal e Circuito de Arte', 'Eixo curatorial: Bienal e Circuito de Arte.');

-- ================= Artista =================
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Elena Almeida', 'Espanhola', '1834-06-28', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Larissa Nascimento', 'Italiana', '1962-02-23', '2006-08-06');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Paulo Suzuki', 'Espanhola', '1835-09-14', '1894-12-01');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Michele Souza', 'Canadense', '1930-09-15', '2008-12-29');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Priscila Martins', 'Japonesa', '1910-08-09', '1931-10-03');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Giulia Suzuki', 'Russa', '1891-01-19', '1949-09-02');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Camila Costa', 'Suica', '1898-03-03', '1979-11-15');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Isabela Oliveira', 'Mexicana', '1960-12-08', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Rafael Hoffmann', 'Suica', '1882-08-09', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Valentina Schmidt', 'Portuguesa', '1933-08-06', '1959-10-28');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Sofia Martins', 'Espanhola', '1968-09-17', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Diego Rodrigues', 'Japonesa', '1898-03-16', '1983-08-27');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Diego Muller', 'Italiana', '1867-08-05', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Cristina Araujo', 'Japonesa', '1925-11-04', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Leandro Dubois', 'Canadense', '1878-06-09', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Larissa Rossi', 'Portuguesa', '1981-03-27', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Larissa Oliveira', 'Argentina', '1974-06-14', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Helena Rossi', 'Mexicana', '1868-02-25', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Valentina Novak', 'Canadense', '1855-08-21', '1919-11-16');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Daniela Ribeiro', 'Chinesa', '1964-01-15', '2001-12-09');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Michele Petrov', 'Francesa', '1846-04-24', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Gustavo Araujo', 'Suica', '1972-02-15', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Beatriz Dubois', 'Coreana', '1898-06-22', '2002-06-11');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Isabela Hoffmann', 'Francesa', '1984-06-14', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Luca Lopez', 'Britanica', '1964-09-24', '1989-09-20');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Vinicius Araujo', 'Coreana', '1911-06-01', '1978-08-29');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Claire Fernandes', 'Britanica', '1921-02-04', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Ivan Garcia', 'Japonesa', '1939-04-09', '1992-10-19');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Daniela Fernandez', 'Brasileira', '1994-10-22', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Lucas Schmidt', 'Britanica', '1987-09-02', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Bruno Santos', 'Italiana', '1873-03-21', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Rafael Petrov', 'Alemã', '1976-06-02', '2002-01-17');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Sofia Ivanov', 'Suica', '1928-08-26', '1995-12-23');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Vinicius Gomes', 'Britanica', '1996-09-04', '2018-12-01');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Andre Schmidt', 'Belga', '1908-08-11', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Lucas Rocha', 'Austriaca', '1870-04-26', '1894-01-28');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Alexandre Martins', 'Portuguesa', '1935-08-03', '1961-12-10');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Larissa Pereira', 'Coreana', '1992-06-17', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Bruno Alves', 'Austriaca', '1950-01-14', '2021-04-02');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Sabrina Rocha', 'Francesa', '1970-10-14', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Camila Suzuki', 'Portuguesa', '1893-07-28', '1997-05-10');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Luca Rodrigues', 'Francesa', '1840-11-16', '1921-09-29');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Bruno Carvalho', 'Holandesa', '1864-02-17', '1909-04-08');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Rodrigo Alves', 'Belga', '1913-01-04', '1946-07-10');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Ahmed Hoffmann', 'Brasileira', '1847-07-27', '1964-07-20');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Rafael Rocha', 'Argentina', '1859-11-04', '1966-03-14');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Diego Lefevre', 'Mexicana', '1991-12-05', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Isabela Novak', 'Polonesa', '1881-03-08', '2000-11-21');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Gustavo Carvalho', 'Austriaca', '1883-03-29', '1913-09-20');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Pierre Lopez', 'Portuguesa', '1840-12-08', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Joao Ivanov', 'Coreana', '1920-03-24', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Juliana Santos', 'Italiana', '1921-02-14', '1957-10-12');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Cristina Pereira', 'Mexicana', '1951-02-26', NULL);
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Paulo Oliveira', 'Austriaca', '1941-02-19', '2020-02-05');
INSERT INTO artista (nome, nacionalidade, data_nascimento, data_falecimento) VALUES ('Simone Fernandez', 'Argentina', '1886-10-07', NULL);

-- ================= Cargo =================
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Bilheteiro Junior', 2918.34);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Analista de TI Chefe', 8460.41);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Tecnico em Iluminacao Coordenador', 6678.75);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Seguranca Patrimonial Pleno', 4079.88);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Museologo Chefe', 8394.76);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Assistente Administrativo Pleno', 3653.52);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Seguranca Patrimonial Junior', 2097.3);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Bibliotecario Chefe', 9216.94);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Tecnico em Conservacao Junior', 2760.63);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Guia de Visitacao Chefe', 8652.88);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Guia de Visitacao Junior', 2636.9);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Fotografo Institucional Pleno', 4008.56);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Coordenador de Exposicoes Senior', 5172.98);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Tecnico em Conservacao Pleno', 3375.12);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Recepcionista Chefe', 8971.41);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Coordenador de Exposicoes Junior', 2320.8);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Recepcionista Coordenador', 6542.6);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Analista de TI Senior', 5417.76);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Assistente Administrativo Chefe', 8419.53);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Museologo Pleno', 4210.3);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Auxiliar de Limpeza Pleno', 3584.62);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Educador Museal Chefe', 9102.59);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Curador Chefe', 9158.46);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Tecnico em Conservacao Chefe', 8445.22);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Educador Museal Senior', 5626.04);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Fotografo Institucional Senior', 5338.31);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Bilheteiro Pleno', 3506.46);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Tecnico em Iluminacao Pleno', 3276.36);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Designer Expositivo Chefe', 9050.66);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Recepcionista Senior', 5286.26);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Assistente Administrativo Coordenador', 7060.35);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Tecnico em Conservacao Coordenador', 7247.47);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Museologo Junior', 2828.03);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Designer Expositivo Coordenador', 6864.26);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Bilheteiro Chefe', 8230.36);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Historiador da Arte Chefe', 9164.74);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Curador Junior', 2187.34);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Curador Senior', 5538.65);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Analista de TI Junior', 2981.91);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Assessor de Comunicacao Chefe', 8242.08);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Historiador da Arte Senior', 5556.23);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Restaurador Junior', 2280.26);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Curador Coordenador', 7365.07);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Designer Expositivo Pleno', 3680.03);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Bilheteiro Coordenador', 7582.66);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Bibliotecario Senior', 5027.21);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Seguranca Patrimonial Senior', 5889.46);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Arquivista Coordenador', 6709.09);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Fotografo Institucional Coordenador', 6548.83);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Assistente Administrativo Senior', 5379.66);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Recepcionista Pleno', 3771.91);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Designer Expositivo Junior', 2787.16);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Coordenador de Exposicoes Coordenador', 7255.54);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Auxiliar de Limpeza Junior', 2934.29);
INSERT INTO cargo (nome_cargo, salario_base) VALUES ('Guia de Visitacao Coordenador', 7310.74);

-- ================= Funcionario =================
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (13, 'Diego Suzuki Pereira', '10007792296', '2019-11-25', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (40, 'Aline Almeida Cardoso', '10004315855', '2011-12-09', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (21, 'Andre Monteiro Hoffmann', '10001338311', '2009-04-21', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (25, 'Luca Fernandes Cardoso', '10003698173', '2017-04-16', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (20, 'Vanessa Gomes Suzuki', '10006881611', '2018-01-04', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (21, 'Leandro Kowalski Kowalski', '10006089711', '2009-10-17', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (51, 'Mateus Araujo Costa', '10003017139', '2016-07-24', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (40, 'Marcelo Costa Rocha', '10006271848', '2011-12-18', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (13, 'Gustavo Souza Oliveira', '10002906273', '2015-08-29', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (50, 'Beatriz Novak Tanaka', '10008212003', '2019-02-16', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (46, 'Giulia Dubois Petrov', '10004371288', '2010-06-22', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (45, 'Ana Rodrigues Suzuki', '10003009220', '2008-12-11', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (45, 'Rogerio Novak Santos', '10005852141', '2010-08-04', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (8, 'Leandro Nascimento Novak', '10006849935', '2016-11-30', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (39, 'Aline Kowalski Garcia', '10004996889', '2023-08-19', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (29, 'Mateus Araujo Ivanov', '10005289892', '2010-10-25', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (54, 'Elena Alves Fernandez', '10005677923', '2019-01-22', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (29, 'Beatriz Monteiro Rocha', '10004054528', '2012-07-14', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (35, 'Rafael Nascimento Lima', '10003824877', '2013-08-04', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (46, 'Eduardo Pereira Tanaka', '10005361163', '2012-06-03', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (27, 'Joao Gomes Tanaka', '10005313649', '2025-04-18', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (45, 'Carlos Dubois Ivanov', '10002312348', '2012-11-21', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (25, 'Olga Tanaka Lopez', '10008425816', '2021-06-24', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (39, 'Mateus Martins Petrov', '10004244584', '2011-02-14', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (2, 'Tatiane Bianchi Lefevre', '10008441654', '2008-09-14', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (9, 'Ricardo Lopez Souza', '10010025454', '2013-11-02', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (43, 'Carlos Costa Suzuki', '10003872391', '2024-06-11', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (4, 'Isabela Dubois Rossi', '10004593020', '2015-03-14', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (49, 'Valentina Dubois Alves', '10009083093', '2023-08-30', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (54, 'Rafael Ivanov Souza', '10009162283', '2017-02-05', '2021-07-07', false);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (15, 'Marco Pereira Oliveira', '10009304825', '2005-09-12', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (13, 'Ivan Souza Lima', '10005226540', '2007-11-01', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (8, 'Simone Gomes Novak', '10009067255', '2010-10-01', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (11, 'Cristina Almeida Araujo', '10011316251', '2011-12-24', '2013-01-17', false);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (20, 'Simone Dubois Lefevre', '10011237061', '2021-01-14', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (38, 'Giulia Rocha Rodrigues', '10009352339', '2022-04-30', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (44, 'Cristina Almeida Oliveira', '10006620284', '2016-12-13', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (24, 'Beatriz Garcia Bianchi', '10004007014', '2024-01-21', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (32, 'Camila Suzuki Schmidt', '10010730245', '2015-04-25', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (28, 'Rodrigo Fernandez Alves', '10009106850', '2023-02-16', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (50, 'Sabrina Novak Suzuki', '10010912382', '2021-05-25', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (21, 'Olga Rocha Costa', '10006580689', '2024-10-10', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (49, 'Leandro Dubois Bianchi', '10004656372', '2016-02-02', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (12, 'Fabio Gomes Muller', '10010991572', '2010-10-18', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (39, 'Giulia Alves Hoffmann', '10004711805', '2016-08-03', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (6, 'Bruno Tanaka Petrov', '10009233554', '2022-01-02', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (31, 'Marco Petrov Kowalski', '10011260818', '2005-05-22', '2010-11-07', false);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (26, 'Giulia Rocha Cardoso', '10010318457', '2018-01-17', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (36, 'Rogerio Muller Suzuki', '10011086600', '2017-05-06', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (45, 'Leandro Alves Cardoso', '10007182533', '2010-03-04', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (13, 'Aline Almeida Lopez', '10012955484', '2022-02-04', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (13, 'Eduardo Ivanov Alves', '10011221223', '2018-03-23', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (34, 'Cristina Monteiro Rodrigues', '10012203179', '2009-05-10', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (24, 'Rodrigo Cardoso Silva', '10011300413', '2016-12-24', NULL, true);
INSERT INTO funcionario (id_cargo, nome, cpf, data_admissao, data_demissao, ativo) VALUES (3, 'Joao Hoffmann Monteiro', '10013311839', '2007-11-01', NULL, true);

-- ================= Obra_Arte =================
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (49, 1, 'Fragmentos de Infancia 1', 1890, 'Tecnica mista', 'Ruim', 'Comodato', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (4, 31, 'Paisagem de Cidade 2', 1855, 'Tecnica mista', 'Excelente', 'Deposito', 'Acervo/Reserva Tecnica');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (10, 37, 'Natureza Morta com Cidade 3', 1777, 'Aquarela sobre papel', 'Em Restauro', 'Comodato', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (50, 29, 'Silencio em Memoria 4', 1802, 'Tinta acrilica sobre tela', 'Ruim', 'Comodato', 'Acervo/Reserva Tecnica');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (40, NULL, 'Paisagem de Solidao 5', 1970, 'Marmore esculpido', 'Regular', 'Deposito', 'Acervo/Reserva Tecnica');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (11, 36, 'Paisagem de Familia 6', 1651, 'Ceramica vidrada', 'Ruim', 'Deposito', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (19, 19, 'Cena de Infancia 7', 2009, 'Tecnica mista', 'Excelente', 'Deposito', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (17, 41, 'Fragmentos de Solidao 8', 1867, 'Aquarela sobre papel', 'Em Restauro', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (18, 5, 'Retrato de Familia 9', 1807, 'Tinta acrilica sobre tela', 'Em Restauro', 'Comodato', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (8, 20, 'Cena de Travessia 10', 1789, 'Carvao sobre papel', 'Em Restauro', 'Comodato', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (6, 28, 'Cena de Trabalho 11', 1959, 'Fotografia em prata gelatinosa', 'Excelente', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (44, 37, 'Fragmentos de Manha 12', 1994, 'Fotografia em prata gelatinosa', 'Em Restauro', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (31, 29, 'Silencio em Sombra 13', 1742, 'Tinta acrilica sobre tela', 'Ruim', 'Deposito', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (6, 27, 'Vista de Trabalho 14', 1993, 'Aquarela sobre papel', 'Bom', 'Comodato', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (45, 43, 'Alegoria da Liberdade 15', 1668, 'Tecnica mista', 'Excelente', 'Comodato', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (21, 50, 'Alegoria da Raizes 16', 1650, 'Madeira entalhada', 'Em Restauro', 'Comodato', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (4, 24, 'Fragmentos de Tempo 17', 1970, 'Tecnica mista', 'Excelente', 'Proprio', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (36, 19, 'Memorias de Tempo 18', 1712, 'Oleo sobre tela', 'Em Restauro', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (20, 36, 'Alegoria da Cidade 19', 1765, 'Aquarela sobre papel', 'Ruim', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (32, NULL, 'Natureza Morta com Raizes 20', 2011, 'Fotografia em prata gelatinosa', 'Ruim', 'Comodato', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (16, 10, 'Alegoria da Solidao 21', 1956, 'Carvao sobre papel', 'Bom', 'Proprio', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (50, 27, 'Vista de Raizes 22', 1786, 'Oleo sobre tela', 'Regular', 'Deposito', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (54, 43, 'Memorias de Montanha 23', 1878, 'Carvao sobre papel', 'Ruim', 'Comodato', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (36, 25, 'Memorias de Trabalho 24', 1746, 'Vidro soprado', 'Bom', 'Deposito', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (15, NULL, 'Alegoria da Outono 25', 1812, 'Vidro soprado', 'Ruim', 'Deposito', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (25, NULL, 'Ensaio sobre Montanha 26', 1903, 'Oleo sobre tela', 'Bom', 'Deposito', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (7, NULL, 'Memorias de Mar 27', 1919, 'Tecnica mista', 'Excelente', 'Deposito', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (27, NULL, 'Estudo sobre Cidade 28', 1890, 'Fotografia em prata gelatinosa', 'Regular', 'Deposito', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (42, 22, 'Ritmo de Liberdade 29', 1844, 'Gravura em metal', 'Ruim', 'Deposito', 'Acervo/Reserva Tecnica');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (40, 41, 'Impressao de Infancia 30', 1766, 'Vidro soprado', 'Excelente', 'Comodato', 'Acervo/Reserva Tecnica');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (49, 7, 'Memorias de Familia 31', 2005, 'Fotografia em prata gelatinosa', 'Excelente', 'Proprio', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (51, 23, 'Vista de Horizonte 32', 1724, 'Marmore esculpido', 'Em Restauro', 'Comodato', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (11, 40, 'Ritmo de Travessia 33', 1967, 'Madeira entalhada', 'Bom', 'Comodato', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (15, 17, 'Memorias de Sombra 34', 1991, 'Oleo sobre tela', 'Ruim', 'Comodato', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (5, 23, 'Fragmentos de Infancia 35', 1977, 'Ceramica vidrada', 'Regular', 'Comodato', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (13, NULL, 'Ritmo de Tempo 36', 1704, 'Marmore esculpido', 'Ruim', 'Deposito', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (37, 45, 'Natureza Morta com Manha 37', 1987, 'Ceramica vidrada', 'Regular', 'Proprio', 'Acervo/Reserva Tecnica');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (39, 54, 'Silencio em Infancia 38', 1767, 'Tinta acrilica sobre tela', 'Regular', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (40, 49, 'Cena de Montanha 39', 1971, 'Aquarela sobre papel', 'Excelente', 'Comodato', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (3, 47, 'Estudo sobre Cidade 40', 1801, 'Gravura em metal', 'Ruim', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (9, 24, 'Reflexos de Raizes 41', 1789, 'Bronze fundido', 'Regular', 'Comodato', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (48, NULL, 'Ensaio sobre Mar 42', 1889, 'Aquarela sobre papel', 'Bom', 'Proprio', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (55, 24, 'Paisagem de Travessia 43', 1657, 'Fotografia em prata gelatinosa', 'Em Restauro', 'Proprio', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (24, 44, 'Natureza Morta com Travessia 44', 1976, 'Gravura em metal', 'Excelente', 'Deposito', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (31, 36, 'Vista de Luz 45', 1981, 'Aquarela sobre papel', 'Ruim', 'Deposito', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (42, 9, 'Retrato de Outono 46', 1805, 'Tecnica mista', 'Excelente', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (35, 30, 'Vista de Liberdade 47', 1864, 'Tinta acrilica sobre tela', 'Bom', 'Comodato', 'Acervo/Reserva Tecnica');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (54, 27, 'Natureza Morta com Outono 48', 2003, 'Gravura em metal', 'Bom', 'Comodato', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (16, NULL, 'Paisagem de Festa 49', 1928, 'Madeira entalhada', 'Regular', 'Proprio', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (18, 8, 'Ritmo de Memoria 50', 1696, 'Madeira entalhada', 'Bom', 'Deposito', 'Acervo/Reserva Tecnica');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (4, 16, 'Estudo sobre Solidao 51', 1685, 'Carvao sobre papel', 'Bom', 'Deposito', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (53, NULL, 'Vista de Montanha 52', 1955, 'Oleo sobre tela', 'Regular', 'Proprio', 'Em Exposicao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (35, 12, 'Paisagem de Manha 53', 1717, 'Oleo sobre tela', 'Regular', 'Proprio', 'Emprestada');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (2, 4, 'Estudo sobre Horizonte 54', 1919, 'Aquarela sobre papel', 'Excelente', 'Comodato', 'Em Restauracao');
INSERT INTO obra_arte (id_categoria, id_artista, titulo, ano_criacao, tecnica_material, status_conservacao, tipo_posse, situacao_atual) VALUES (50, 38, 'Paisagem de Memoria 55', 1907, 'Marmore esculpido', 'Em Restauro', 'Proprio', 'Emprestada');

-- ================= Sala_Exposicao =================
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Galeria Principal - Sala 1', 0, 20);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Galeria Principal - Sala 2', 3, 100);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Sul - Sala 3', 3, 120);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Sul - Sala 4', 0, 80);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Salao Nobre - Sala 5', 1, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Leste - Sala 6', 2, 150);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Pavilhao Central - Sala 7', 3, 150);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Anexo Historico - Sala 8', 3, 150);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Salao Nobre - Sala 9', 3, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Sul - Sala 10', 4, 50);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 11', 3, 50);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 12', 2, 120);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 13', 3, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Pavilhao Central - Sala 14', 3, 80);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Anexo Historico - Sala 15', 2, 40);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Galeria Principal - Sala 16', 0, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Sul - Sala 17', 0, 100);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Sul - Sala 18', 2, 40);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Espaco Multiuso - Sala 19', 0, 150);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Espaco Multiuso - Sala 20', 2, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 21', 2, 100);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Norte - Sala 22', 2, 60);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Pavilhao Central - Sala 23', 0, 150);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Oeste - Sala 24', 1, 120);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Oeste - Sala 25', 0, 80);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Espaco Multiuso - Sala 26', 2, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Anexo Historico - Sala 27', 4, 50);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 28', 4, 150);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Norte - Sala 29', 4, 60);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Norte - Sala 30', 1, 60);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Anexo Historico - Sala 31', 2, 80);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Norte - Sala 32', 1, 40);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Salao Nobre - Sala 33', 3, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Leste - Sala 34', 0, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Espaco Multiuso - Sala 35', 1, 100);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 36', 3, 80);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Leste - Sala 37', 2, 60);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Pavilhao Central - Sala 38', 4, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Norte - Sala 39', 1, 40);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Salao Nobre - Sala 40', 0, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Anexo Historico - Sala 41', 3, 100);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Galeria Principal - Sala 42', 4, 120);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 43', 2, 50);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Espaco Multiuso - Sala 44', 0, 80);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 45', 0, 60);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Salao Nobre - Sala 46', 3, 150);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Anexo Historico - Sala 47', 0, 50);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Torre Mirante - Sala 48', 4, 20);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Norte - Sala 49', 1, 60);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Oeste - Sala 50', 1, 60);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Anexo Historico - Sala 51', 2, 30);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Norte - Sala 52', 3, 100);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Ala Leste - Sala 53', 1, 100);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Espaco Multiuso - Sala 54', 1, 150);
INSERT INTO sala_exposicao (nome, andar, capacidade_pessoas) VALUES ('Espaco Multiuso - Sala 55', 2, 30);

-- ================= Exposicao =================
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (26, 'Olhares sobre Retratos e Autorretratos', '2024-10-13', '2024-12-01', 'Permanente', 37);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (26, 'Territorios de Retratos e Autorretratos', '2021-06-29', '2021-08-03', 'Permanente', 40);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (30, 'Constelacoes: Arquitetura Moderna', '2016-12-22', '2017-02-17', 'Temporaria', 26);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (34, 'Travessias: Arte Contemporanea Global', '2023-11-17', NULL, 'Itinerante', 22);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (50, 'Entre Linhas - Arte Naval', '2016-09-17', '2016-11-15', 'Itinerante', 50);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (23, 'Constelacoes: Religiosidade Popular', '2018-04-24', '2018-06-30', 'Permanente', 39);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (10, 'Travessias: Ciencia e Museologia', '2018-12-22', NULL, 'Itinerante', 49);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (37, 'Raizes e Literatura e Ilustracao', '2025-01-25', '2025-07-18', 'Itinerante', 40);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (21, 'Constelacoes: Mitologia e Folclore', '2018-05-21', '2018-10-18', 'Permanente', 51);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (18, 'Raizes e Musica e Artes Visuais', '2016-04-05', '2016-05-23', 'Permanente', 3);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (4, 'Constelacoes: Corpo e Movimento', '2021-06-09', '2021-08-01', 'Itinerante', 25);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (30, 'Raizes e Arquitetura Moderna', '2015-12-03', '2016-07-27', 'Itinerante', 21);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (39, 'Fragmentos e Arte Naif Brasileira', '2026-03-31', '2026-05-15', 'Permanente', 54);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (22, 'Travessias: Trabalho e Industria', '2026-04-26', '2026-06-05', 'Temporaria', 29);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (34, 'Diálogos com Arte Contemporanea Global', '2018-07-24', '2018-11-03', 'Permanente', 22);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (44, 'Raizes e Vida Rural', '2016-03-04', '2016-09-15', 'Permanente', 7);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (36, 'Territorios de Historia da Navegacao', '2021-05-16', '2021-11-30', 'Itinerante', 22);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (6, 'Raizes e Historia do Brasil Colonial', '2018-03-04', NULL, 'Permanente', NULL);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (45, 'Territorios de Arte Urbana Contemporanea', '2017-11-22', '2018-01-12', 'Permanente', 42);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (51, 'Constelacoes: Astronomia Antiga', '2017-11-12', '2018-06-19', 'Itinerante', NULL);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (6, 'Territorios de Historia do Brasil Colonial', '2026-05-28', '2026-09-27', 'Permanente', 14);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (22, 'Fragmentos e Trabalho e Industria', '2019-04-22', '2019-06-26', 'Temporaria', 55);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (51, 'Travessias: Astronomia Antiga', '2026-05-21', '2026-12-26', 'Itinerante', 22);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (50, 'Raizes e Arte Naval', '2017-12-09', '2018-02-16', 'Temporaria', 45);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (50, 'Raizes e Arte Naval', '2018-09-18', '2018-10-29', 'Permanente', 47);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (16, 'Fragmentos e Feminismo na Arte', '2021-05-23', '2022-01-08', 'Permanente', 16);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (20, 'Fragmentos e Espaco e Astronomia', '2019-05-09', '2019-11-01', 'Permanente', 19);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (50, 'Territorios de Arte Naval', '2026-04-12', '2026-06-22', 'Temporaria', 9);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (17, 'Olhares sobre Infancia e Brincadeiras', '2025-10-11', NULL, 'Itinerante', NULL);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (46, 'Diálogos com Cinema e Museu', '2017-10-18', '2018-05-31', 'Temporaria', 33);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (10, 'Territorios de Ciencia e Museologia', '2017-01-21', NULL, 'Temporaria', 23);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (2, 'Territorios de Natureza e Meio Ambiente', '2016-03-12', '2016-07-15', 'Temporaria', 6);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (24, 'Vestigios de Arte e Politica', '2015-08-19', '2015-10-13', 'Itinerante', 51);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (10, 'Entre Linhas - Ciencia e Museologia', '2015-11-10', '2016-04-08', 'Itinerante', 49);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (46, 'Fragmentos e Cinema e Museu', '2025-01-22', '2025-03-13', 'Temporaria', 54);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (10, 'Diálogos com Ciencia e Museologia', '2024-06-29', '2024-10-10', 'Temporaria', 4);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (16, 'Territorios de Feminismo na Arte', '2025-04-02', '2025-09-06', 'Itinerante', 41);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (33, 'Raizes e Colonizacao e Resistencia', '2020-06-04', '2020-09-16', 'Permanente', 23);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (16, 'Raizes e Feminismo na Arte', '2024-05-05', '2024-11-22', 'Temporaria', 24);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (5, 'Diálogos com Migracoes e Fronteiras', '2026-05-19', '2026-10-25', 'Itinerante', 31);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (3, 'Territorios de Arte e Tecnologia', '2023-05-17', '2023-06-20', 'Permanente', 23);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (16, 'Travessias: Feminismo na Arte', '2022-06-16', '2022-10-14', 'Itinerante', 42);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (12, 'Fragmentos e Revolucao Industrial', '2025-09-25', '2026-05-20', 'Temporaria', 50);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (30, 'Olhares sobre Arquitetura Moderna', '2021-07-31', '2022-03-20', 'Temporaria', 21);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (20, 'Diálogos com Espaco e Astronomia', '2023-12-07', NULL, 'Itinerante', 3);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (49, 'Vestigios de Grandes Navegacoes', '2021-06-01', '2022-01-16', 'Temporaria', 22);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (18, 'Travessias: Musica e Artes Visuais', '2023-04-03', '2023-08-13', 'Itinerante', 25);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (22, 'Entre Linhas - Trabalho e Industria', '2026-02-16', '2026-06-20', 'Itinerante', 6);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (47, 'Territorios de Patrimonio Industrial', '2016-10-08', '2017-06-05', 'Temporaria', 21);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (7, 'Travessias: Modernismo Brasileiro', '2022-05-10', '2022-08-26', 'Permanente', 28);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (11, 'Fragmentos e Arte Sacra Barroca', '2022-11-19', '2023-06-23', 'Permanente', 28);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (18, 'Olhares sobre Musica e Artes Visuais', '2016-09-06', '2017-01-17', 'Permanente', 48);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (44, 'Entre Linhas - Vida Rural', '2015-09-13', '2016-03-16', 'Itinerante', 3);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (9, 'Travessias: Povos Indigenas', '2020-04-17', '2020-08-18', 'Permanente', 37);
INSERT INTO exposicao (id_tema, titulo, data_inicio, data_fim, tipo, id_curador) VALUES (3, 'Raizes e Arte e Tecnologia', '2018-06-10', '2018-10-12', 'Permanente', 5);

-- ================= Fornecedor =================
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('ColaArte Adesivos 001', '11000000000237', 'contato1@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Pedestais & Bases SA 002', '11000000000515', 'contato2@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('ClimaMuseu Sensores 003', '11000000001274', 'contato3@fornecedor.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('LuzCerta Iluminacao Museal 004', '11000000000899', 'contato4@industria.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('SeguraObra Equipamentos 005', '11000000000605', 'contato5@suprimentos.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('MetalArte Estruturas 006', '11000000000801', 'contato6@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('TecidoMuseu Textil 007', '11000000000883', 'contato7@fornecedor.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Museu Supply Brasil 008', '11000000001238', 'contato8@fornecedor.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Museu Supply Brasil 009', '11000000001702', 'contato9@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Transportadora ArtSafe 010', '11000000001696', 'contato10@fornecedor.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('SeguraObra Equipamentos 011', '11000000001364', 'contato11@suprimentos.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('LuzCerta Iluminacao Museal 012', '11000000001976', 'contato12@suprimentos.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('ClimaMuseu Sensores 013', '11000000001385', 'contato13@fornecedor.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('ClimaMuseu Sensores 014', '11000000002167', 'contato14@suprimentos.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Transportadora ArtSafe 015', '11000000002022', 'contato15@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('MetalArte Estruturas 016', '11000000002374', 'contato16@industria.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('VernizPro Restauro 017', '11000000002554', 'contato17@fornecedor.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('VidroForte Vitrines 018', '11000000002153', 'contato18@industria.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('PapelConserva Insumos 019', '11000000002263', 'contato19@suprimentos.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Museu Supply Brasil 020', '11000000002068', 'contato20@suprimentos.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('MetalArte Estruturas 021', '11000000002514', 'contato21@industria.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Transportadora ArtSafe 022', '11000000002265', 'contato22@industria.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('LuzCerta Iluminacao Museal 023', '11000000003017', 'contato23@fornecedor.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('PapelConserva Insumos 024', '11000000003260', 'contato24@fornecedor.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('PapelConserva Insumos 025', '11000000002581', 'contato25@suprimentos.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('LuzCerta Iluminacao Museal 026', '11000000002852', 'contato26@industria.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Transportadora ArtSafe 027', '11000000003589', 'contato27@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Museu Supply Brasil 028', '11000000002972', 'contato28@fornecedor.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('MadeiraNobre Suportes 029', '11000000002941', 'contato29@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('VernizPro Restauro 030', '11000000003456', 'contato30@fornecedor.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('LuzCerta Iluminacao Museal 031', '11000000003613', 'contato31@industria.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('LuzCerta Iluminacao Museal 032', '11000000003778', 'contato32@industria.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Quimica Conservacao Ltda 033', '11000000004063', 'contato33@industria.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Restauro & Cia 034', '11000000003381', 'contato34@fornecedor.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('MadeiraNobre Suportes 035', '11000000004061', 'contato35@fornecedor.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('EcoConserva Materiais 036', '11000000004124', 'contato36@industria.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('TecidoMuseu Textil 037', '11000000004499', 'contato37@industria.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('VidroForte Vitrines 038', '11000000004343', 'contato38@suprimentos.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('ClimaMuseu Sensores 039', '11000000004607', 'contato39@industria.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('VidroForte Vitrines 040', '11000000004344', 'contato40@fornecedor.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('LuzCerta Iluminacao Museal 041', '11000000004427', 'contato41@suprimentos.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('MetalArte Estruturas 042', '11000000004282', 'contato42@suprimentos.com.br', 'Mobiliario Expositivo');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('VitrineMax Industria 043', '11000000004491', 'contato43@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Transportadora ArtSafe 044', '11000000005266', 'contato44@suprimentos.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Transportadora ArtSafe 045', '11000000004892', 'contato45@industria.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Quimica Conservacao Ltda 046', '11000000004709', 'contato46@suprimentos.com.br', 'Materiais de Restauro');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('MadeiraNobre Suportes 047', '11000000005019', 'contato47@fornecedor.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('TechExpo Equipamentos 048', '11000000004707', 'contato48@suprimentos.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('VernizPro Restauro 049', '11000000005181', 'contato49@fornecedor.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('Quimica Conservacao Ltda 050', '11000000005806', 'contato50@industria.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('PigmentoArte Insumos 051', '11000000005728', 'contato51@fornecedor.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('PapelConserva Insumos 052', '11000000005522', 'contato52@suprimentos.com.br', 'Transporte de Obras');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('TecidoMuseu Textil 053', '11000000005164', 'contato53@fornecedor.com.br', 'Insumos Quimicos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('PapelConserva Insumos 054', '11000000005706', 'contato54@fornecedor.com.br', 'Equipamentos Expositivos');
INSERT INTO fornecedor (nome, cnpj, contato, tipo_servico) VALUES ('ColaArte Adesivos 055', '11000000005696', 'contato55@fornecedor.com.br', 'Materiais de Restauro');

-- ================= Material_Insumo =================
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (39, 'Adesivo Reversivel 001', 'Unidade', 268.35, 43.12);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (17, 'Pincel de Pelo de Marta 002', 'Metro', 182.97, 23.03);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (13, 'Pincel de Pelo de Marta 003', 'Rolo', 144.3, 22.39);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (36, 'Gaze de Restauro 004', 'Rolo', 340.2, 10.35);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (NULL, 'Espatula de Restauro 005', 'Unidade', 397.45, 20.26);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (NULL, 'Solvente Mineral 006', 'Kg', 301.23, 23.06);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (3, 'Solvente Mineral 007', 'Caixa', 166.52, 26.32);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (39, 'Consolidante Acrilico 008', 'Kg', 163.98, 32.59);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (40, 'Cera Microcristalina 009', 'Rolo', 168.19, 42.27);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (46, 'Massa de Restauro 010', 'Unidade', 237.45, 5.75);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (8, 'Filme de Poliester 011', 'Rolo', 153.84, 45.44);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (41, 'Verniz Damar 012', 'Rolo', 237.3, 48.52);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (50, 'Massa de Restauro 013', 'Rolo', 113.77, 7.31);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (34, 'Lixa Fina de Restauro 014', 'Metro', 73.89, 35.63);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (45, 'Algodao Hidrofilo 015', 'Kg', 9.47, 19.12);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (45, 'Pigmento Ultramar 016', 'Metro', 250.91, 32.52);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (55, 'Cola PVA Neutra 017', 'Caixa', 69.04, 14.33);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (43, 'Adesivo Reversivel 018', 'Rolo', 188.41, 48.05);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (35, 'Bisturi de Precisao 019', 'Rolo', 177.14, 39.74);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (42, 'Gaze de Restauro 020', 'Rolo', 242.09, 48.08);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (20, 'Resina Acrilica 021', 'Unidade', 385.59, 36.72);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (32, 'Bisturi de Precisao 022', 'Metro', 174.4, 47.02);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (18, 'Cera Microcristalina 023', 'Litro', 286.74, 29.44);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (26, 'Pincel de Pelo de Marta 024', 'Kg', 145.23, 17.94);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (23, 'Papel de Seda Sem Acido 025', 'Caixa', 128.22, 26.56);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (35, 'Gaze de Restauro 026', 'Rolo', 348.09, 11.18);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (38, 'Resina Acrilica 027', 'Kg', 25.38, 45.73);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (15, 'Cola PVA Neutra 028', 'Litro', 206.65, 37.28);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (50, 'Solvente Mineral 029', 'Litro', 482.26, 49.01);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (42, 'Adesivo Reversivel 030', 'Metro', 325.27, 39.02);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (19, 'Cola PVA Neutra 031', 'Litro', 326.15, 15.45);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (55, 'Cola PVA Neutra 032', 'Kg', 208.94, 42.69);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (NULL, 'Cola PVA Neutra 033', 'Metro', 393.98, 13.38);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (19, 'Cola PVA Neutra 034', 'Litro', 149.2, 32.13);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (NULL, 'Bisturi de Precisao 035', 'Unidade', 227.17, 33.86);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (9, 'Consolidante Acrilico 036', 'Metro', 136.42, 41.4);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (47, 'Papel de Seda Sem Acido 037', 'Caixa', 128.63, 13.38);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (51, 'Cera Microcristalina 038', 'Rolo', 337.2, 13.69);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (41, 'Espatula de Restauro 039', 'Metro', 257.64, 8.9);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (12, 'Solvente Mineral 040', 'Metro', 161.8, 16.16);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (16, 'Papel de Seda Sem Acido 041', 'Unidade', 477.02, 18.59);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (1, 'Gaze de Restauro 042', 'Caixa', 179.78, 15.63);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (30, 'Cera Microcristalina 043', 'Kg', 202.71, 27.61);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (46, 'Cera Microcristalina 044', 'Caixa', 58.71, 46.23);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (40, 'Resina Acrilica 045', 'Kg', 478.68, 26.52);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (39, 'Pincel de Pelo de Marta 046', 'Metro', 350.97, 46.08);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (52, 'Pigmento Ultramar 047', 'Kg', 340.17, 31.81);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (34, 'Papel de Seda Sem Acido 048', 'Rolo', 351.88, 8.51);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (4, 'Tinta Aquarela Profissional 049', 'Rolo', 101.08, 29.15);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (55, 'Consolidante Acrilico 050', 'Metro', 58.12, 14.24);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (6, 'Consolidante Acrilico 051', 'Metro', 404.35, 25.4);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (30, 'Massa de Restauro 052', 'Litro', 279.4, 35.27);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (2, 'Espatula de Restauro 053', 'Unidade', 408.23, 38.56);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (3, 'Filme de Poliester 054', 'Unidade', 350.19, 29.35);
INSERT INTO material_insumo (id_fornecedor, nome, unidade_medida, quantidade_estoque, quantidade_minima) VALUES (5, 'Adesivo Reversivel 055', 'Litro', 143.55, 13.1);

-- ================= Equipamento_Expositivo =================
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (42, 'Suporte de Parede', 'Suporte de Parede modelo B001', 'Regular', 25);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (25, 'Suporte de Parede', 'Suporte de Parede modelo C002', 'Excelente', 35);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (23, 'Pedestal', 'Pedestal modelo D003', 'Bom', 35);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (9, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo E004', 'Excelente', 2);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Base Giratoria', 'Base Giratoria modelo F005', 'Necessita Reparo', 35);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (15, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo G006', 'Necessita Reparo', 23);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (13, 'Pedestal', 'Pedestal modelo H007', 'Excelente', 27);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (2, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo I008', 'Bom', 5);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (3, 'Base Giratoria', 'Base Giratoria modelo J009', 'Excelente', 16);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (26, 'Base Giratoria', 'Base Giratoria modelo K010', 'Bom', 35);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (50, 'Vitrine', 'Vitrine modelo L011', 'Bom', 33);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo M012', 'Regular', 37);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (44, 'Cordao de Isolamento', 'Cordao de Isolamento modelo N013', 'Bom', 20);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo O014', 'Necessita Reparo', 20);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (36, 'Painel Informativo', 'Painel Informativo modelo P015', 'Necessita Reparo', 36);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (23, 'Suporte de Parede', 'Suporte de Parede modelo Q016', 'Regular', 27);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (20, 'Suporte de Parede', 'Suporte de Parede modelo R017', 'Bom', 35);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (55, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo S018', 'Regular', 10);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (4, 'Suporte de Parede', 'Suporte de Parede modelo T019', 'Necessita Reparo', 36);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (25, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo U020', 'Regular', 14);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (6, 'Base Giratoria', 'Base Giratoria modelo V021', 'Regular', 6);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (54, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo W022', 'Excelente', 18);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (39, 'Vitrine', 'Vitrine modelo X023', 'Excelente', 13);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (38, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo Y024', 'Necessita Reparo', 14);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Cordao de Isolamento', 'Cordao de Isolamento modelo Z025', 'Regular', 1);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (13, 'Pedestal', 'Pedestal modelo A026', 'Necessita Reparo', 16);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (46, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo B027', 'Necessita Reparo', 16);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (50, 'Sensor Climatico', 'Sensor Climatico modelo C028', 'Necessita Reparo', 30);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (23, 'Sensor Climatico', 'Sensor Climatico modelo D029', 'Regular', 24);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (32, 'Base Giratoria', 'Base Giratoria modelo E030', 'Excelente', 31);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (21, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo F031', 'Regular', 21);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (37, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo G032', 'Bom', 2);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (38, 'Suporte de Parede', 'Suporte de Parede modelo H033', 'Regular', 10);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (15, 'Suporte de Parede', 'Suporte de Parede modelo I034', 'Bom', 32);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (44, 'Cordao de Isolamento', 'Cordao de Isolamento modelo J035', 'Regular', 32);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Base Giratoria', 'Base Giratoria modelo K036', 'Necessita Reparo', 11);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (23, 'Painel Informativo', 'Painel Informativo modelo L037', 'Bom', 35);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (35, 'Vitrine', 'Vitrine modelo M038', 'Excelente', 5);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Vitrine', 'Vitrine modelo N039', 'Excelente', 27);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (41, 'Sistema de Iluminacao', 'Sistema de Iluminacao modelo O040', 'Excelente', 10);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (33, 'Base Giratoria', 'Base Giratoria modelo P041', 'Regular', 4);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (43, 'Base Giratoria', 'Base Giratoria modelo Q042', 'Necessita Reparo', 2);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (36, 'Suporte de Parede', 'Suporte de Parede modelo R043', 'Excelente', 2);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (18, 'Sensor Climatico', 'Sensor Climatico modelo S044', 'Excelente', 33);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (44, 'Suporte de Parede', 'Suporte de Parede modelo T045', 'Bom', 7);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Painel Informativo', 'Painel Informativo modelo U046', 'Bom', 13);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (17, 'Cordao de Isolamento', 'Cordao de Isolamento modelo V047', 'Regular', 26);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (26, 'Base Giratoria', 'Base Giratoria modelo W048', 'Bom', 15);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (53, 'Pedestal', 'Pedestal modelo X049', 'Excelente', 6);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (25, 'Base Giratoria', 'Base Giratoria modelo Y050', 'Excelente', 1);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (6, 'Base Giratoria', 'Base Giratoria modelo Z051', 'Necessita Reparo', 22);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (55, 'Pedestal', 'Pedestal modelo A052', 'Excelente', 15);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (45, 'Base Giratoria', 'Base Giratoria modelo B053', 'Regular', 3);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Sensor Climatico', 'Sensor Climatico modelo C054', 'Excelente', 12);
INSERT INTO equipamento_expositivo (id_fornecedor, tipo, descricao, estado_conservacao, quantidade_estoque) VALUES (NULL, 'Cordao de Isolamento', 'Cordao de Isolamento modelo D055', 'Excelente', 14);

-- ================= Emprestimo_Acervo =================
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (38, 'Museu Nacional de Belas Artes', '2024-06-08', '2024-06-17', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (11, 'Museu do Amanha', '2018-09-11', '2018-12-19', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (25, 'Museu Nacional de Belas Artes', '2024-11-11', '2024-12-13', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (4, 'Museu de Arte do Rio', '2020-11-25', '2020-12-04', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (39, 'Museu Paulista (Museu do Ipiranga)', '2022-09-05', '2022-12-13', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (2, 'Louvre', '2024-10-14', '2025-02-16', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (23, 'Museu Catavento', '2020-03-17', '2020-04-09', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (6, 'Museu Paulista (Museu do Ipiranga)', '2019-04-24', '2019-05-03', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (18, 'Museu Nacional de Belas Artes', '2020-04-05', '2020-05-14', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (21, 'Prado', '2017-03-12', '2017-03-12', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (29, 'Prado', '2024-07-15', '2024-07-28', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (6, 'Museu Oscar Niemeyer', '2020-10-31', '2021-02-12', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (2, 'MAM Rio', '2019-12-20', '2020-01-12', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (25, 'MASP', '2019-04-10', '2019-05-29', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (47, 'Museu Catavento', '2026-02-24', '2026-05-08', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (44, 'Uffizi', '2017-11-25', '2017-12-12', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (18, 'Museu Nacional de Portugal', '2017-08-20', '2017-08-30', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (18, 'British Museum', '2019-05-12', '2019-05-31', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (17, 'Museu Historico Nacional', '2024-01-31', '2024-06-05', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (30, 'Museu de Arte do Rio', '2017-07-08', '2017-07-08', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (22, 'Museu Paulista (Museu do Ipiranga)', '2020-04-05', '2020-05-31', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (28, 'Museu Paulista (Museu do Ipiranga)', '2017-07-11', '2017-08-21', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (31, 'Tate Modern', '2017-12-28', '2018-02-06', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (48, 'Museu Nacional de Portugal', '2022-06-16', '2022-07-27', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (18, 'Uffizi', '2020-02-04', '2020-03-11', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (38, 'Museu Catavento', '2018-01-06', '2018-01-12', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (46, 'Instituto Inhotim', '2020-11-30', '2021-02-26', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (53, 'British Museum', '2023-07-19', '2023-08-23', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (16, 'Louvre', '2023-05-21', '2023-07-05', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (51, 'Uffizi', '2016-10-29', '2017-02-28', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (35, 'Centro Cultural Banco do Brasil', '2026-04-27', '2026-07-05', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (51, 'Prado', '2023-11-13', '2024-04-13', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (7, 'Museu Historico Nacional', '2023-05-17', '2023-06-07', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (37, 'Uffizi', '2024-06-09', '2024-08-03', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (1, 'Museu de Arte do Rio', '2018-11-25', '2019-01-29', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (29, 'Prado', '2020-05-21', '2020-09-26', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (23, 'MASP', '2021-05-31', '2021-06-18', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (6, 'Museu de Arte do Rio', '2025-04-28', '2025-05-20', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (22, 'Hermitage', '2024-10-17', '2024-12-22', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (23, 'Museu Nacional de Portugal', '2017-02-03', '2017-05-29', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (5, 'MoMA', '2016-07-02', '2016-07-03', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (42, 'Museu de Arte do Rio', '2023-08-05', '2023-09-21', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (34, 'Museu Oscar Niemeyer', '2022-03-10', '2022-03-31', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (30, 'Museu Historico Nacional', '2024-12-11', '2025-03-01', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (12, 'British Museum', '2020-06-08', '2020-06-27', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (29, 'Museu do Amanha', '2020-10-25', '2020-10-25', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (14, 'Louvre', '2024-06-08', '2024-06-14', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (24, 'Tate Modern', '2018-03-18', '2018-04-16', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (43, 'Museu Nacional de Portugal', '2021-12-01', '2022-02-19', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (40, 'Uffizi', '2022-08-01', '2022-08-23', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (55, 'Hermitage', '2022-12-03', '2023-01-24', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (40, 'Museu do Amanha', '2016-12-13', '2017-01-02', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (16, 'MoMA', '2017-04-24', '2017-05-17', 'Envio');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (33, 'Uffizi', '2020-09-09', '2020-10-14', 'Recebimento');
INSERT INTO emprestimo_acervo (id_obra, instituicao_origem_destino, data_inicio, data_fim, tipo_movimento) VALUES (28, 'Museu Oscar Niemeyer', '2021-06-16', '2021-10-31', 'Envio');

-- ================= Alocacao_Sala_Exposicao =================
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (16, 20);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (50, 52);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (53, 14);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (29, 32);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (46, 54);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (40, 41);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (48, 54);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (18, 50);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (33, 8);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (50, 30);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (35, 14);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (32, 27);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (23, 46);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (3, 49);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (42, 32);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (37, 48);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (37, 2);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (32, 36);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (51, 49);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (24, 35);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (52, 48);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (15, 35);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (53, 25);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (37, 8);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (3, 18);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (28, 11);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (29, 40);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (19, 11);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (37, 23);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (35, 53);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (17, 23);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (4, 23);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (9, 13);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (36, 33);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (53, 49);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (21, 54);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (40, 9);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (53, 6);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (15, 19);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (1, 32);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (50, 50);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (42, 49);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (36, 11);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (28, 7);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (52, 4);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (38, 45);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (9, 12);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (11, 6);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (3, 29);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (47, 29);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (51, 14);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (32, 19);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (16, 14);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (27, 44);
INSERT INTO alocacao_sala_exposicao (id_exposicao, id_sala) VALUES (29, 8);

-- ================= Alocacao_Obra_Exposicao =================
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (35, 18, '2018-08-03', '2018-08-23');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (46, 19, '2017-12-10', '2018-01-11');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (44, 53, '2015-10-07', '2016-01-20');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (4, 18, '2018-08-18', '2018-08-26');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (16, 10, '2016-05-20', '2016-05-21');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (49, 54, '2020-07-12', '2020-07-21');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (37, 41, '2023-06-03', '2023-06-15');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (29, 5, '2016-10-27', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (50, 6, '2018-06-14', '2018-06-22');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (45, 24, '2018-02-05', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (21, 38, '2020-06-04', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (55, 47, '2023-04-26', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (30, 41, '2023-06-08', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (51, 35, '2025-02-16', '2025-03-01');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (53, 14, '2026-05-27', '2026-05-31');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (22, 36, '2024-09-10', '2024-10-07');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (32, 51, '2023-02-14', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (49, 4, '2023-11-28', '2024-03-24');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (2, 8, '2025-03-06', '2025-03-06');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (28, 13, '2026-05-14', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (42, 20, '2017-12-22', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (18, 6, '2018-06-09', '2018-06-20');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (43, 42, '2022-07-07', '2022-09-25');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (20, 47, '2023-06-01', '2023-06-12');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (46, 7, '2018-12-22', '2019-01-10');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (9, 38, '2020-07-02', '2020-08-27');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (1, 1, '2024-11-26', '2024-11-26');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (28, 45, '2024-01-09', '2024-03-07');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (25, 6, '2018-05-07', '2018-05-30');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (20, 9, '2018-08-26', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (49, 9, '2018-06-26', '2018-09-06');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (1, 40, '2026-06-30', '2026-09-30');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (14, 41, '2023-05-26', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (40, 44, '2021-11-21', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (6, 7, '2019-01-26', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (38, 47, '2023-07-10', '2023-08-06');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (21, 51, '2022-12-24', '2023-06-07');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (6, 16, '2016-07-23', '2016-09-07');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (39, 19, '2018-01-10', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (2, 55, '2018-09-26', '2018-10-05');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (14, 34, '2016-03-19', '2016-03-31');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (19, 42, '2022-06-22', NULL);
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (51, 16, '2016-07-08', '2016-08-07');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (32, 41, '2023-05-21', '2023-05-21');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (24, 21, '2026-06-13', '2026-08-24');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (27, 24, '2018-02-16', '2018-02-16');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (49, 31, '2017-08-06', '2017-08-06');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (1, 17, '2021-07-10', '2021-07-25');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (51, 26, '2021-09-29', '2021-12-29');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (33, 50, '2022-07-02', '2022-07-27');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (6, 41, '2023-06-20', '2023-06-20');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (10, 18, '2018-03-25', '2018-08-02');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (14, 52, '2016-10-15', '2016-12-04');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (38, 41, '2023-05-21', '2023-06-03');
INSERT INTO alocacao_obra_exposicao (id_obra, id_exposicao, data_entrada, data_saida) VALUES (47, 55, '2018-07-10', '2018-07-21');

-- ================= Alocacao_Equipamento =================
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (28, 8, 30, '2025-01-25', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (20, 43, 48, '2025-09-25', 3);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (8, 1, 46, '2024-10-13', 3);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (45, 1, 11, '2024-10-13', 8);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (23, 34, 34, '2015-11-10', 5);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (11, 24, 9, '2017-12-09', 5);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (47, 8, 50, '2025-01-25', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (22, 52, 28, '2016-09-06', 5);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (34, 5, 17, '2016-09-17', 2);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (32, 30, 33, '2017-10-18', 6);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (4, 32, 55, '2016-03-12', 3);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (24, 11, 17, '2021-06-09', 2);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (37, 44, 47, '2021-07-31', 2);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (15, 48, 33, '2026-02-16', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (3, 55, 1, '2018-06-10', 4);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (3, 31, 24, '2017-01-21', 7);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (10, 12, 55, '2015-12-03', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (36, 52, 46, '2016-09-06', 7);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (15, 21, 16, '2026-05-28', 7);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (47, 21, 18, '2026-05-28', 2);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (37, 24, 8, '2017-12-09', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (12, 15, 52, '2018-07-24', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (26, 5, 30, '2016-09-17', 5);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (50, 55, 20, '2018-06-10', 6);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (6, 36, 30, '2024-06-29', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (24, 13, 19, '2026-03-31', 5);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (48, 40, 16, '2026-05-19', 8);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (24, 38, 32, '2020-06-04', 4);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (47, 35, 49, '2025-01-22', 4);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (10, 1, 27, '2024-10-13', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (15, 35, 23, '2025-01-22', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (22, 1, 49, '2024-10-13', 7);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (55, 48, 47, '2026-02-16', 5);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (7, 14, 34, '2026-04-26', 4);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (27, 32, 4, '2016-03-12', 3);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (46, 18, 6, '2018-03-04', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (15, 55, 34, '2018-06-10', 7);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (45, 24, 30, '2017-12-09', 2);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (38, 7, 33, '2018-12-22', 3);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (41, 53, 26, '2015-09-13', 2);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (38, 37, 4, '2025-04-02', 7);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (43, 9, 16, '2018-05-21', 5);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (17, 55, 21, '2018-06-10', 7);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (45, 54, 48, '2020-04-17', 6);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (21, 29, 18, '2025-10-11', 4);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (5, 13, 9, '2026-03-31', 2);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (10, 7, 11, '2018-12-22', 8);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (30, 21, 27, '2026-05-28', 2);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (35, 23, 50, '2026-05-21', 4);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (29, 20, 30, '2017-11-12', 5);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (55, 8, 6, '2025-01-25', 3);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (52, 44, 20, '2021-07-31', 1);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (14, 54, 55, '2020-04-17', 6);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (10, 6, 46, '2018-04-24', 4);
INSERT INTO alocacao_equipamento (id_equipamento, id_exposicao, id_sala, data_alocacao, quantidade_alocada) VALUES (23, 26, 33, '2021-05-23', 1);

-- ================= Restauracao =================
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (44, NULL, 'Laboratorio de Conservacao UFSC', '2021-09-14', '2021-09-15', 'Higienizacao e desinfeccao');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (48, 4, NULL, '2020-08-08', '2020-08-16', 'Tratamento contra fungos e umidade');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (9, 41, NULL, '2019-06-12', NULL, 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (38, 5, NULL, '2020-10-21', NULL, 'Tratamento contra fungos e umidade');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (42, 55, NULL, '2024-12-11', NULL, 'Estabilizacao estrutural da base');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (8, 37, NULL, '2015-12-16', NULL, 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (53, 23, NULL, '2023-11-10', '2024-02-05', 'Tratamento contra fungos e umidade');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (12, NULL, 'Restauradora Independente Ltda', '2021-03-02', '2021-03-04', 'Tratamento contra fungos e umidade');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (42, 18, NULL, '2021-08-14', '2021-12-14', 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (9, NULL, 'Restauradora Independente Ltda', '2024-05-27', '2024-07-29', 'Limpeza de superficie e remocao de sujidades');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (25, NULL, 'Restauradora Independente Ltda', '2023-01-20', '2023-04-18', 'Estabilizacao estrutural da base');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (25, 52, NULL, '2021-01-24', '2021-04-10', 'Reintegracao cromatica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (4, 43, NULL, '2025-07-31', '2025-08-20', 'Tratamento contra fungos e umidade');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (18, 54, NULL, '2016-04-03', '2016-05-22', 'Restauro de moldura e suporte');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (12, 45, NULL, '2020-04-21', '2020-07-05', 'Estabilizacao estrutural da base');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (37, NULL, 'Laboratorio de Conservacao UFSC', '2018-03-10', '2018-05-02', 'Higienizacao e desinfeccao');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (20, 15, NULL, '2018-12-09', '2018-12-12', 'Limpeza de superficie e remocao de sujidades');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (34, 46, NULL, '2025-09-20', '2025-11-10', 'Restauro de moldura e suporte');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (52, NULL, 'Instituto de Restauro SP', '2022-04-04', '2022-05-11', 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (55, 43, NULL, '2023-03-09', NULL, 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (38, NULL, 'Laboratorio de Conservacao UFSC', '2017-04-07', '2017-04-24', 'Reparo de fissuras na tela');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (42, NULL, 'Instituto de Restauro SP', '2022-02-12', '2022-03-12', 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (20, 50, NULL, '2021-08-09', '2021-08-18', 'Consolidacao de pigmentos soltos');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (3, NULL, 'Instituto de Restauro SP', '2019-01-31', '2019-02-13', 'Estabilizacao estrutural da base');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (48, NULL, 'Atelier Conserva Arte', '2016-09-29', '2016-10-20', 'Estabilizacao estrutural da base');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (29, 51, NULL, '2015-04-04', '2015-04-12', 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (47, 11, NULL, '2015-01-11', '2015-04-14', 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (32, NULL, 'Restauradora Independente Ltda', '2023-06-30', '2023-07-12', 'Tratamento contra fungos e umidade');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (11, 17, NULL, '2025-02-13', '2025-02-22', 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (5, NULL, 'Restauradora Independente Ltda', '2022-09-01', '2022-09-21', 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (22, NULL, 'Restauradora Independente Ltda', '2025-10-29', '2026-02-26', 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (11, 45, NULL, '2016-03-14', '2016-05-15', 'Higienizacao e desinfeccao');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (47, 26, NULL, '2020-12-13', '2021-01-12', 'Consolidacao de pigmentos soltos');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (36, 19, NULL, '2026-01-04', '2026-01-04', 'Consolidacao de pigmentos soltos');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (31, NULL, 'Atelier Conserva Arte', '2019-06-24', '2019-07-04', 'Reparo de fissuras na tela');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (55, 43, NULL, '2017-08-04', '2017-10-03', 'Reintegracao cromatica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (6, 3, NULL, '2023-09-10', '2023-10-27', 'Reintegracao cromatica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (29, 49, NULL, '2025-06-06', '2025-08-17', 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (6, 49, NULL, '2022-09-17', NULL, 'Consolidacao de pigmentos soltos');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (15, NULL, 'Laboratorio de Conservacao UFSC', '2016-05-14', NULL, 'Higienizacao e desinfeccao');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (44, 26, NULL, '2025-08-25', '2025-10-24', 'Limpeza de superficie e remocao de sujidades');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (33, NULL, 'Instituto de Restauro SP', '2018-04-22', '2018-05-14', 'Tratamento contra fungos e umidade');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (52, NULL, 'Laboratorio de Conservacao UFSC', '2019-04-28', '2019-05-08', 'Tratamento contra fungos e umidade');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (53, 47, NULL, '2018-04-26', NULL, 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (6, 1, NULL, '2023-09-15', '2023-10-20', 'Consolidacao de pigmentos soltos');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (38, 38, NULL, '2024-05-30', '2024-06-08', 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (7, NULL, 'Studio ArteViva', '2017-04-07', '2017-07-04', 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (42, 26, NULL, '2025-11-21', '2025-11-30', 'Restauro de moldura e suporte');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (40, 48, NULL, '2024-01-04', '2024-04-01', 'Reparo de fissuras na tela');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (18, 32, NULL, '2023-05-10', '2023-06-18', 'Consolidacao de camada pictorica');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (15, NULL, 'Studio ArteViva', '2018-01-05', '2018-04-14', 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (39, NULL, 'Restauradora Independente Ltda', '2017-01-01', '2017-02-22', 'Estabilizacao estrutural da base');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (53, 33, NULL, '2016-04-05', '2016-04-09', 'Remocao de verniz oxidado');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (9, 3, NULL, '2015-08-26', '2015-10-18', 'Reparo de fissuras na tela');
INSERT INTO restauracao (id_obra, id_funcionario, entidade_externa, data_inicio, data_conclusao, descricao_procedimento) VALUES (4, NULL, 'Restauradora Independente Ltda', '2023-01-31', '2023-03-19', 'Remocao de verniz oxidado');

-- ================= Uso_Material_Restauracao =================
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (41, 8, 13.78);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (16, 24, 10.03);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (29, 12, 19.23);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (31, 38, 11.25);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (23, 11, 16.83);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (17, 48, 16.7);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (6, 19, 1.04);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (4, 11, 17.15);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (50, 14, 17.21);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (42, 15, 13.72);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (18, 42, 8.49);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (2, 50, 19.36);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (44, 1, 9.74);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (9, 42, 3.88);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (52, 1, 4.86);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (39, 52, 18.89);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (46, 46, 13.03);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (28, 25, 17.11);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (30, 17, 4.76);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (20, 44, 10.65);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (40, 26, 11.9);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (1, 33, 19.99);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (54, 54, 7.8);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (42, 39, 12.38);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (7, 31, 1.74);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (18, 41, 6.84);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (18, 17, 13.29);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (42, 20, 4.17);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (34, 49, 5.19);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (4, 52, 17.22);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (52, 39, 8.38);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (21, 44, 3.23);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (2, 42, 10.2);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (19, 17, 18.18);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (26, 25, 14.87);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (38, 46, 19.9);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (53, 13, 7.19);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (46, 15, 13.88);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (41, 51, 9.78);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (43, 23, 10.39);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (55, 11, 16.89);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (36, 12, 6.23);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (31, 9, 14.95);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (47, 52, 11.4);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (12, 44, 18.04);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (42, 6, 4.83);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (15, 48, 17.49);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (27, 51, 17.79);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (24, 17, 11.92);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (30, 55, 2.8);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (4, 41, 11.88);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (40, 5, 9.71);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (13, 33, 2.84);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (44, 25, 10.83);
INSERT INTO uso_material_restauracao (id_restauracao, id_material, quantidade_utilizada) VALUES (27, 4, 17.48);

-- ================= Ingresso =================
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (13, '2024-12-02 15:45:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (46, '2024-01-05 10:45:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (12, '2024-10-03 09:00:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (49, '2023-12-12 11:45:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (28, '2026-07-21 15:45:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (NULL, '2025-02-24 09:00:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (24, '2023-01-29 14:15:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (41, '2024-05-24 12:30:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (25, '2025-10-27 13:15:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (20, '2024-08-18 16:30:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (9, '2024-12-02 16:30:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (52, '2025-04-06 09:15:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (9, '2024-03-08 09:15:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (42, '2023-03-18 15:30:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (39, '2023-04-09 10:00:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (27, '2025-06-28 15:00:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (45, '2023-11-10 12:00:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (7, '2025-12-01 13:15:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (7, '2025-11-13 10:30:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (32, '2024-02-11 12:30:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (NULL, '2025-01-03 15:30:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (32, '2024-03-01 16:30:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (43, '2023-07-02 10:45:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (NULL, '2025-11-13 10:00:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (30, '2024-08-29 13:45:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (12, '2023-03-22 13:30:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (8, '2023-07-14 09:00:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (11, '2024-11-04 14:45:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (47, '2023-07-10 14:30:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (26, '2025-07-23 13:45:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (42, '2023-12-08 10:15:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (NULL, '2023-11-23 10:45:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (37, '2025-06-16 11:45:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (44, '2023-09-25 16:45:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (29, '2023-04-05 10:30:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (44, '2025-12-10 12:30:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (45, '2026-06-20 10:45:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (43, '2026-08-06 15:15:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (40, '2023-04-22 09:15:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (55, '2025-10-12 11:00:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (22, '2024-07-23 09:15:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (26, '2024-04-26 10:45:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (29, '2023-06-30 16:45:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (32, '2026-08-31 09:00:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (36, '2026-01-29 09:00:00', 'Idoso', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (NULL, '2026-07-29 13:15:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (NULL, '2025-01-14 09:15:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (50, '2026-06-23 16:30:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (49, '2024-03-30 09:30:00', 'Gratuita', 0.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (52, '2024-08-20 17:30:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (11, '2025-10-05 11:45:00', 'Inteira', 40.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (13, '2024-01-20 10:45:00', 'Meia', 20.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (51, '2024-01-26 14:00:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (41, '2026-04-20 10:45:00', 'Estudante', 15.0);
INSERT INTO ingresso (id_exposicao, data_hora_visita, tipo, valor) VALUES (33, '2023-10-03 16:00:00', 'Idoso', 0.0);
COMMIT;


-- >>>>>>>>>> 03_triggers.sql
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


-- >>>>>>>>>> 04_views_e_permissoes.sql
-- =====================================================================
-- PARTE 4 DE 5 - VIEWS E PERMISSOES
-- Projeto BD Museu (PostgreSQL / Supabase)
--
-- Views que o site consulta (resumo, estoque de materiais e equipamentos,
-- obras, exposicoes, restauracoes e alertas) e a seguranca (RLS):
-- a chave publica do site so le, e nao le o CPF dos funcionarios.
-- Rodar depois da parte 2. Pode rodar de novo sem apagar nada.
-- =====================================================================

-- ------------------------------------------------------------------
-- 1. Views usadas pelo site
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
-- 2. Seguranca: RLS ligado, com leitura publica e nenhuma escrita.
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


-- >>>>>>>>>> 05_pagina_triggers_ao_vivo.sql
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
