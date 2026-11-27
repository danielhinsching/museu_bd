import { useEffect, useMemo, useRef, useState } from 'react'
import { useConsulta } from '../lib/supabase.js'
import { fmtData, normalizar, rotulo, tombo } from '../lib/format.js'
import { Busca, Cabecalho, Estado, Filtros, Opcoes, Situacao } from '../components.jsx'

const SITUACOES = [
  ['todas', 'Todas'],
  ['Em Exposicao', 'Em exposição'],
  ['Acervo/Reserva Tecnica', 'Reserva técnica'],
  ['Emprestada', 'Emprestadas'],
  ['Em Restauracao', 'Em restauração'],
]

export default function Acervo() {
  const q = useConsulta((s) => s.from('vw_obras').select('*').order('id_obra'))
  const [busca, setBusca] = useState('')
  const [situacao, setSituacao] = useState('todas')
  const [aberta, setAberta] = useState(null)

  const linhas = useMemo(() => {
    const termo = normalizar(busca)
    return (q.data ?? [])
      .filter((o) => situacao === 'todas' || o.situacao_atual === situacao)
      .filter((o) => !termo || normalizar(`${o.titulo} ${o.artista} ${o.categoria} ${o.id_obra}`).includes(termo))
  }, [q.data, busca, situacao])

  return (
    <>
      <Cabecalho titulo="Acervo">
        Todas as obras registradas, com a situação atual de cada uma. Abra uma obra para ver a ficha e o histórico
        de restaurações, empréstimos e exposições.
      </Cabecalho>
      <Filtros>
        <Busca valor={busca} onChange={setBusca} placeholder="Buscar título, artista ou categoria" />
        <Opcoes
          nome="Situação"
          valor={situacao}
          onChange={setSituacao}
          opcoes={SITUACOES.map(([v, t]) => [
            v,
            `${t} (${v === 'todas' ? q.data?.length ?? 0 : (q.data ?? []).filter((o) => o.situacao_atual === v).length})`,
          ])}
        />
      </Filtros>
      <Estado {...q} vazio={q.data && linhas.length === 0 && 'Nenhuma obra encontrada com esses filtros.'}>
        <ul className="etiquetas">
          {linhas.map((o) => (
            <li key={o.id_obra}>
              <button className="etiqueta" onClick={() => setAberta(o)}>
                <span className="etiqueta-furo" aria-hidden="true" />
                <span className="etiqueta-tombo">{tombo(o.id_obra)}</span>
                <span className="etiqueta-titulo">{o.titulo}</span>
                <span className="etiqueta-meta">
                  {o.artista ?? 'Autoria desconhecida'}, {o.ano_criacao ?? 's.d.'}
                </span>
                <span className="etiqueta-rodape">
                  <span>{o.categoria}</span>
                  <span className={`situacao situacao-${classe(o.situacao_atual)}`}>{rotulo(o.situacao_atual)}</span>
                </span>
              </button>
            </li>
          ))}
        </ul>
      </Estado>
      {aberta && <Ficha obra={aberta} fechar={() => setAberta(null)} />}
    </>
  )
}

const classe = (s) =>
  ({ 'Em Exposicao': 'exposicao', 'Acervo/Reserva Tecnica': 'reserva', Emprestada: 'emprestada', 'Em Restauracao': 'restauracao' })[s]

function Ficha({ obra, fechar }) {
  const ref = useRef(null)
  useEffect(() => {
    const dlg = ref.current
    dlg?.showModal()
    return () => dlg?.close()
  }, [])

  const restauracoes = useConsulta((s) => s.from('vw_restauracoes').select('*').eq('id_obra', obra.id_obra), [obra.id_obra])
  const emprestimos = useConsulta((s) => s.from('emprestimo_acervo').select('*').eq('id_obra', obra.id_obra), [obra.id_obra])
  const exposicoes = useConsulta(
    (s) =>
      s.from('alocacao_obra_exposicao').select('id_alocacao, data_entrada, data_saida, exposicao(titulo)').eq('id_obra', obra.id_obra),
    [obra.id_obra],
  )

  const historico = [
    ...(restauracoes.data ?? []).map((r) => ({
      chave: `r${r.id_restauracao}`,
      data: r.data_inicio,
      tipo: 'Restauração',
      texto: r.descricao_procedimento,
      detalhe: `${r.responsavel} (${r.tipo_responsavel.toLowerCase()}), ${r.data_conclusao ? `concluída em ${fmtData(r.data_conclusao)}` : 'em andamento'}`,
    })),
    ...(emprestimos.data ?? []).map((e) => ({
      chave: `e${e.id_emprestimo}`,
      data: e.data_inicio,
      tipo: e.tipo_movimento === 'Envio' ? 'Empréstimo enviado' : 'Empréstimo recebido',
      texto: e.instituicao_origem_destino,
      detalhe: `até ${fmtData(e.data_fim)}`,
    })),
    ...(exposicoes.data ?? []).map((a) => ({
      chave: `x${a.id_alocacao}`,
      data: a.data_entrada,
      tipo: 'Exposição',
      texto: a.exposicao?.titulo,
      detalhe: a.data_saida ? `saiu em ${fmtData(a.data_saida)}` : 'sem data de saída',
    })),
  ].sort((a, b) => String(b.data).localeCompare(String(a.data)))

  const carregando = restauracoes.loading || emprestimos.loading || exposicoes.loading
  const erro = restauracoes.error || emprestimos.error || exposicoes.error

  return (
    <dialog ref={ref} className="ficha" onClose={fechar} onClick={(e) => e.target === ref.current && fechar()} aria-labelledby="ficha-titulo">
      <div className="ficha-papel">
        <div className="ficha-topo">
          <span className="ficha-tombo">{tombo(obra.id_obra)}</span>
          <button className="fechar" onClick={fechar} aria-label="Fechar ficha">×</button>
        </div>
        <h2 id="ficha-titulo">{obra.titulo}</h2>
        <p className="ficha-autor">
          {obra.artista ?? 'Autoria desconhecida'}
          {obra.nacionalidade && `, ${obra.nacionalidade.toLowerCase()}`}
          {obra.artista_nascimento &&
            ` (${obra.artista_nascimento.slice(0, 4)}–${obra.artista_falecimento ? obra.artista_falecimento.slice(0, 4) : ''})`}
        </p>
        <dl className="ficha-campos">
          <div><dt>Ano</dt><dd>{obra.ano_criacao ?? 's.d.'}</dd></div>
          <div><dt>Categoria</dt><dd>{obra.categoria}</dd></div>
          <div><dt>Técnica</dt><dd>{obra.tecnica_material ?? '—'}</dd></div>
          <div><dt>Posse</dt><dd>{rotulo(obra.tipo_posse)}</dd></div>
          <div><dt>Conservação</dt><dd><Situacao valor={obra.status_conservacao} /></dd></div>
          <div><dt>Situação</dt><dd>{rotulo(obra.situacao_atual)}</dd></div>
        </dl>
        <h3>Histórico</h3>
        <Estado loading={carregando} error={erro} vazio={!carregando && historico.length === 0 && 'Nenhuma movimentação registrada.'}>
          <ol className="historico">
            {historico.map((h) => (
              <li key={h.chave}>
                <time>{fmtData(h.data)}</time>
                <div>
                  <strong>{h.tipo}</strong>: {h.texto}
                  <span className="secundario"> {h.detalhe}</span>
                </div>
              </li>
            ))}
          </ol>
        </Estado>
      </div>
    </dialog>
  )
}
