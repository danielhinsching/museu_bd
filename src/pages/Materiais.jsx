import { useMemo, useState } from 'react'
import { useConsulta } from '../lib/supabase.js'
import { fmtNum, normalizar } from '../lib/format.js'
import { Busca, Cabecalho, Estado, Filtros, Medidor, Opcoes, Situacao } from '../components.jsx'

const PESO = { Critico: 0, Atencao: 1, OK: 2 }

export default function Materiais() {
  const q = useConsulta((s) => s.from('vw_estoque_materiais').select('*'))
  const [busca, setBusca] = useState('')
  const [nivel, setNivel] = useState('todos')

  const linhas = useMemo(() => {
    const termo = normalizar(busca)
    return (q.data ?? [])
      .filter((m) => nivel === 'todos' || m.nivel === nivel)
      .filter((m) => !termo || normalizar(`${m.nome} ${m.fornecedor}`).includes(termo))
      .sort(
        (a, b) =>
          PESO[a.nivel] - PESO[b.nivel] ||
          a.quantidade_estoque / a.quantidade_minima - b.quantidade_estoque / b.quantidade_minima,
      )
  }, [q.data, busca, nivel])

  const contagem = (n) => (q.data ?? []).filter((m) => m.nivel === n).length

  return (
    <>
      <Cabecalho titulo="Materiais de restauro">
        Estoque do laboratório de conservação. Cada uso numa restauração dá baixa automática no saldo. O traço
        vertical marca a quantidade mínima.
      </Cabecalho>
      <Filtros>
        <Busca valor={busca} onChange={setBusca} placeholder="Buscar material ou fornecedor" />
        <Opcoes
          nome="Nível do estoque"
          valor={nivel}
          onChange={setNivel}
          opcoes={[
            ['todos', `Todos (${q.data?.length ?? 0})`],
            ['Critico', `Crítico (${contagem('Critico')})`],
            ['Atencao', `Atenção (${contagem('Atencao')})`],
            ['OK', `OK (${contagem('OK')})`],
          ]}
        />
      </Filtros>
      <Estado {...q} vazio={q.data && linhas.length === 0 && 'Nenhum material encontrado com esses filtros.'}>
        <div className="tabela-rolagem">
          <table className="tabela">
            <thead>
              <tr>
                <th>Material</th>
                <th>Fornecedor</th>
                <th className="col-medidor">Estoque × mínimo</th>
                <th className="num">Em estoque</th>
                <th className="num">Mínimo</th>
                <th className="num">Já consumido</th>
                <th>Nível</th>
              </tr>
            </thead>
            <tbody>
              {linhas.map((m) => (
                <tr key={m.id_material}>
                  <td>{m.nome}</td>
                  <td className="secundario">{m.fornecedor ?? 'Sem fornecedor'}</td>
                  <td className="col-medidor">
                    <Medidor estoque={m.quantidade_estoque} minimo={m.quantidade_minima} />
                  </td>
                  <td className="num">
                    {fmtNum(m.quantidade_estoque)} <span className="unidade">{m.unidade_medida}</span>
                  </td>
                  <td className="num">{fmtNum(m.quantidade_minima)}</td>
                  <td className="num">
                    {fmtNum(m.total_consumido)}
                    {m.qtd_restauracoes > 0 && <span className="unidade"> em {m.qtd_restauracoes}</span>}
                  </td>
                  <td><Situacao valor={m.nivel} /></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </Estado>
    </>
  )
}
