import { useConsulta } from '../lib/supabase.js'
import { fmtNum, fmtMoeda } from '../lib/format.js'
import { Estado, Medidor } from '../components.jsx'

const SITUACOES = [
  ['obras_exposicao', 'Em exposição', 'exposicao'],
  ['obras_reserva', 'Reserva técnica', 'reserva'],
  ['obras_emprestadas', 'Emprestadas', 'emprestada'],
  ['obras_restauracao', 'Em restauração', 'restauracao'],
]

export default function Painel({ irPara }) {
  const resumo = useConsulta((s) => s.from('vw_resumo').select('*').single())
  const criticos = useConsulta((s) =>
    s.from('vw_estoque_materiais').select('*').neq('nivel', 'OK').order('quantidade_estoque'),
  )
  const alertas = useConsulta((s) => s.from('vw_alertas').select('area, gravidade, tipo'))

  const r = resumo.data
  const gruposAlerta = agrupar(alertas.data ?? [])

  return (
    <Estado loading={resumo.loading} error={resumo.error}>
      {r && (
        <>
          <section className="acervo-faixa" aria-labelledby="t-acervo">
            <div className="acervo-cabeca">
              <h1 id="t-acervo">Onde estão as {r.total_obras} obras do acervo</h1>
              <button className="link" onClick={() => irPara('acervo')}>Abrir o acervo</button>
            </div>
            <div className="faixa" role="img" aria-label={SITUACOES.map(([k, t]) => `${t}: ${r[k]}`).join(', ')}>
              {SITUACOES.map(([k, , cls]) => (
                <div key={k} className={`faixa-parte faixa-${cls}`} style={{ flexGrow: r[k] }} />
              ))}
            </div>
            <dl className="faixa-legenda">
              {SITUACOES.map(([k, texto, cls]) => (
                <div key={k}>
                  <dt><span className={`ponto faixa-${cls}`} />{texto}</dt>
                  <dd>{r[k]}</dd>
                </div>
              ))}
            </dl>
          </section>

          <section className="indicadores" aria-label="Indicadores">
            <Indicador valor={r.materiais_criticos} texto="materiais abaixo do mínimo" alerta={r.materiais_criticos > 0} onClick={() => irPara('materiais')} />
            <Indicador valor={r.equipamentos_reparo} texto={`modelos de equipamento precisando de reparo, de ${r.tipos_equipamento}`} onClick={() => irPara('equipamentos')} />
            <Indicador valor={r.restauracoes_andamento} texto="restaurações em andamento" onClick={() => irPara('acervo')} />
            <Indicador valor={r.exposicoes_em_cartaz} texto="exposições em cartaz" onClick={() => irPara('exposicoes')} />
            <Indicador valor={fmtNum(r.unidades_equipamento)} texto="unidades de equipamento expositivo em estoque" onClick={() => irPara('equipamentos')} />
            <Indicador valor={fmtMoeda(r.receita_ingressos)} texto={`em ${r.total_ingressos} ingressos vendidos`} onClick={() => irPara('exposicoes')} />
          </section>

          <div className="duas-colunas">
            <section className="bloco" aria-labelledby="t-repor">
              <h2 id="t-repor">Materiais para repor</h2>
              <Estado {...criticos} vazio={criticos.data?.length === 0 && 'Todos os materiais estão acima do mínimo.'}>
                <ul className="lista-medidor">
                  {(criticos.data ?? []).map((m) => (
                    <li key={m.id_material}>
                      <div className="lista-linha">
                        <span>{m.nome}</span>
                        <span className="numero">
                          {fmtNum(m.quantidade_estoque)} / mín. {fmtNum(m.quantidade_minima)} {m.unidade_medida}
                        </span>
                      </div>
                      <Medidor estoque={m.quantidade_estoque} minimo={m.quantidade_minima} />
                    </li>
                  ))}
                </ul>
              </Estado>
              <button className="link" onClick={() => irPara('materiais')}>Ver todos os materiais</button>
            </section>

            <section className="bloco" aria-labelledby="t-alertas">
              <h2 id="t-alertas">Alertas</h2>
              <Estado {...alertas}>
                <ul className="lista-alertas">
                  {gruposAlerta.map((g) => (
                    <li key={g.tipo}>
                      <span className={`marca marca-${g.gravidade}`} aria-hidden="true" />
                      <span>{g.tipo}</span>
                      <span className="numero">{g.qtd}</span>
                    </li>
                  ))}
                </ul>
              </Estado>
              <button className="link" onClick={() => irPara('alertas')}>Ver os alertas</button>
            </section>
          </div>
        </>
      )}
    </Estado>
  )
}

function Indicador({ valor, texto, alerta, onClick }) {
  return (
    <button className={`indicador ${alerta ? 'indicador-alerta' : ''}`} onClick={onClick}>
      <span className="indicador-valor">{valor}</span>
      <span className="indicador-texto">{texto}</span>
    </button>
  )
}

const PESO = { Alta: 0, Media: 1, Baixa: 2 }

export function agrupar(alertas) {
  const mapa = new Map()
  for (const a of alertas) {
    const g = mapa.get(a.tipo) ?? { tipo: a.tipo, gravidade: a.gravidade, area: a.area, qtd: 0, itens: [] }
    g.qtd += 1
    g.itens.push(a)
    mapa.set(a.tipo, g)
  }
  return [...mapa.values()].sort((a, b) => PESO[a.gravidade] - PESO[b.gravidade] || b.qtd - a.qtd)
}
