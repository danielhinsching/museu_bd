import { useState } from 'react'
import { useConsulta } from '../lib/supabase.js'
import { fmtData, fmtMoeda, rotulo } from '../lib/format.js'
import { Cabecalho, Estado, Filtros, Opcoes, Situacao } from '../components.jsx'

export default function Exposicoes() {
  const q = useConsulta((s) => s.from('vw_exposicoes').select('*').order('data_inicio', { ascending: false }))
  const [situacao, setSituacao] = useState('Em cartaz')
  const dados = q.data ?? []
  const linhas = dados.filter((x) => situacao === 'todas' || x.situacao === situacao)
  const conta = (s) => dados.filter((x) => x.situacao === s).length

  return (
    <>
      <Cabecalho titulo="Exposições">
        Cada exposição com o tema curatorial, as salas ocupadas e quanto do acervo e dos equipamentos ela usa.
      </Cabecalho>
      <Filtros>
        <Opcoes
          nome="Situação"
          valor={situacao}
          onChange={setSituacao}
          opcoes={[
            ['Em cartaz', `Em cartaz (${conta('Em cartaz')})`],
            ['Agendada', `Agendadas (${conta('Agendada')})`],
            ['Encerrada', `Encerradas (${conta('Encerrada')})`],
            ['todas', `Todas (${dados.length})`],
          ]}
        />
      </Filtros>
      <Estado {...q} vazio={q.data && linhas.length === 0 && 'Nenhuma exposição nessa situação.'}>
        <ul className="exposicoes">
          {linhas.map((x) => (
            <li key={x.id_exposicao} className="exposicao">
              <div className="exposicao-datas">
                <span>{fmtData(x.data_inicio)}</span>
                <span className="secundario">{x.data_fim ? `até ${fmtData(x.data_fim)}` : 'sem data de término'}</span>
              </div>
              <div className="exposicao-corpo">
                <h2>{x.titulo}</h2>
                <p className="secundario">
                  {rotulo(x.tipo)}, tema {x.tema}. Curadoria: {x.curador ?? 'não definida'}.
                </p>
                <p className="exposicao-salas">{x.salas ?? 'Nenhuma sala alocada'}</p>
              </div>
              <dl className="exposicao-numeros">
                <div><dt>Obras</dt><dd>{x.qtd_obras}</dd></div>
                <div><dt>Equipamentos</dt><dd>{x.qtd_equipamentos}</dd></div>
                <div><dt>Ingressos</dt><dd>{x.qtd_ingressos}</dd></div>
                <div><dt>Receita</dt><dd>{fmtMoeda(x.receita)}</dd></div>
              </dl>
              <div className="exposicao-selo"><Situacao valor={x.situacao} /></div>
            </li>
          ))}
        </ul>
      </Estado>
    </>
  )
}
