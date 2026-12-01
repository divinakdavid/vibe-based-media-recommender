import { useState } from 'react'
import { getMedia, getVibes } from '../api'
import { TYPE_LABELS, titleCase } from '../format'
import { useDebounced, useFetch } from '../hooks'
import MediaCard from '../components/MediaCard'
import StateBox from '../components/StateBox'

export default function Discover() {
  const [selected, setSelected] = useState([])   // vibe names, e.g. ['cozy', 'mystery']
  const [type, setType] = useState('')
  const [search, setSearch] = useState('')
  const q = useDebounced(search)                 // wait until typing pauses

  const vibes = useFetch(getVibes, [])
  const media = useFetch(
    () => getMedia({ vibes: selected, type, q }),
    [selected.join('|'), type, q],               // re-run when any filter changes
  )

  function toggleVibe(name) {
    setSelected(sel => sel.includes(name) ? sel.filter(v => v !== name) : [...sel, name])
  }

  return (
    <div className="page">
      <div className="hero">
        <div className="hero-text">
          <h1>What's Your Vibe?</h1>
          <p className="hero-sub">Track your media and discover more with the same vibe!</p>
          <p style={{ color: 'var(--color-muted)' }}>
            Pick one or more vibes. Books, shows, movies, podcasts and songs that match show up together.
          </p>
        </div>
        {/* Optional artwork: export a PNG from your slides, save it as frontend/public/hero-art.png.
            If the file doesn't exist this image just hides itself. */}
        <img
          className="hero-art" src="/hero-art.png" alt=""
          onError={e => { e.currentTarget.style.display = 'none' }}
        />
      </div>

      <StateBox loading={vibes.loading} error={vibes.error} onRetry={vibes.reload} />
      <div className="chips">
        {(vibes.data || []).map(v => (
          <button
            key={v.tag_id}
            className={`chip ${selected.includes(v.name) ? 'selected' : ''}`}
            onClick={() => toggleVibe(v.name)}
          >
            {titleCase(v.name)}<small>{v.item_count}</small>
          </button>
        ))}
        {selected.length > 0 && (
          <button className="chip" onClick={() => setSelected([])}>Clear</button>
        )}
      </div>

      <div className="toolbar">
        <input
          type="search" placeholder="Search By Title…" value={search}
          onChange={e => setSearch(e.target.value)}
        />
        <select value={type} onChange={e => setType(e.target.value)}>
          <option value="">All Types</option>
          {Object.entries(TYPE_LABELS).map(([value, label]) => (
            <option key={value} value={value}>{label}</option>
          ))}
        </select>
      </div>

      <StateBox
        loading={media.loading} error={media.error} onRetry={media.reload}
        empty={media.data && media.data.length === 0}
        emptyText="No matches. Try fewer vibes or a different search."
      />
      <div className="grid">
        {(media.data || []).map(item => (
          <MediaCard
            key={item.media_id} item={item}
            extra={selected.length > 0 ? `${item.matched} of ${selected.length} ${selected.length === 1 ? 'Vibe' : 'Vibes'}` : null}
          />
        ))}
      </div>
    </div>
  )
}
