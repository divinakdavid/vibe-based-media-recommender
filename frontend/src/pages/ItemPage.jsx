import { useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { getItem, getSimilar, getTracked, markFinished, unmarkFinished } from '../api'
import { STATUS_LABELS, formatDuration, titleCase } from '../format'
import { useFetch } from '../hooks'
import { useUser } from '../UserContext'
import Badge from '../components/Badge'
import MediaCard from '../components/MediaCard'
import StateBox from '../components/StateBox'

// The facts differ by type, so one small table describes how to show each.
function facts(item) {
  const d = item.details || {}
  const rows = {
    book: [['Author', d.author], ['Pages', d.page_count], ['ISBN', d.isbn]],
    tv_show: [['Director', d.director]],
    movie: [['Director', d.director], ['Runtime', formatDuration(d.duration_minutes)]],
    podcast: [['Host', d.host]],
    song: [['Artist', d.artist], ['Length', formatDuration(d.duration_minutes)]],
  }[item.media_type] || []
  return rows.filter(([, value]) => value != null && value !== '')
}

function Episodes({ item }) {
  if (!item.episodes || item.episodes.length === 0) return null
  const isTv = item.media_type === 'tv_show'
  return (
    <>
      <h2>Episodes</h2>
      <ul className="episodes">
        {item.episodes.map(e => (
          <li key={`${e.season_number ?? 0}-${e.episode_number}`}>
            {isTv && `S${e.season_number}E${e.episode_number} · `}
            {!isTv && `#${e.episode_number} · `}
            {e.title}
            {e.duration_minutes != null && ` (${formatDuration(e.duration_minutes)})`}
          </li>
        ))}
      </ul>
    </>
  )
}

export default function ItemPage() {
  const { id } = useParams()
  const { userId } = useUser()
  const [message, setMessage] = useState(null)   // { text, error }

  const item = useFetch(() => getItem(id), [id])
  const similar = useFetch(() => getSimilar(id), [id])
  const tracked = useFetch(
    () => (userId ? getTracked(userId) : Promise.resolve([])),
    [userId, id],
  )

  const mine = (tracked.data || []).find(t => String(t.media_id) === String(id))

  async function toggleFinished() {
    setMessage(null)
    try {
      if (mine && mine.media_status === 'finished') {
        await unmarkFinished(userId, id)
        setMessage({ text: 'Removed from your finished list.' })
      } else {
        await markFinished(userId, Number(id))
        setMessage({ text: 'Marked as finished.' })
      }
      tracked.reload()
    } catch (err) {
      setMessage({ text: err.message, error: true })
    }
  }

  if (item.loading || item.error) {
    return <div className="page"><StateBox loading={item.loading} error={item.error} onRetry={item.reload} /></div>
  }
  const it = item.data

  return (
    <div className="page">
      <Link to="/" className="back">← Back To Vibes</Link>
      <div><Badge type={it.media_type} /></div>
      <h1>{it.title}</h1>
      <p style={{ color: 'var(--color-muted)' }}>{it.release_year ?? 'Year unknown'}</p>

      <div>{it.vibes.map(v => <span className="tag" key={v}>{titleCase(v)}</span>)}</div>
      {it.summary && <p style={{ marginTop: '1rem' }}>{it.summary}</p>}

      <dl className="facts">
        {facts(it).map(([label, value]) => (
          <div key={label} style={{ display: 'contents' }}>
            <dt>{label}</dt><dd>{value}</dd>
          </div>
        ))}
      </dl>

      <div className="action-row">
        {!userId && <span style={{ color: 'var(--color-muted)' }}>Choose who you are (top right) to track this.</span>}
        {userId && mine && mine.media_status !== 'finished' && (
          <span>In your list: {STATUS_LABELS[mine.media_status] || mine.media_status}</span>
        )}
        {userId && (!mine || mine.media_status === 'finished') && (
          <button className="button" onClick={toggleFinished}>
            {mine ? 'Remove From Finished' : 'Mark As Finished'}
          </button>
        )}
      </div>
      {message && <div className={`notice ${message.error ? 'error' : ''}`}>{message.text}</div>}

      <Episodes item={it} />

      <h2>If You Like This, Try…</h2>
      <p style={{ color: 'var(--color-muted)' }}>Other kinds of media that share its vibes.</p>
      <StateBox
        loading={similar.loading} error={similar.error} onRetry={similar.reload}
        empty={similar.data && similar.data.length === 0}
        emptyText="No cross-type matches for this one yet."
      />
      <div className="grid">
        {(similar.data || []).map(s => (
          <MediaCard key={s.media_id} item={s} extra={`${s.shared_tags} shared vibe${s.shared_tags === 1 ? '' : 's'}`} />
        ))}
      </div>
    </div>
  )
}
