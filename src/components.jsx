import { rotulo } from './lib/format.js'

export function Cabecalho({ titulo, children }) {
  return (
    <header className="cabecalho">
      <h1>{titulo}</h1>
      {children && <p className="cabecalho-texto">{children}</p>}
    </header>
  )
}

export function Situacao({ valor }) {
  if (!valor) return null
  const tom = TOM[valor] ?? 'neutro'
  return <span className={`selo selo-${tom}`}>{rotulo(valor)}</span>
}

const TOM = {
  Critico: 'critico',
  Superalocado: 'critico',
  Alta: 'critico',
  Ruim: 'critico',
  Atencao: 'atencao',
  Esgotado: 'atencao',
  Reparo: 'atencao',
  Media: 'atencao',
  'Necessita Reparo': 'atencao',
  'Em Restauro': 'atencao',
  Regular: 'atencao',
  OK: 'ok',
  Disponivel: 'ok',
  Excelente: 'ok',
  Bom: 'ok',
  'Em cartaz': 'ok',
  Concluida: 'ok',
  'Em andamento': 'atencao',
  Agendada: 'neutro',
  Encerrada: 'apagado',
}

export function Estado({ loading, error, vazio, children }) {
  if (error)
    return (
      <div className="aviso aviso-erro" role="alert">
        <strong>Não foi possível ler o banco.</strong> {error.message}
        <br />
        Confira se os scripts da pasta <code>supabase/</code> foram executados no SQL Editor.
      </div>
    )
  if (loading) return <div className="carregando" aria-live="polite">Consultando o banco…</div>
  if (vazio) return <div className="aviso">{vazio}</div>
  return children
}

/** Medidor de estoque: barra até 4× o mínimo, com um traço no mínimo. */
export function Medidor({ estoque, minimo }) {
  const est = Number(estoque)
  const min = Number(minimo)
  const escala = Math.max(min * 4, 1)
  const largura = Math.min(est / escala, 1) * 100
  const marca = (min / escala) * 100
  const tom = est < min ? 'critico' : est < min * 1.5 ? 'atencao' : 'ok'
  return (
    <div className="medidor" aria-hidden="true">
      <div className={`medidor-barra medidor-${tom}`} style={{ width: `${largura}%` }} />
      <div className="medidor-minimo" style={{ left: `${marca}%` }} />
    </div>
  )
}

export function Filtros({ children }) {
  return <div className="filtros">{children}</div>
}

export function Busca({ valor, onChange, placeholder }) {
  return (
    <label className="busca">
      <span className="sr-only">{placeholder}</span>
      <input type="search" value={valor} placeholder={placeholder} onChange={(e) => onChange(e.target.value)} />
    </label>
  )
}

export function Opcoes({ valor, onChange, opcoes, nome }) {
  return (
    <div className="opcoes" role="radiogroup" aria-label={nome}>
      {opcoes.map(([v, texto]) => (
        <button
          key={v}
          type="button"
          role="radio"
          aria-checked={valor === v}
          className={valor === v ? 'ativa' : ''}
          onClick={() => onChange(v)}
        >
          {texto}
        </button>
      ))}
    </div>
  )
}
