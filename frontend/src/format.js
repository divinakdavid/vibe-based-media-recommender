// "dark academia" -> "Dark Academia", "muskan,divina" -> "Muskan,Divina".
// Use it on anything that comes from the database in lower case (vibes, usernames).
export function titleCase(text) {
  if (!text) return text
  return String(text).replace(/(^|[\s\-,/])(\p{L})/gu, (_, before, letter) => before + letter.toUpperCase())
}

export const TYPE_LABELS = {
  book: 'Book',
  tv_show: 'TV Show',
  movie: 'Movie',
  podcast: 'Podcast',
  song: 'Song',
}

export const STATUS_LABELS = {
  want_to_consume: 'Want To',
  in_progress: 'In Progress',
  finished: 'Finished',
  dropped: 'Dropped',
}

export const typeLabel = t => TYPE_LABELS[t] || t

// The database stores decimal minutes: 103.5 means 1 h 43 min 30 s (not 1:43.5).
export function formatDuration(minutes) {
  if (minutes == null) return null
  const totalSeconds = Math.round(minutes * 60)
  const h = Math.floor(totalSeconds / 3600)
  const m = Math.floor((totalSeconds % 3600) / 60)
  const s = totalSeconds % 60
  if (h > 0) return `${h} h ${m} min`
  if (s === 0) return `${m} min`
  return `${m} min ${s} s`
}
