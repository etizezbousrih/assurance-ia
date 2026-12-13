// Téléchargement fiable d'un PDF protégé par le jeton de connexion.
//
// Pourquoi ce fichier : un `fetch('/api/...')` sans adresse complète interroge le
// serveur du portail (Vite, port 5173) et non Django (port 8000). Vite répond alors
// par sa page HTML avec le code 200 : le navigateur l'enregistre sous le nom
// « rapport.pdf » et le lecteur PDF la déclare corrompue.
// Ici on interroge Django, et on vérifie que la réponse est bien un PDF.

/** Adresse du backend Django (même machine que le portail, port 8000). */
export function apiBase() {
  const fromEnv = import.meta.env?.VITE_API_URL;
  if (fromEnv) return String(fromEnv).replace(/\/$/, '');
  const { protocol, hostname } = window.location;
  return `${protocol}//${hostname}:8000`;
}

function tokenFromObject(obj, depth) {
  if (!obj || typeof obj !== 'object' || depth > 2) return '';
  for (const key of ['access', 'access_token', 'accessToken', 'token']) {
    if (typeof obj[key] === 'string' && obj[key]) return obj[key];
  }
  for (const value of Object.values(obj)) {
    const found = tokenFromObject(value, depth + 1);
    if (found) return found;
  }
  return '';
}

function tokenFromValue(raw) {
  if (!raw || typeof raw !== 'string') return '';
  const value = raw.trim();
  if (/^[\w-]+\.[\w-]+\.[\w-]+$/.test(value)) return value; // jeton JWT brut
  try {
    return tokenFromObject(JSON.parse(value), 0);
  } catch {
    return '';
  }
}

/** Retrouve le jeton d'accès, quel que soit le format de stockage de la session. */
export function findAccessToken() {
  const keys = ['access', 'access_token', 'token', 'session', 'auth'];
  for (const key of Object.keys(localStorage)) {
    if (!keys.includes(key)) keys.push(key);
  }
  for (const key of keys) {
    if (key.toLowerCase().includes('refresh')) continue; // jamais le jeton de renouvellement
    const token = tokenFromValue(localStorage.getItem(key));
    if (token) return token;
  }
  return '';
}

async function errorMessage(res) {
  let text = '';
  try {
    text = await res.text();
  } catch {
    /* ignoré */
  }
  try {
    const data = JSON.parse(text);
    if (data.detail) return String(data.detail);
  } catch {
    /* pas du JSON */
  }
  return `Erreur du serveur (${res.status}).`;
}

/** Récupère le PDF et vérifie que c'en est un. Renvoie un Blob. */
export async function fetchPdfBlob(path) {
  const token = findAccessToken();
  const url = `${apiBase()}${path}`;
  const res = await fetch(url, {
    headers: token ? { Authorization: `Bearer ${token}` } : {},
  });

  if (res.status === 401) {
    throw new Error('Session expirée : reconnectez-vous puis réessayez.');
  }
  if (!res.ok) throw new Error(await errorMessage(res));

  const buffer = await res.arrayBuffer();
  const head = new Uint8Array(buffer.slice(0, 5));
  const isPdf =
    head[0] === 0x25 && head[1] === 0x50 && head[2] === 0x44 && head[3] === 0x46; // « %PDF »
  if (!isPdf) {
    const type = res.headers.get('content-type') || 'type inconnu';
    throw new Error(
      `Le serveur n’a pas renvoyé un PDF (reçu : ${type}). ` +
        `Adresse interrogée : ${url}`,
    );
  }
  return new Blob([buffer], { type: 'application/pdf' });
}

/** Télécharge le PDF sous le nom [filename]. */
export async function downloadPdfFile(path, filename) {
  const blob = await fetchPdfBlob(path);
  const blobUrl = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = blobUrl;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(blobUrl), 1500);
}