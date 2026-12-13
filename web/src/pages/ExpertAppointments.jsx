import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api.js';
import './ExpertAppointments.css';

function formatDateTime(raw) {
  if (!raw) return 'Date à préciser';
  const d = new Date(raw);
  if (Number.isNaN(d.getTime())) return String(raw);
  const pad = (n) => String(n).padStart(2, '0');
  return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function normalizeAppointments(payload) {
  const list = Array.isArray(payload)
    ? payload
    : payload?.results ||
      payload?.appointments ||
      payload?.upcoming_appointments ||
      payload?.prochains_rendez_vous ||
      [];

  return list.map((item, idx) => {
    const dateVal =
      item.datetime ||
      item.date_rdv ||
      item.appointment_date ||
      item.scheduled_at ||
      item.date ||
      '';
    const claimRef =
      item.claim_number ||
      item.claim_reference ||
      item.sinistre_ref ||
      item.claim?.reference ||
      item.claim?.number ||
      (item.claim_id ? `SIN-${item.claim_id}` : '');
    const clientName =
      item.client_name ||
      item.assure_name ||
      item.insured_name ||
      [item.client?.first_name, item.client?.last_name].filter(Boolean).join(' ') ||
      [item.assure?.first_name, item.assure?.last_name].filter(Boolean).join(' ') ||
      'Client';
    const location =
      item.location ||
      item.address ||
      item.lieu ||
      item.adresse ||
      'Lieu non précisé';
    const rawStatus = String(item.status || item.statut || 'Confirmé').toLowerCase();

    let statusLabel = 'Confirmé';
    let statusKey = 'confirmed';
    if (rawStatus.includes('att') || rawStatus.includes('pend')) {
      statusLabel = 'En attente';
      statusKey = 'pending';
    } else if (rawStatus.includes('annul') || rawStatus.includes('cancel')) {
      statusLabel = 'Annulé';
      statusKey = 'cancelled';
    }

    return {
      id: item.id ?? idx,
      claimId: item.claim_id || item.claim?.id || null,
      formattedDate: formatDateTime(dateVal),
      claimRef,
      clientName,
      location,
      statusLabel,
      statusKey,
    };
  });
}

export default function ExpertAppointments() {
  const [appointments, setAppointments] = useState([]);
  const [filter, setFilter] = useState('all');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    let active = true;

    async function loadAppointments() {
      setLoading(true);
      setError('');

      try {
        const res = await api('/api/expert/appointments/');
        if (!active) return;
        setAppointments(normalizeAppointments(res));
      } catch {
        try {
          const dash = await api('/api/expert/dashboard/');
          if (!active) return;
          const fromDash = normalizeAppointments(dash);
          if (fromDash.length > 0) {
            setAppointments(fromDash);
          } else {
            const claimsRes = await api('/api/expert/claims/');
            if (!active) return;
            const claims = Array.isArray(claimsRes)
              ? claimsRes
              : claimsRes?.results || [];
            const mapped = claims
              .filter((c) => c.appointment_date || c.rdv_date || c.date_rdv)
              .map((c, i) => ({
                id: c.id ?? i,
                claimId: c.id ?? null,
                formattedDate: formatDateTime(
                  c.appointment_date || c.rdv_date || c.date_rdv
                ),
                claimRef: c.reference || c.numero || `SIN-${c.id}`,
                clientName:
                  c.assure_name ||
                  c.client_name ||
                  [c.assure?.first_name, c.assure?.last_name]
                    .filter(Boolean)
                    .join(' ') ||
                  'Assuré',
                location:
                  c.appointment_location ||
                  c.lieu_rdv ||
                  c.location ||
                  'Lieu non précisé',
                statusLabel: 'Confirmé',
                statusKey: 'confirmed',
              }));
            setAppointments(mapped);
          }
        } catch (err) {
          if (!active) return;
          setError(err.message || 'Impossible de charger les rendez-vous.');
        }
      } finally {
        if (active) setLoading(false);
      }
    }

    loadAppointments();
    return () => {
      active = false;
    };
  }, []);

  const filtered = useMemo(() => {
    if (filter === 'all') return appointments;
    return appointments.filter((a) => a.statusKey === filter);
  }, [appointments, filter]);

  return (
    <section className="appointments-page">
      <div className="appointments-header">
        <div>
          <h2 className="appointments-title">Prochains rendez-vous d&apos;expertise</h2>
          <p className="appointments-subtitle">
            Consultez vos créneaux planifiés, lieux d&apos;expertise et statuts
          </p>
        </div>

        <Link to="/expert" className="appointments-back-link">
          ← Retour au tableau de bord
        </Link>
      </div>

      <div
        className="appointments-filters"
        role="tablist"
        aria-label="Filtrer les rendez-vous"
      >
        <button
          type="button"
          className={`filter-chip ${filter === 'all' ? 'filter-chip--active' : ''}`}
          onClick={() => setFilter('all')}
        >
          Tous ({appointments.length})
        </button>
        <button
          type="button"
          className={`filter-chip ${
            filter === 'confirmed' ? 'filter-chip--active' : ''
          }`}
          onClick={() => setFilter('confirmed')}
        >
          Confirmés
        </button>
        <button
          type="button"
          className={`filter-chip ${
            filter === 'pending' ? 'filter-chip--active' : ''
          }`}
          onClick={() => setFilter('pending')}
        >
          En attente
        </button>
      </div>

      {loading && <div className="info">Chargement des rendez-vous…</div>}
      {error && <div className="error">{error}</div>}

      {!loading && !error && filtered.length === 0 && (
        <div className="appointments-empty">
          Aucun rendez-vous d&apos;expertise trouvé pour ce filtre.
        </div>
      )}

      <div className="appointments-list">
        {filtered.map((rdv) => {
          const titlePart = [rdv.claimRef, rdv.clientName].filter(Boolean).join(', ');
          return (
            <article key={rdv.id} className="appointment-card">
              <div className="appointment-main">
                <div className="appointment-headline">
                  <strong>{rdv.formattedDate}</strong>
                  {titlePart && <span> — {titlePart}</span>}
                </div>
                <div className="appointment-meta">
                  {rdv.location} ·{' '}
                  <span
                    className={`appointment-status appointment-status--${rdv.statusKey}`}
                  >
                    {rdv.statusLabel}
                  </span>
                </div>
              </div>

              {rdv.claimId && (
                <Link
                  to={`/expert/claims/${rdv.claimId}`}
                  className="appointment-link"
                >
                  Voir le dossier →
                </Link>
              )}
            </article>
          );
        })}
      </div>
    </section>
  );
}