import { Link } from 'react-router-dom'
import { titleCase } from '../format'
import Badge from './Badge'

// One item in a grid. `extra` is an optional line like "2 shared vibes".
export default function MediaCard({ item, extra }) {
  return (
    <Link to={`/media/${item.media_id}`} className="card">
      <Badge type={item.media_type} />
      <h3>{item.title}</h3>
      <div className="meta">
        {/* undefined = this endpoint doesn't send a year; null = the database doesn't know it */}
        {item.release_year !== undefined && (item.release_year ?? 'Year unknown')}
        {item.release_year !== undefined && extra && ' · '}
        {extra}
      </div>
      {item.vibes && item.vibes.map(v => <span className="tag" key={v}>{titleCase(v)}</span>)}
    </Link>
  )
}
