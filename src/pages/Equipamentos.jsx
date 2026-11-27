import { useMemo, useState } from 'react'
import { useConsulta } from '../lib/supabase.js'
import { fmtNum, normalizar, rotulo } from '../lib/format.js'
import { Busca, Cabecalho, Estado, Filtros, Opcoes, Situacao } from '../components.jsx'

export default function Equipamentos() {
  const q = useConsulta((s) => s.from('vw_estoque_equipamentos').select('*').order('tipo'))
  const [busca, setBusca] = useState('')
  const [tipo, setTipo] = useState('todos')
  const [soReparo, setSoReparo] = useState('todos')

  const dados = q.data ?? []

  const porTipo = useMemo(() => {
    const mapa = new Map()
    for (const e of dados) {
      const t = mapa.get(e.tipo) ?? { tipo: e.tipo, total: 0, reparo: 0, uso: 0 }
      t.total += e.quantidade_estoque
      t.uso += e.alocado_em_cartaz
      if (e.estado_conservacao === 'Necessita Reparo') t.reparo += e.quantidade_estoque
      mapa.set(e.tipo, t)
    }
    return [...mapa.values()].sort((a, b) => b.total - a.total)
  }, [dados])
  const maior = Math.max(1, ...porTipo.map((t) => t.total))

  const linhas = dados
    .filter((e) => tipo === 'todos' || e.tipo === tipo)
    .filter((e) => soReparo === 'todos' || e.estado_conservacao === 'Necessita Reparo')
    .filter((e) => !busca || normalizar(`${e.descricao} ${e.fornecedor}`).includes(normalizar(busca)))

  return (
    <>
      <Cabecalho titulo="Equipamentos expositivos">
        Vitrines, pedestais, iluminação e sensores usados para montar as exposições. “Em uso” conta só o que está
        alocado em exposições em cartaz hoje.
      </Cabecalho>

      <Estado {...q}>
        <section className="bloco" aria-labelledby="t-tipos">
          <h2 id="t-tipos">Unidades por tipo</h2>
          <ul className="barras-tipo">
            {porTipo.map((t) => (
              <li key={t.tipo}>
                <button
                  className={`barra-tipo ${tipo === t.tipo ? 'ativa' : ''}`}
                  onClick={() => setTipo(tipo === t.tipo ? 'todos' : t.tipo)}
                  aria-pressed={tipo === t.tipo}
                >
                  <span className="barra-tipo-nome">{rotulo(t.tipo)}</span>
                  <span className="barra-tipo-trilho" aria-hidden="true">
                    <span className="barra-tipo-ok" style={{ width: `${((t.total - t.reparo) / maior) * 100}%` }} />
                    <span className="barra-tipo-reparo" style={{ width: `${(t.reparo / maior) * 100}%` }} />
                  </span>
                  <span className="numero">
                    {fmtNum(t.total)}
                    {t.reparo > 0 && <span className="unidade">, {t.reparo} em reparo</span>}
                  </span>
                </button>
              </li>
            ))}
          </ul>
          <p className="legenda">
            <span className="ponto barra-tipo-ok" /> em condições de uso <span className="ponto barra-tipo-reparo" /> precisa de reparo.
            Clique num tipo para filtrar a tabela.
          </p>
        </section>

        <Filtros>
          <Busca valor={busca} onChange={setBusca} placeholder="Buscar modelo ou fornecedor" />
          <Opcoes
            nome="Estado"
            valor={soReparo}
            onChange={setSoReparo}
            opcoes={[
              ['todos', 'Todos os estados'],
              ['reparo', 'Só os que precisam de reparo'],
            ]}
          />
          {tipo !== 'todos' && (
            <button className="link" onClick={() => setTipo('todos')}>
              Limpar filtro “{rotulo(tipo)}”
            </button>
          )}
        </Filtros>

        {linhas.length === 0 ? (
          <div className="aviso">Nenhum equipamento encontrado com esses filtros.</div>
        ) : (
          <div className="tabela-rolagem">
            <table className="tabela">
              <thead>
                <tr>
                  <th>Modelo</th>
                  <th>Tipo</th>
                  <th>Conservação</th>
                  <th>Fornecedor</th>
                  <th className="num">Estoque</th>
                  <th className="num">Em uso</th>
                  <th className="num">Disponível</th>
                  <th>Situação</th>
                </tr>
              </thead>
              <tbody>
                {linhas.map((e) => (
                  <tr key={e.id_equipamento}>
                    <td>{e.descricao}</td>
                    <td className="secundario">{rotulo(e.tipo)}</td>
                    <td><Situacao valor={e.estado_conservacao} /></td>
                    <td className="secundario">{e.fornecedor ?? 'Sem fornecedor'}</td>
                    <td className="num">{e.quantidade_estoque}</td>
                    <td className="num">{e.alocado_em_cartaz}</td>
                    <td className="num">{e.disponivel}</td>
                    <td><Situacao valor={e.situacao} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Estado>
    </>
  )
}
