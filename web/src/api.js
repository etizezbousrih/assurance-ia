const API = import.meta.env.VITE_API_URL || 'http://127.0.0.1:8000';

export const session = {
  get() {
    try { return JSON.parse(localStorage.getItem('session')); } catch { return null; }
  },
  set(s) { localStorage.setItem('session', JSON.stringify(s)); },
  clear() { localStorage.removeItem('session'); },
};

function errorMessage(data) {
  if (!data) return 'Erreur du serveur.';
  if (typeof data === 'string') return data;
  if (data.detail) return data.detail;
  if (Array.isArray(data)) return data.join(' ');
  const [field, value] = Object.entries(data)[0] || [];
  if (!field) return 'Erreur du serveur.';
  return `${field} : ${Array.isArray(value) ? value.join(' ') : value}`;
}

export async function login(email, password) {
  const res = await fetch(`${API}/api/auth/login/`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const data = await res.json().catch(() => null);
  if (!res.ok) {
    throw new Error(res.status === 401 ? 'Email ou mot de passe incorrect.' : errorMessage(data));
  }
  session.set({ access: data.access, refresh: data.refresh, user: data.user });
  return data.user;
}

/** Demande de compte expert : le compte reste en attente jusqu'à validation par l'admin. */
export async function registerExpert(payload) {
  const res = await fetch(`${API}/api/auth/register-expert/`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  });
  const data = await res.json().catch(() => null);
  if (!res.ok) throw new Error(errorMessage(data));
  return data;
}

let refreshPromise = null;

async function refreshAccess() {
  if (refreshPromise) {
    return refreshPromise;
  }

  refreshPromise = (async () => {
    const s = session.get();
    if (!s?.refresh) return false;
    try {
      const res = await fetch(`${API}/api/auth/refresh/`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ refresh: s.refresh }),
      });
      if (!res.ok) return false;
      const data = await res.json().catch(() => null);
      if (!data?.access) return false;
      const current = session.get() || s;
      session.set({ ...current, access: data.access, refresh: data.refresh || current.refresh });
      return true;
    } catch {
      return false;
    }
  })();

  try {
    return await refreshPromise;
  } finally {
    refreshPromise = null;
  }
}

export async function api(path, { method = 'GET', body } = {}) {
  const send = () => {
    const s = session.get();
    const headers = {};
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    if (s?.access) headers.Authorization = `Bearer ${s.access}`;
    return fetch(`${API}${path}`, {
      method,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
  };

  let res = await send();
  if (res.status === 401 && (await refreshAccess())) {
    res = await send();
  }
  if (res.status === 401) {
    session.clear();
    window.location.href = '/login';
    throw new Error('Session expirée.');
  }
  const data = res.status === 204 ? null : await res.json().catch(() => null);
  if (!res.ok) throw new Error(errorMessage(data));
  return data;
}

/** Étape 1 : demande d'envoi du code OTP à 6 chiffres par e-mail. */
export async function requestPasswordReset(email) {
  const res = await fetch(`${API}/api/auth/password/forgot/`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email }),
  });
  const data = await res.json().catch(() => null);
  if (!res.ok) throw new Error(errorMessage(data));
  return data;
}

/** Étape 2 : validation du code OTP + définition du nouveau mot de passe. */
export async function confirmPasswordReset({ email, code, newPassword }) {
  const res = await fetch(`${API}/api/auth/password/reset/`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email,
      code,
      new_password: newPassword,
    }),
  });
  const data = await res.json().catch(() => null);
  if (!res.ok) throw new Error(errorMessage(data));
  return data;
}