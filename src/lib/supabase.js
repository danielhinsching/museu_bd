import { createClient } from '@supabase/supabase-js'
import { useEffect, useState } from 'react'

const url = import.meta.env.VITE_SUPABASE_URL
const key = import.meta.env.VITE_SUPABASE_ANON_KEY

export const configurado = Boolean(url && key)
export const supabase = configurado ? createClient(url, key) : null

/**
 * Executa uma consulta do Supabase e devolve { data, error, loading }.
 * `consulta` recebe o client e retorna a query; `deps` refaz a busca quando mudar.
 */
export function useConsulta(consulta, deps = []) {
  const [estado, setEstado] = useState({ data: null, error: null, loading: true })

  useEffect(() => {
    if (!supabase) return
    let ativo = true
    setEstado((s) => ({ ...s, loading: true }))
    Promise.resolve(consulta(supabase)).then(({ data, error }) => {
      if (ativo) setEstado({ data, error, loading: false })
    })
    return () => {
      ativo = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps)

  return estado
}
