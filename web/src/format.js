export const fmtDateTime = (iso) =>
  new Date(iso).toLocaleString('fr-FR', {
    timeZone: 'Africa/Tunis',
    dateStyle: 'short',
    timeStyle: 'short',
  });

export const fmtDate = (iso) =>
  new Date(iso).toLocaleDateString('fr-FR', { timeZone: 'Africa/Tunis' });