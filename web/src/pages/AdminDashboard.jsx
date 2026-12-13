import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api.js';
import PendingExperts from '../components/PendingExperts.jsx';
import BarHistogram from '../components/BarHistogram.jsx';
import './AdminDashboard.css';

const MONTHS = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.',
];
const monthLabel = (ym) => `${MONTHS[Number(ym.slice(5, 7)) - 1]} ${ym.slice(0, 4)}`;

export default function AdminDashboard() {
  const [d, setD] = useState(null);
  const [error, setError] = useState('');

  useEffect(() => {
    api('/api/admin/dashboard/')
      .then(setD)
      .catch((e) => setError(e.message));
  }, []);

  if (error) {
    return (
      <div className="dash-error" role="alert">
        <strong>Erreur de chargement :</strong> {error}
      </div>
    );
  }

  if (!d) {
    return (
      <div className="dash-loading">
        <span className="dash-spinner" aria-hidden="true" />
        <span>Chargement des indicateurs de supervision…</span>
      </div>
    );
  }

  const statusData = (d.claims_by_status || []).map((s) => ({
    label: s.label,
    value: s.count,
  }));

  const monthData = (d.claims_by_month || []).map((m) => ({
    label: monthLabel(m.month),
    value: m.count,
  }));

  const usersData = [
    { label: 'Assurés', value: d.users.assures },
    { label: 'Experts', value: d.users.experts },
    { label: 'Admins', value: d.users.admins },
  ];

  const kpis = [
    {
      key: 'total',
      value: d.claims_total,
      label: 'Sinistres déclarés',
      hint: 'Volume global',
      tone: 'blue',
    },
    {
      key: 'processed',
      value: d.claims_processed,
      label: 'Dossiers traités',
      hint: 'Expertise clôturée',
      tone: 'green',
    },
    {
      key: 'delay',
      value: d.avg_processing_days ?? '–',
      label: 'Délai moyen (jours)',
      hint: 'Temps de traitement',
      tone: 'amber',
    },
    {
      key: 'ai-damages',
      value: d.ai_damages_detected,
      label: 'Dommages détectés (IA)',
      hint: 'Analyse automatique',
      tone: 'purple',
    },
    {
      key: 'ai-rate',
      value: `${d.ai_correction_rate} %`,
      label: 'Taux de correction IA',
      hint: 'Ajustement expert',
      tone: 'indigo',
    },
  ];

  const hasAlerts = d.claims_unassigned > 0 || d.contracts_expiring_30d > 0;

  return (
    <div className="dash-container">
      {/* En-tête de section */}
      <div className="dash-header">
        <div>
          <h1 className="dash-title">Tableau de bord</h1>
          <p className="dash-subtitle">
            Vue d’ensemble opérationnelle, activité IA et supervision des dossiers
          </p>
        </div>
        <div className="dash-header__actions">
          <PendingExperts />
        </div>
      </div>

      {/* Alertes compactes */}
      {hasAlerts && (
        <div className="dash-alerts-row">
          {d.claims_unassigned > 0 && (
            <div className="dash-alert-pill dash-alert-pill--warn">
              <div className="dash-alert-text">
                <span className="dash-alert-dot" />
                <span>
                  <strong>{d.claims_unassigned}</strong> sinistre(s) en attente d’affectation
                </span>
              </div>
              <Link to="/admin/claims" className="dash-alert-link">
                Affecter →
              </Link>
            </div>
          )}

          {d.contracts_expiring_30d > 0 && (
            <div className="dash-alert-pill dash-alert-pill--info">
              <div className="dash-alert-text">
                <span className="dash-alert-dot" />
                <span>
                  <strong>{d.contracts_expiring_30d}</strong> contrat(s) expirent sous 30 jours
                </span>
              </div>
              <Link to="/admin/contracts" className="dash-alert-link">
                Voir les contrats →
              </Link>
            </div>
          )}
        </div>
      )}

      {/* Cartes KPI */}
      <section className="dash-kpis" aria-label="Indicateurs clés">
        {kpis.map((item) => (
          <article key={item.key} className={`kpi-card kpi-card--${item.tone}`}>
            <div className="kpi-top">
              <span className="kpi-label">{item.label}</span>
              <span className="kpi-badge">{item.hint}</span>
            </div>
            <div className="kpi-value">{item.value}</div>
          </article>
        ))}
      </section>

      {/* Graphiques analytiques */}
      <section className="dash-charts-section" aria-label="Graphiques statistiques">
        <div className="dash-section-heading">
          <h2>Analyses &amp; Répartitions</h2>
          <span>Données temps réel</span>
        </div>

        <div className="dash-charts-grid">
          <div className="dash-chart-card">
            <BarHistogram
              title="Sinistres par mois"
              subtitle="Évolution mensuelle des déclarations"
              data={monthData}
              barColor="#2563eb"
            />
          </div>

          <div className="dash-chart-card">
            <BarHistogram
              title="Sinistres par statut"
              subtitle="Répartition selon l’avancement du dossier"
              data={statusData}
              barColor="#16a34a"
            />
          </div>

          <div className="dash-chart-card">
            <BarHistogram
              title="Utilisateurs"
              subtitle="Répartition des comptes sur la plateforme"
              data={usersData}
              barColor="#d97706"
            />
          </div>
        </div>
      </section>
    </div>
  );
}