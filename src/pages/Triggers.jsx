import { useCallback, useEffect, useRef, useState } from 'react'
import { supabase } from '../lib/supabase.js'
import { fmtNum } from '../lib/format.js'
import { Cabecalho } from '../components.jsx'

// Mesmo cenário do roteiro 01_demonstracao.sql
const MATERIAL = 8
const RESTAURACAO = 3

const TRIGGERS = [
  {
    nome: 'trg_uso_bi_validar_estoque',
    momento: 'BEFORE INSERT',
    le: 'NEW',
    quem: 'Matheus',
    titulo: 'Valida o consumo antes de gravar',
    faz:
      'Roda antes da linha entrar na tabela. Confere a quantidade pedida (NEW.quantidade_utilizada), busca o material e o estoque com SELECT … INTO e, se algo estiver errado, cancela o INSERT com uma mensagem. Como é BEFORE, a linha inválida nem chega a ser gravada e o estoque não é tocado.',
    regra: 'Não se registra consumo com quantidade zero ou negativa, de material que não existe ou acima do estoque.',
    acoes: [
      { rotulo: 'Usar 0', op: 'inserir', material: MATERIAL, qtd: 0, espera: 'Erro: quantidade deve ser maior que zero' },
      { rotulo: 'Usar −5', op: 'inserir', material: MATERIAL, qtd: -5, espera: 'Erro: quantidade deve ser maior que zero' },
      { rotulo: 'Usar 500', op: 'inserir', material: MATERIAL, qtd: 500, espera: 'Erro: estoque insuficiente (há 163,98)' },
      { rotulo: 'Material 9999', op: 'inserir', material: 9999, qtd: 1, espera: 'Erro: material inexistente' },
    ],
  },
  {
    nome: 'trg_uso_ai_baixar_estoque',
    momento: 'AFTER INSERT',
    le: 'NEW',
    quem: 'Daniel',
    titulo: 'Baixa o estoque automaticamente',
    faz:
      'Roda depois que o Trigger 1 aprovou e a linha foi gravada. Faz um UPDATE em outra tabela, a Material_Insumo, subtraindo NEW.quantidade_utilizada do estoque do NEW.id_material. Ninguém precisa lembrar de dar baixa: o próprio INSERT já resolve.',
    regra: 'Todo consumo registrado desconta a quantidade do estoque do material.',
    acoes: [{ rotulo: 'Usar 20', op: 'inserir', material: MATERIAL, qtd: 20, espera: 'Estoque 163,98 → 143,98' }],
  },
  {
    nome: 'trg_uso_au_ajustar_estoque',
    momento: 'AFTER UPDATE',
    le: 'OLD e NEW',
    quem: 'Josué',
    titulo: 'Ajusta o estoque pela diferença',
    faz:
      'Quando a quantidade usada é corrigida, compara o valor antigo (OLD) com o novo (NEW). A diferença NEW − OLD sai do estoque: positiva consome mais, negativa devolve. Antes de ajustar, recusa a troca de material e o aumento maior do que o estoque disponível.',
    regra: 'Alterar a quantidade corrige o estoque pela diferença. Trocar o material do registro não é permitido.',
    acoes: [
      { rotulo: 'Mudar para 35', op: 'alterar', material: MATERIAL, qtd: 35, espera: 'Diferença +15: estoque 143,98 → 128,98' },
      { rotulo: 'Mudar para 30', op: 'alterar', material: MATERIAL, qtd: 30, espera: 'Diferença −5: estoque 128,98 → 133,98' },
      { rotulo: 'Mudar para 1000', op: 'alterar', material: MATERIAL, qtd: 1000, espera: 'Erro: aumento maior que o estoque' },
      { rotulo: 'Trocar para material 24', op: 'alterar', material: MATERIAL, novo: 24, espera: 'Erro: não pode trocar o material' },
    ],
  },
  {
    nome: 'trg_uso_ad_repor_estoque',
    momento: 'AFTER DELETE',
    le: 'OLD',
    quem: 'Leandro',
    titulo: 'Devolve o material ao excluir o uso',
    faz:
      'Roda depois que o registro de consumo foi apagado. No DELETE não existe NEW: só OLD guarda qual material e quanto tinha sido usado. O trigger soma OLD.quantidade_utilizada de volta ao estoque.',
    regra: 'Excluir um registro de consumo devolve a quantidade ao estoque do material.',
    acoes: [{ rotulo: 'Excluir o uso', op: 'excluir', material: MATERIAL, espera: 'Estoque volta a 163,98' }],
  },
]

function sqlDe(a) {
  if (a.op === 'inserir')
    return `INSERT INTO Uso_Material_Restauracao (id_restauracao, id_material, quantidade_utilizada)\nVALUES (${RESTAURACAO}, ${a.material}, ${a.qtd});`
  if (a.op === 'alterar')
    return `UPDATE Uso_Material_Restauracao\nSET ${a.novo != null ? `id_material = ${a.novo}` : `quantidade_utilizada = ${a.qtd}`}\nWHERE id_restauracao = ${RESTAURACAO} AND id_material = ${a.material};`
  return `DELETE FROM Uso_Material_Restauracao\nWHERE id_restauracao = ${RESTAURACAO} AND id_material = ${a.material};`
}

function executar(a) {
  if (a.op === 'inserir') return supabase.rpc('demo_inserir_uso', { p_id_material: a.material, p_quantidade: a.qtd })
  if (a.op === 'alterar')
    return supabase.rpc('demo_alterar_uso', {
      p_id_material: a.material,
      p_quantidade: a.novo != null ? null : a.qtd,
      p_novo_material: a.novo ?? null,
    })
  return supabase.rpc('demo_excluir_uso', { p_id_material: a.material })
}

async function lerEstado() {
  const [mat, usos] = await Promise.all([
    supabase
      .from('material_insumo')
      .select('id_material, nome, quantidade_estoque, quantidade_minima')
      .eq('id_material', MATERIAL)
      .single(),
    supabase
      .from('uso_material_restauracao')
      .select('id_uso, id_restauracao, id_material, quantidade_utilizada')
      .eq('id_restauracao', RESTAURACAO)
      .order('id_uso'),
  ])
  const erro = mat.error || usos.error
  if (erro) return { erro }
  const sit = await supabase.rpc('fn_situacao_estoque', {
    p_estoque: mat.data.quantidade_estoque,
    p_minimo: mat.data.quantidade_minima,
  })
  return { material: { ...mat.data, situacao: sit.data ?? '—' }, usos: usos.data }
}

const chaveEstado = (e) => (e?.material ? JSON.stringify([e.material.quantidade_estoque, e.usos]) : '')

export default function Triggers() {
  const [estado, setEstado] = useState(null)
  const [anterior, setAnterior] = useState(null)
  const [erroLeitura, setErroLeitura] = useState(null)
  const [triggers, setTriggers] = useState([])
  const [log, setLog] = useState([])
  const [ocupado, setOcupado] = useState(false)
  const [livre, setLivre] = useState({ op: 'inserir', material: MATERIAL, qtd: 10 })
  const atual = useRef(null)
  const ocupadoRef = useRef(false)

  const aplicar = useCallback((novo, origem) => {
    if (novo.erro) {
      setErroLeitura(novo.erro)
      return
    }
    setErroLeitura(null)
    const velho = atual.current
    if (velho && chaveEstado(velho) !== chaveEstado(novo)) {
      setAnterior(velho)
      if (origem === 'externo')
        setLog((l) => [
          {
            id: Date.now(),
            externo: true,
            antes: velho.material.quantidade_estoque,
            depois: novo.material.quantidade_estoque,
          },
          ...l,
        ])
    }
    atual.current = novo
    setEstado(novo)
  }, [])

  // Leitura inicial + atualização a cada 3 s (pega também o que for feito no SQL Editor)
  useEffect(() => {
    let ativo = true
    supabase.rpc('demo_listar_triggers').then(({ data }) => ativo && setTriggers(data ?? []))
    const ler = async () => {
      if (ocupadoRef.current) return
      const e = await lerEstado()
      if (ativo && !ocupadoRef.current) aplicar(e, 'externo')
    }
    ler()
    const t = setInterval(() => document.visibilityState === 'visible' && ler(), 3000)
    return () => {
      ativo = false
      clearInterval(t)
    }
  }, [aplicar])

  async function rodar(acao, trigger) {
    ocupadoRef.current = true
    setOcupado(true)
    const antes = atual.current
    const { data, error } = await executar(acao)
    const depois = await lerEstado()
    aplicar(depois, 'site')
    setLog((l) => [
      {
        id: Date.now(),
        trigger,
        sql: sqlDe(acao),
        ok: !error,
        mensagem: error ? error.message : acao.op === 'inserir' ? '1 linha inserida' : `${data} linha(s) afetada(s)`,
        antes: antes?.material.quantidade_estoque,
        depois: depois.material?.quantidade_estoque,
      },
      ...l,
    ])
    ocupadoRef.current = false
    setOcupado(false)
  }

  async function resetar() {
    ocupadoRef.current = true
    setOcupado(true)
    const { error } = await supabase.rpc('demo_resetar')
    const depois = await lerEstado()
    aplicar(depois, 'site')
    setAnterior(null)
    setLog(error ? [{ id: Date.now(), ok: false, sql: 'RESET', mensagem: error.message }] : [])
    ocupadoRef.current = false
    setOcupado(false)
  }

  const m = estado?.material
  const mAnt = anterior?.material

  return (
    <>
      <Cabecalho titulo="Triggers ao vivo">
        Cada botão executa no banco a mesma operação do roteiro de demonstração, sempre na restauração {RESTAURACAO}{' '}
        e no material {MATERIAL}. Os triggers disparam de verdade e a tabela ao lado mostra o resultado. Mudanças
        feitas no SQL Editor também aparecem aqui em poucos segundos.
      </Cabecalho>

      <div className="demo">
        <aside className="demo-estado" aria-labelledby="t-estado" aria-live="polite">
          <div className="demo-estado-topo">
            <h2 id="t-estado">A tabela agora</h2>
            <button className="link" onClick={resetar} disabled={ocupado}>
              Voltar ao início
            </button>
          </div>

          {erroLeitura && (
            <div className="aviso aviso-erro" role="alert">
              <strong>Não foi possível ler o banco.</strong> {erroLeitura.message}
              <br />
              Rode <code>supabase/05_demo_triggers.sql</code> no SQL Editor (ou o <code>db_museu_postgres.sql</code>{' '}
              completo).
            </div>
          )}

          {m && (
            <>
              {log[0] && !log[0].externo && (
                <div key={log[0].id} className={`ultimo ${log[0].ok ? 'ultimo-ok' : 'ultimo-erro'}`} role="status">
                  <span className="ultimo-titulo">
                    {log[0].ok ? 'Operação aceita' : 'O trigger recusou a operação'}
                  </span>
                  <span className="ultimo-msg">{log[0].mensagem}</span>
                  <span className="secundario">{log[0].trigger}</span>
                </div>
              )}
              <div className="estoque-grande">
                <span className="estoque-rotulo">Estoque de {m.nome}</span>
                <span className="estoque-valor">
                  {mAnt && mAnt.quantidade_estoque !== m.quantidade_estoque && (
                    <s className="estoque-antes">{fmtNum(mAnt.quantidade_estoque)}</s>
                  )}
                  <span key={m.quantidade_estoque} className="estoque-atual">
                    {fmtNum(m.quantidade_estoque)}
                  </span>
                </span>
                <span className={`estoque-situacao situacao-${m.situacao}`}>
                  fn_situacao_estoque: {m.situacao}
                  <span className="secundario"> (mínimo {fmtNum(m.quantidade_minima)})</span>
                </span>
              </div>

              <p className="grade-titulo">Material_Insumo</p>
              <div className="grade-rolagem">
                <table className="grade">
                  <thead>
                    <tr>
                      <th>id_material</th>
                      <th>nome</th>
                      <th>quantidade_estoque</th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr>
                      <td>{m.id_material}</td>
                      <td>{m.nome}</td>
                      <td key={m.quantidade_estoque} className={mAnt && mAnt.quantidade_estoque !== m.quantidade_estoque ? 'mudou' : ''}>
                        {Number(m.quantidade_estoque).toFixed(2)}
                      </td>
                    </tr>
                  </tbody>
                </table>
              </div>

              <p className="grade-titulo">Uso_Material_Restauracao (id_restauracao = {RESTAURACAO})</p>
              <div className="grade-rolagem">
                <table className="grade">
                  <thead>
                    <tr>
                      <th>id_uso</th>
                      <th>id_restauracao</th>
                      <th>id_material</th>
                      <th>quantidade_utilizada</th>
                    </tr>
                  </thead>
                  <tbody>
                    {estado.usos.length === 0 ? (
                      <tr>
                        <td colSpan={4} className="grade-vazia">
                          Nenhuma linha. A restauração {RESTAURACAO} não tem consumo registrado.
                        </td>
                      </tr>
                    ) : (
                      estado.usos.map((u) => {
                        const velho = anterior?.usos.find((x) => x.id_uso === u.id_uso)
                        const nova = anterior && !velho
                        const mudou = velho && velho.quantidade_utilizada !== u.quantidade_utilizada
                        return (
                          <tr key={`${u.id_uso}-${u.quantidade_utilizada}`} className={nova ? 'mudou' : ''}>
                            <td>{u.id_uso}</td>
                            <td>{u.id_restauracao}</td>
                            <td>{u.id_material}</td>
                            <td className={mudou ? 'mudou' : ''}>{Number(u.quantidade_utilizada).toFixed(2)}</td>
                          </tr>
                        )
                      })
                    )}
                  </tbody>
                </table>
              </div>

              <p className="grade-titulo">Triggers no banco</p>
              <ul className="lista-triggers">
                {triggers.length === 0 && <li className="secundario">Nenhum trigger encontrado.</li>}
                {triggers.map((t) => (
                  <li key={t.trigger_name}>
                    <code>{t.trigger_name}</code>
                    <span className="secundario">
                      {t.momento} {t.evento}
                    </span>
                  </li>
                ))}
              </ul>
            </>
          )}
        </aside>

        <div className="demo-passos">
          <ol className="passos">
            {TRIGGERS.map((t) => (
              <li key={t.nome} className="passo">
                <div className="passo-cabeca">
                  <span className="passo-momento">{t.momento}</span>
                  <span className="secundario">lê {t.le}, apresenta {t.quem}</span>
                </div>
                <h2>{t.titulo}</h2>
                <code className="passo-nome">{t.nome}</code>
                <p>{t.faz}</p>
                <p className="passo-regra">
                  <strong>Regra de negócio:</strong> {t.regra}
                </p>
                <div className="passo-acoes">
                  {t.acoes.map((a) => (
                    <button key={a.rotulo} className="acao" disabled={ocupado || !m} onClick={() => rodar(a, t.nome)}>
                      <span className="acao-rotulo">{a.rotulo}</span>
                      <span className="acao-espera">{a.espera}</span>
                    </button>
                  ))}
                </div>
              </li>
            ))}
          </ol>

          <section className="bloco livre" aria-labelledby="t-livre">
            <h2 id="t-livre">Teste livre</h2>
            <p className="secundario">Para responder perguntas: escolha a operação e os valores.</p>
            <form
              className="livre-form"
              onSubmit={(e) => {
                e.preventDefault()
                rodar({ ...livre, material: Number(livre.material), qtd: Number(livre.qtd) }, 'teste livre')
              }}
            >
              <label>
                Operação
                <select value={livre.op} onChange={(e) => setLivre({ ...livre, op: e.target.value })}>
                  <option value="inserir">INSERT (triggers 1 e 2)</option>
                  <option value="alterar">UPDATE da quantidade (trigger 3)</option>
                  <option value="excluir">DELETE (trigger 4)</option>
                </select>
              </label>
              <label>
                id_material
                <input type="number" value={livre.material} onChange={(e) => setLivre({ ...livre, material: e.target.value })} />
              </label>
              {livre.op !== 'excluir' && (
                <label>
                  Quantidade
                  <input type="number" step="0.01" value={livre.qtd} onChange={(e) => setLivre({ ...livre, qtd: e.target.value })} />
                </label>
              )}
              <button className="acao acao-primaria" disabled={ocupado || !m}>
                Executar
              </button>
            </form>
          </section>
        </div>
      </div>

      <section className="bloco" aria-labelledby="t-log">
        <h2 id="t-log">O que aconteceu</h2>
        {log.length === 0 ? (
          <p className="secundario">Clique numa ação acima. Cada execução aparece aqui, da mais recente para a mais antiga.</p>
        ) : (
          <ol className="log">
            {log.map((r) =>
              r.externo ? (
                <li key={r.id} className="log-item log-externo">
                  <div className="log-resultado">Alteração feita fora do site (SQL Editor)</div>
                  <div className="numero">
                    Estoque {fmtNum(r.antes)} → {fmtNum(r.depois)}
                  </div>
                </li>
              ) : (
                <li key={r.id} className={`log-item ${r.ok ? 'log-ok' : 'log-erro'}`}>
                  <pre>{r.sql}</pre>
                  <div>
                    <div className="log-resultado">
                      {r.ok ? 'OK' : 'ERRO'}: {r.mensagem}
                    </div>
                    <div className="secundario">
                      {r.trigger}.{' '}
                      {r.antes !== r.depois
                        ? `Estoque ${fmtNum(r.antes)} → ${fmtNum(r.depois)}`
                        : `Estoque não mudou (${fmtNum(r.depois)})`}
                    </div>
                  </div>
                </li>
              ),
            )}
          </ol>
        )}
      </section>
    </>
  )
}
