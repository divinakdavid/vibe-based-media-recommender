import { getGroups } from '../api'
import { titleCase } from '../format'
import { useFetch } from '../hooks'
import Badge from '../components/Badge'
import StateBox from '../components/StateBox'

export default function Groups() {
  const groups = useFetch(getGroups, [])

  // The API returns one row per (group, item). Gather them by group name.
  const byGroup = {}
  for (const row of groups.data || []) {
    byGroup[row.group_name] ??= { createdBy: row.created_by, items: [] }
    byGroup[row.group_name].items.push(row)
  }

  return (
    <div className="page">
      <h1>Groups</h1>
      <p style={{ color: 'var(--color-muted)' }}>What each group recommends.</p>
      <StateBox
        loading={groups.loading} error={groups.error} onRetry={groups.reload}
        empty={groups.data && groups.data.length === 0} emptyText="No group recommendations yet."
      />
      {Object.entries(byGroup).map(([name, g]) => (
        <section key={name}>
          <h2>{name}</h2>
          <p style={{ color: 'var(--color-muted)' }}>Created By {titleCase(g.createdBy)}</p>
          <ul>
            {g.items.map(i => (
              <li key={i.title} style={{ marginBottom: '.3rem' }}>
                <Badge type={i.media_type} /> {i.title}
              </li>
            ))}
          </ul>
        </section>
      ))}
    </div>
  )
}
