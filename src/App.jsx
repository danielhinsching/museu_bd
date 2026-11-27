import { useEffect, useState } from 'react'
import { configurado } from './lib/supabase.js'
import Painel from './pages/Painel.jsx'
import Materiais from './pages/Materiais.jsx'
import Equipamentos from './pages/Equipamentos.jsx'
import Acervo from './pages/Acervo.jsx'
import Exposicoes from './pages/Exposicoes.jsx'
import Alertas from './pages/Alertas.jsx'
import Banco from './pages/Banco.jsx'
import Triggers from './pages/Triggers.jsx'

const PAGINAS = [
  ['painel', 'Painel', Painel],
  ['materiais', 'Materiais de restauro', Materiais],
  ['equipamentos', 'Equipamentos expositivos', Equipamentos],
  ['acervo', 'Acervo', Acervo],
  ['exposicoes', 'Exposições', Exposicoes],
  ['alertas', 'Alertas', Alertas],
  ['triggers', 'Triggers ao vivo', Triggers],
  ['banco', 'O banco de dados', Banco],
]

const lerHash = () => {
  const h = window.location.hash.replace('#/', '')
  return PAGINAS.some(([id]) => id === h) ? h : 'painel'
}

export default function App() {
  const [pagina, setPagina] = useState(lerHash)

  useEffect(() => {
    const ouvir = () => setPagina(lerHash())
    window.addEventListener('hashchange', ouvir)
    return () => window.removeEventListener('hashchange', ouvir)
  }, [])

  const irPara = (id) => {
    window.location.hash = `/${id}`
    window.scrollTo(0, 0)
  }

  const Atual = PAGINAS.find(([id]) => id === pagina)[2]

  return (
    <div className="app">
      <a className="pular" href="#conteudo">Pular para o conteúdo</a>
      <aside className="lateral">
        <div className="marca-museu">
          <span className="marca-nome">Reserva Técnica</span>
          <span className="marca-sub">Estoque e acervo do museu</span>
        </div>
        <nav aria-label="Seções">
          <ul>
            {PAGINAS.map(([id, nome]) => (
              <li key={id}>
                <a href={`#/${id}`} aria-current={pagina === id ? 'page' : undefined}>
                  {nome}
                </a>
              </li>
            ))}
          </ul>
        </nav>
        <p className="lateral-rodape">Banco de Dados II, IFC Araquari</p>
      </aside>
      <main id="conteudo" className="conteudo" tabIndex={-1}>
        {configurado ? <Atual irPara={irPara} /> : <Configurar />}
      </main>
    </div>
  )
}

function Configurar() {
  return (
    <div className="aviso aviso-erro">
      <strong>O site ainda não sabe qual banco ler.</strong> Defina <code>VITE_SUPABASE_URL</code> e{' '}
      <code>VITE_SUPABASE_ANON_KEY</code> no arquivo <code>.env</code> (local) ou nas Environment Variables do
      projeto na Vercel e publique de novo. Os valores ficam no Supabase, em Project Settings, API.
    </div>
  )
}
