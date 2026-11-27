const num = new Intl.NumberFormat('pt-BR', { maximumFractionDigits: 2 })
const moeda = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' })

export const fmtNum = (n) => (n == null ? '—' : num.format(Number(n)))
export const fmtMoeda = (n) => moeda.format(Number(n ?? 0))

export function fmtData(d) {
  if (!d) return '—'
  const [a, m, dia] = String(d).slice(0, 10).split('-')
  return `${dia}/${m}/${a}`
}

export const tombo = (id) => `N.º ${String(id).padStart(4, '0')}`

export function normalizar(texto) {
  return String(texto ?? '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
}

/** Os ENUMs do banco não têm acento; aqui viram texto para leitura. */
const ROTULOS = {
  'Acervo/Reserva Tecnica': 'Reserva técnica',
  'Em Exposicao': 'Em exposição',
  Emprestada: 'Emprestada',
  'Em Restauracao': 'Em restauração',
  'Em Restauro': 'Em restauro',
  Proprio: 'Próprio',
  Deposito: 'Depósito',
  Comodato: 'Comodato',
  Temporaria: 'Temporária',
  Permanente: 'Permanente',
  Itinerante: 'Itinerante',
  'Necessita Reparo': 'Precisa de reparo',
  'Sistema de Iluminacao': 'Sistema de iluminação',
  'Sensor Climatico': 'Sensor climático',
  'Cordao de Isolamento': 'Cordão de isolamento',
  'Suporte de Parede': 'Suporte de parede',
  'Base Giratoria': 'Base giratória',
  'Painel Informativo': 'Painel informativo',
  Critico: 'Crítico',
  Atencao: 'Atenção',
  Disponivel: 'Disponível',
  Superalocado: 'Superalocado',
  Esgotado: 'Esgotado',
  Reparo: 'Em reparo',
}

export const rotulo = (v) => ROTULOS[v] ?? v
