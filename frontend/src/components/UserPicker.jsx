import { getUsers } from '../api'
import { useFetch } from '../hooks'
import { titleCase } from '../format'
import { useUser } from '../UserContext'

export default function UserPicker() {
  const { data: users } = useFetch(getUsers, [])
  const { userId, setUserId } = useUser()

  return (
    <label>
      <span style={{ marginRight: '.4rem', color: 'var(--color-muted)' }}>Who Are You?</span>
      <select value={userId ?? ''} onChange={e => setUserId(e.target.value || null)}>
        <option value="">Not Signed In</option>
        {(users || []).map(u => (
          <option key={u.user_id} value={u.user_id}>{titleCase(u.username)}</option>
        ))}
      </select>
    </label>
  )
}
