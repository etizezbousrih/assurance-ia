import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { api, session } from '../api.js';
import './ExpertProfile.css';

function extractUser(data) {
  if (!data || typeof data !== 'object') return null;
  return data.user && typeof data.user === 'object' ? data.user : data;
}

function getLicenseValue(u) {
  return (
    u?.license_number ??
    u?.licence_number ??
    u?.license ??
    ''
  );
}

export default function ExpertProfile({ user, onUserUpdated }) {
  const initialUser = extractUser(user) || extractUser(session.get()?.user) || {};

  const [firstName, setFirstName] = useState(initialUser.first_name ?? '');
  const [lastName, setLastName] = useState(initialUser.last_name ?? '');
  const [phone, setPhone] = useState(initialUser.phone ?? '');
  const [licenseNumber, setLicenseNumber] = useState(getLicenseValue(initialUser));
  const [email, setEmail] = useState(initialUser.email ?? '');
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');

  function applyUserData(rawUser) {
    const u = extractUser(rawUser);
    if (!u) return;
    if (u.first_name !== undefined) setFirstName(u.first_name ?? '');
    if (u.last_name !== undefined) setLastName(u.last_name ?? '');
    if (u.phone !== undefined) setPhone(u.phone ?? '');
    const lic = getLicenseValue(u);
    if (lic !== '' || 'license_number' in u || 'licence_number' in u) {
      setLicenseNumber(lic);
    }
    if (u.email !== undefined) setEmail(u.email ?? '');
  }

  useEffect(() => {
    const u = extractUser(user) || extractUser(session.get()?.user);
    if (u) {
      applyUserData(u);
    }
  }, [user]);

  useEffect(() => {
    let active = true;

    async function fetchProfile() {
      try {
        const res = await api('/api/auth/me/');
        if (!active || !res) return;
        const u = extractUser(res);
        applyUserData(u);

        const currentSession = session.get();
        if (currentSession && u) {
          session.set({
            ...currentSession,
            user: { ...currentSession.user, ...u },
          });
        }
        if (typeof onUserUpdated === 'function' && u) {
          onUserUpdated(u);
        }
      } catch {
        // Garde les valeurs locales en cas d'erreur réseau
      }
    }

    fetchProfile();
    return () => {
      active = false;
    };
  }, []);

  const initials =
    `${firstName?.[0] || ''}${lastName?.[0] || ''}`.toUpperCase() ||
    (email?.[0] || 'E').toUpperCase();

  async function handleSubmit(e) {
    e.preventDefault();
    setSaving(true);
    setMessage('');
    setError('');

    if (password && password !== confirm) {
      setSaving(false);
      setError('La confirmation du mot de passe ne correspond pas.');
      return;
    }

    try {
      const trimmedLicense = licenseNumber.trim();
      const payload = {
        first_name: firstName.trim(),
        last_name: lastName.trim(),
        phone: phone.trim(),
        license_number: trimmedLicense,
      };
      if (password) {
        payload.password = password;
      }

      const res = await api('/api/auth/me/', {
        method: 'PATCH',
        body: payload,
      });

      const returnedUser = extractUser(res) || {};
      const mergedUser = {
        ...payload,
        ...returnedUser,
        license_number:
          getLicenseValue(returnedUser) !== ''
            ? getLicenseValue(returnedUser)
            : trimmedLicense,
      };

      const currentSession = session.get();
      if (currentSession) {
        session.set({
          ...currentSession,
          user: { ...currentSession.user, ...mergedUser },
        });
      }

      if (typeof onUserUpdated === 'function') {
        onUserUpdated(mergedUser);
      }

      applyUserData(mergedUser);
      setPassword('');
      setConfirm('');
      setMessage('Coordonnées mises à jour avec succès.');
    } catch (err) {
      setError(err.message || 'Impossible de mettre à jour les coordonnées.');
    } finally {
      setSaving(false);
    }
  }

  return (
    <section className="profile-card">
      <div className="profile-header">
        <div className="profile-identity">
          <div className="profile-avatar" aria-hidden="true">
            {initials}
          </div>
          <div>
            <h2 className="profile-title">Mon profil</h2>
            <p className="profile-subtitle">
              Informations et coordonnées de l’expert
            </p>
          </div>
        </div>

        <Link to="/expert" className="profile-back-link">
          ← Retour au tableau de bord
        </Link>
      </div>

      {message && (
        <div className="info" role="status">
          {message}
        </div>
      )}
      {error && (
        <div className="error" role="alert">
          {error}
        </div>
      )}

      <form className="profile-form" onSubmit={handleSubmit}>
        <div className="profile-grid">
          <div className="profile-field">
            <label htmlFor="profile-first-name">Prénom</label>
            <input
              id="profile-first-name"
              type="text"
              value={firstName}
              onChange={(e) => setFirstName(e.target.value)}
              required
            />
          </div>

          <div className="profile-field">
            <label htmlFor="profile-last-name">Nom</label>
            <input
              id="profile-last-name"
              type="text"
              value={lastName}
              onChange={(e) => setLastName(e.target.value)}
              required
            />
          </div>

          <div className="profile-field">
            <label htmlFor="profile-phone">Téléphone</label>
            <input
              id="profile-phone"
              type="tel"
              value={phone}
              onChange={(e) => setPhone(e.target.value)}
            />
          </div>

          <div className="profile-field">
            <label htmlFor="profile-license-number">Numéro d’agrément / licence</label>
            <input
              id="profile-license-number"
              type="text"
              maxLength={30}
              value={licenseNumber}
              onChange={(e) => setLicenseNumber(e.target.value)}
            />
          </div>

          <div className="profile-field profile-field--full">
            <label htmlFor="profile-email">Adresse e-mail</label>
            <input
              id="profile-email"
              type="email"
              value={email}
              disabled
            />
          </div>
        </div>

        <div className="profile-actions">
          <button className="btn profile-submit-btn" type="submit" disabled={saving}>
            {saving ? 'Enregistrement…' : 'Enregistrer les modifications'}
          </button>
        </div>
      </form>
    </section>
  );
}