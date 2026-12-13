// ============================================================
// 1) EN HAUT de ClaimDetail.jsx, avec les autres import :
// ============================================================
import { downloadPdfFile } from '../pdfDownload.js';

// ============================================================
// 2) Dans ClaimDetail.jsx : REMPLACER toute la fonction
//    « async function downloadPdf(claimRefFallback) { ... } »
//    (de sa première ligne jusqu'à son accolade fermante)
//    par celle-ci :
// ============================================================
  async function downloadPdf(claimRefFallback) {
    setError('');
    setDownloadingPdf(true);
    try {
      const params = new URLSearchParams();
      if (apptForm.scheduled_at) params.set('scheduled_at', apptForm.scheduled_at);
      if (apptForm.location) params.set('location', apptForm.location);
      const query = params.toString() ? `?${params.toString()}` : '';
      await downloadPdfFile(
        `/api/claims/${id}/expertise-report/pdf/${query}`,
        `rapport_expertise_${c?.number || claimRefFallback || id}.pdf`,
      );
      setMsg('Rapport d’expertise PDF téléchargé.');
    } catch (err) {
      fail(err.message);
    } finally {
      setDownloadingPdf(false);
    }
  }

// ============================================================
// 3) Vous pouvez supprimer de ClaimDetail.jsx la fonction
//    getStoredToken() : elle n'est plus utilisée.
// ============================================================