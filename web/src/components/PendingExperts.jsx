import { useEffect, useState, useRef } from 'react';
import { api } from '../api.js';
import './PendingExperts.css';

export default function PendingExperts() {
  const [items, setItems] = useState([]);
  const [open, setOpen] = useState(false);
  const [loadingId, setLoadingId] = useState(null);
  const wrapRef = useRef(null);

  const load = async () => {
    try {
      const data = await api('/api/auth/experts/pending/');
      setItems(data.results || []);
    } catch {
      // silencieux si non autorisé ou erreur réseau ponctuelle
    }
  };

  useEffect(() => {
    load();
    const timer = setInterval(load, 30000);
    return () => clearInterval(timer);
  }, []);

  useEffect(() => {
    const handleClickOutside = (e) => {
      if (wrapRef.current && !wrapRef.current.contains(e.target)) {
        setOpen(false);
      }
    };
    document.addEventListener('mousedown', handleClickOutside);
    return () => document.removeEventListener('mousedown', handleClickOutside);
  }, []);

  const act = async (id, action) => {
    setLoadingId(id);
    try {
      await api(`/api/auth/experts/${id}/${action}/`, { method: 'POST' });
      setItems((prev) => prev.filter((item) => item.id !== id));
    } finally {
      setLoadingId(null);
    }
  };

  return (
    <div className="notif-wrap" ref={wrapRef}>
      <button
        type="button"
        className={`notif-bell-btn ${items.length > 0 ? 'has-items' : ''}`}
        onClick={() => setOpen((v) => !v)}
        aria-expanded={open}
      >
        <span className="notif-bell-icon" aria-hidden="true">🔔</span>
        <span>Demandes experts</span>
        {items.length > 0 && <span className="notif-badge">{items.length}</span>}
      </button>

      {open && (
        <div className="notif-popover">
          <div className="notif-popover__header">
            <strong>Demandes d&apos;accès expert</strong>
            <span>{items.length} en attente</span>
          </div>

          {items.length === 0 ? (
            <p className="notif-empty">Aucune demande en attente.</p>
          ) : (
            <div className="notif-list">
              {items.map((u) => (
                <div className="notif-item" key={u.id}>
                  <div className="notif-item__info">
                    <div className="notif-item__name">
                      {u.first_name} {u.last_name}
                    </div>
                    <div className="notif-item__meta">{u.email}</div>
                    {u.license_number && (
                      <div className="notif-item__meta">N° agrément : {u.license_number}</div>
                    )}
                  </div>
                  <div className="notif-item__actions">
                    <button
                      type="button"
                      className="btn-approve"
                      disabled={loadingId === u.id}
                      onClick={() => act(u.id, 'approve')}
                    >
                      Approuver
                    </button>
                    <button
                      type="button"
                      className="btn-reject"
                      disabled={loadingId === u.id}
                      onClick={() => act(u.id, 'reject')}
                    >
                      Refuser
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}
    </div>
  );
}