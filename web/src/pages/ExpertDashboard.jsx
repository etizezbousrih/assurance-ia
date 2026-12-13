import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api.js';
import { fmtDateTime } from '../format.js';

const money = (n) => `${Number(n).toLocaleString('fr-FR')} DT`;
const STATUS_OPTIONS = [
  ['', 'Tous les statuts'],
  ['attente_expertise', "En attente d'expertise"],
  ['expertise', 'Expertise'],
  ['validation', 'Validation'],
  ['indemnisation', 'Indemnisation'],
];

export default function ExpertDashboard() {
  const [stats, setStats] = useState(null);
  const [claims, setClaims] = useState([]);
  const [status, setStatus] = useState('');
  const [q, setQ] = useState('');
  const [error, setError] = useState('');

  // Profil et coordonnées de l'expert
  const [profile, setProfile] = useState(null);
  const [firstName, setFirstName] = useState('');
  const [lastName, setLastName] = useState('');
  const [phone, setPhone] = useState('');
  const [savingProfile, setSavingProfile] = useState(false);
  const [profileMessage, setProfileMessage] = useState('');
  const [profileError, setProfileError] = useState('');

  useEffect(() => {
    api('/api/expert/dashboard/')
      .then(setStats)
      .catch((e) => setError(e.message));
  }, []);

  useEffect(() => {
    api('/api/auth/me/')
      .then((me) => {
        setProfile(me);
        setFirstName(me?.first_name || '');
        setLastName(me?.last_name || '');
        setPhone(me?.phone || '');
      })
      .catch((e) => setProfileError(e.message));
  }, []);

  useEffect(() => {
    const timer = setTimeout(() => {
      const params = new URLSearchParams();
      if (status) params.set('status', status);
      if (q.trim()) params.set('q', q.trim());
      api(`/api/expert/claims/?${params}`)
        .then(setClaims)
        .catch((e) => setError(e.message));
    }, 300);
    return () => clearTimeout(timer);
  }, [status, q]);

  async function handleSaveProfile(e) {
    e.preventDefault();
    setSavingProfile(true);
    setProfileMessage('');
    setProfileError('');

    try {
      const updated = await api('/api/auth/me/', {
        method: 'PATCH',
        body: JSON.stringify({
          first_name: firstName.trim(),
          last_name: lastName.trim(),
          phone: phone.trim(),
        }),
      });
      setProfile(updated);
      setFirstName(updated?.first_name || '');
      setLastName(updated?.last_name || '');
      setPhone(updated?.phone || '');
      setProfileMessage('Vos coordonnées ont été mises à jour.');
    } catch (err) {
      setProfileError(err.message || 'Erreur lors de la mise à jour.');
    } finally {
      setSavingProfile(false);
    }
  }

  const expertFullName = [profile?.first_name, profile?.last_name]
    .filter(Boolean)
    .join(' ')
    .trim();

  return (
    <>
      <h1>Tableau de bord</h1>
      <p className="muted">
        {expertFullName
          ? `Bienvenue, ${expertFullName} — Vos dossiers d'expertise`
          : "Vos dossiers d'expertise"}
      </p>
      {error && <div className="error">{error}</div>}

      {stats && (
        <div className="grid">
          <div className="stat">
            <div className="value">{stats.total}</div>
            <div className="label">Dossiers affectés</div>
          </div>
          <div className="stat warn">
            <div className="value">{stats.pending}</div>
            <div className="label">En attente d'expertise</div>
          </div>
          <div className="stat purple">
            <div className="value">{stats.in_expertise}</div>
            <div className="label">En cours d'expertise</div>
          </div>
          <div className="stat ok">
            <div className="value">{stats.validated}</div>
            <div className="label">Validés</div>
          </div>
        </div>
      )}

      <div className="two-col">
        <div className="panel" style={{ gridColumn: 'span 2' }}>
          <h2>Mes sinistres</h2>
          <div className="toolbar">
            <input
              placeholder="Rechercher (SIN-2026-0002, nom, immatriculation)"
              value={q}
              onChange={(e) => setQ(e.target.value)}
            />
            <select value={status} onChange={(e) => setStatus(e.target.value)}>
              {STATUS_OPTIONS.map(([v, l]) => (
                <option key={v} value={v}>
                  {l}
                </option>
              ))}
            </select>
          </div>
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>N° sinistre</th>
                  <th>Assuré</th>
                  <th>Véhicule</th>
                  <th>Type de choc</th>
                  <th>Statut</th>
                  <th>Dommages à valider</th>
                  <th>Estimation</th>
                </tr>
              </thead>
              <tbody>
                {claims.map((c) => (
                  <tr key={c.id}>
                    <td>
                      <Link className="link" to={`/expert/claims/${c.id}`}>
                        {c.number}
                      </Link>
                    </td>
                    <td>{c.insured_name}</td>
                    <td>{c.vehicle_label}</td>
                    <td>{c.collision_type}</td>
                    <td>
                      <span className={`badge ${c.status}`}>{c.status_label}</span>
                    </td>
                    <td>
                      {c.pending_damages} / {c.damages_count}
                    </td>
                    <td>
                      {c.estimate_range.max > 0
                        ? `${money(c.estimate_range.min)} – ${money(c.estimate_range.max)}`
                        : '–'}
                    </td>
                  </tr>
                ))}
                {claims.length === 0 && (
                  <tr>
                    <td colSpan="7" className="muted">
                      Aucun dossier.
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        </div>
      </div>

      {stats && (
        <div className="panel">
          <h2>Prochains rendez-vous d'expertise</h2>
          {stats.upcoming_appointments.length === 0 && (
            <div className="muted">Aucun rendez-vous prévu.</div>
          )}
          {stats.upcoming_appointments.map((a) => (
            <div className="appt" key={a.id}>
              <strong>{fmtDateTime(a.scheduled_at)}</strong> — {a.claim_number}, {a.insured_name}
              <div className="muted">
                {a.location} · {a.status_label}
              </div>
            </div>
          ))}
        </div>
      )}

     
       
       

       
      
    </>
  );
}