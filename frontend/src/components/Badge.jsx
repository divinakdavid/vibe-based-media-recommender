import { typeLabel } from '../format'

export default function Badge({ type }) {
  return <span className={`badge ${type}`}>{typeLabel(type)}</span>
}
