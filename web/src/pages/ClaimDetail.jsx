import { useCallback, useEffect, useRef, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { api } from '../api.js';
import { fmtDate, fmtDateTime } from '../format.js';
import { downloadPdfFile } from '../pdfDownload.js';
import './ClaimDetail.css';


const TYPES = [
  ['rayure', 'Rayure'],
  ['bosse', 'Bosse'],
  ['fissure', 'Fissure'],
  ['vitre', 'Vitre brisée'],
  ['phare', 'Phare cassé'],
  ['pneu', 'Pneu crevé'],
];
const SEVERITIES = [
  ['legere', 'Légère'],
  ['moyenne', 'Moyenne'],
  ['grave', 'Grave'],
];
const LOCKED = ['validation', 'indemnisation'];
const money = (n) => `${Number(n || 0).toLocaleString('fr-FR')} DT`;

const NOTES_TEMPLATE =
  'Dégâts constatés cohérents avec les circonstances déclarées et les photographies fournies. '
  + 'Les pièces endommagées sont compatibles avec la nature du choc et l’estimation retenue '
  + 'couvre la remise en état conforme aux règles de l’art.';

const STORAGE_SIGNER_KEY = 'assurance_expert_signer_name';
const STORAGE_SIGNATURE_KEY = 'assurance_expert_signature_data';

const COLLISION_LABELS = {
  choc_arriere: 'Choc arrière',
  'choc arriere': 'Choc arrière',
  choc_avant: 'Choc avant',
  'choc avant': 'Choc avant',
  choc_lateral_gauche: 'Choc latéral gauche',
  'choc lateral gauche': 'Choc latéral gauche',
  choc_lateral_droit: 'Choc latéral droit',
  'choc lateral droit': 'Choc latéral droit',
  carambolage: 'Carambolage',
  stationnement: 'Véhicule à l’arrêt / stationné',
  autre: 'Autre',
};

function formatCollisionLabel(value) {
  if (!value) return '–';
  const normalized = String(value).trim().toLowerCase();
  if (COLLISION_LABELS[normalized]) return COLLISION_LABELS[normalized];
  const cleaned = String(value).replace(/[_-]+/g, ' ').trim();
  return cleaned.charAt(0).toUpperCase() + cleaned.slice(1);
}

function toDatetimeLocalValue(raw) {
  if (!raw) return '';
  const d = new Date(raw);
  if (Number.isNaN(d.getTime())) return '';
  const pad = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function parseDescriptionAndSignature(rawDescription) {
  const cleaned = String(rawDescription || '').replace('[DEMO] ', '').trim();
  if (!cleaned) {
    return { body: 'Aucune description fournie.', signature: '' };
  }
  const match = cleaned.match(/^(.*?)\s*Signature\s*:\s*(.+)$/i);
  if (match) {
    return {
      body: match[1].trim() || 'Aucune description fournie.',
      signature: match[2].trim(),
    };
  }
  return { body: cleaned, signature: '' };
}

function fetchTariff(vehicle, part, severity) {
  const params = new URLSearchParams({
    brand: vehicle?.brand || '',
    model: vehicle?.model || '',
    part,
    severity,
  });
  return api(`/api/pricing/estimate/?${params}`);
}

function scrollToId(id) {
  const el = document.getElementById(id);
  if (el) el.scrollIntoView({ behavior: 'smooth', block: 'start' });
}

function SignaturePad({ value, onChange, disabled }) {
  const canvasRef = useRef(null);
  const drawingRef = useRef(false);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!value) {
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      return;
    }
    const currentData = canvas.toDataURL('image/png');
    if (currentData !== value && value.startsWith('data:image/')) {
      const img = new Image();
      img.onload = () => {
        ctx.clearRect(0, 0, canvas.width, canvas.height);
        ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
      };
      img.src = value;
    }
  }, [value]);

  function getPos(e) {
    const canvas = canvasRef.current;
    const rect = canvas.getBoundingClientRect();
    const clientX = e.touches ? e.touches[0].clientX : e.clientX;
    const clientY = e.touches ? e.touches[0].clientY : e.clientY;
    const scaleX = canvas.width / rect.width;
    const scaleY = canvas.height / rect.height;
    return {
      x: (clientX - rect.left) * scaleX,
      y: (clientY - rect.top) * scaleY,
    };
  }

  function startDraw(e) {
    if (disabled) return;
    e.preventDefault();
    const ctx = canvasRef.current.getContext('2d');
    const { x, y } = getPos(e);
    ctx.strokeStyle = '#0f172a';
    ctx.lineWidth = 2.4;
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(x, y);
    drawingRef.current = true;
  }

  function moveDraw(e) {
    if (!drawingRef.current || disabled) return;
    e.preventDefault();
    const ctx = canvasRef.current.getContext('2d');
    const { x, y } = getPos(e);
    ctx.lineTo(x, y);
    ctx.stroke();
  }

  function endDraw() {
    if (!drawingRef.current) return;
    drawingRef.current = false;
    onChange(canvasRef.current.toDataURL('image/png'));
  }

  function clearPad() {
    const canvas = canvasRef.current;
    const ctx = canvas.getContext('2d');
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    onChange('');
  }

  return (
    <div className="field">
      <span>Signature (dessinez avec la souris ou le doigt)</span>
      <div style={{ border: '1px solid #cbd5e1', borderRadius: 8, background: '#fff', padding: 6 }}>
        <canvas
          ref={canvasRef}
          width={420}
          height={130}
          style={{ width: '100%', height: 130, touchAction: 'none', display: 'block' }}
          onMouseDown={startDraw}
          onMouseMove={moveDraw}
          onMouseUp={endDraw}
          onMouseLeave={endDraw}
          onTouchStart={startDraw}
          onTouchMove={moveDraw}
          onTouchEnd={endDraw}
        />
      </div>
      <div style={{ marginTop: 6, display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <span className="muted">{value ? 'Signature enregistrée' : 'Aucune signature tracée'}</span>
        <button type="button" className="btn btn-sm btn-ghost" onClick={clearPad} disabled={disabled}>
          Effacer la signature
        </button>
      </div>
    </div>
  );
}

function DamageRow({ d, vehicle, editable, onChange, onError }) {
  const [edit, setEdit] = useState(false);
  const [form, setForm] = useState({});
  const [hint, setHint] = useState('');
  const rejected = d.status === 'rejete';
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  function startEdit() {
    setForm({
      part: d.part,
      damage_type: d.damage_type,
      severity: d.severity,
      cost_min: d.cost_min,
      cost_max: d.cost_max,
    });
    setHint('');
    setEdit(true);
  }

  async function run(fn) {
    try {
      await fn();
      setEdit(false);
      onChange();
    } catch (e) {
      onError(e.message);
    }
  }

  async function suggest() {
    setHint('');
    if (!form.part || !form.part.trim()) {
      setHint('Indiquez la pièce.');
      return;
    }
    try {
      const r = await fetchTariff(vehicle, form.part, form.severity);
      if (!r.found) {
        setHint(r.reason);
        return;
      }
      setForm({ ...form, cost_min: r.min, cost_max: r.max });
      setHint(`Barème${r.exact ? '' : ' (approx.)'} : ${money(r.min)} – ${money(r.max)}`);
    } catch (e) {
      setHint(e.message);
    }
  }

  const patch = (body) => run(() => api(`/api/expert/damages/${d.id}/`, { method: 'PATCH', body }));
  const remove = () => run(() => api(`/api/expert/damages/${d.id}/`, { method: 'DELETE' }));
  const save = () => patch({
    ...form,
    cost_min: Number(form.cost_min),
    cost_max: Number(form.cost_max),
    status: 'confirme',
  });

  if (edit) {
    return (
      <tr>
        <td>
          <input className="cell-input" list="parts-list" value={form.part} onChange={set('part')} />
        </td>
        <td>
          <select className="cell-input" value={form.damage_type} onChange={set('damage_type')}>
            {TYPES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
          </select>
        </td>
        <td>
          <select className="cell-input" value={form.severity} onChange={set('severity')}>
            {SEVERITIES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
          </select>
        </td>
        <td>–</td>
        <td>
          <input className="cell-input small" type="number" min="0" value={form.cost_min} onChange={set('cost_min')} />
          {' – '}
          <input className="cell-input small" type="number" min="0" value={form.cost_max} onChange={set('cost_max')} />
          <div style={{ marginTop: 6 }}>
            <button type="button" className="btn btn-sm btn-ghost" onClick={suggest}>Suggérer le tarif</button>
          </div>
          {hint && <div className="muted">{hint}</div>}
        </td>
        <td>–</td>
        <td>–</td>
        <td className="row-actions">
          <button className="btn btn-sm btn-ok" onClick={save}>Enregistrer</button>
          <button className="btn btn-sm btn-ghost" onClick={() => setEdit(false)}>Annuler</button>
        </td>
      </tr>
    );
  }

  return (
    <tr className={rejected ? 'damage-rejected' : ''}>
      <td><strong>{d.part}</strong></td>
      <td>{d.damage_type_label}</td>
      <td><span className={`badge ${d.severity}`}>{d.severity_label}</span></td>
      <td>{d.source === 'ia' ? `${Math.round((d.confidence || 0) * 100)} %` : '–'}</td>
      <td>
        {money(d.cost_min)} – {money(d.cost_max)}
        <Reference d={d} />
      </td>
      <td><span className={`badge src-${d.source}`}>{d.source === 'ia' ? 'IA' : 'Expert'}</span></td>
      <td>
        <span className={`badge ${d.status}`}>{d.status_label}</span>
        {d.modified_by_expert && d.source === 'ia' && !rejected && <div className="muted">corrigé</div>}
      </td>
      <td className="row-actions">
        {editable && rejected && (
          <button className="btn btn-sm btn-ghost" onClick={() => patch({ status: 'a_valider' })}>Rétablir</button>
        )}
        {editable && !rejected && (
          <>
            {d.status !== 'confirme' && (
              <button className="btn btn-sm btn-ok" onClick={() => patch({ status: 'confirme' })}>Valider</button>
            )}
            <button className="btn btn-sm btn-ghost" onClick={startEdit}>Corriger</button>
            <button className="btn btn-sm btn-danger" onClick={remove}>
              {d.source === 'ia' ? 'Rejeter' : 'Supprimer'}
            </button>
          </>
        )}
      </td>
    </tr>
  );
}

function Reference({ d }) {
  const r = d.reference;
  if (!r) return null;
  if (!r.found) return <div className="muted">Hors barème : coût à saisir</div>;
  const approx = r.exact ? '' : ' (approx.)';
  const same = Number(r.min) === Number(d.cost_min) && Number(r.max) === Number(d.cost_max);
  if (same) return <div className="muted">✓ conforme au barème{approx}</div>;
  return <div className="muted">Barème : {money(r.min)} – {money(r.max)}{approx}</div>;
}

function Info({ label, children }) {
  const empty = children === undefined || children === null || children === '';
  return (
    <div className="info">
      <span>{label}</span>
      <strong>{empty ? '–' : children}</strong>
    </div>
  );
}

/** Jauge : fourchette estimée (bande bleue) et montant retenu (repère noir). */
function AmountGauge({ min, max, amount }) {
  const hasAmount = amount !== null && !Number.isNaN(amount);
  const top = Math.max(max, hasAmount ? amount : 0) * 1.15 || 1;
  const pct = (v) => `${Math.min(100, Math.max(0, (v / top) * 100))}%`;

  let tone = 'is-empty';
  let message = 'Saisissez le montant que vous retenez pour l’assuré.';
  if (hasAmount) {
    if (amount >= min && amount <= max) {
      tone = 'is-ok';
      message = 'Le montant est dans la fourchette estimée.';
    } else if (amount < min) {
      tone = 'is-warn';
      message = `Le montant est ${money(min - amount)} sous le minimum estimé. Précisez pourquoi dans les observations.`;
    } else {
      tone = 'is-warn';
      message = `Le montant dépasse le maximum estimé de ${money(amount - max)}. Précisez pourquoi dans les observations.`;
    }
  }

  return (
    <div>
      <div className="xp-gauge-title">Montant retenu et fourchette estimée</div>
      <div className="xp-gauge" role="img" aria-label={message}>
        <div
          className="xp-gauge-range"
          style={{ left: pct(min), width: `calc(${pct(max)} - ${pct(min)})` }}
        />
        {hasAmount && (
          <div className="xp-gauge-mark" style={{ left: pct(amount) }}>
            <span>{money(amount)}</span>
          </div>
        )}
      </div>
      <div className="xp-gauge-scale">
        <span>0 DT</span>
        <span>Estimation : {money(min)} à {money(max)}</span>
      </div>
      <div className={`xp-gauge-msg ${tone}`}>{message}</div>
    </div>
  );
}

export default function ClaimDetail() {
  const { id } = useParams();
  const [c, setC] = useState(null);
  const [parts, setParts] = useState([]);
  const [error, setError] = useState('');
  const [msg, setMsg] = useState('');
  const [notes, setNotes] = useState('');
  const [amount, setAmount] = useState('');
  const [signerName, setSignerName] = useState(
    () => localStorage.getItem(STORAGE_SIGNER_KEY) || ''
  );
  const [signatureData, setSignatureData] = useState(
    () => localStorage.getItem(STORAGE_SIGNATURE_KEY) || ''
  );
  const [signingReport, setSigningReport] = useState(false);
  const [downloadingPdf, setDownloadingPdf] = useState(false);
  const [newD, setNewD] = useState({
    part: '',
    damage_type: 'bosse',
    severity: 'moyenne',
    cost_min: '',
    cost_max: '',
  });
  const [apptForm, setApptForm] = useState({
    scheduled_at: '',
    location: '',
  });
  const [editingApptId, setEditingApptId] = useState(null);
  const [showApptForm, setShowApptForm] = useState(false);
  const [sendingAppt, setSendingAppt] = useState(false);

  function handleSignerNameChange(value) {
    setSignerName(value);
    localStorage.setItem(STORAGE_SIGNER_KEY, value);
  }

  function handleSignatureChange(value) {
    setSignatureData(value);
    if (value) {
      localStorage.setItem(STORAGE_SIGNATURE_KEY, value);
    } else {
      localStorage.removeItem(STORAGE_SIGNATURE_KEY);
    }
  }

  const syncFromClaim = useCallback((data, resetForm = false) => {
    setC(data);
    if (data) {
      setApptForm((prev) => ({
        ...prev,
        location: prev.location || data.location?.address || '',
      }));
    }
    if (resetForm && data) {
      setNotes(data.expert_notes || '');
      setAmount(data.final_amount ?? '');

      const savedName = localStorage.getItem(STORAGE_SIGNER_KEY) || '';
      const apiName = data.signed_by || data.expert?.name || data.expert?.full_name || '';
      const resolvedName = apiName || savedName;
      setSignerName(resolvedName);
      if (resolvedName) localStorage.setItem(STORAGE_SIGNER_KEY, resolvedName);

      const savedSig = localStorage.getItem(STORAGE_SIGNATURE_KEY) || '';
      const resolvedSig = data.signature_image || savedSig;
      setSignatureData(resolvedSig);
      if (resolvedSig) localStorage.setItem(STORAGE_SIGNATURE_KEY, resolvedSig);
    }
  }, []);

  const load = useCallback((resetForm = false) => (
    api(`/api/expert/claims/${id}/`)
      .then((data) => syncFromClaim(data, resetForm))
      .catch((e) => setError(e.message))
  ), [id, syncFromClaim]);

  useEffect(() => {
    load(true);
  }, [load]);

  useEffect(() => {
    api('/api/pricing/parts/').then(setParts).catch(() => {});
  }, []);

  function fail(message) {
    setMsg('');
    setError(message);
  }

  async function action(path, body, successMsg) {
    setError('');
    setMsg('');
    try {
      const data = await api(path, { method: 'POST', body });
      syncFromClaim(data, true);
      if (successMsg) setMsg(successMsg);
    } catch (e) {
      fail(e.message);
    }
  }

  const decision = () => {
    const body = {
      expert_notes: notes,
      signer_name: signerName.trim(),
      signature_image: signatureData,
    };
    if (amount !== '' && amount !== null && amount !== undefined) {
      body.final_amount = Number(amount);
    }
    return body;
  };

  async function saveNotes() {
    setError('');
    setMsg('');
    if (signerName.trim()) {
      localStorage.setItem(STORAGE_SIGNER_KEY, signerName.trim());
    }
    if (signatureData) {
      localStorage.setItem(STORAGE_SIGNATURE_KEY, signatureData);
    }
    try {
      const data = await api(`/api/expert/claims/${id}/notes/`, { method: 'PATCH', body: decision() });
      syncFromClaim(data, true);
      setMsg('Brouillon enregistré.');
    } catch (e) {
      fail(e.message);
    }
  }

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

  async function signAndSendReport() {
    setError('');
    setMsg('');
    if (!signerName.trim()) {
      fail('Saisissez votre nom pour signer le rapport d’expertise.');
      return;
    }
    if (!signatureData) {
      fail('Veuillez tracer votre signature avant d’envoyer le rapport.');
      return;
    }

    localStorage.setItem(STORAGE_SIGNER_KEY, signerName.trim());
    localStorage.setItem(STORAGE_SIGNATURE_KEY, signatureData);

    setSigningReport(true);
    try {
      const targetLocation = (apptForm.location || c?.location?.address || '').trim();
      if (apptForm.scheduled_at && targetLocation && (c.appointments || []).length === 0) {
        await api(`/api/claims/${id}/appointments/`, {
          method: 'POST',
          body: {
            scheduled_at: apptForm.scheduled_at,
            location: targetLocation,
          },
        });
      }

      const payload = {
        ...decision(),
        signer_name: signerName.trim(),
        signature_image: signatureData,
        appointment_scheduled_at: apptForm.scheduled_at || '',
        appointment_location: targetLocation,
        mark_completed: true,
      };
      const updated = await api(`/api/claims/${id}/sign-report/`, {
        method: 'POST',
        body: payload,
      });
      syncFromClaim(updated, true);
      setMsg('Rapport signé et envoyé à l’assuré.');
      await downloadPdf(updated?.number);
    } catch (err) {
      fail(err.message);
    } finally {
      setSigningReport(false);
    }
  }

  async function suggestNew() {
    setError('');
    setMsg('');
    if (!newD.part.trim()) {
      fail('Indiquez la pièce avant de demander le tarif.');
      return;
    }
    try {
      const r = await fetchTariff(c.vehicle, newD.part, newD.severity);
      if (!r.found) {
        fail(r.reason);
        return;
      }
      setNewD({ ...newD, cost_min: r.min, cost_max: r.max });
      setMsg(`Tarif du barème : ${money(r.min)} – ${money(r.max)}${r.exact ? '' : ' (approx.)'}`);
    } catch (e) {
      fail(e.message);
    }
  }

  async function addDamage(e) {
    e.preventDefault();
    setError('');
    setMsg('');
    try {
      await api(`/api/expert/claims/${id}/damages/`, {
        method: 'POST',
        body: {
          ...newD,
          cost_min: Number(newD.cost_min || 0),
          cost_max: Number(newD.cost_max || 0),
        },
      });
      setNewD({ part: '', damage_type: 'bosse', severity: 'moyenne', cost_min: '', cost_max: '' });
      await load();
      setMsg('Dommage ajouté.');
    } catch (err) {
      fail(err.message);
    }
  }

  function startEditAppointment(appt) {
    setEditingApptId(appt.id);
    setShowApptForm(true);
    setApptForm({
      scheduled_at: toDatetimeLocalValue(appt.scheduled_at),
      location: appt.location || '',
    });
    setError('');
    setMsg('');
  }

  function cancelEditAppointment() {
    setEditingApptId(null);
    setShowApptForm(false);
    setApptForm({
      scheduled_at: '',
      location: c?.location?.address || '',
    });
  }

  async function createAppointment(e) {
    e.preventDefault();
    setError('');
    setMsg('');
    if (!apptForm.scheduled_at) {
      fail('Choisissez la date et l’heure du rendez-vous.');
      return;
    }
    const targetLocation = (apptForm.location || c?.location?.address || '').trim();
    if (!targetLocation) {
      fail('Indiquez le lieu du rendez-vous sur place.');
      return;
    }

    const isUpdate = Boolean(editingApptId);
    const payload = {
      scheduled_at: apptForm.scheduled_at,
      location: targetLocation,
      expert_notes: notes,
    };
    if (amount !== '' && amount !== null && amount !== undefined) {
      const parsedAmount = Number(amount);
      if (!Number.isNaN(parsedAmount)) {
        payload.final_amount = parsedAmount;
      }
    }
    if (isUpdate) {
      payload.appointment_id = editingApptId;
    }

    setSendingAppt(true);
    try {
      const updated = await api(`/api/claims/${id}/appointments/`, {
        method: isUpdate ? 'PATCH' : 'POST',
        body: payload,
      });
      syncFromClaim(updated, true);
      setEditingApptId(null);
      setShowApptForm(false);
      setApptForm((prev) => ({ ...prev, scheduled_at: '' }));
      setMsg(
        isUpdate
          ? 'Rendez-vous mis à jour : l’assuré voit la nouvelle date.'
          : 'Rendez-vous envoyé : l’assuré le voit dans son application.'
      );
    } catch (err) {
      fail(err.message);
    } finally {
      setSendingAppt(false);
    }
  }

  if (!c) {
    return error ? <div className="error">{error}</div> : <p className="muted">Chargement...</p>;
  }

  const locked = LOCKED.includes(c.status);
  const setN = (k) => (e) => setNewD({ ...newD, [k]: e.target.value });
  const loc = c.location || {};
  const est = c.estimate || { min: 0, max: 0, note: '' };
  const hasCoords = loc.latitude != null && loc.longitude != null;
  const collisionLabel = formatCollisionLabel(c.collision_type);
  const { body: descBody, signature: descSignature } = parseDescriptionAndSignature(c.description);

  // ----- Données du parcours expert -----
  const allDamages = c.damages || [];
  const retained = allDamages.filter((d) => d.status !== 'rejete');
  const rejectedCount = allDamages.length - retained.length;
  const pendingCount = retained.filter((d) => d.status === 'a_valider').length;
  const estMin = Number(est.min || 0);
  const estMax = Number(est.max || 0);
  const estAvg = Math.round((estMin + estMax) / 2);
  const amountNum = amount === '' || amount === null || amount === undefined ? null : Number(amount);
  const appointments = c.appointments || [];

  const damagesOk = retained.length > 0 && pendingCount === 0;
  const amountOk = amountNum !== null && !Number.isNaN(amountNum) && amountNum > 0;
  const notesOk = notes.trim().length > 0;
  const signOk = signerName.trim().length > 0 && Boolean(signatureData);
  const apptOk = appointments.length > 0;
  const isSigned = Boolean(c.signed_at);

  const missing = [];
  if (!amountOk) missing.push('le montant final');
  if (!notesOk) missing.push('les observations');
  if (!signOk) missing.push('votre nom et votre signature');
  const canSend = missing.length === 0 && !signingReport;

  const step1Done = damagesOk && amountOk;
  const showForm = showApptForm || Boolean(editingApptId) || !apptOk;

  return (
    <>
      <datalist id="parts-list">
        {parts.map((p) => <option key={p} value={p} />)}
      </datalist>

      <Link className="back" to="/expert">← Retour au tableau de bord</Link>
      <div className="page-head">
        <h1>{c.number}</h1>
        <span className={`badge ${c.status}`}>{c.status_label}</span>
        <span className="muted">Déclaré le {fmtDateTime(c.created_at)}</span>
      </div>

      {error && <div className="error">{error}</div>}
      {msg && <div className="success">{msg}</div>}

      {c.status === 'attente_expertise' && (
        <div className="panel">
          <strong>Ce dossier attend votre expertise.</strong>
          <button
            className="btn btn-sm"
            style={{ marginLeft: 12 }}
            onClick={() => action(`/api/expert/claims/${id}/start/`, undefined, 'Expertise démarrée.')}
          >
            Démarrer l'expertise
          </button>
        </div>
      )}
      {locked && (
        <div className="panel">Dossier validé : il est en lecture seule.</div>
      )}

      <div className="two-col">
        <div className="panel">
          <h2>Assuré</h2>
          <Info label="Nom">{c.insured?.name}</Info>
          <Info label="Email">{c.insured?.email}</Info>
          <Info label="Téléphone">{c.insured?.phone}</Info>
          <Info label="Sinistres précédents">{String(c.insured?.previous_claims ?? 0)}</Info>
        </div>

        <div className="panel">
          <h2>Véhicule</h2>
          <Info label="Marque / modèle">{`${c.vehicle?.brand || ''} ${c.vehicle?.model || ''}`.trim()}</Info>
          <Info label="Immatriculation">{c.vehicle?.plate_number}</Info>
          <Info label="Année">{c.vehicle?.year != null ? String(c.vehicle.year) : ''}</Info>
          <Info label="N° de châssis">{c.vehicle?.vin}</Info>
        </div>

        <div className="panel">
          <h2>Contrat</h2>
          {c.contract ? (
            <>
              <Info label="Numéro">{c.contract.number}</Info>
              <Info label="Formule">{c.contract.formula}</Info>
              <Info label="Validité">{fmtDate(c.contract.start_date)} → {fmtDate(c.contract.end_date)}</Info>
              <Info label="État">{c.contract.is_active ? 'Actif' : 'Expiré'}</Info>
              <Info label="Garanties">{c.contract.guarantees}</Info>
            </>
          ) : <span className="muted">Aucun contrat rattaché.</span>}
        </div>

        <div className="panel circumstances-panel">
          <div className="circumstances-head">
            <h2>Circonstances</h2>
            {c.collision_type && (
              <span className="circumstances-pill">{collisionLabel}</span>
            )}
          </div>
          <div className="circumstances-meta">
            <Info label="Type de choc">{collisionLabel}</Info>
            <Info label="Véhicules impliqués">
              {c.vehicles_involved != null ? String(c.vehicles_involved) : ''}
            </Info>
            <Info label="Date de l'accident">
              {loc.timestamp ? fmtDateTime(loc.timestamp) : ''}
            </Info>
          </div>
          <div className="circumstances-note">
            <span className="circumstances-note-label">Déclaration</span>
            <p className="circumstances-note-body">{descBody}</p>
          </div>
          {descSignature && (
            <div className="circumstances-sig">
              <span>Signature de l’assuré</span>
              <strong>{descSignature}</strong>
            </div>
          )}
        </div>

        <div className="panel">
          <h2>Tiers impliqué</h2>
          {c.third_party ? (
            <>
              <Info label="Conducteur">{c.third_party.name}</Info>
              <Info label="Immatriculation">{c.third_party.plate_number}</Info>
              <Info label="Assurance">{c.third_party.insurer}</Info>
            </>
          ) : <span className="muted">Aucun tiers (accident sans autre véhicule).</span>}
        </div>

        <div className="panel">
          <h2>Localisation</h2>
          <Info label="Adresse">{loc.address}</Info>
          <Info label="Coordonnées GPS">
            {hasCoords ? `${loc.latitude}, ${loc.longitude}` : ''}
          </Info>
          {hasCoords && (
            <p style={{ margin: '12px 0 0' }}>
              <a
                className="link"
                target="_blank"
                rel="noreferrer"
                href={`https://www.openstreetmap.org/?mlat=${loc.latitude}&mlon=${loc.longitude}#map=16/${loc.latitude}/${loc.longitude}`}
              >
                Voir sur la carte
              </a>
            </p>
          )}
        </div>
      </div>

      <div className="panel">
        <h2>Photographies</h2>
        {(c.photos || []).length === 0 && <span className="muted">Aucune photo pour ce dossier de démonstration.</span>}
        <div className="photos">
          {(c.photos || []).map((p) => (
            <a key={p.id} href={p.image} target="_blank" rel="noreferrer">
              <img src={p.image} alt={p.angle || 'Photo du véhicule'} />
            </a>
          ))}
        </div>
      </div>

      <div className="panel">
        <h2>Analyse IA : dommages détectés</h2>
        <p className="muted" style={{ marginTop: -6 }}>
          Les coûts viennent de la table de tarification pour {c.vehicle?.brand} {c.vehicle?.model}
          {' '}(pièce et gravité). Validez, corrigez ou rejetez chaque détection :
          les corrections alimentent le taux de correction de l'IA.
        </p>
        <div className="table-wrap">
          <table>
            <thead>
              <tr>
                <th>Pièce</th><th>Type</th><th>Gravité</th><th>Confiance</th>
                <th>Coût estimé</th><th>Source</th><th>Statut</th><th>Actions</th>
              </tr>
            </thead>
            <tbody>
              {allDamages.map((d) => (
                <DamageRow
                  key={d.id}
                  d={d}
                  vehicle={c.vehicle}
                  editable={!locked}
                  onChange={() => load()}
                  onError={fail}
                />
              ))}
              {allDamages.length === 0 && (
                <tr><td colSpan="8" className="muted">Aucun dommage détecté.</td></tr>
              )}
            </tbody>
          </table>
        </div>

        {!locked && (
          <form className="add-damage" onSubmit={addDamage}>
            <strong>Ajouter un dommage oublié par l'IA</strong>
            <div className="toolbar" style={{ marginTop: 8 }}>
              <input
                required
                list="parts-list"
                placeholder="Pièce (ex. Capot)"
                value={newD.part}
                onChange={setN('part')}
              />
              <select value={newD.damage_type} onChange={setN('damage_type')}>
                {TYPES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
              </select>
              <select value={newD.severity} onChange={setN('severity')}>
                {SEVERITIES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
              </select>
              <input type="number" min="0" placeholder="Coût min (DT)" value={newD.cost_min} onChange={setN('cost_min')} />
              <input type="number" min="0" placeholder="Coût max (DT)" value={newD.cost_max} onChange={setN('cost_max')} />
              <button type="button" className="btn btn-sm btn-ghost" onClick={suggestNew}>Suggérer le tarif</button>
              <button className="btn btn-sm">Ajouter</button>
            </div>
            <div className="muted">Si vous laissez les coûts vides, le tarif du barème est appliqué automatiquement.</div>
          </form>
        )}
      </div>

      {/* ================= Parcours de l'expert ================= */}

      <div className="xp-steps">
        <button type="button" className={`xp-step ${step1Done ? 'is-done' : ''}`} onClick={() => scrollToId('etape-1')}>
          <span className="xp-step-num">{step1Done ? '✓' : '1'}</span>
          <span>
            <strong>Estimation et montant</strong>
            <small>{step1Done ? 'Terminé' : 'À compléter'}</small>
          </span>
        </button>
        <button type="button" className={`xp-step ${apptOk ? 'is-done' : 'is-optional'}`} onClick={() => scrollToId('etape-2')}>
          <span className="xp-step-num">{apptOk ? '✓' : '2'}</span>
          <span>
            <strong>Rendez-vous sur place</strong>
            <small>{apptOk ? 'Planifié' : 'Facultatif'}</small>
          </span>
        </button>
        <button type="button" className={`xp-step ${isSigned ? 'is-done' : ''}`} onClick={() => scrollToId('etape-3')}>
          <span className="xp-step-num">{isSigned ? '✓' : '3'}</span>
          <span>
            <strong>Observations et signature</strong>
            <small>{isSigned ? 'Envoyé à l’assuré' : 'À compléter'}</small>
          </span>
        </button>
      </div>

      {/* ---------- Étape 1 : estimation et montant ---------- */}
      <section className="panel xp-section" id="etape-1">
        <div className="xp-section-head">
          <span className="xp-step-num">1</span>
          <div>
            <h2>Estimation et montant final</h2>
            <p>
              L’estimation additionne les dommages que vous avez retenus ci-dessus.
              Choisissez ensuite le montant que l’assuré recevra.
            </p>
          </div>
          <span className={`xp-pill ${step1Done ? 'is-done' : ''}`}>{step1Done ? 'Terminé' : 'À compléter'}</span>
        </div>

        <div className="xp-kpis">
          <div className="xp-kpi is-main">
            <div className="xp-kpi-label">Fourchette estimée</div>
            <div className="xp-kpi-value">{money(estMin)} – {money(estMax)}</div>
            <div className="xp-kpi-sub">Moyenne : {money(estAvg)}</div>
          </div>
          <div className="xp-kpi">
            <div className="xp-kpi-label">Dommages retenus</div>
            <div className="xp-kpi-value">{retained.length}</div>
            <div className="xp-kpi-sub">sur {allDamages.length} détecté{allDamages.length > 1 ? 's' : ''}</div>
          </div>
          <div className="xp-kpi">
            <div className="xp-kpi-label">Dommages rejetés</div>
            <div className="xp-kpi-value">{rejectedCount}</div>
            <div className="xp-kpi-sub">non comptés</div>
          </div>
        </div>

        {pendingCount > 0 && (
          <div className="xp-alert is-warn">
            <span aria-hidden="true">⚠</span>
            <span>
              {pendingCount} dommage{pendingCount > 1 ? 's ne sont pas encore validés' : ' n’est pas encore validé'}.
              Validez, corrigez ou rejetez-les dans le tableau ci-dessus avant de fixer le montant.
            </span>
          </div>
        )}

        {retained.length > 0 && (
          <table className="xp-lines">
            <thead>
              <tr>
                <th>Dommage retenu</th>
                <th>Gravité</th>
                <th>Coût estimé</th>
              </tr>
            </thead>
            <tbody>
              {retained.map((d) => (
                <tr key={d.id}>
                  <td>{d.part} <span className="muted">· {d.damage_type_label}</span></td>
                  <td>{d.severity_label}</td>
                  <td>{money(d.cost_min)} – {money(d.cost_max)}</td>
                </tr>
              ))}
            </tbody>
            <tfoot>
              <tr>
                <td colSpan="2">Total estimé</td>
                <td>{money(estMin)} – {money(estMax)}</td>
              </tr>
            </tfoot>
          </table>
        )}
        {est.note && <p className="muted" style={{ marginBottom: 0 }}>{est.note}</p>}

        <div className="xp-amount">
          <div>
            <label htmlFor="final-amount">Montant final retenu (DT)</label>
            <input
              id="final-amount"
              type="number"
              min="0"
              value={amount}
              disabled={locked}
              onChange={(e) => setAmount(e.target.value)}
              placeholder="Ex. 300"
            />
            {!locked && (
              <div className="xp-quick">
                <button type="button" className="btn btn-sm btn-ghost" onClick={() => setAmount(estMin)}>Minimum</button>
                <button type="button" className="btn btn-sm btn-ghost" onClick={() => setAmount(estAvg)}>Moyenne</button>
                <button type="button" className="btn btn-sm btn-ghost" onClick={() => setAmount(estMax)}>Maximum</button>
              </div>
            )}
          </div>
          <AmountGauge min={estMin} max={estMax} amount={amountNum} />
        </div>
      </section>

      {/* ---------- Étape 2 : rendez-vous ---------- */}
      <section className="panel xp-section" id="etape-2">
        <div className="xp-section-head">
          <span className="xp-step-num">2</span>
          <div>
            <h2>Rendez-vous sur place</h2>
            <p>
              Facultatif. Si vous devez voir le véhicule, fixez une date : l’assuré la voit
              tout de suite dans son application.
            </p>
          </div>
          <span className={`xp-pill ${apptOk ? 'is-done' : 'is-info'}`}>{apptOk ? 'Planifié' : 'Facultatif'}</span>
        </div>

        {apptOk && (
          <div className="xp-appt-list">
            {appointments.map((a) => (
              <div className={`xp-appt-card ${editingApptId === a.id ? 'is-editing' : ''}`} key={a.id}>
                <div>
                  <div className="xp-appt-date">{fmtDateTime(a.scheduled_at)}</div>
                  <div className="xp-appt-loc">{a.location}</div>
                </div>
                <span className="xp-pill is-done" style={{ marginLeft: 0 }}>{a.status_label || a.status || 'Confirmé'}</span>
                <button type="button" className="btn btn-sm btn-ghost" onClick={() => startEditAppointment(a)}>
                  Modifier la date ou le lieu
                </button>
              </div>
            ))}
          </div>
        )}

        {!showForm && (
          <button
            type="button"
            className="btn btn-sm btn-ghost"
            style={{ marginTop: 12 }}
            onClick={() => setShowApptForm(true)}
          >
            Ajouter un autre rendez-vous
          </button>
        )}

        {showForm && (
          <form className="xp-appt-form" onSubmit={createAppointment}>
            <div>
              <label htmlFor="appt-scheduled-at">Date et heure</label>
              <input
                id="appt-scheduled-at"
                type="datetime-local"
                value={apptForm.scheduled_at}
                onChange={(e) => setApptForm({ ...apptForm, scheduled_at: e.target.value })}
              />
            </div>
            <div>
              <label htmlFor="appt-location">Lieu du rendez-vous</label>
              <input
                id="appt-location"
                type="text"
                placeholder={loc.address || 'Adresse du rendez-vous'}
                value={apptForm.location}
                onChange={(e) => setApptForm({ ...apptForm, location: e.target.value })}
              />
            </div>
            <div className="xp-appt-actions">
              <button type="submit" className="btn btn-sm" disabled={sendingAppt}>
                {sendingAppt
                  ? 'Envoi...'
                  : editingApptId
                    ? 'Mettre à jour le rendez-vous'
                    : 'Envoyer le rendez-vous'}
              </button>
              {(editingApptId || apptOk) && (
                <button type="button" className="btn btn-sm btn-ghost" onClick={cancelEditAppointment}>
                  Annuler
                </button>
              )}
            </div>
          </form>
        )}
        {showForm && !apptOk && (
          <p className="xp-appt-note">
            Le lieu est prérempli avec l’adresse de l’accident : modifiez-le si le rendez-vous a lieu ailleurs.
          </p>
        )}
      </section>

      {/* ---------- Étape 3 : observations et signature ---------- */}
      <section className="panel xp-section" id="etape-3">
        <div className="xp-section-head">
          <span className="xp-step-num">3</span>
          <div>
            <h2>Observations et signature</h2>
            <p>
              Rédigez vos observations et signez. Le bouton d’envoi génère le rapport PDF
              et le met à disposition de l’assuré.
            </p>
          </div>
          <span className={`xp-pill ${isSigned ? 'is-done' : ''}`}>{isSigned ? 'Envoyé' : 'À compléter'}</span>
        </div>

        {isSigned && (
          <div className="xp-alert is-ok xp-signed">
            <span aria-hidden="true">✓</span>
            <span>
              Rapport signé par <strong>{c.signed_by}</strong> le {fmtDateTime(c.signed_at)}.
              L’assuré peut le consulter dans son application. Vous pouvez le modifier et le renvoyer.
            </span>
          </div>
        )}

        <div className="xp-sign-grid">
          <div>
            <label className="field" htmlFor="expert-notes" style={{ marginTop: 0 }}>
              Observations de l’expert
            </label>
            <textarea
              id="expert-notes"
              value={notes}
              disabled={locked}
              onChange={(e) => setNotes(e.target.value)}
              placeholder="Cohérence des dégâts avec les circonstances, remarques, justification du montant..."
            />
            {!locked && (
              <div className="xp-textarea-tools">
                <span className="muted">{notes.trim().length} caractères</span>
                <button
                  type="button"
                  className="btn btn-sm btn-ghost"
                  onClick={() => setNotes(NOTES_TEMPLATE)}
                  disabled={notes.trim().length > 0}
                  title={notes.trim().length > 0 ? 'Videz le champ pour insérer le texte type' : ''}
                >
                  Insérer un texte type
                </button>
              </div>
            )}
          </div>

          <div>
            <label className="field" style={{ marginTop: 0 }}>
              Nom de l’expert signataire
              <input
                type="text"
                value={signerName}
                onChange={(e) => handleSignerNameChange(e.target.value)}
                placeholder="Ex. Afifa Bousrih"
              />
            </label>
            <SignaturePad
              value={signatureData}
              onChange={handleSignatureChange}
              disabled={signingReport}
            />
          </div>
        </div>

        <ul className="xp-checklist" aria-label="Avant d’envoyer">
          <li className={damagesOk ? 'is-ok' : 'is-warn'}>
            <span className="xp-check-mark">{damagesOk ? '✓' : '!'}</span>
            <span>
              Dommages vérifiés
              {!damagesOk && (
                <small>
                  {' '}— {retained.length === 0 ? 'aucun dommage retenu' : `${pendingCount} à valider`} (conseillé)
                </small>
              )}
            </span>
          </li>
          <li className={amountOk ? 'is-ok' : ''}>
            <span className="xp-check-mark">{amountOk ? '✓' : '○'}</span>
            <span>Montant final : {amountOk ? money(amountNum) : 'à saisir'}</span>
          </li>
          <li className={notesOk ? 'is-ok' : ''}>
            <span className="xp-check-mark">{notesOk ? '✓' : '○'}</span>
            <span>Observations {notesOk ? 'rédigées' : 'à rédiger'}</span>
          </li>
          <li className={signOk ? 'is-ok' : ''}>
            <span className="xp-check-mark">{signOk ? '✓' : '○'}</span>
            <span>Nom et signature {signOk ? 'prêts' : 'à compléter'}</span>
          </li>
          <li className={apptOk ? 'is-ok' : ''}>
            <span className="xp-check-mark">{apptOk ? '✓' : '–'}</span>
            <span>
              Rendez-vous {apptOk ? `le ${fmtDateTime(appointments[0].scheduled_at)}` : <small>non prévu (facultatif)</small>}
            </span>
          </li>
        </ul>

        <div className="xp-actions">
          <button
            type="button"
            className="btn btn-ok xp-send"
            disabled={!canSend}
            onClick={signAndSendReport}
          >
            {signingReport ? 'Envoi en cours...' : 'Signer et envoyer à l’assuré'}
          </button>
          <button
            type="button"
            className="btn btn-ghost"
            disabled={downloadingPdf}
            onClick={() => downloadPdf(c.number)}
          >
            {downloadingPdf ? 'Téléchargement...' : 'Voir le PDF actuel'}
          </button>
          {!locked && (
            <button type="button" className="btn btn-ghost" onClick={saveNotes}>
              Enregistrer le brouillon
            </button>
          )}
          {!locked && c.status === 'expertise' && (
            <button
              type="button"
              className="btn btn-ghost"
              onClick={() => action(`/api/expert/claims/${id}/validate/`, decision(), 'Dossier validé.')}
            >
              Valider le dossier
            </button>
          )}
          {!canSend && !signingReport && (
            <p className="xp-missing">
              Pour envoyer, il manque : {missing.join(', ')}.
            </p>
          )}
        </div>
        {c.status === 'attente_expertise' && (
          <p className="muted">Démarrez l’expertise en haut de page pour pouvoir valider le dossier.</p>
        )}
      </section>
    </>
  );
}