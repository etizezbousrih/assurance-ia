import { useEffect, useState } from 'react';
import { api } from '../api.js';
import { useAuth } from '../auth.jsx';
import './AdminClaims.css';

const ROLE_LABELS = {
  assure: 'Assuré',
  expert: 'Expert',
  admin: 'Administrateur',
};

export default function AdminUsers() {
  const { user: currentUser } = useAuth();
  const [users, setUsers] = useState([]);
  const [roleFilter, setRoleFilter] = useState('');
  const [query, setQuery] = useState('');
  const [loading, setLoading] = useState(true);
  const [savingId, setSavingId] = useState(null);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');

  const loadUsers = async (searchVal = query, roleVal = roleFilter) => {
    setLoading(true);
    setError('');
    try {
      const params = new URLSearchParams();
      if (roleVal) params.set('role', roleVal);
      if (searchVal.trim()) params.set('q', searchVal.trim());

      const qs = params.toString() ? `?${params.toString()}` : '';
      const data = await api(`/api/auth/admin/users/${qs}`);
      setUsers(data.results || data);
    } catch (e) {
      setError(e.message || 'Erreur lors du chargement des utilisateurs.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadUsers(query, roleFilter);
  }, [roleFilter]);

  const handleSearch = (e) => {
    e.preventDefault();
    loadUsers(query, roleFilter);
  };

  const handleUpdateUser = async (targetId, payload, successText) => {
    setSavingId(targetId);
    setMessage('');
    setError('');
    try {
      await api(`/api/auth/admin/users/${targetId}/`, {
        method: 'PATCH',
        body: payload,
      });
      setMessage(successText);
      await loadUsers(query, roleFilter);
    } catch (e) {
      setError(e.message || 'Modification impossible.');
    } finally {
      setSavingId(null);
    }
  };

  return (
    <section className="claims-page">
      <div className="claims-header">
        <div>
          <h1>Utilisateurs &amp; Rôles</h1>
          <p className="muted">Gérer les comptes assurés, experts et administrateurs</p>
        </div>

        <form className="claims-toolbar" onSubmit={handleSearch}>
          <input
            type="text"
            className="claims-search-input"
            placeholder="Nom, e-mail, téléphone..."
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
          <select
            className="claims-select"
            value={roleFilter}
            onChange={(e) => setRoleFilter(e.target.value)}
          >
            <option value="">Tous les rôles</option>
            <option value="assure">Assurés</option>
            <option value="expert">Experts</option>
            <option value="admin">Administrateurs</option>
          </select>
          <button type="submit" className="claims-btn">
            Rechercher
          </button>
        </form>
      </div>

      {error && (
        <div className="claims-alert-error" role="alert">
          {error}
        </div>
      )}
      {message && (
        <div className="claims-alert-success" role="status">
          {message}
        </div>
      )}

      <div className="claims-table-card">
        <table className="claims-table">
          <thead>
            <tr>
              <th>Utilisateur</th>
              <th>Contact</th>
              <th>Rôle</th>
              <th>Statut</th>
              <th>Actions</th>
            </tr>
          </thead>
          <tbody>
            {loading ? (
              <tr>
                <td colSpan={5} className="claims-empty">
                  Chargement des comptes…
                </td>
              </tr>
            ) : users.length === 0 ? (
              <tr>
                <td colSpan={5} className="claims-empty">
                  Aucun utilisateur trouvé.
                </td>
              </tr>
            ) : (
              users.map((u) => {
                const isSelf = currentUser?.id === u.id;
                const fullName = `${u.first_name || ''} ${u.last_name || ''}`.trim() || 'Sans nom';

                return (
                  <tr key={u.id}>
                    <td>
                      <strong>{fullName}</strong>
                      <div className="muted claims-sub">{u.email}</div>
                    </td>
                    <td>{u.phone || <span className="muted">–</span>}</td>
                    <td>
                      <select
                        className="claims-select"
                        disabled={isSelf || savingId === u.id}
                        value={u.role}
                        onChange={(e) =>
                          handleUpdateUser(
                            u.id,
                            { role: e.target.value },
                            `Rôle mis à jour en ${ROLE_LABELS[e.target.value] || e.target.value}.`
                          )
                        }
                      >
                        <option value="assure">Assuré</option>
                        <option value="expert">Expert</option>
                        <option value="admin">Administrateur</option>
                      </select>
                    </td>
                    <td>
                      {u.is_active ? (
                        <span className="claims-badge claims-badge-assigned">Actif</span>
                      ) : (
                        <span className="claims-badge claims-badge-unassigned">Désactivé</span>
                      )}
                    </td>
                    <td>
                      <button
                        type="button"
                        className="claims-btn"
                        disabled={isSelf || savingId === u.id}
                        onClick={() =>
                          handleUpdateUser(
                            u.id,
                            { is_active: !u.is_active },
                            u.is_active ? 'Compte désactivé.' : 'Compte activé.'
                          )
                        }
                      >
                        {u.is_active ? 'Désactiver' : 'Activer'}
                      </button>
                    </td>
                  </tr>
                );
              })
            )}
          </tbody>
        </table>
      </div>
    </section>
  );
}