import { useState } from 'react';
import { NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom';
import { useAuth } from '../auth.jsx';
import './Layout.css';

const LINKS = {
  expert: [
    { to: '/expert', label: 'Tableau de bord', icon: 'dashboard' },
    { to: '/expert/appointments', label: 'Rendez-vous', icon: 'appointments' },
    { to: '/expert/assures', label: 'Assurés', icon: 'insured' },
  ],
  admin: [
    { to: '/admin', label: 'Tableau de bord', icon: 'dashboard' },
    { to: '/admin/claims', label: 'Sinistres', icon: 'claims' },
    { to: '/admin/users', label: 'Utilisateurs', icon: 'users' },
    { to: '/admin/contracts', label: 'Contrats', icon: 'contracts' },
    { to: '/admin/pricing', label: 'Tarification', icon: 'pricing' },
    { to: '/admin/journaux', label: 'Journaux', icon: 'logs' },
  ],
};

const ROLE_LABEL = {
  expert: 'Expert automobile',
  admin: 'Administrateur',
};

function NavIcon({ name }) {
  const props = {
    width: 18,
    height: 18,
    viewBox: '0 0 24 24',
    fill: 'none',
    stroke: 'currentColor',
    strokeWidth: 2,
    strokeLinecap: 'round',
    strokeLinejoin: 'round',
  };

  switch (name) {
    case 'dashboard':
      return (
        <svg {...props}>
          <rect x="3" y="3" width="7" height="7" rx="2" />
          <rect x="14" y="3" width="7" height="7" rx="2" />
          <rect x="14" y="14" width="7" height="7" rx="2" />
          <rect x="3" y="14" width="7" height="7" rx="2" />
        </svg>
      );
    case 'appointments':
      return (
        <svg {...props}>
          <rect x="3" y="4" width="18" height="18" rx="2" ry="2" />
          <line x1="16" y1="2" x2="16" y2="6" />
          <line x1="8" y1="2" x2="8" y2="6" />
          <line x1="3" y1="10" x2="21" y2="10" />
        </svg>
      );
    case 'insured':
      return (
        <svg {...props}>
          <path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2" />
          <circle cx="9" cy="7" r="4" />
          <path d="M22 21v-2a4 4 0 0 0-3-3.87" />
          <path d="M16 3.13a4 4 0 0 1 0 7.75" />
        </svg>
      );
    case 'claims':
      return (
        <svg {...props}>
          <path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z" />
          <polyline points="14 2 14 8 20 8" />
          <line x1="12" y1="18" x2="12" y2="12" />
          <line x1="9" y1="15" x2="15" y2="15" />
        </svg>
      );
    case 'users':
      return (
        <svg {...props}>
          <path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2" />
          <circle cx="9" cy="7" r="4" />
          <path d="M23 21v-2a4 4 0 0 0-3-3.87" />
          <path d="M16 3.13a4 4 0 0 1 0 7.75" />
        </svg>
      );
    case 'contracts':
      return (
        <svg {...props}>
          <path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z" />
          <polyline points="9 12 11 14 15 10" />
        </svg>
      );
    case 'pricing':
      return (
        <svg {...props}>
          <line x1="12" y1="1" x2="12" y2="23" />
          <path d="M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6" />
        </svg>
      );
    case 'logs':
      return (
        <svg {...props}>
          <polyline points="22 12 18 12 15 21 9 3 6 12 2 12" />
        </svg>
      );
    default:
      return null;
  }
}

export default function Layout() {
  const { user, signOut } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [mobileOpen, setMobileOpen] = useState(false);

  function logout() {
    signOut();
    navigate('/login');
  }

  function goToProfile() {
    setMobileOpen(false);
    const profilePath = user?.role === 'admin' ? '/admin/profil' : '/expert/profil';
    navigate(profilePath);
  }

  const navItems = LINKS[user?.role] || [];
  const fullName = `${user?.first_name || ''} ${user?.last_name || ''}`.trim();
  const displayName = fullName || user?.email || 'Expert Automobile';
  const initials =
    `${user?.first_name?.[0] || ''}${user?.last_name?.[0] || ''}`.toUpperCase() ||
    (user?.email?.[0] || 'E').toUpperCase();

  const isProfilePage = location.pathname.endsWith('/profil');
  const currentNav =
    navItems.find((item) =>
      item.to === '/admin' || item.to === '/expert'
        ? location.pathname === item.to
        : location.pathname.startsWith(item.to)
    ) || (isProfilePage ? { label: 'Mon profil' } : navItems[0]);

  return (
    <div className="shell-modern">
      <div className="shell-bg-car" aria-hidden="true" />
      <div className="shell-bg-overlay" aria-hidden="true" />

      {mobileOpen && (
        <div
          className="sidebar-backdrop"
          onClick={() => setMobileOpen(false)}
          aria-hidden="true"
        />
      )}

      <aside className={`sidebar-modern ${mobileOpen ? 'is-open' : ''}`}>
        <div className="brand-modern">
          <div className="brand-logo-ring">
            <div className="brand-logo">
              <svg
                width="20"
                height="20"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="2.1"
                strokeLinecap="round"
                strokeLinejoin="round"
              >
                <path d="M19 17h2c.6 0 1-.4 1-1v-3c0-.9-.7-1.7-1.5-1.9C18.7 10.6 16 10 16 10s-1.3-1.4-2.2-2.3c-.5-.4-1.1-.7-1.8-.7H5c-.6 0-1.1.4-1.4.9l-1.4 2.9A3.7 3.7 0 0 0 2 12v4c0 .6.4 1 1 1h2" />
                <circle cx="7" cy="17" r="2" />
                <path d="M9 17h6" />
                <circle cx="17" cy="17" r="2" />
              </svg>
            </div>
          </div>

          <div className="brand-identity">
            <div className="brand-title">{displayName}</div>
            <div className="brand-role-pill">
              <span className="brand-role-dot" />
              <span>{ROLE_LABEL[user?.role] || user?.role || 'Expert automobile'}</span>
            </div>
          </div>
        </div>

        <div className="brand-app-tag">ASSURANCE IA · PORTAIL PRO</div>

        <div className="nav-section-label">Navigation</div>
        <nav className="nav-modern">
          {navItems.map((l) => (
            <NavLink
              key={l.to}
              to={l.to}
              end={l.to === '/admin' || l.to === '/expert'}
              className={({ isActive }) =>
                `nav-item-modern ${isActive ? 'active' : ''}`
              }
              onClick={() => setMobileOpen(false)}
            >
              <span className="nav-icon">
                <NavIcon name={l.icon} />
              </span>
              <span>{l.label}</span>
              <span className="nav-chevron" aria-hidden="true">›</span>
            </NavLink>
          ))}
        </nav>

        <div className="user-card-modern">
          <button
            type="button"
            className="user-profile-trigger"
            onClick={goToProfile}
            title="Modifier mes coordonnées"
          >
            <div className="user-avatar-modern" aria-hidden="true">
              {initials}
            </div>
            <div className="user-details-modern">
              <div className="user-name-modern">{displayName}</div>
              {user?.email && (
                <div className="user-email-modern">{user.email}</div>
              )}
              <div className="user-edit-hint">Modifier mes coordonnées →</div>
            </div>
          </button>

          <button type="button" className="btn-logout-modern" onClick={logout}>
            <svg
              width="16"
              height="16"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              strokeWidth="2"
              strokeLinecap="round"
              strokeLinejoin="round"
            >
              <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4" />
              <polyline points="16 17 21 12 16 7" />
              <line x1="21" y1="12" x2="9" y2="12" />
            </svg>
            <span>Se déconnecter</span>
          </button>
        </div>
      </aside>

      <div className="main-wrapper">
        <header className="topbar-modern">
          <div className="topbar-left">
            <button
              type="button"
              className="mobile-menu-btn"
              onClick={() => setMobileOpen((prev) => !prev)}
              aria-label="Ouvrir le menu"
            >
              ☰
            </button>
            <div>
              <span className="topbar-kicker">
                Espace {ROLE_LABEL[user?.role] || 'Gestion'}
              </span>
              <h2 className="topbar-title">{currentNav?.label || 'Assurance IA'}</h2>
            </div>
          </div>

          <div className="topbar-right">
            <span className="status-chip">
              <span className="status-dot" />
              Plateforme active
            </span>
          </div>
        </header>

        <main className="content-modern">
          <div className="content-surface">
            <Outlet />
          </div>
        </main>
      </div>
    </div>
  );
}