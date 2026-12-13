import { useEffect, useState } from 'react';
import { api } from '../api.js';
import './AdminContracts.css';

const FORMULA_OPTIONS = [
  { value: 'tous_risques', label: 'Tous risques' },
  { value: 'intermediaire', label: 'Tiers + vol et incendie' },
  { value: 'tiers', label: 'Responsabilité civile (tiers)' },
];

function formatVehicleLabel(v) {
  const name = [v.brand, v.model].filter(Boolean).join(' ').trim();
  const plate = v.plate_number ? `[${v.plate_number}]` : '';
  const ins = [v.insurance_company, v.insurance_agency].filter(Boolean).join(' - ');
  return [`#${v.id}`, name || 'Véhicule', plate, ins ? `(${ins})` : '']
    .filter(Boolean)
    .join(' ');
}

function getInsuredDisplayName(ins) {
  if (!ins) return '';
  return `${ins.first_name || ''} ${ins.last_name || ''}`.trim() || ins.full_name || ins.email;
}

function getInitials(name) {
  const parts = (name || '').trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return 'AS';
  if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
  return `${parts[0][0]}${parts[parts.length - 1][0]}`.toUpperCase();
}

export default function AdminContracts() {
  const [insureds, setInsureds] = useState([]);
  const [selectedInsured, setSelectedInsured] = useState(null);
  const [contracts, setContracts] = useState([]);
  const [query, setQuery] = useState('');
  const [loadingInsureds, setLoadingInsureds] = useState(true);
  const [loadingContracts, setLoadingContracts] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');

  // Champs du formulaire de création
  const [vehicleId, setVehicleId] = useState('');
  const [formula, setFormula] = useState('tous_risques');
  const [guarantees, setGuarantees] = useState('');
  const [premium, setPremium] = useState('');
  const [startDate, setStartDate] = useState('');
  const [endDate, setEndDate] = useState('');

  // État pour la modification d'un contrat existant
  const [editingContractId, setEditingContractId] = useState(null);
  const [editForm, setEditForm] = useState({
    vehicle: '',
    formula: 'tous_risques',
    guarantees: '',
    premium: '',
    start_date: '',
    end_date: '',
  });
  const [updatingContract, setUpdatingContract] = useState(false);

  const loadContractsForInsured = async (insuredId) => {
    if (!insuredId) return;
    setLoadingContracts(true);
    setError('');
    try {
      const data = await api(`/api/contracts/admin/contracts/?holder_id=${insuredId}`);
      setContracts(data.results || data);
    } catch (e) {
      setError(e.message || 'Erreur lors du chargement des contrats.');
    } finally {
      setLoadingContracts(false);
    }
  };

  const applySelectedInsured = (insured) => {
    setSelectedInsured(insured);
    setEditingContractId(null);
    const listVehicles = insured?.vehicles || [];
    setVehicleId(listVehicles.length > 0 ? String(listVehicles[0].id) : '');
    loadContractsForInsured(insured.id);
  };

  const handleSelectInsured = (insured) => {
    setMessage('');
    applySelectedInsured(insured);
  };

  const loadInsureds = async (searchVal = query, autoSelectFirst = false) => {
    setLoadingInsureds(true);
    setError('');
    try {
      const qs = searchVal.trim() ? `?q=${encodeURIComponent(searchVal.trim())}` : '';
      const data = await api(`/api/contracts/admin/contracts/insureds/${qs}`);
      const list = data.results || data;
      setInsureds(list);

      if (selectedInsured) {
        const refreshed = list.find((item) => item.id === selectedInsured.id);
        if (refreshed) {
          setSelectedInsured(refreshed);
          const refreshedVehicles = refreshed.vehicles || [];
          if (!refreshedVehicles.some((v) => String(v.id) === String(vehicleId))) {
            setVehicleId(refreshedVehicles.length > 0 ? String(refreshedVehicles[0].id) : '');
          }
        }
      } else if (autoSelectFirst && list.length > 0) {
        applySelectedInsured(list[0]);
      } else if (list.length === 0) {
        setSelectedInsured(null);
        setVehicleId('');
        setContracts([]);
      }
    } catch (e) {
      setError(e.message || 'Erreur lors du chargement des assurés.');
    } finally {
      setLoadingInsureds(false);
    }
  };

  useEffect(() => {
    loadInsureds('', true);
  }, []);

  const handleSearch = (e) => {
    e.preventDefault();
    loadInsureds(query, false);
  };

  const handleCreateContract = async (e) => {
    e.preventDefault();
    if (!selectedInsured) return;
    if (!vehicleId) {
      setError("Cet assuré n'a aucun véhicule enregistré pour rattacher le contrat.");
      return;
    }

    setSaving(true);
    setError('');
    setMessage('');

    const insuredName = getInsuredDisplayName(selectedInsured);

    try {
      await api('/api/contracts/admin/contracts/', {
        method: 'POST',
        body: {
          holder_id: selectedInsured.id,
          vehicle: Number(vehicleId),
          formula,
          guarantees: guarantees.trim(),
          premium: premium !== '' ? Number(premium) : undefined,
          start_date: startDate,
          end_date: endDate,
        },
      });

      setGuarantees('');
      setPremium('');
      setStartDate('');
      setEndDate('');
      setMessage(`Contrat créé pour ${insuredName} (ID #${selectedInsured.id}).`);
      await Promise.all([
        loadContractsForInsured(selectedInsured.id),
        loadInsureds(query, false),
      ]);
    } catch (e) {
      setError(e.message || 'Impossible de créer le contrat.');
    } finally {
      setSaving(false);
    }
  };

  const startEditingContract = (c) => {
    setError('');
    setMessage('');
    setEditingContractId(c.id);
    setEditForm({
      vehicle: c.vehicle != null ? String(c.vehicle) : '',
      formula: c.formula || 'tous_risques',
      guarantees: c.guarantees || '',
      premium: c.premium != null ? String(c.premium) : '',
      start_date: c.start_date || '',
      end_date: c.end_date || '',
    });
  };

  const cancelEditingContract = () => {
    setEditingContractId(null);
  };

  const handleUpdateContract = async (e, contractId) => {
    e.preventDefault();
    if (!selectedInsured) return;

    setUpdatingContract(true);
    setError('');
    setMessage('');

    const insuredName = getInsuredDisplayName(selectedInsured);

    try {
      const payload = {
        formula: editForm.formula,
        guarantees: editForm.guarantees.trim(),
        start_date: editForm.start_date,
        end_date: editForm.end_date,
      };
      if (editForm.vehicle !== '') {
        payload.vehicle = Number(editForm.vehicle);
      }
      if (editForm.premium !== '') {
        payload.premium = Number(editForm.premium);
      }

      await api(`/api/contracts/admin/contracts/${contractId}/`, {
        method: 'PATCH',
        body: payload,
      });

      setEditingContractId(null);
      setMessage(`Contrat #${contractId} mis à jour pour ${insuredName}.`);
      await loadContractsForInsured(selectedInsured.id);
    } catch (err) {
      setError(err.message || 'Impossible de modifier le contrat.');
    } finally {
      setUpdatingContract(false);
    }
  };

  const insuredVehicles = selectedInsured?.vehicles || [];
  const selectedName = getInsuredDisplayName(selectedInsured);

  return (
    <section className="ctr-page">
      <div className="ctr-header">
        <div>
          <h1 className="ctr-title">Contrats des Assurés</h1>
          <p className="ctr-subtitle">
            Sélectionnez un assuré pour consulter ses véhicules, gérer ses contrats ou en créer un nouveau
          </p>
        </div>

        <form className="ctr-search-form" onSubmit={handleSearch}>
          <input
            type="text"
            className="ctr-input"
            placeholder="Nom, prénom, e-mail..."
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
          <button type="submit" className="ctr-btn ctr-btn--primary">
            Rechercher
          </button>
        </form>
      </div>

      {error && (
        <div className="ctr-alert ctr-alert--error" role="alert">
          {error}
        </div>
      )}
      {message && (
        <div className="ctr-alert ctr-alert--success" role="status">
          {message}
        </div>
      )}

      <div className="ctr-layout">
        {/* Colonne gauche : Assurés */}
        <aside className="ctr-card ctr-insureds-card" aria-label="Liste des assurés">
          <div className="ctr-card-head">
            <h2>Assurés</h2>
            <span className="ctr-count-pill">{insureds.length}</span>
          </div>

          <div className="ctr-insured-list">
            {loadingInsureds ? (
              <div className="ctr-empty">Chargement des assurés…</div>
            ) : insureds.length === 0 ? (
              <div className="ctr-empty">Aucun assuré trouvé.</div>
            ) : (
              insureds.map((ins) => {
                const isSelected = selectedInsured?.id === ins.id;
                const fullName = getInsuredDisplayName(ins);

                return (
                  <button
                    type="button"
                    key={ins.id}
                    onClick={() => handleSelectInsured(ins)}
                    className={`ctr-insured-item ${isSelected ? 'is-selected' : ''}`}
                  >
                    <div className="ctr-insured-main">
                      <span className="ctr-insured-id">#{ins.id}</span>
                      <div className="ctr-insured-info">
                        <div className="ctr-insured-name">{fullName}</div>
                        <div className="ctr-insured-email">{ins.email}</div>
                      </div>
                    </div>
                    <span
                      className="ctr-badge"
                      title={`${ins.contracts_count ?? 0} contrat(s)`}
                    >
                      {ins.contracts_count ?? 0}
                    </span>
                  </button>
                );
              })
            )}
          </div>
        </aside>

        {/* Colonne droite : Détails assuré, contrats & création */}
        <div className="ctr-card ctr-detail-card">
          {!selectedInsured ? (
            <div className="ctr-empty ctr-empty--lg">
              Sélectionnez un assuré dans la liste de gauche pour afficher ses véhicules et contrats.
            </div>
          ) : (
            <>
              {/* En-tête de l'assuré sélectionné */}
              <div className="ctr-holder-banner">
                <div className="ctr-holder-left">
                  <div className="ctr-holder-avatar">{getInitials(selectedName)}</div>
                  <div>
                    <div className="ctr-holder-title-row">
                      <h2 className="ctr-holder-name">{selectedName}</h2>
                      <span className="ctr-id-tag">ID #{selectedInsured.id}</span>
                    </div>
                    <div className="ctr-holder-meta">
                      <span>{selectedInsured.email}</span>
                      {selectedInsured.phone && <span>· {selectedInsured.phone}</span>}
                    </div>
                  </div>
                </div>
                <div className="ctr-holder-stats">
                  <span>{insuredVehicles.length} véhicule(s)</span>
                  <span>·</span>
                  <span>{contracts.length} contrat(s)</span>
                </div>
              </div>

              {/* Véhicules enregistrés */}
              <div className="ctr-section">
                <h3 className="ctr-section-title">Véhicules &amp; assurance associés</h3>
                {insuredVehicles.length === 0 ? (
                  <p className="ctr-muted-note">
                    Aucun véhicule enregistré pour cet assuré. Un véhicule est requis pour créer un contrat.
                  </p>
                ) : (
                  <div className="ctr-vehicles-list">
                    {insuredVehicles.map((v) => (
                      <span key={v.id} className="ctr-vehicle-chip">
                        {formatVehicleLabel(v)}
                      </span>
                    ))}
                  </div>
                )}
              </div>

              {/* Liste des contrats */}
              <div className="ctr-section">
                <h3 className="ctr-section-title">Contrats enregistrés</h3>

                {loadingContracts ? (
                  <div className="ctr-empty">Chargement des contrats…</div>
                ) : contracts.length === 0 ? (
                  <div className="ctr-empty">
                    Aucun contrat enregistré pour cet assuré pour le moment.
                  </div>
                ) : (
                  <div className="ctr-contracts-stack">
                    {contracts.map((c) => {
                      const active = Boolean(c.is_active);
                      const matchedVehicle = insuredVehicles.find(
                        (v) => Number(v.id) === Number(c.vehicle)
                      );
                      const isEditing = editingContractId === c.id;

                      return (
                        <article key={c.id} className="ctr-contract-item">
                          <div className="ctr-contract-top">
                            <div>
                              <strong className="ctr-contract-num">
                                {c.number || `CTR-${c.id}`}
                              </strong>
                              <span className="ctr-contract-veh">
                                Véhicule :{' '}
                                {matchedVehicle
                                  ? formatVehicleLabel(matchedVehicle)
                                  : `#${c.vehicle}`}
                              </span>
                            </div>

                            <div className="ctr-contract-actions">
                              <span
                                className={`ctr-status-badge ${
                                  active ? 'is-active' : 'is-inactive'
                                }`}
                              >
                                {c.status || (active ? 'Actif' : 'Inactif')}
                              </span>
                              {!isEditing && (
                                <button
                                  type="button"
                                  className="ctr-btn ctr-btn--ghost ctr-btn--sm"
                                  onClick={() => startEditingContract(c)}
                                >
                                  Modifier
                                </button>
                              )}
                            </div>
                          </div>

                          {!isEditing ? (
                            <div className="ctr-contract-grid">
                              <div>
                                <span className="ctr-field-label">Formule</span>
                                <div className="ctr-field-val">
                                  {c.formula_label || c.formula || '–'}
                                </div>
                              </div>
                              <div>
                                <span className="ctr-field-label">Validité</span>
                                <div className="ctr-field-val">
                                  {c.start_date || '–'} → {c.end_date || '–'}
                                </div>
                              </div>
                              <div>
                                <span className="ctr-field-label">Prime</span>
                                <div className="ctr-field-val">
                                  {c.premium != null ? `${c.premium} DT` : '–'}
                                </div>
                              </div>
                              <div>
                                <span className="ctr-field-label">Garanties</span>
                                <div className="ctr-field-val">{c.guarantees || '–'}</div>
                              </div>
                            </div>
                          ) : (
                            <form
                              onSubmit={(e) => handleUpdateContract(e, c.id)}
                              className="ctr-edit-form"
                            >
                              <div className="ctr-form-grid-3">
                                <select
                                  className="ctr-select"
                                  value={editForm.vehicle}
                                  onChange={(e) =>
                                    setEditForm((prev) => ({ ...prev, vehicle: e.target.value }))
                                  }
                                >
                                  {insuredVehicles.map((v) => (
                                    <option key={v.id} value={v.id}>
                                      {formatVehicleLabel(v)}
                                    </option>
                                  ))}
                                </select>

                                <select
                                  className="ctr-select"
                                  value={editForm.formula}
                                  onChange={(e) =>
                                    setEditForm((prev) => ({ ...prev, formula: e.target.value }))
                                  }
                                >
                                  {FORMULA_OPTIONS.map((opt) => (
                                    <option key={opt.value} value={opt.value}>
                                      {opt.label}
                                    </option>
                                  ))}
                                </select>

                                <input
                                  type="number"
                                  step="0.01"
                                  className="ctr-input"
                                  placeholder="Prime (DT)"
                                  value={editForm.premium}
                                  onChange={(e) =>
                                    setEditForm((prev) => ({ ...prev, premium: e.target.value }))
                                  }
                                />
                              </div>

                              <div className="ctr-form-grid-2">
                                <label className="ctr-date-field">
                                  <span>Début</span>
                                  <input
                                    type="date"
                                    className="ctr-input"
                                    value={editForm.start_date}
                                    onChange={(e) =>
                                      setEditForm((prev) => ({
                                        ...prev,
                                        start_date: e.target.value,
                                      }))
                                    }
                                    required
                                  />
                                </label>
                                <label className="ctr-date-field">
                                  <span>Échéance</span>
                                  <input
                                    type="date"
                                    className="ctr-input"
                                    value={editForm.end_date}
                                    onChange={(e) =>
                                      setEditForm((prev) => ({
                                        ...prev,
                                        end_date: e.target.value,
                                      }))
                                    }
                                    required
                                  />
                                </label>
                              </div>

                              <input
                                type="text"
                                className="ctr-input"
                                placeholder="Garanties supplémentaires"
                                value={editForm.guarantees}
                                onChange={(e) =>
                                  setEditForm((prev) => ({
                                    ...prev,
                                    guarantees: e.target.value,
                                  }))
                                }
                              />

                              <div className="ctr-form-btns">
                                <button
                                  type="submit"
                                  className="ctr-btn ctr-btn--primary"
                                  disabled={updatingContract}
                                >
                                  {updatingContract ? 'Mise à jour...' : 'Sauvegarder'}
                                </button>
                                <button
                                  type="button"
                                  className="ctr-btn ctr-btn--ghost"
                                  onClick={cancelEditingContract}
                                  disabled={updatingContract}
                                >
                                  Annuler
                                </button>
                              </div>
                            </form>
                          )}
                        </article>
                      );
                    })}
                  </div>
                )}
              </div>

              {/* Formulaire de création d'un contrat */}
              <form onSubmit={handleCreateContract} className="ctr-create-box">
                <h3 className="ctr-create-title">
                  Créer un contrat pour {selectedName}{' '}
                  <span className="ctr-id-tag">#{selectedInsured.id}</span>
                </h3>

                <div className="ctr-form-grid-3">
                  <select
                    className="ctr-select"
                    value={vehicleId}
                    onChange={(e) => setVehicleId(e.target.value)}
                    required
                  >
                    <option value="">
                      {insuredVehicles.length > 0
                        ? '-- Choisir un véhicule --'
                        : 'Aucun véhicule pour cet assuré'}
                    </option>
                    {insuredVehicles.map((v) => (
                      <option key={v.id} value={v.id}>
                        {formatVehicleLabel(v)}
                      </option>
                    ))}
                  </select>

                  <select
                    className="ctr-select"
                    value={formula}
                    onChange={(e) => setFormula(e.target.value)}
                  >
                    {FORMULA_OPTIONS.map((opt) => (
                      <option key={opt.value} value={opt.value}>
                        {opt.label}
                      </option>
                    ))}
                  </select>

                  <input
                    type="number"
                    step="0.01"
                    className="ctr-input"
                    placeholder="Prime (ex. 850 DT)"
                    value={premium}
                    onChange={(e) => setPremium(e.target.value)}
                  />
                </div>

                <div className="ctr-form-grid-2">
                  <label className="ctr-date-field">
                    <span>Date de début</span>
                    <input
                      type="date"
                      className="ctr-input"
                      value={startDate}
                      onChange={(e) => setStartDate(e.target.value)}
                      required
                    />
                  </label>
                  <label className="ctr-date-field">
                    <span>Date d’échéance</span>
                    <input
                      type="date"
                      className="ctr-input"
                      value={endDate}
                      onChange={(e) => setEndDate(e.target.value)}
                      required
                    />
                  </label>
                </div>

                <input
                  type="text"
                  className="ctr-input"
                  placeholder="Garanties supplémentaires (ex. Bris de glace, Vol, Assistance 0 km)"
                  value={guarantees}
                  onChange={(e) => setGuarantees(e.target.value)}
                />

                <div className="ctr-form-btns">
                  <button
                    type="submit"
                    className="ctr-btn ctr-btn--primary"
                    disabled={saving || insuredVehicles.length === 0}
                  >
                    {saving ? 'Enregistrement...' : 'Enregistrer le contrat'}
                  </button>
                </div>
              </form>
            </>
          )}
        </div>
      </div>
    </section>
  );
}