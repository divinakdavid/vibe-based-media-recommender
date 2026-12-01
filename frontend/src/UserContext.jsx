import { createContext, useContext, useState } from 'react'

// "Who are you?" -- there is no real login. We remember the chosen user id.
const UserContext = createContext({ userId: null, setUserId: () => {} })

function readSaved() {
  try { return localStorage.getItem('userId') } catch { return null }
}

export function UserProvider({ children }) {
  const [userId, setUserIdState] = useState(readSaved())

  function setUserId(id) {
    setUserIdState(id)
    try {
      if (id) localStorage.setItem('userId', id)
      else localStorage.removeItem('userId')
    } catch { /* private mode: just don't remember */ }
  }

  return <UserContext.Provider value={{ userId, setUserId }}>{children}</UserContext.Provider>
}

export const useUser = () => useContext(UserContext)
