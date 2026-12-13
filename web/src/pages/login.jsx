import { useState } from 'react';
import { useNavigate, Link } from 'react-router-dom';
import { useAuth } from '../auth.jsx';
import { requestPasswordReset, confirmPasswordReset } from '../api.js';
import './Login.css';

function EyeToggleIcon({ visible }) {
  if (visible) {
    return (
      <svg
        width="20"
        height="20"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth="2"
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
      >
        <path d="M17.9 17.9A10.6 10.6 0 0 1 12 19c-6.4 0-10-7-10-7a18.5 18.5 0 0 1 4.1-5.1M9.9 5.2A9.7 9.7 0 0 1 12 5c6.4 0 10 7 10 7a18.5 18.5 0 0 1-2.2 3.2" />
        <path d="M14.1 14.1a3 3 0 1 1-4.2-4.2" />
        <path d="m2 2 20 20" />
      </svg>
    );
  }

  return (
    <svg
      width="20"
      height="20"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7-10-7-10-7Z" />
      <circle cx="12" cy="12" r="3" />
    </svg>
  );
}

export default function Login() {
  const { signIn } = useAuth();
  const navigate = useNavigate();

  // États connexion
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPw, setShowPw] = useState(false);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);

  // États "Mot de passe oublié ?"
  const [forgotMode, setForgotMode] = useState(false);
  const [resetStep, setResetStep] = useState('email'); // 'email' | 'code'
  const [resetEmail, setResetEmail] = useState('');
  const [code, setCode] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [showNewPw, setShowNewPw] = useState(false);
  const [showConfirmPw, setShowConfirmPw] = useState(false);
  const [resetError, setResetError] = useState('');
  const [resetInfo, setResetInfo] = useState('');
  const [resetLoading, setResetLoading] = useState(false);

  function openForgotMode() {
    setForgotMode(true);
    setResetStep('email');
    setResetEmail(email.trim());
    setCode('');
    setNewPassword('');
    setConfirmPassword('');
    setShowNewPw(false);
    setShowConfirmPw(false);
    setResetError('');
    setResetInfo('');
  }

  function backToLogin(successMessage = '') {
    setForgotMode(false);
    setResetStep('email');
    setResetError('');
    if (successMessage) {
      setError('');
      setResetInfo(successMessage);
    }
  }

  async function submit(e) {
    e.preventDefault();
    setError('');
    setResetInfo('');
    setLoading(true);
    try {
      const u = await signIn(email.trim(), password);
      navigate(u.role === 'admin' ? '/admin' : '/expert', { replace: true });
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  }

  async function handleSendCode(e) {
    e.preventDefault();
    setResetError('');
    setResetInfo('');

    const cleanEmail = resetEmail.trim();
    if (!cleanEmail) {
      setResetError('Veuillez saisir votre adresse e-mail.');
      return;
    }

    setResetLoading(true);
    try {
      await requestPasswordReset(cleanEmail);
      setEmail(cleanEmail);
      setResetStep('code');
      setResetInfo('Un code de vérification à 6 chiffres a été envoyé par e-mail.');
    } catch (err) {
      setResetError(err.message);
    } finally {
      setResetLoading(false);
    }
  }

  async function handleConfirmReset(e) {
    e.preventDefault();
    setResetError('');
    setResetInfo('');

    const cleanCode = code.trim();
    if (!/^\d{6}$/.test(cleanCode)) {
      setResetError('Veuillez saisir un code valide à 6 chiffres.');
      return;
    }
    if (newPassword.length < 8) {
      setResetError('Le nouveau mot de passe doit contenir au moins 8 caractères.');
      return;
    }
    if (newPassword !== confirmPassword) {
      setResetError('Les deux mots de passe ne correspondent pas.');
      return;
    }

    setResetLoading(true);
    try {
      await confirmPasswordReset({
        email: resetEmail.trim(),
        code: cleanCode,
        newPassword,
      });
      setPassword('');
      backToLogin('Mot de passe réinitialisé avec succès. Vous pouvez vous connecter.');
    } catch (err) {
      setResetError(err.message);
    } finally {
      setResetLoading(false);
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
        <h2>Des expertises automobiles plus rapides, des décisions mieux appuyées.</h2>
        <p>Analysez les sinistres, validez les dossiers et suivez l’activité depuis un seul espace.</p>
      </section>

      {!forgotMode ? (
        <form className="login-card" onSubmit={submit}>
          <h1>Connexion</h1>
          <p className="muted login-sub">Portail Expert et Administration</p>

          {resetInfo && (
            <div className="info" role="status">
              {resetInfo}
            </div>
          )}

          <label className="field">
            <span>Adresse e-mail</span>
            <input
              type="email"
              placeholder="nom@assurance.tn"
              autoComplete="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
            />
          </label>

          <label className="field">
            <span>Mot de passe</span>
            <div className="pw-wrap">
              <input
                type={showPw ? 'text' : 'password'}
                placeholder="Votre mot de passe"
                autoComplete="current-password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                required
              />
              <button
                type="button"
                className="pw-toggle"
                onClick={() => setShowPw((s) => !s)}
                aria-label={showPw ? 'Masquer le mot de passe' : 'Afficher le mot de passe'}
                aria-pressed={showPw}
              >
                <EyeToggleIcon visible={showPw} />
              </button>
            </div>
          </label>

          <div style={{ display: 'flex', justifyContent: 'flex-end', marginBottom: '12px' }}>
            <button
              type="button"
              onClick={openForgotMode}
              style={{
                background: 'none',
                border: 'none',
                padding: 0,
                cursor: 'pointer',
                textDecoration: 'underline',
                fontSize: '0.875rem',
                color: 'inherit',
              }}
            >
              Mot de passe oublié ?
            </button>
          </div>

          {error && <div className="error" role="alert">{error}</div>}
          <button className="btn" disabled={loading}>{loading ? 'Connexion…' : 'Se connecter'}</button>

          <p className="login-foot">
            Nouvel expert ? <Link to="/inscription">Demander un accès</Link>
          </p>
        </form>
      ) : resetStep === 'email' ? (
        <form className="login-card" onSubmit={handleSendCode}>
          <h1>Mot de passe oublié</h1>
          <p className="muted login-sub">Recevez un code à 6 chiffres par e-mail</p>

          <label className="field">
            <span>Adresse e-mail</span>
            <input
              type="email"
              placeholder="admin@assurance.tn"
              autoComplete="email"
              value={resetEmail}
              onChange={(e) => setResetEmail(e.target.value)}
              required
            />
          </label>

          {resetError && <div className="error" role="alert">{resetError}</div>}

          <button className="btn" disabled={resetLoading}>
            {resetLoading ? 'Envoi en cours…' : 'Envoyer le code'}
          </button>

          <p className="login-foot">
            <button
              type="button"
              onClick={() => backToLogin()}
              style={{
                background: 'none',
                border: 'none',
                padding: 0,
                cursor: 'pointer',
                textDecoration: 'underline',
                fontSize: 'inherit',
                color: 'inherit',
              }}
            >
              Retour à la connexion
            </button>
          </p>
        </form>
      ) : (
        <form className="login-card" onSubmit={handleConfirmReset}>
          <h1>Nouveau mot de passe</h1>
          <p className="muted login-sub">Saisissez le code reçu pour {resetEmail}</p>

          {resetInfo && (
            <div className="info" role="status">
              {resetInfo}
            </div>
          )}

          <label className="field">
            <span>Code à 6 chiffres</span>
            <input
              type="text"
              inputMode="numeric"
              maxLength={6}
              placeholder="123456"
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
              required
            />
          </label>

          <label className="field">
            <span>Nouveau mot de passe</span>
            <div className="pw-wrap">
              <input
                type={showNewPw ? 'text' : 'password'}
                placeholder="Minimum 8 caractères"
                autoComplete="new-password"
                value={newPassword}
                onChange={(e) => setNewPassword(e.target.value)}
                required
              />
              <button
                type="button"
                className="pw-toggle"
                onClick={() => setShowNewPw((s) => !s)}
                aria-label={showNewPw ? 'Masquer le mot de passe' : 'Afficher le mot de passe'}
                aria-pressed={showNewPw}
              >
                <EyeToggleIcon visible={showNewPw} />
              </button>
            </div>
          </label>

          <label className="field">
            <span>Confirmer le mot de passe</span>
            <div className="pw-wrap">
              <input
                type={showConfirmPw ? 'text' : 'password'}
                placeholder="Répétez le mot de passe"
                autoComplete="new-password"
                value={confirmPassword}
                onChange={(e) => setConfirmPassword(e.target.value)}
                required
              />
              <button
                type="button"
                className="pw-toggle"
                onClick={() => setShowConfirmPw((s) => !s)}
                aria-label={showConfirmPw ? 'Masquer la confirmation du mot de passe' : 'Afficher la confirmation du mot de passe'}
                aria-pressed={showConfirmPw}
              >
                <EyeToggleIcon visible={showConfirmPw} />
              </button>
            </div>
          </label>

          {resetError && <div className="error" role="alert">{resetError}</div>}

          <button className="btn" disabled={resetLoading}>
            {resetLoading ? 'Réinitialisation…' : 'Réinitialiser le mot de passe'}
          </button>

          <p className="login-foot">
            <button
              type="button"
              onClick={() => setResetStep('email')}
              style={{
                background: 'none',
                border: 'none',
                padding: 0,
                cursor: 'pointer',
                textDecoration: 'underline',
                fontSize: 'inherit',
                color: 'inherit',
                marginRight: '12px',
              }}
            >
              Renvoyer un code
            </button>
            <button
              type="button"
              onClick={() => backToLogin()}
              style={{
                background: 'none',
                border: 'none',
                padding: 0,
                cursor: 'pointer',
                textDecoration: 'underline',
                fontSize: 'inherit',
                color: 'inherit',
              }}
            >
              Annuler
            </button>
          </p>
        </form>
      )}
    </div>
  );
}