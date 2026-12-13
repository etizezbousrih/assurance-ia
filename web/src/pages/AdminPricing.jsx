import { useEffect, useMemo, useState } from "react";
import { api } from "../api.js";

const PIECE_IMAGE_OPTIONS = [
  { label: "Pare-choc avant", value: "/images/pieces/pare-choc-avant.jpg" },
  { label: "Pare-choc arrière", value: "/images/pieces/pare-choc-arriere.jpg" },
  { label: "Rétroviseur", value: "/images/pieces/retroviseur.jpg" },
  { label: "Phare avant", value: "/images/pieces/phare-avant.jpg" },
  { label: "Feu arrière", value: "/images/pieces/feu-arriere.jpg" },
  { label: "Aile avant", value: "/images/pieces/aile-avant.jpg" },
  { label: "Portière avant", value: "/images/pieces/portiere-avant.jpg" },
  { label: "Capot", value: "/images/pieces/capot.jpg" },
  { label: "Pare-brise", value: "/images/pieces/pare-brise.jpg" },
  { label: "Pneu", value: "/images/pieces/pneu.jpg" },
  { label: "Portière arrière", value: "/images/pieces/portiere-arriere.jpg" },
  { label: "Toit", value: "/images/pieces/toit.jpg" },
  { label: "Vitre-latérale", value: "/images/pieces/vitre-laterale.jpg" },
];

const SEVERITIES = ["Faible", "Moyenne", "Élevée"];
const CATEGORIES = ["Économique", "Moyenne", "Premium"];

const SEVERITY_COLORS = {
  Faible: { bg: "#ecfdf5", fg: "#047857" },
  Moyenne: { bg: "#fffbeb", fg: "#b45309" },
  Élevée: { bg: "#fef2f2", fg: "#b91c1c" },
};

const CATEGORY_COLORS = {
  Économique: { bg: "#eff6ff", fg: "#1d4ed8" },
  Moyenne: { bg: "#f5f3ff", fg: "#6d28d9" },
  Premium: { bg: "#fff7ed", fg: "#c2410c" },
};

/* ------------------------------------------------------------------ */
/* Images de voitures : un catalogue (galerie) par modèle              */
/* Placez vos photos dans  public/images/cars/                         */
/*   audi-a3.jpg      (photo principale = carte du catalogue)          */
/*   audi-a3-2.jpg, audi-a3-3.jpg ... jusqu'à audi-a3-8.jpg (galerie)   */
/* Formats acceptés : jpg, jpeg, png, webp.                            */
/* Nom = marque-modele en minuscules, sans accent, séparés par "-".    */
/* La galerie s'arrête à la première photo numérotée manquante.        */
/* ------------------------------------------------------------------ */
const IMAGE_EXTENSIONS = ["jpg", "jpeg", "png", "webp"];
const MAX_GALLERY_IMAGES = 8;

const slugify = (value) =>
  String(value || "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");

const carImageBase = (brand, model) => `${slugify(brand)}-${slugify(model)}`;

// Toutes les URL possibles (une par extension) pour la photo numéro n.
const carImageSources = (brand, model, n = 1) => {
  const suffix = n === 1 ? "" : `-${n}`;
  return IMAGE_EXTENSIONS.map(
    (ext) => `/images/cars/${carImageBase(brand, model)}${suffix}.${ext}`
  );
};

const loadImage = (src) =>
  new Promise((resolve) => {
    const img = new Image();
    img.onload = () => resolve(true);
    img.onerror = () => resolve(false);
    img.src = src;
  });

// Retourne la première URL existante parmi une liste, ou null.
const firstExistingImage = async (sources) => {
  for (const src of sources) {
    if (await loadImage(src)) return src;
  }
  return null;
};

const dominantCategory = (counts) => {
  const entries = Object.entries(counts).sort((a, b) => b[1] - a[1]);
  return entries.length ? entries[0][0] : "";
};

const formatDT = (value) => `${Number(value ?? 0)} DT`;

const STYLES = `
.ap-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); gap: 16px; }
.ap-parts { display: grid; grid-template-columns: repeat(auto-fill, minmax(340px, 1fr)); gap: 16px; }
.ap-card { background: #fff; border: 1px solid #e2e8f0; border-radius: 16px; padding: 0; cursor: pointer;
  text-align: left; overflow: hidden; transition: transform .15s ease, box-shadow .15s ease, border-color .15s ease; }
.ap-card:hover { transform: translateY(-3px); box-shadow: 0 10px 24px rgba(15, 23, 42, .12); border-color: #94a3b8; }
.ap-card:focus-visible { outline: 3px solid #2563eb; outline-offset: 2px; }
.ap-btn { padding: 7px 14px; border-radius: 8px; border: 1px solid #cbd5e1; background: #fff; cursor: pointer; font-size: .9rem; }
.ap-btn:hover { background: #f1f5f9; }
.ap-btn:disabled { opacity: .6; cursor: not-allowed; }
.ap-input { padding: 9px 12px; border-radius: 8px; border: 1px solid #cbd5e1; background: #fff; font-size: .95rem; }
`;

function CarSilhouette({ maxWidth = "70%" }) {
  return (
    <svg
      viewBox="0 0 200 90"
      role="img"
      aria-label="Voiture (image non disponible)"
      style={{ width: "100%", maxWidth, color: "#94a3b8" }}
    >
      <path
        d="M10 64 Q12 50 30 46 L56 29 Q63 24 76 24 L126 24 Q139 24 147 30 L169 46 Q190 50 190 64 L190 72 L10 72 Z"
        fill="currentColor"
        opacity="0.35"
      />
      <path
        d="M62 31 L78 28 L98 28 L98 45 L48 45 Z M106 28 L126 28 L142 45 L106 45 Z"
        fill="#fff"
        opacity="0.75"
      />
      <circle cx="53" cy="72" r="14" fill="#475569" />
      <circle cx="53" cy="72" r="6" fill="#e2e8f0" />
      <circle cx="148" cy="72" r="14" fill="#475569" />
      <circle cx="148" cy="72" r="6" fill="#e2e8f0" />
    </svg>
  );
}

/** Miniature utilisée dans les cartes du catalogue. */
function CarThumb({ brand, model }) {
  const sources = useMemo(() => carImageSources(brand, model, 1), [brand, model]);
  const [index, setIndex] = useState(0);

  if (index >= sources.length) return <CarSilhouette />;

  return (
    <img
      key={sources[index]}
      src={sources[index]}
      alt={`${brand} ${model}`}
      loading="lazy"
      onError={() => setIndex((i) => i + 1)}
      style={{ width: "100%", height: "100%", objectFit: "contain" }}
    />
  );
}

const NAV_BUTTON_STYLE = {
  position: "absolute",
  top: "50%",
  transform: "translateY(-50%)",
  width: 44,
  height: 44,
  borderRadius: "50%",
  border: "1px solid #cbd5e1",
  background: "rgba(255,255,255,0.92)",
  boxShadow: "0 2px 8px rgba(15,23,42,.18)",
  cursor: "pointer",
  fontSize: "1.6rem",
  lineHeight: 1,
  color: "#0f172a",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
};

/** Catalogue d'images d'un modèle : grande image + flèches + miniatures. */
function CarGallery({ brand, model }) {
  const [images, setImages] = useState([]);
  const [active, setActive] = useState(0);
  const [touchStartX, setTouchStartX] = useState(null);

  useEffect(() => {
    let cancelled = false;
    setImages([]);
    setActive(0);

    (async () => {
      const found = [];
      for (let n = 1; n <= MAX_GALLERY_IMAGES; n += 1) {
        const hit = await firstExistingImage(carImageSources(brand, model, n));
        if (cancelled) return;
        if (!hit) break; // la galerie s'arrête à la première photo manquante
        found.push(hit);
        setImages([...found]);
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [brand, model]);

  const total = images.length;
  const current = total ? images[active] : null;

  const goPrev = () => setActive((i) => (i - 1 + total) % total);
  const goNext = () => setActive((i) => (i + 1) % total);

  const handleKeyDown = (e) => {
    if (total < 2) return;
    if (e.key === "ArrowLeft") {
      e.preventDefault();
      goPrev();
    } else if (e.key === "ArrowRight") {
      e.preventDefault();
      goNext();
    }
  };

  const handleTouchEnd = (e) => {
    if (touchStartX === null || total < 2) return;
    const delta = e.changedTouches[0].clientX - touchStartX;
    if (Math.abs(delta) > 50) {
      if (delta > 0) goPrev();
      else goNext();
    }
    setTouchStartX(null);
  };

  const mainName = `${carImageBase(brand, model)}.jpg`;

  return (
    <div tabIndex={0} onKeyDown={handleKeyDown} style={{ outline: "none" }}>
      <div
        onTouchStart={(e) => setTouchStartX(e.touches[0].clientX)}
        onTouchEnd={handleTouchEnd}
        style={{
          position: "relative",
          height: 320,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          background: "radial-gradient(circle at 50% 40%, #ffffff 0%, #e2e8f0 100%)",
          borderRadius: 16,
          overflow: "hidden",
        }}
      >
        {current ? (
          <img
            key={current}
            src={current}
            alt={`${brand} ${model} (photo ${active + 1} sur ${total})`}
            style={{ maxWidth: "100%", maxHeight: "100%", objectFit: "contain" }}
          />
        ) : (
          <div style={{ width: "100%", textAlign: "center" }}>
            <CarSilhouette maxWidth="360px" />
            <p style={{ margin: "8px 0 0", color: "#64748b", fontSize: ".85rem" }}>
              Ajoutez <code>public/images/cars/{mainName}</code> pour afficher la photo
            </p>
          </div>
        )}

        {total > 1 && (
          <>
            <button
              type="button"
              aria-label="Photo précédente"
              onClick={goPrev}
              style={{ ...NAV_BUTTON_STYLE, left: 12 }}
            >
              ‹
            </button>
            <button
              type="button"
              aria-label="Photo suivante"
              onClick={goNext}
              style={{ ...NAV_BUTTON_STYLE, right: 12 }}
            >
              ›
            </button>
            <span
              style={{
                position: "absolute",
                right: 12,
                bottom: 10,
                padding: "3px 10px",
                borderRadius: 999,
                background: "rgba(15,23,42,.75)",
                color: "#fff",
                fontSize: ".8rem",
                fontWeight: 700,
              }}
            >
              {active + 1} / {total}
            </span>
          </>
        )}
      </div>

      {total > 1 && (
        <div
          style={{
            display: "flex",
            justifyContent: "center",
            flexWrap: "wrap",
            gap: 10,
            marginTop: 12,
          }}
        >
          {images.map((src, index) => (
            <button
              key={src}
              type="button"
              onClick={() => setActive(index)}
              aria-label={`Voir la photo ${index + 1}`}
              style={{
                width: 84,
                height: 56,
                padding: 0,
                borderRadius: 10,
                overflow: "hidden",
                cursor: "pointer",
                background: "#fff",
                border: index === active ? "3px solid #2563eb" : "1px solid #cbd5e1",
              }}
            >
              <img
                src={src}
                alt=""
                style={{ width: "100%", height: "100%", objectFit: "cover" }}
              />
            </button>
          ))}
        </div>
      )}
    </div>
  );
}

/** Liste des noms de fichiers attendus + état (trouvé / manquant). */
function ImageChecklist({ vehicles }) {
  const [status, setStatus] = useState({});
  const [copied, setCopied] = useState("");

  useEffect(() => {
    let cancelled = false;
    setStatus({});

    vehicles.forEach(async (v) => {
      const hit = await firstExistingImage(carImageSources(v.brand, v.model, 1));
      if (!cancelled) setStatus((prev) => ({ ...prev, [v.key]: Boolean(hit) }));
    });

    return () => {
      cancelled = true;
    };
  }, [vehicles]);

  const fileName = (v) => `${carImageBase(v.brand, v.model)}.jpg`;
  const foundCount = vehicles.filter((v) => status[v.key] === true).length;
  const missing = vehicles.filter((v) => status[v.key] !== true);

  const copy = async (list, label) => {
    try {
      await navigator.clipboard.writeText(list.map(fileName).join("\n"));
      setCopied(label);
      setTimeout(() => setCopied(""), 2000);
    } catch {
      setCopied("Copie impossible");
    }
  };

  return (
    <div
      style={{
        background: "#fff",
        border: "1px solid #e2e8f0",
        borderRadius: 12,
        padding: 16,
        marginBottom: 24,
      }}
    >
      <div style={{ display: "flex", flexWrap: "wrap", gap: 10, alignItems: "center" }}>
        <strong style={{ flex: 1 }}>
          Images de voitures : {foundCount} / {vehicles.length} modèles avec photo
        </strong>
        <button type="button" className="ap-btn" onClick={() => copy(vehicles, "Tous les noms copiés")}>
          Copier tous les noms
        </button>
        <button type="button" className="ap-btn" onClick={() => copy(missing, "Noms manquants copiés")}>
          Copier les manquants
        </button>
        {copied && <span style={{ color: "#15803d", fontSize: ".85rem" }}>{copied}</span>}
      </div>

      <p style={{ margin: "8px 0 12px", color: "#64748b", fontSize: ".85rem" }}>
        Placez les photos dans <code>public/images/cars/</code> avec exactement ces noms
        (jpg, png ou webp). Pour la galerie d'un modèle, ajoutez{" "}
        <code>-2</code>, <code>-3</code> ... jusqu'à <code>-{MAX_GALLERY_IMAGES}</code> avant l'extension
        (ex. <code>audi-a3-2.jpg</code>), sans trou dans la numérotation. Rechargez ensuite la page.
      </p>

      <div
        style={{
          maxHeight: 260,
          overflowY: "auto",
          display: "grid",
          gridTemplateColumns: "repeat(auto-fill, minmax(260px, 1fr))",
          gap: "4px 16px",
        }}
      >
        {vehicles.map((v) => (
          <div key={v.key} style={{ fontSize: ".85rem", display: "flex", gap: 8 }}>
            <span style={{ color: status[v.key] ? "#16a34a" : "#dc2626", fontWeight: 700 }}>
              {status[v.key] === undefined ? "…" : status[v.key] ? "✓" : "✗"}
            </span>
            <code>{fileName(v)}</code>
          </div>
        ))}
      </div>
    </div>
  );
}

function Badge({ children, colors }) {
  return (
    <span
      style={{
        display: "inline-block",
        padding: "3px 10px",
        borderRadius: 999,
        fontSize: ".78rem",
        fontWeight: 700,
        background: colors?.bg || "#f1f5f9",
        color: colors?.fg || "#334155",
      }}
    >
      {children}
    </span>
  );
}

export default function AdminPricing() {
  const [rules, setRules] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [successMessage, setSuccessMessage] = useState("");

  // Filtres du catalogue
  const [searchQuery, setSearchQuery] = useState("");
  const [brandFilter, setBrandFilter] = useState("");
  const [categoryFilter, setCategoryFilter] = useState("");
  const [showChecklist, setShowChecklist] = useState(false);

  // Modèle ouvert + recherche de pièce
  const [selectedKey, setSelectedKey] = useState(null);
  const [partQuery, setPartQuery] = useState("");

  // Édition d'une ligne
  const [editingId, setEditingId] = useState(null);
  const [editForm, setEditForm] = useState({
    price_min: "",
    price_max: "",
    category: "Économique",
  });
  const [savingId, setSavingId] = useState(null);
  const [savingPart, setSavingPart] = useState(null);

  const fetchRules = async () => {
    setLoading(true);
    setError("");
    try {
      const data = await api("/api/pricing/rules/");
      setRules(Array.isArray(data) ? data : data?.results || []);
    } catch (err) {
      setError(err.message || "Impossible de charger les règles de tarification.");
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchRules();
  }, []);

  /* ---------------- Regroupement par véhicule ---------------- */
  const vehicles = useMemo(() => {
    const map = new Map();

    for (const r of rules) {
      if (!r.brand || !r.model) continue;
      const key = `${r.brand}||${r.model}`;

      if (!map.has(key)) {
        map.set(key, {
          key,
          brand: r.brand,
          model: r.model,
          count: 0,
          min: Infinity,
          max: 0,
          categories: {},
          parts: new Set(),
        });
      }

      const v = map.get(key);
      v.count += 1;
      v.parts.add(r.part);
      v.min = Math.min(v.min, Number(r.price_min ?? 0));
      v.max = Math.max(v.max, Number(r.price_max ?? 0));
      v.categories[r.category] = (v.categories[r.category] || 0) + 1;
    }

    return [...map.values()]
      .map((v) => ({
        key: v.key,
        brand: v.brand,
        model: v.model,
        count: v.count,
        partsCount: v.parts.size,
        min: v.min === Infinity ? 0 : v.min,
        max: v.max,
        category: dominantCategory(v.categories),
      }))
      .sort(
        (a, b) =>
          a.brand.localeCompare(b.brand, "fr") || a.model.localeCompare(b.model, "fr")
      );
  }, [rules]);

  const allBrands = useMemo(
    () => [...new Set(vehicles.map((v) => v.brand))].sort((a, b) => a.localeCompare(b, "fr")),
    [vehicles]
  );

  const filteredVehicles = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return vehicles.filter((v) => {
      if (brandFilter && v.brand !== brandFilter) return false;
      if (categoryFilter && v.category !== categoryFilter) return false;
      if (q && !`${v.brand} ${v.model}`.toLowerCase().includes(q)) return false;
      return true;
    });
  }, [vehicles, searchQuery, brandFilter, categoryFilter]);

  const vehiclesByBrand = useMemo(() => {
    const map = new Map();
    for (const v of filteredVehicles) {
      if (!map.has(v.brand)) map.set(v.brand, []);
      map.get(v.brand).push(v);
    }
    return [...map.entries()];
  }, [filteredVehicles]);

  const selectedVehicle = useMemo(
    () => vehicles.find((v) => v.key === selectedKey) || null,
    [vehicles, selectedKey]
  );

  /* ---------------- Pièces du modèle ouvert ---------------- */
  const partGroups = useMemo(() => {
    if (!selectedVehicle) return [];
    const map = new Map();

    for (const r of rules) {
      if (r.brand !== selectedVehicle.brand || r.model !== selectedVehicle.model) continue;

      if (!map.has(r.part)) {
        map.set(r.part, { part: r.part, image_url: r.image_url || "", rules: [] });
      }
      const group = map.get(r.part);
      group.rules.push(r);
      if (!group.image_url && r.image_url) group.image_url = r.image_url;
    }

    return [...map.values()]
      .map((g) => ({
        ...g,
        rules: [...g.rules].sort(
          (a, b) => SEVERITIES.indexOf(a.severity) - SEVERITIES.indexOf(b.severity)
        ),
      }))
      .sort((a, b) => a.part.localeCompare(b.part, "fr"));
  }, [rules, selectedVehicle]);

  const visibleParts = useMemo(() => {
    const q = partQuery.trim().toLowerCase();
    if (!q) return partGroups;
    return partGroups.filter((g) => g.part?.toLowerCase().includes(q));
  }, [partGroups, partQuery]);

  /* ---------------- Actions ---------------- */
  const openVehicle = (vehicle) => {
    setSelectedKey(vehicle.key);
    setPartQuery("");
    setEditingId(null);
    setError("");
    setSuccessMessage("");
    window.scrollTo({ top: 0, behavior: "smooth" });
  };

  const closeVehicle = () => {
    setSelectedKey(null);
    setEditingId(null);
    setError("");
    setSuccessMessage("");
  };

  const startEdit = (rule) => {
    setSuccessMessage("");
    setError("");
    setEditingId(rule.id);
    setEditForm({
      price_min: rule.price_min ?? 0,
      price_max: rule.price_max ?? 0,
      category: rule.category || "Économique",
    });
  };

  const cancelEdit = () => {
    setEditingId(null);
    setEditForm({ price_min: "", price_max: "", category: "Économique" });
  };

  const handleSave = async (id) => {
    setError("");
    setSuccessMessage("");

    const minVal = Number(editForm.price_min);
    const maxVal = Number(editForm.price_max);

    if (Number.isNaN(minVal) || Number.isNaN(maxVal) || minVal < 0 || maxVal < 0) {
      setError("Veuillez saisir des montants positifs valides (en DT).");
      return;
    }

    if (minVal > maxVal) {
      setError("Le prix minimum doit être inférieur ou égal au prix maximum.");
      return;
    }

    setSavingId(id);
    try {
      const updated = await api(`/api/pricing/rules/${id}/`, {
        method: "PATCH",
        body: {
          price_min: minVal,
          price_max: maxVal,
          category: editForm.category,
        },
      });

      setRules((prev) => prev.map((item) => (item.id === id ? updated : item)));
      setEditingId(null);
      setSuccessMessage(
        `Tarif mis à jour : ${updated.brand} ${updated.model} — ${updated.part} (${updated.severity}).`
      );
    } catch (err) {
      setError(err.message || "Erreur lors de l'enregistrement.");
    } finally {
      setSavingId(null);
    }
  };

  // Change l'image d'une pièce pour ses 3 niveaux de gravité d'un coup.
  const changePartImage = async (group, value) => {
    setError("");
    setSuccessMessage("");
    setSavingPart(group.part);

    try {
      const updatedList = await Promise.all(
        group.rules.map((rule) =>
          api(`/api/pricing/rules/${rule.id}/`, {
            method: "PATCH",
            body: { image_url: value || null },
          })
        )
      );
      const byId = new Map(updatedList.map((u) => [u.id, u]));
      setRules((prev) => prev.map((item) => byId.get(item.id) || item));
      setSuccessMessage(`Image mise à jour pour « ${group.part} ».`);
    } catch (err) {
      setError(err.message || "Erreur lors du changement d'image.");
    } finally {
      setSavingPart(null);
    }
  };

  const resetFilters = () => {
    setSearchQuery("");
    setBrandFilter("");
    setCategoryFilter("");
  };

  /* ---------------- Rendu ---------------- */
  return (
    <div style={{ padding: "24px", maxWidth: "1280px", margin: "0 auto" }}>
      <style>{STYLES}</style>

      <div
        style={{
          display: "flex",
          justifyContent: "space-between",
          alignItems: "center",
          flexWrap: "wrap",
          gap: "12px",
          marginBottom: "20px",
        }}
      >
        <div>
          <h1 style={{ margin: 0, fontSize: "1.6rem" }}>
            Administration des tarifs de réparation 
          </h1>
          <p style={{ margin: "4px 0 0", color: "#64748b" }}>
            {vehicles.length} modèle(s) · {allBrands.length} marque(s) · {rules.length} règle(s)
          </p>
        </div>
       
      </div>

      {error && (
        <div
          role="alert"
          style={{
            padding: "12px 16px",
            borderRadius: "8px",
            background: "#fef2f2",
            color: "#b91c1c",
            border: "1px solid #fecaca",
            marginBottom: "16px",
          }}
        >
          {error}
        </div>
      )}

      {successMessage && (
        <div
          role="status"
          style={{
            padding: "12px 16px",
            borderRadius: "8px",
            background: "#f0fdf4",
            color: "#15803d",
            border: "1px solid #bbf7d0",
            marginBottom: "16px",
          }}
        >
          {successMessage}
        </div>
      )}

      {loading ? (
        <p>Chargement des tarifs...</p>
      ) : selectedVehicle ? (
        /* ================= DÉTAIL D'UN MODÈLE ================= */
        <div>
          <button type="button" className="ap-btn" onClick={closeVehicle} style={{ marginBottom: 16 }}>
            ← Retour au catalogue
          </button>

          {/* Image au centre */}
          <div
            style={{
              background: "#fff",
              border: "1px solid #e2e8f0",
              borderRadius: 20,
              padding: 20,
              marginBottom: 24,
            }}
          >
            <CarGallery
              key={selectedVehicle.key}
              brand={selectedVehicle.brand}
              model={selectedVehicle.model}
            />

            {/* Informations en dessous */}
            <div style={{ textAlign: "center", marginTop: 20 }}>
              <div
                style={{
                  color: "#64748b",
                  fontWeight: 700,
                  letterSpacing: 2,
                  textTransform: "uppercase",
                  fontSize: ".85rem",
                }}
              >
                {selectedVehicle.brand}
              </div>
              <h2 style={{ margin: "4px 0 10px", fontSize: "2rem" }}>{selectedVehicle.model}</h2>
              <Badge colors={CATEGORY_COLORS[selectedVehicle.category]}>
                {selectedVehicle.category || "Catégorie non définie"}
              </Badge>
            </div>

            <div
              style={{
                display: "grid",
                gridTemplateColumns: "repeat(auto-fit, minmax(160px, 1fr))",
                gap: 12,
                marginTop: 20,
              }}
            >
              {[
                ["Pièces", selectedVehicle.partsCount],
                ["Règles tarifaires", selectedVehicle.count],
                ["Prix le plus bas", formatDT(selectedVehicle.min)],
                ["Prix le plus haut", formatDT(selectedVehicle.max)],
              ].map(([label, value]) => (
                <div
                  key={label}
                  style={{
                    background: "#f8fafc",
                    border: "1px solid #e2e8f0",
                    borderRadius: 12,
                    padding: "12px 14px",
                    textAlign: "center",
                  }}
                >
                  <div style={{ color: "#64748b", fontSize: ".8rem" }}>{label}</div>
                  <div style={{ fontWeight: 800, fontSize: "1.2rem", marginTop: 2 }}>{value}</div>
                </div>
              ))}
            </div>
          </div>

          {/* Pièces */}
          <div
            style={{
              display: "flex",
              justifyContent: "space-between",
              alignItems: "center",
              flexWrap: "wrap",
              gap: 12,
              marginBottom: 14,
            }}
          >
            <h3 style={{ margin: 0 }}>Tarifs par pièce ({visibleParts.length})</h3>
            <input
              className="ap-input"
              type="text"
              placeholder="Rechercher une pièce..."
              value={partQuery}
              onChange={(e) => setPartQuery(e.target.value)}
              style={{ minWidth: 240 }}
            />
          </div>

          {visibleParts.length === 0 ? (
            <p>Aucune pièce ne correspond à la recherche.</p>
          ) : (
            <div className="ap-parts">
              {visibleParts.map((group) => (
                <div
                  key={group.part}
                  style={{
                    background: "#fff",
                    border: "1px solid #e2e8f0",
                    borderRadius: 16,
                    padding: 16,
                  }}
                >
                  <div style={{ display: "flex", gap: 12, alignItems: "center", marginBottom: 12 }}>
                    <div
                      style={{
                        width: 76,
                        height: 54,
                        flexShrink: 0,
                        borderRadius: 8,
                        border: "1px solid #cbd5e1",
                        background: "#f8fafc",
                        display: "flex",
                        alignItems: "center",
                        justifyContent: "center",
                        overflow: "hidden",
                      }}
                    >
                      {group.image_url ? (
                        <img
                          src={group.image_url}
                          alt={group.part}
                          onError={(e) => {
                            e.currentTarget.style.display = "none";
                          }}
                          style={{ width: "100%", height: "100%", objectFit: "cover" }}
                        />
                      ) : (
                        <span style={{ color: "#94a3b8" }}>–</span>
                      )}
                    </div>

                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div style={{ fontWeight: 800, fontSize: "1.02rem" }}>{group.part}</div>
                      <select
                        aria-label={`Image de la pièce ${group.part}`}
                        value={group.image_url}
                        disabled={savingPart === group.part}
                        onChange={(e) => changePartImage(group, e.target.value)}
                        style={{
                          marginTop: 6,
                          padding: "4px 6px",
                          borderRadius: 6,
                          fontSize: ".8rem",
                          maxWidth: "100%",
                          border: "1px solid #cbd5e1",
                        }}
                      >
                        <option value="">-- Choisir une image --</option>
                        {PIECE_IMAGE_OPTIONS.map((opt) => (
                          <option key={opt.value} value={opt.value}>
                            {opt.label}
                          </option>
                        ))}
                      </select>
                      {savingPart === group.part && (
                        <span style={{ marginLeft: 8, color: "#64748b", fontSize: ".8rem" }}>
                          Enregistrement...
                        </span>
                      )}
                    </div>
                  </div>

                  <div style={{ borderTop: "1px solid #e2e8f0" }}>
                    {group.rules.map((rule) => {
                      const isEditing = editingId === rule.id;

                      return (
                        <div
                          key={rule.id}
                          style={{
                            display: "flex",
                            alignItems: "center",
                            gap: 10,
                            flexWrap: "wrap",
                            padding: "10px 0",
                            borderBottom: "1px solid #f1f5f9",
                          }}
                        >
                          <div style={{ width: 84 }}>
                            <Badge colors={SEVERITY_COLORS[rule.severity]}>{rule.severity}</Badge>
                          </div>

                          {isEditing ? (
                            <div
                              style={{
                                display: "flex",
                                gap: 8,
                                flexWrap: "wrap",
                                alignItems: "center",
                                flex: 1,
                              }}
                            >
                              <input
                                className="ap-input"
                                type="number"
                                min="0"
                                aria-label="Prix minimum"
                                value={editForm.price_min}
                                onChange={(e) =>
                                  setEditForm((prev) => ({ ...prev, price_min: e.target.value }))
                                }
                                style={{ width: 80 }}
                              />
                              <span>→</span>
                              <input
                                className="ap-input"
                                type="number"
                                min="0"
                                aria-label="Prix maximum"
                                value={editForm.price_max}
                                onChange={(e) =>
                                  setEditForm((prev) => ({ ...prev, price_max: e.target.value }))
                                }
                                style={{ width: 80 }}
                              />
                              <span style={{ color: "#64748b" }}>DT</span>
                              <select
                                className="ap-input"
                                aria-label="Catégorie"
                                value={editForm.category}
                                onChange={(e) =>
                                  setEditForm((prev) => ({ ...prev, category: e.target.value }))
                                }
                              >
                                {CATEGORIES.map((cat) => (
                                  <option key={cat} value={cat}>
                                    {cat}
                                  </option>
                                ))}
                              </select>
                              <button
                                type="button"
                                disabled={savingId === rule.id}
                                onClick={() => handleSave(rule.id)}
                                style={{
                                  padding: "7px 12px",
                                  borderRadius: 8,
                                  border: "none",
                                  background: "#16a34a",
                                  color: "#fff",
                                  cursor: "pointer",
                                }}
                              >
                                {savingId === rule.id ? "..." : "Enregistrer"}
                              </button>
                              <button
                                type="button"
                                className="ap-btn"
                                disabled={savingId === rule.id}
                                onClick={cancelEdit}
                              >
                                Annuler
                              </button>
                            </div>
                          ) : (
                            <>
                              <div style={{ flex: 1, fontWeight: 700 }}>
                                {formatDT(rule.price_min)}{" "}
                                <span style={{ color: "#94a3b8", fontWeight: 400 }}>→</span>{" "}
                                {formatDT(rule.price_max)}
                              </div>
                              <button type="button" className="ap-btn" onClick={() => startEdit(rule)}>
                                Modifier
                              </button>
                            </>
                          )}
                        </div>
                      );
                    })}
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      ) : (
        /* ================= CATALOGUE PAR MARQUE ================= */
        <div>
          {showChecklist && <ImageChecklist vehicles={vehicles} />}

          <div
            style={{
              display: "grid",
              gridTemplateColumns: "repeat(auto-fit, minmax(180px, 1fr))",
              gap: "12px",
              background: "#f8fafc",
              padding: "16px",
              borderRadius: "12px",
              border: "1px solid #e2e8f0",
              marginBottom: "24px",
            }}
          >
            <input
              className="ap-input"
              type="text"
              placeholder="Rechercher (marque, modèle)..."
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
            />

            <select
              className="ap-input"
              value={brandFilter}
              onChange={(e) => setBrandFilter(e.target.value)}
            >
              <option value="">Toutes les marques</option>
              {allBrands.map((b) => (
                <option key={b} value={b}>
                  {b}
                </option>
              ))}
            </select>

            <select
              className="ap-input"
              value={categoryFilter}
              onChange={(e) => setCategoryFilter(e.target.value)}
            >
              <option value="">Toutes les catégories</option>
              {CATEGORIES.map((c) => (
                <option key={c} value={c}>
                  {c}
                </option>
              ))}
            </select>

            <button type="button" className="ap-btn" onClick={resetFilters}>
              Réinitialiser les filtres
            </button>
          </div>

          {vehiclesByBrand.length === 0 ? (
            <p>Aucun modèle ne correspond aux critères sélectionnés.</p>
          ) : (
            vehiclesByBrand.map(([brand, list]) => (
              <section key={brand} style={{ marginBottom: 32 }}>
                <div
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 12,
                    marginBottom: 14,
                    paddingBottom: 10,
                    borderBottom: "2px solid #e2e8f0",
                  }}
                >
                  <span
                    style={{
                      width: 40,
                      height: 40,
                      borderRadius: 12,
                      background: "#0f2a52",
                      color: "#fff",
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "center",
                      fontWeight: 800,
                      fontSize: ".9rem",
                    }}
                  >
                    {brand.slice(0, 2).toUpperCase()}
                  </span>
                  <h2 style={{ margin: 0, fontSize: "1.3rem" }}>{brand}</h2>
                  <span style={{ color: "#64748b" }}>{list.length} modèle(s)</span>
                </div>

                <div className="ap-grid">
                  {list.map((v) => (
                    <button
                      key={v.key}
                      type="button"
                      className="ap-card"
                      onClick={() => openVehicle(v)}
                      aria-label={`Ouvrir les tarifs ${v.brand} ${v.model}`}
                    >
                      {/* Image de voiture au centre */}
                      <div
                        style={{
                          height: 150,
                          display: "flex",
                          alignItems: "center",
                          justifyContent: "center",
                          background: "radial-gradient(circle at 50% 40%, #ffffff 0%, #e2e8f0 100%)",
                          padding: 10,
                        }}
                      >
                        <CarThumb brand={v.brand} model={v.model} />
                      </div>

                      {/* Informations en dessous */}
                      <div style={{ padding: "14px 16px 16px", textAlign: "center" }}>
                        <div style={{ fontWeight: 800, fontSize: "1.1rem" }}>
                          {v.brand} {v.model}
                        </div>
                        <div style={{ margin: "8px 0" }}>
                          <Badge colors={CATEGORY_COLORS[v.category]}>{v.category || "—"}</Badge>
                        </div>
                        <div style={{ color: "#475569", fontSize: ".88rem" }}>
                          {v.partsCount} pièces · {v.count} règles
                        </div>
                        <div style={{ marginTop: 4, fontWeight: 700, fontSize: ".92rem" }}>
                          {formatDT(v.min)} → {formatDT(v.max)}
                        </div>
                      </div>
                    </button>
                  ))}
                </div>
              </section>
            ))
          )}
        </div>
      )}
    </div>
  );
}