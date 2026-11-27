# Reserva Técnica: estoque e acervo de um museu

Projeto de Banco de Dados II (IFC Araquari). O banco foi modelado em **MySQL** e adaptado para **PostgreSQL** no
Supabase, que alimenta um site de visualização publicado na Vercel.

## O que tem aqui

| Pasta / arquivo | Conteúdo |
|---|---|
| `mysql/db_museu_mysql.sql` | Script original em MySQL/MariaDB (18 tabelas, 55 registros cada) |
| `mysql/triggers_seminario2.sql` | Os 4 triggers do Seminário 2 (Restauro Automático) em MySQL |
| `supabase/01_tabelas.sql` | Parte 1: tipos e as 18 tabelas, com chaves e restrições (zera o banco) |
| `supabase/02_dados.sql` | Parte 2: os mesmos dados do script MySQL |
| `supabase/03_triggers.sql` | Parte 3: os 4 triggers do Seminário 2 |
| `supabase/04_views_e_permissoes.sql` | Parte 4: views do site e permissões (RLS somente leitura) |
| `supabase/05_pagina_triggers_ao_vivo.sql` | Parte 5: `fn_situacao_estoque`, `sp_materiais_fornecedor` e as funções da página "Triggers ao vivo" |
| `supabase/db_museu_postgres.sql` | As 5 partes juntas num arquivo só |
| `supabase/consultas_apresentacao.sql` | Consultas e testes para rodar bloco a bloco na apresentação |
| `src/` | Site (React + Vite + supabase-js), uma aplicação só, sem backend |

## 1. Criar o banco no Supabase

1. Crie um projeto em [supabase.com](https://supabase.com).
2. Abra **SQL Editor** e rode as partes **na ordem**, uma por aba: `01_tabelas`, `02_dados`, `03_triggers`,
   `04_views_e_permissoes` e `05_pagina_triggers_ao_vivo`. Ou rode só o `db_museu_postgres.sql`, que é tudo junto.
   A parte 1 apaga e recria as tabelas: depois dela, rode de novo as partes 2 a 5.
3. Confira em **Table Editor**: 18 tabelas com 55 linhas cada.

## 2. Rodar o site no computador

```bash
npm install
cp .env.example .env   # preencha com os dados do Supabase
npm run dev
```

Os valores do `.env` ficam no Supabase em **Project Settings → API**: a *Project URL* e a chave pública
(*anon* / *publishable*). Nunca use a chave `service_role` no site.

## 3. Publicar na Vercel

1. Em [vercel.com](https://vercel.com), **Add New → Project** e importe este repositório.
2. A Vercel detecta Vite sozinha (build `npm run build`, saída `dist`).
3. Em **Environment Variables**, adicione `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY`.
4. **Deploy**. Se mudar as variáveis depois, faça um *Redeploy*.

## Telas

- **Painel**: onde estão as obras (exposição, reserva técnica, empréstimo, restauração), indicadores e o que repor.
- **Materiais de restauro**: estoque comparado ao mínimo de cada material e quanto já foi consumido.
- **Equipamentos expositivos**: unidades por tipo, o que precisa de reparo e o que está em uso nas exposições em cartaz.
- **Acervo**: busca e filtro das obras; cada obra abre uma ficha com o histórico de restaurações, empréstimos e exposições.
- **Exposições**: em cartaz, agendadas e encerradas, com salas, obras, equipamentos e ingressos.
- **Alertas**: estoque abaixo do mínimo, alocações maiores que o estoque e registros inconsistentes do acervo.
- **Triggers ao vivo**: roda o roteiro do Seminário 2 (material 8, restauração 3) com botões; os triggers disparam no banco e a tabela muda na tela. Mudanças feitas no SQL Editor também aparecem.
- **O banco de dados**: tabelas por área, regras garantidas pelo banco e as adaptações MySQL → PostgreSQL.

## Por que PostgreSQL se a disciplina é MySQL?

O Supabase só oferece PostgreSQL, e ele dá a API que o site usa sem precisar escrever um backend. O modelo é o
mesmo; as diferenças de sintaxe estão na tela "O banco de dados" e no começo de `supabase/01_tabelas.sql`.

| MySQL | PostgreSQL |
|---|---|
| `INT AUTO_INCREMENT` | `INT GENERATED ALWAYS AS IDENTITY` |
| `ENUM(...)` dentro da coluna | `CREATE TYPE ... AS ENUM` |
| `REGEXP` | operador `~` |
| `CREATE TRIGGER ... BEGIN ... END` | função `plpgsql` + `CREATE TRIGGER ... EXECUTE FUNCTION` |
| `SIGNAL SQLSTATE '45000'` | `RAISE EXCEPTION` |
| 2 triggers com `SIGNAL SQLSTATE` para a regra XOR | um `CHECK` (o MariaDB não aceitava CHECK em coluna com FK `ON DELETE SET NULL`) |
| `ativo` = `1` / `0` | `true` / `false` |
| `CREATE SCHEMA db_museu; USE db_museu;` | schema `public` |
| `DATETIME` | `TIMESTAMP` |

Além disso, a versão PostgreSQL ganhou:

- **Os 4 triggers do Seminário 2** em `uso_material_restauracao`, com os mesmos nomes e mensagens da versão MySQL
  (`mysql/triggers_seminario2.sql`): `trg_uso_bi_validar_estoque` (BEFORE INSERT, valida),
  `trg_uso_ai_baixar_estoque` (AFTER INSERT, baixa), `trg_uso_au_ajustar_estoque` (AFTER UPDATE, ajusta pela
  diferença) e `trg_uso_ad_repor_estoque` (AFTER DELETE, repõe). No PostgreSQL a exclusão em cascata também
  dispara o trigger 4, ao contrário do MySQL.
- **Views** (`vw_resumo`, `vw_estoque_materiais`, `vw_estoque_equipamentos`, `vw_obras`, `vw_exposicoes`,
  `vw_restauracoes`, `vw_alertas`) que concentram as consultas do site.
- **Row Level Security**: a chave pública só lê, e não lê o CPF dos funcionários.
