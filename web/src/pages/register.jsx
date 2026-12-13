import { useState } from 'react';
import { Link } from 'react-router-dom';
import { registerExpert } from '../api.js';
import './Login.css';

const EyeOn = (
  <>
    <path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7-10-7-10-7Z" />
    <circle cx="12" cy="12" r="3" />
  </>
);
const EyeOff = (
  <>
    <path d="M17.9 17.9A10.6 10.6 0 0 1 12 19c-6.4 0-10-7-10-7a18.5 18.5 0 0 1 4.1-5.1M9.9 5.2A9.7 9.7 0 0 1 12 5c6.4 0 10 7 10 7a18.5 18.5 0 0 1-2.2 3.2" />
    <path d="M14.1 14.1a3 3 0 1 1-4.2-4.2" />
    <path d="m2 2 20 20" />
  </>
);

export default function Register() {
  const [form, setForm] = useState({
    first_name: '', last_name: '', email: '', phone: '',
    license_number: '', password: '', confirm: '',
  });
  const [showPw, setShowPw] = useState(false);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  const [sent, setSent] = useState(false);

  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));

  async function submit(e) {
    e.preventDefault();
    setError('');
    if (form.password.length < 8) {
      return setError('Le mot de passe doit contenir au moins 8 caractères.');
    }
    if (form.password !== form.confirm) {
      return setError('Les deux mots de passe ne sont pas identiques.');
    }
    setLoading(true);
    try {
      await registerExpert({
        first_name: form.first_name.trim(),
        last_name: form.last_name.trim(),
        email: form.email.trim(),
        phone: form.phone.trim(),
        license_number: form.license_number.trim(),
        password: form.password,
      });
      setSent(true);
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="login-page">
      <section className="login-intro">
        <div className="login-brand">
          <svg width="30" height="30" viewBox="0 0 24 24" fill="none" aria-hidden="true">
            <path d="M12 2 4 5v6c0 5 3.4 9.3 8 11 4.6-1.7 8-6 8-11V5l-8-3Z" fill="#F5B52E" />
            <path d="m8.5 12 2.5 2.5 4.5-5" stroke="#11161D" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
          </svg>
          <span>Assurance IA</span>
        </div>
        <h2>Rejoignez l’équipe d’experts.</h2>
        <p>Envoyez votre demande d’accès. Un administrateur la validera avant votre première connexion.</p>
      </section>

      {sent ? (
        <div className="login-card register-card">
          <h1>Demande envoyée</h1>
          <p className="muted login-sub">
            Votre compte est en attente de validation par un administrateur.
            Vous pourrez vous connecter dès qu’il sera approuvé.
          </p>
          <Link className="btn login-linkbtn" to="/login">Retour à la connexion</Link>
        </div>
      ) : (
        <form className="login-card register-card" onSubmit={submit}>
          <h1>Demande d’accès</h1>
          <p className="muted login-sub">Compte expert</p>

          <div className="field-row">
            <label className="field">
              <span>Prénom</span>
              <input type="text" autoComplete="given-name" value={form.first_name}
                onChange={set('first_name')} required />
            </label>
            <label className="field">
              <span>Nom</span>
              <input type="text" autoComplete="family-name" value={form.last_name}
                onChange={set('last_name')} required />
            </label>
          </div>

          <label className="field">
            <span>Adresse e-mail</span>
            <input type="email" placeholder="nom@assurance.tn" autoComplete="email"
              value={form.email} onChange={set('email')} required />
          </label>

          <div className="field-row">
            <label className="field">
              <span>Téléphone</span>
              <input type="tel" autoComplete="tel" value={form.phone} onChange={set('phone')} />
            </label>
            <label className="field">
              <span>N° d’agrément</span>
              <input type="text" value={form.license_number} onChange={set('license_number')} required />
            </label>
          </div>

          <div className="field-row">
            <label className="field">
              <span>Mot de passe</span>
              <div className="pw-wrap">
                <input type={showPw ? 'text' : 'password'} autoComplete="new-password"
                  placeholder="8 caractères min." value={form.password}
                  onChange={set('password')} required />
                <button type="button" className="pw-toggle" onClick={() => setShowPw((v) => !v)}
                  aria-label={showPw ? 'Masquer le mot de passe' : 'Afficher le mot de passe'}>
                  <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor"
                    strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                    {showPw ? EyeOff : EyeOn}
                  </svg>
                </button>
              </div>
            </label>
            <label className="field">
              <span>Confirmer</span>
              <input type={showPw ? 'text' : 'password'} autoComplete="new-password"
                value={form.confirm} onChange={set('confirm')} required />
            </label>
          </div>

          {error && <div className="error" role="alert">{error}</div>}
          <button className="btn" disabled={loading}>{loading ? 'Envoi…' : 'Envoyer la demande'}</button>

          <p className="login-foot">
            Déjà un compte ? <Link to="/login">Se connecter</Link>
          </p>
        </form>
      )}
    </div>
  );
}