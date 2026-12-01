import { BrowserRouter, NavLink, Link, Route, Routes } from 'react-router-dom'
import { UserProvider } from './UserContext'
import UserPicker from './components/UserPicker'
import Discover from './pages/Discover'
import Groups from './pages/Groups'
import ItemPage from './pages/ItemPage'
import MyList from './pages/MyList'

function Header() {
  return (
    <header className="header">
      <div className="header-inner">
        <Link to="/" className="brand">Vibe Media Tracker</Link>
        <nav className="nav">
          <NavLink to="/" end>Discover</NavLink>
          <NavLink to="/me">My List</NavLink>
          <NavLink to="/groups">Groups</NavLink>
        </nav>
        <UserPicker />
      </div>
    </header>
  )
}

export default function App() {
  return (
    <UserProvider>
      <BrowserRouter>
        <Header />
        <Routes>
          <Route path="/" element={<Discover />} />
          <Route path="/media/:id" element={<ItemPage />} />
          <Route path="/me" element={<MyList />} />
          <Route path="/groups" element={<Groups />} />
          <Route path="*" element={<div className="page"><h1>Page not found</h1><Link to="/">Back home</Link></div>} />
        </Routes>
      </BrowserRouter>
    </UserProvider>
  )
}
