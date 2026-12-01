import { useEffect, useState } from 'react'

// useFetch(() => getItem(5), [5])  ->  { data, error, loading, reload }
// Runs the function when the page loads and again whenever anything in `deps` changes.
export function useFetch(fn, deps) {
  const [state, setState] = useState({ data: null, error: null, loading: true })
  const [tick, setTick] = useState(0)

  useEffect(() => {
    let cancelled = false   // ignore answers that arrive after we've moved on
    setState(s => ({ ...s, loading: true, error: null }))
    fn()
      .then(data => { if (!cancelled) setState({ data, error: null, loading: false }) })
      .catch(err => { if (!cancelled) setState({ data: null, error: err.message, loading: false }) })
    return () => { cancelled = true }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [...deps, tick])

  return { ...state, reload: () => setTick(t => t + 1) }
}

// Returns `value` only after it has stopped changing for `delay` ms (for the search box).
export function useDebounced(value, delay = 250) {
  const [debounced, setDebounced] = useState(value)
  useEffect(() => {
    const id = setTimeout(() => setDebounced(value), delay)
    return () => clearTimeout(id)
  }, [value, delay])
  return debounced
}
