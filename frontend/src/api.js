// Every call to the Flask API lives in this one file. Components never call fetch directly.
import { mock } from './mock'

// Set VITE_USE_MOCK=true in frontend/.env.local to work without the API running.
const USE_MOCK = import.meta.env.VITE_USE_MOCK === 'true'

async function request(method, path, body) {
  if (USE_MOCK) {
    if (method !== 'GET') return { ok: true }   // pretend writes succeed
    return mock(path)
  }
  const res = await fetch(path, {
    method,
    headers: body ? { 'Content-Type': 'application/json' } : undefined,
    body: body ? JSON.stringify(body) : undefined,
  })
  let data = null
  try { data = await res.json() } catch { /* empty or non-JSON body */ }
  if (!res.ok) throw new Error((data && data.error) || `Request failed (${res.status})`)
  return data
}

const get = path => request('GET', path)

export const getVibes = () => get('/api/vibes')

export function getMedia({ vibes = [], type = '', q = '' } = {}) {
  const params = new URLSearchParams()
  vibes.forEach(v => params.append('vibe', v))
  if (type) params.set('type', type)
  if (q) params.set('q', q)
  return get(`/api/media?${params}`)
}

export const getItem = id => get(`/api/media/${id}`)
export const getSimilar = id => get(`/api/media/${id}/similar`)
export const getUsers = () => get('/api/users')
export const getTracked = userId => get(`/api/users/${userId}/tracked`)
export const getRecommendations = userId => get(`/api/users/${userId}/recommendations`)
export const getFriendsPicks = userId => get(`/api/users/${userId}/friends-picks`)
export const getGroups = () => get('/api/groups')

export const markFinished = (userId, mediaId) =>
  request('POST', `/api/users/${userId}/finished`, { media_id: mediaId })
export const unmarkFinished = (userId, mediaId) =>
  request('DELETE', `/api/users/${userId}/finished/${mediaId}`)
