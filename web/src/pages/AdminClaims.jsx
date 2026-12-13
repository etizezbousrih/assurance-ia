import { useEffect, useState } from 'react';
import { api } from '../api.js';
import './AdminClaims.css';

export default function AdminClaims({ onlyUnassignedInitial = false }) {
  const [claims, setClaims] = useState([]);
  const [experts, setExperts] = useState([]);
  const [selectedExpert, setSelectedExpert] = useState({});
  const [unassignedOnly, setUnassignedOnly] = useState(onlyUnassignedInitial);
  const [query, setQuery] = useState('');
  const [loading, setLoading] = useState(true);
  const [loadingId, setLoadingId] = useState(null);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');

  const loadData = async (searchValue = query, onlyUnassignedValue = unassignedOnly) => {
    setError('');
    setLoading(true);
    try {
      const params = new URLSearchParams();
      if (onlyUnassignedValue) params.set('unassigned', 'true');
      if (searchValue.trim()) params.set('q', searchValue.trim());

      const qs = params.toString() ? `?${params.toString()}` : '';
      const [claimsData, expertsData] = await Promise.all([
        api(`/api/admin/claims/${qs}`),
        api('/api/admin/experts/'),
      ]);

      const claimList = claimsData.results || claimsData;
      const expertList = expertsData.results || expertsData;

      setClaims(claimList);
      setExperts(expertList);

      const initialSel = {};
      for (const c of claimList) {
        initialSel[c.id] = c.expert?.id ?? c.expert ?? (expertList[0]?.id || '');
      }
      setSelectedExpert(initialSel);
    } catch (e) {
      setError(e.message || 'Erreur de chargement');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadData(query, unassignedOnly);
  }, [unassignedOnly]);

  const handleSearch = (e) => {
    e.preventDefault();
    loadData(query, unassignedOnly);
  };

  const handleAssign = async (claimId) => {
    const expertId = selectedExpert[claimId];
    if (!expertId) return;

    setLoadingId(claimId);
    setMessage('');
    setError('');
    try {
      await api(`/api/admin/claims/${claimId}/assign/`, {
        method: 'POST',
        body: { expert: Number(expertId) },
      });
      setMessage('Expert affecté au sinistre avec succès.');
      await loadData(query, unassignedOnly);
    } catch (e) {
      setError(e.message || "Impossible d'affecter l'expert.");
    } finally {
      setLoadingId(null);
    }
  };

  const formatInsuredAndVehicle = (c) => {
    const insured = c.insured_name || c.owner_name || c.user_name || '';
    const plate = c.vehicle_plate || c.vehicle?.plate_number || '';
    const company =
      c.insurance_company_display ||
      c.vehicle?.insurance_company_display ||
      c.insurance_company ||
      c.vehicle?.insurance_company ||
      '';
    const agency = c.insurance_agency || c.vehicle?.insurance_agency || '';

    const mainPart = [insured, plate].filter(Boolean).join(' — ');
    const insurerPart = [company, agency].filter(Boolean).join(' · ');

    if (!mainPart && !insurerPart) {
      return <span className="muted">–</span>;
    }

    return (
      <div>
        <div>{mainPart || <span className="muted">–</span>}</div>
        {insurerPart && <div className="muted claims-sub">{insurerPart}</div>}
      </div>
    );
  };

  return (
    <section className="claims-page">
      <div className="claims-header">
        <div>
          <h1>Sinistres &amp; Affectations</h1>
          <p className="muted">Affecter les dossiers déclarés aux experts approuvés</p>
        </div>

        <form className="claims-toolbar" onSubmit={handleSearch}>
          <input
            type="text"
            className="claims-search-input"
            placeholder="N° sinistre, assuré, plaque..."
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
          <button type="submit" className="claims-btn">
            Rechercher
          </button>
          <label className="claims-checkbox">
            <input
              type="checkbox"
              checked={unassignedOnly}
              onChange={(e) => setUnassignedOnly(e.target.checked)}
            />
            Sans expert uniquement
          </label>
        </form>
      </div>

      {error && <div className="claims-alert-error" role="alert">{error}</div>}
      {message && <div className="claims-alert-success" role="status">{message}</div>}

      <div className="claims-table-card">
        <table className="claims-table">
          <thead>
            <tr>
              <th>N° Dossier</th>
              <th>Assuré / Véhicule</th>
              <th>Statut</th>
              <th>Expert actuel</th>
              <th>Affecter un expert</th>
            </tr>
          </thead>
          <tbody>
            {loading ? (
              <tr>
                <td colSpan={5} className="claims-empty">
                  Chargement des dossiers…
                </td>
              </tr>
            ) : claims.length === 0 ? (
              <tr>
                <td colSpan={5} className="claims-empty">
                  Aucun sinistre trouvé.
                </td>
              </tr>
            ) : (
              claims.map((c) => {
                const currentExpertName = c.expert_name || c.expert?.name || '';
                return (
                  <tr key={c.id}>
                    <td>
                      <strong>{c.number || `#${c.id}`}</strong>
                    </td>
                    <td>{formatInsuredAndVehicle(c)}</td>
                    <td>
                      <span className="claims-badge">{c.status_label || c.status}</span>
                    </td>
                    <td>
                      {currentExpertName ? (
                        <span className="claims-badge claims-badge-assigned">
                          {currentExpertName}
                        </span>
                      ) : (
                        <span className="claims-badge claims-badge-unassigned">
                          Non affecté
                        </span>
                      )}
                    </td>
                    <td>
                      <div className="claims-assign-group">
                        <select
                          className="claims-select"
                          value={selectedExpert[c.id] || ''}
                          onChange={(e) =>
                            setSelectedExpert((prev) => ({ ...prev, [c.id]: e.target.value }))
                          }
                        >
                          <option value="">-- Choisir un expert --</option>
                          {experts.map((exp) => (
                            <option key={exp.id} value={exp.id}>
                              {exp.name} ({exp.total} dossier(s))
                            </option>
                          ))}
                        </select>
                        <button
                          type="button"
                          className="claims-btn claims-btn-assign"
                          disabled={!selectedExpert[c.id] || loadingId === c.id}
                          onClick={() => handleAssign(c.id)}
                        >
                          {loadingId === c.id ? 'Affectation...' : 'Affecter'}
                        </button>
                      </div>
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