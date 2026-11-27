import { useConsulta } from '../lib/supabase.js'
import { Cabecalho, Estado } from '../components.jsx'
import { agrupar } from './Painel.jsx'

const GRAVIDADE = { Alta: 'Alta', Media: 'Média', Baixa: 'Baixa' }

export default function Alertas() {
  const q = useConsulta((s) => s.from('vw_alertas').select('*'))
  const grupos = agrupar(q.data ?? [])

  return (
    <>
      <Cabecalho titulo="Alertas">
        Itens de estoque que precisam de ação e registros do acervo que não fecham entre si. Tudo vem da view{' '}
        <code>vw_alertas</code>, então corrigir o dado no banco tira o alerta daqui.
      </Cabecalho>
      <Estado {...q} vazio={q.data?.length === 0 && 'Nenhum alerta. Estoque e acervo estão consistentes.'}>
        <div className="alertas">
          {grupos.map((g) => (
            <details key={g.tipo} className="alerta-grupo" open={g.qtd <= 6}>
              <summary>
                <span className={`marca marca-${g.gravidade}`} aria-hidden="true" />
                <span className="alerta-tipo">{g.tipo}</span>
                <span className="secundario">
                  {g.area}, gravidade {GRAVIDADE[g.gravidade].toLowerCase()}
                </span>
                <span className="numero">{g.qtd}</span>
              </summary>
              <ul>
                {g.itens.map((a, i) => (
                  <li key={i}>
                    <span>{a.item}</span>
                    <span className="secundario">{a.detalhe}</span>
                  </li>
                ))}
              </ul>
            </details>
          ))}
        </div>
      </Estado>
    </>
  )
}
