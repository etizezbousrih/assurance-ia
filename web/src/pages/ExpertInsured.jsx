import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api.js';
import './ExpertInsured.css';

const API_BASE = import.meta.env.VITE_API_URL || 'http://localhost:8000';

function resolveMediaUrl(url) {
  if (!url || typeof url !== 'string') return '';
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  if (url.startsWith('/')) return `${API_BASE}${url}`;
  return `${API_BASE}/media/${url}`;
}

function extractInsuredFromItem(item, idx = 0) {
  const assureObj =
    item.assure ||
    item.insured ||
    item.client ||
    item.policyholder ||
    item.user ||
    item.contract?.user ||
    item.contract?.assure ||
    {};

  const firstName =
    assureObj.first_name || item.assure_first_name || item.first_name || '';
  const lastName =
    assureObj.last_name || item.assure_last_name || item.last_name || '';

  const fullName =
    [firstName, lastName].filter(Boolean).join(' ').trim() ||
    assureObj.full_name ||
    item.assure_name ||
    item.client_name ||
    '';

  const email =
    assureObj.email || item.assure_email || item.email || '';
  const phone =
    assureObj.phone || item.assure_phone || item.phone || '';
  const isVerified = Boolean(
    assureObj.is_verified ?? item.assure_is_verified ?? item.is_verified
  );

  const photo = resolveMediaUrl(
    assureObj.photo || item.assure_photo || item.photo || ''
  );
  const cinFront = resolveMediaUrl(
    assureObj.cin_front || item.assure_cin_front || item.cin_front || ''
  );
  const cinBack = resolveMediaUrl(
    assureObj.cin_back || item.assure_cin_back || item.cin_back || ''
  );
  const permisImage = resolveMediaUrl(
    assureObj.permis_image || item.assure_permis_image || item.permis_image || ''
  );

  const claimId =
    item.claim_id || (item.reference || item.numero || item.status ? item.id : null);
  const claimRef =
    item.reference || item.numero || (claimId ? `SIN-${claimId}` : '');

  const hasDocFields =
    'cin_front' in assureObj ||
    'cin_back' in assureObj ||
    'permis_image' in assureObj ||
    'cin_front' in item ||
    'permis_image' in item;

  return {
    id: assureObj.id ?? item.user_id ?? item.assure_id ?? item.id ?? idx,
    fullName: fullName || (email ? email.split('@')[0] : 'Assuré'),
    email: email || '—',
    phone: phone || '—',
    isVerified,
    photo,
    cinFront,
    cinBack,
    permisImage,
    claimId,
    claimRef,
    hasCompleteInfo: Boolean((fullName || email || phone) && hasDocFields),
  };
}

export default function ExpertInsured() {
  const [insured, setInsured] = useState([]);
  const [search, setSearch] = useState('');
  const [previewImg, setPreviewImg] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    let active = true;

    async function loadInsured() {
      setLoading(true);
      setError('');

      try {
        const res = await api('/api/expert/assures/');
        if (!active) return;
        const list = Array.isArray(res) ? res : res?.results || res?.assures || [];
        setInsured(list.map((item, idx) => extractInsuredFromItem(item, idx)));
      } catch {
        try {
          const claimsRes = await api('/api/expert/claims/');
          if (!active) return;
          const claims = Array.isArray(claimsRes)
            ? claimsRes
            : claimsRes?.results || [];

          const detailedClaims = await Promise.all(
            claims.map(async (c) => {
              const preview = extractInsuredFromItem(c);
              if (preview.hasCompleteInfo || !c.id) return c;
              try {
                return await api(`/api/expert/claims/${c.id}/`);
              } catch {
                return c;
              }
            })
          );

          if (!active) return;

          const mapByKey = new Map();
          detailedClaims.forEach((c, idx) => {
            const normalized = extractInsuredFromItem(c, idx);
            const key =
              normalized.email !== '—'
                ? normalized.email.toLowerCase()
                : normalized.fullName !== 'Assuré'
                ? normalized.fullName.toLowerCase()
                : `claim-${normalized.claimId || idx}`;

            if (!mapByKey.has(key)) {
              mapByKey.set(key, normalized);
            }
          });

          setInsured(Array.from(mapByKey.values()));
        } catch (err) {
          if (!active) return;
          setError(err.message || 'Impossible de charger les informations des assurés.');
        }
      } finally {
        if (active) setLoading(false);
      }
    }

    loadInsured();
    return () => {
      active = false;
    };
  }, []);

  const filteredInsured = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return insured;
    return insured.filter(
      (person) =>
        person.fullName.toLowerCase().includes(q) ||
        person.email.toLowerCase().includes(q) ||
        person.phone.toLowerCase().includes(q) ||
        person.claimRef.toLowerCase().includes(q)
    );
  }, [insured, search]);

  return (
    <section className="insured-page">
      <div className="insured-header">
        <div>
          <h2 className="insured-title">Informations des assurés</h2>
          <p className="insured-subtitle">
            Coordonnées, état de vérification, CIN et permis de conduire
          </p>
        </div>

        <input
          type="search"
          className="insured-search"
          placeholder="Rechercher par nom, email, téléphone ou sinistre…"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          aria-label="Rechercher un assuré"
        />
      </div>

      {loading && <div className="info">Chargement des assurés…</div>}
      {error && <div className="error">{error}</div>}

      {!loading && !error && filteredInsured.length === 0 && (
        <div className="insured-empty">Aucun assuré trouvé.</div>
      )}

      <div className="insured-grid">
        {filteredInsured.map((person) => (
          <article key={person.id} className="insured-card">
            <div className="insured-card-top">
              <div>
                <h3 className="insured-name">{person.fullName}</h3>
                <div className="insured-email">{person.email}</div>
              </div>
              <span
                className={`insured-badge ${
                  person.isVerified ? 'insured-badge--ok' : 'insured-badge--warn'
                }`}
              >
                {person.isVerified ? 'Vérifié' : 'Non vérifié'}
              </span>
            </div>

            <div className="insured-info-list">
              <div className="insured-info-row">
                <span>Téléphone</span>
                <strong>{person.phone}</strong>
              </div>
            </div>

            <div className="insured-docs">
              <div className="insured-doc-box">
                <span className="insured-doc-label">CIN Recto</span>
                {person.cinFront ? (
                  <button
                    type="button"
                    className="insured-thumb-btn"
                    onClick={() =>
                      setPreviewImg({
                        url: person.cinFront,
                        title: `CIN Recto — ${person.fullName}`,
                      })
                    }
                  >
                    <img
                      src={person.cinFront}
                      alt="CIN recto"
                      className="insured-thumb"
                    />
                  </button>
                ) : (
                  <span className="insured-doc-missing">Non renseignée</span>
                )}
              </div>

              <div className="insured-doc-box">
                <span className="insured-doc-label">CIN Verso</span>
                {person.cinBack ? (
                  <button
                    type="button"
                    className="insured-thumb-btn"
                    onClick={() =>
                      setPreviewImg({
                        url: person.cinBack,
                        title: `CIN Verso — ${person.fullName}`,
                      })
                    }
                  >
                    <img
                      src={person.cinBack}
                      alt="CIN verso"
                      className="insured-thumb"
                    />
                  </button>
                ) : (
                  <span className="insured-doc-missing">Non renseignée</span>
                )}
              </div>

              <div className="insured-doc-box">
                <span className="insured-doc-label">Permis</span>
                {person.permisImage ? (
                  <button
                    type="button"
                    className="insured-thumb-btn"
                    onClick={() =>
                      setPreviewImg({
                        url: person.permisImage,
                        title: `Permis de conduire — ${person.fullName}`,
                      })
                    }
                  >
                    <img
                      src={person.permisImage}
                      alt="Permis de conduire"
                      className="insured-thumb"
                    />
                  </button>
                ) : (
                  <span className="insured-doc-missing">Non renseigné</span>
                )}
              </div>
            </div>

            {person.claimId && (
              <div className="insured-card-footer">
                <Link to={`/expert/claims/${person.claimId}`} className="insured-link">
                  Voir dossier {person.claimRef || `#${person.claimId}`} →
                </Link>
              </div>
            )}
          </article>
        ))}
      </div>

      {previewImg && (
        <div
          className="insured-modal-backdrop"
          onClick={() => setPreviewImg(null)}
          role="dialog"
          aria-modal="true"
        >
          <div className="insured-modal" onClick={(e) => e.stopPropagation()}>
            <div className="insured-modal-header">
              <strong>{previewImg.title}</strong>
              <button
                type="button"
                className="insured-modal-close"
                onClick={() => setPreviewImg(null)}
              >
                ✕
              </button>
            </div>
            <img
              src={previewImg.url}
              alt={previewImg.title}
              className="insured-modal-img"
            />
          </div>
        </div>
      )}
    </section>
  );
}