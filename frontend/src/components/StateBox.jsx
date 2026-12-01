// Shows "Loading...", an error with a retry button, or an empty message.
export default function StateBox({ loading, error, empty, emptyText = 'Nothing here yet.', onRetry }) {
  if (loading) return <div className="state">Loading…</div>
  if (error) {
    return (
      <div className="state error">
        <p>Something went wrong: {error}</p>
        {onRetry && <button className="button secondary" onClick={onRetry}>Try again</button>}
      </div>
    )
  }
  if (empty) return <div className="state">{emptyText}</div>
  return null
}
