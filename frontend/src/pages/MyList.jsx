import { getFriendsPicks, getRecommendations, getTracked } from '../api'
import { STATUS_LABELS, titleCase } from '../format'
import { useFetch } from '../hooks'
import { useUser } from '../UserContext'
import MediaCard from '../components/MediaCard'
import StateBox from '../components/StateBox'

const STATUS_ORDER = ['in_progress', 'want_to_consume', 'finished', 'dropped']

function Section({ title, hint, fetched, emptyText, children }) {
  return (
    <>
      <h2>{title}</h2>
      {hint && <p style={{ color: 'var(--color-muted)' }}>{hint}</p>}
      <StateBox
        loading={fetched.loading} error={fetched.error} onRetry={fetched.reload}
        empty={fetched.data && fetched.data.length === 0} emptyText={emptyText}
      />
      <div className="grid">{children}</div>
    </>
  )
}

export default function MyList() {
  const { userId } = useUser()
  const tracked = useFetch(() => getTracked(userId), [userId])
  const recs = useFetch(() => getRecommendations(userId), [userId])
  const friends = useFetch(() => getFriendsPicks(userId), [userId])

  if (!userId) {
    return (
      <div className="page">
        <h1>My List</h1>
        <StateBox empty emptyText="Pick who you are (top right) to see your list and recommendations." />
      </div>
    )
  }

  const byStatus = STATUS_ORDER
    .map(s => [s, (tracked.data || []).filter(t => t.media_status === s)])
    .filter(([, items]) => items.length > 0)

  return (
    <div className="page">
      <h1>My List</h1>

      <Section title="Tracked" fetched={tracked} emptyText="You aren't tracking anything yet. Open an item and mark it finished.">
        {byStatus.flatMap(([status, items]) =>
          items.map(t => <MediaCard key={t.media_id} item={t} extra={STATUS_LABELS[status]} />),
        )}
      </Section>

      <Section
        title="Because Of What You Finished"
        hint="Things you haven't tracked that share vibes with what you've finished."
        fetched={recs} emptyText="Finish something to get recommendations."
      >
        {(recs.data || []).map(r => (
          <MediaCard key={r.media_id} item={r} extra={`${r.matching_tags} matching vibe${r.matching_tags === 1 ? '' : 's'}`} />
        ))}
      </Section>

      <Section
        title="From People You Follow"
        hint="Finished by your friends, not yet in your list."
        fetched={friends} emptyText="Nothing new from your friends."
      >
        {(friends.data || []).map(f => (
          <MediaCard key={f.media_id} item={f} extra={`Finished By ${titleCase(f.recommended_by)}`} />
        ))}
      </Section>
    </div>
  )
}
