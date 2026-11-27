import { useConsulta } from '../lib/supabase.js'
import { Cabecalho, Estado } from '../components.jsx'

// tabela -> coluna usada para contar (a chave publica nao le todas as colunas de funcionario)
const AREAS = [
  ['Acervo', 'As obras e quem as criou', [
    ['obra_arte', 'id_obra'], ['artista', 'id_artista'], ['categoria', 'id_categoria'],
  ]],
  ['Movimentação das obras', 'Para onde cada obra vai e quando volta', [
    ['emprestimo_acervo', 'id_emprestimo'], ['restauracao', 'id_restauracao'], ['alocacao_obra_exposicao', 'id_alocacao'],
  ]],
  ['Estoque', 'Materiais consumidos na restauração e equipamentos usados para expor', [
    ['material_insumo', 'id_material'], ['uso_material_restauracao', 'id_uso'], ['equipamento_expositivo', 'id_equipamento'],
    ['alocacao_equipamento', 'id_alocacao_equip'], ['fornecedor', 'id_fornecedor'],
  ]],
  ['Exposições e espaços', 'O que está em cartaz, onde e para quem', [
    ['exposicao', 'id_exposicao'], ['tema', 'id_tema'], ['sala_exposicao', 'id_sala'],
    ['alocacao_sala_exposicao', 'id_sala'], ['ingresso', 'id_ingresso'],
  ]],
  ['Equipe', 'Quem cura e quem restaura', [
    ['funcionario', 'id_funcionario'], ['cargo', 'id_cargo'],
  ]],
]

const ADAPTACOES = [
  ['INT AUTO_INCREMENT', 'INT GENERATED ALWAYS AS IDENTITY', 'Sintaxe padrão SQL para chave autoincremento.'],
  ['ENUM(...) dentro da coluna', 'CREATE TYPE ... AS ENUM', 'No Postgres o enum é um tipo próprio, criado antes da tabela.'],
  ["cpf REGEXP '^[0-9]{11}$'", "cpf ~ '^[0-9]{11}$'", 'O operador de expressão regular é outro.'],
  ['2 triggers com SIGNAL SQLSTATE', 'CHECK ck_restauracao_xor', 'O MariaDB não aceita CHECK em coluna com FK ON DELETE SET NULL; o Postgres aceita.'],
  ['ativo = 1 / 0', 'ativo = true / false', 'O Postgres não converte inteiro em boolean sozinho.'],
  ['CREATE SCHEMA db_museu; USE', 'schema public', 'O Supabase expõe o schema public para a API.'],
  ['DATETIME', 'TIMESTAMP', 'Tipo equivalente de data e hora.'],
]

export default function Banco() {
  const contagens = useConsulta(async (s) => {
    const todas = AREAS.flatMap(([, , t]) => t)
    const res = await Promise.all(
      todas.map(([tabela, col]) => s.from(tabela).select(col, { count: 'exact', head: true })),
    )
    const erro = res.find((r) => r.error)?.error ?? null
    return { data: Object.fromEntries(todas.map(([t], i) => [t, res[i].count])), error: erro }
  })

  return (
    <>
      <Cabecalho titulo="O banco de dados">
        O projeto foi modelado em MySQL. Para publicar o site, a gente adaptou o mesmo modelo para PostgreSQL no
        Supabase: 18 tabelas, as mesmas chaves e restrições e os mesmos dados.
      </Cabecalho>

      <Estado {...contagens}>
        <div className="areas">
          {AREAS.map(([nome, desc, tabelas]) => (
            <section key={nome} className="area" aria-labelledby={`a-${nome}`}>
              <h2 id={`a-${nome}`}>{nome}</h2>
              <p className="secundario">{desc}</p>
              <ul>
                {tabelas.map(([t]) => (
                  <li key={t}>
                    <code>{t}</code>
                    <span className="numero">{contagens.data?.[t] ?? '—'}</span>
                  </li>
                ))}
              </ul>
            </section>
          ))}
        </div>
      </Estado>

      <section className="bloco" aria-labelledby="t-regras">
        <h2 id="t-regras">Regras que o próprio banco garante</h2>
        <ul className="regras">
          <li>
            <strong>Restauração tem um responsável só.</strong> Ou um funcionário do museu, ou uma entidade externa,
            nunca os dois e nunca nenhum (<code>CHECK ck_restauracao_xor</code>).
          </li>
          <li>
            <strong>Baixa automática de estoque.</strong> Registrar um uso em <code>uso_material_restauracao</code>{' '}
            desconta do material; apagar o uso devolve; sem saldo, o banco recusa (
            <code>trg_baixa_estoque_material</code>).
          </li>
          <li>
            <strong>Datas coerentes.</strong> Fim nunca antes do início em exposições, empréstimos, alocações e
            restaurações; falecimento depois do nascimento.
          </li>
          <li>
            <strong>Documentos válidos.</strong> CPF com 11 dígitos e CNPJ com 14, conferidos por expressão regular.
          </li>
          <li>
            <strong>Site só lê.</strong> Row Level Security ligado em todas as tabelas, com permissão apenas de
            leitura para a chave pública, e o CPF dos funcionários fora do alcance dela.
          </li>
        </ul>
      </section>

      <section className="bloco" aria-labelledby="t-adapt">
        <h2 id="t-adapt">O que mudou do MySQL para o PostgreSQL</h2>
        <div className="tabela-rolagem">
          <table className="tabela">
            <thead>
              <tr>
                <th>MySQL</th>
                <th>PostgreSQL</th>
                <th>Por quê</th>
              </tr>
            </thead>
            <tbody>
              {ADAPTACOES.map(([a, b, c]) => (
                <tr key={a}>
                  <td><code>{a}</code></td>
                  <td><code>{b}</code></td>
                  <td className="secundario">{c}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>
    </>
  )
}
