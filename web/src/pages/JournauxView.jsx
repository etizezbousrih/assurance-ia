import React, { useCallback, useEffect, useMemo, useState } from "react";

const DEFAULT_API_URL = "http://127.0.0.1:8000/api/admin/audit-logs/";

const LEVEL_BADGE = {
  success: { label: "Succès", bg: "#dcfce7", color: "#166534", dot: "#16a34a" },
  info: { label: "Info", bg: "#e0f2fe", color: "#075985", dot: "#0284c7" },
  warning: { label: "Avertissement", bg: "#fef3c7", color: "#92400e", dot: "#d97706" },
  error: { label: "Erreur", bg: "#fee2e2", color: "#991b1b", dot: "#dc2626" },
};

const CATEGORY_LABEL = {
  all: "Toutes les catégories",
  contract: "Contrats",
  user: "Utilisateurs",
  claim: "Sinistres",
  auth: "Sécurité & Auth",
  system: "Système",
};

function formatTimestamp(value) {
  if (!value) return "—";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return String(value);
  return date.toLocaleString("fr-FR", {
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
  });
}

function getAuthToken() {
  const keys = ["access_token", "access", "auth_token", "jwt_access", "token"];

  for (const storage of [window.localStorage, window.sessionStorage]) {
    if (!storage) continue;

    for (const key of keys) {
      const val = storage.getItem(key);
      if (val && val !== "undefined" && val !== "null") {
        return val.replace(/^"|"$/g, "");
      }
    }

    for (const objKey of ["auth", "user", "session", "authTokens", "tokens"]) {
      const raw = storage.getItem(objKey);
      if (!raw) continue;
      try {
        const parsed = JSON.parse(raw);
        const token =
          parsed?.access ||
          parsed?.access_token ||
          parsed?.token ||
          parsed?.tokens?.access;
        if (token) return String(token).replace(/^"|"$/g, "");
      } catch {
        // Ignorer si la valeur n'est pas du JSON
      }
    }
  }

  return "";
}

export default function JournauxView({ apiUrl = DEFAULT_API_URL }) {
  const [logs, setLogs] = useState([]);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState("");
  const [search, setSearch] = useState("");
  const [category, setCategory] = useState("all");
  const [level, setLevel] = useState("all");
  const [selectedLog, setSelectedLog] = useState(null);

  const fetchLogs = useCallback(
    async ({ isRefresh = false } = {}) => {
      if (isRefresh) {
        setRefreshing(true);
      } else {
        setLoading(true);
      }
      setError("");

      try {
        const token = getAuthToken();
        const res = await fetch(apiUrl, {
          method: "GET",
          headers: {
            "Content-Type": "application/json",
            ...(token ? { Authorization: `Bearer ${token}` } : {}),
          },
        });

        if (!res.ok) {
          let detail = `Erreur HTTP ${res.status}`;
          try {
            const errBody = await res.json();
            if (errBody?.detail) detail = errBody.detail;
          } catch {
            // Ignorer si la réponse n'est pas du JSON
          }
          throw new Error(detail);
        }

        const data = await res.json();
        const items = Array.isArray(data) ? data : data.results || [];
        setLogs(items);
      } catch (err) {
        setError(err.message || "Impossible de charger les journaux d'audit.");
      } finally {
        setLoading(false);
        setRefreshing(false);
      }
    },
    [apiUrl]
  );

  useEffect(() => {
    fetchLogs({ isRefresh: false });
  }, [fetchLogs]);

  const filteredLogs = useMemo(() => {
    const q = search.trim().toLowerCase();
    return logs.filter((item) => {
      const matchCat = category === "all" || item.category === category;
      const matchLvl = level === "all" || item.level === level;
      const matchSearch =
        !q ||
        (item.actor_email || "").toLowerCase().includes(q) ||
        (item.action || "").toLowerCase().includes(q) ||
        String(item.target_id || "").toLowerCase().includes(q) ||
        (item.description || "").toLowerCase().includes(q);
      return matchCat && matchLvl && matchSearch;
    });
  }, [logs, search, category, level]);

  const stats = useMemo(
    () => ({
      total: logs.length,
      contracts: logs.filter((l) => l.category === "contract").length,
      warnings: logs.filter((l) => l.level === "warning" || l.level === "error").length,
    }),
    [logs]
  );

  return (
    <div
      style={{
        fontFamily: "Inter, system-ui, -apple-system, sans-serif",
        padding: 24,
        background: "#f8fafc",
        minHeight: "100vh",
        color: "#0f172a",
      }}
    >
      <div style={{ maxWidth: 1160, margin: "0 auto" }}>
        {/* En-tête */}
        <div
          style={{
            display: "flex",
            justifyContent: "space-between",
            alignItems: "flex-end",
            marginBottom: 20,
            flexWrap: "wrap",
            gap: 12,
          }}
        >
          <div>
            <div
              style={{
                fontSize: 12,
                fontWeight: 700,
                letterSpacing: "0.06em",
                color: "#0284c7",
                textTransform: "uppercase",
              }}
            >
              Espace Administrateur · Audit & Traçabilité
            </div>
            <h1 style={{ margin: "4px 0 0", fontSize: 26, fontWeight: 700 }}>
              Journaux d&apos;activité
            </h1>
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
            <span
              style={{
                fontSize: 13,
                color: "#64748b",
                background: "#fff",
                padding: "8px 14px",
                borderRadius: 999,
                border: "1px solid #e2e8f0",
              }}
            >
              {filteredLogs.length} événement(s) affiché(s)
            </span>
            <button
              type="button"
              onClick={() => fetchLogs({ isRefresh: true })}
              disabled={refreshing || loading}
              style={{
                padding: "8px 14px",
                borderRadius: 10,
                border: "1px solid #cbd5e1",
                background: "#fff",
                color: "#0f172a",
                fontSize: 13,
                fontWeight: 600,
                cursor: refreshing || loading ? "not-allowed" : "pointer",
              }}
            >
              {refreshing ? "Actualisation..." : "Actualiser"}
            </button>
          </div>
        </div>

        {/* Cartes KPI */}
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))",
            gap: 14,
            marginBottom: 20,
          }}
        >
          {[
            { label: "Événements enregistrés", value: stats.total, accent: "#0f172a" },
            { label: "Actions sur contrats", value: stats.contracts, accent: "#0284c7" },
            { label: "Alertes & erreurs", value: stats.warnings, accent: "#d97706" },
          ].map((card) => (
            <div
              key={card.label}
              style={{
                background: "#fff",
                borderRadius: 14,
                padding: 16,
                border: "1px solid #e2e8f0",
                boxShadow: "0 1px 2px rgba(15,23,42,0.04)",
              }}
            >
              <div style={{ fontSize: 13, color: "#64748b" }}>{card.label}</div>
              <div style={{ fontSize: 24, fontWeight: 700, color: card.accent, marginTop: 6 }}>
                {card.value}
              </div>
            </div>
          ))}
        </div>

        {/* Barre de filtres */}
        <div
          style={{
            background: "#fff",
            borderRadius: 14,
            padding: 14,
            border: "1px solid #e2e8f0",
            marginBottom: 16,
            display: "flex",
            gap: 12,
            flexWrap: "wrap",
            alignItems: "center",
          }}
        >
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Rechercher par e-mail, référence (CTR-2026-0006), action..."
            style={{
              flex: "1 1 280px",
              padding: "10px 14px",
              borderRadius: 10,
              border: "1px solid #cbd5e1",
              fontSize: 14,
            }}
          />
          <select
            value={category}
            onChange={(e) => setCategory(e.target.value)}
            style={{
              padding: "10px 12px",
              borderRadius: 10,
              border: "1px solid #cbd5e1",
              background: "#fff",
              fontSize: 14,
            }}
          >
            {Object.entries(CATEGORY_LABEL).map(([key, label]) => (
              <option key={key} value={key}>
                {label}
              </option>
            ))}
          </select>
          <select
            value={level}
            onChange={(e) => setLevel(e.target.value)}
            style={{
              padding: "10px 12px",
              borderRadius: 10,
              border: "1px solid #cbd5e1",
              background: "#fff",
              fontSize: 14,
            }}
          >
            <option value="all">Tous les niveaux</option>
            <option value="success">Succès</option>
            <option value="info">Info</option>
            <option value="warning">Avertissement</option>
            <option value="error">Erreur</option>
          </select>
        </div>

        {/* États chargement / erreur */}
        {loading && (
          <div
            style={{
              background: "#fff",
              borderRadius: 16,
              padding: 28,
              border: "1px solid #e2e8f0",
              textAlign: "center",
              color: "#64748b",
            }}
          >
            Chargement des journaux d&apos;audit depuis le serveur...
          </div>
        )}

        {!loading && error && (
          <div
            style={{
              background: "#fef2f2",
              borderRadius: 16,
              padding: 20,
              border: "1px solid #fecaca",
              color: "#991b1b",
              marginBottom: 16,
              display: "flex",
              justifyContent: "space-between",
              alignItems: "center",
              gap: 12,
              flexWrap: "wrap",
            }}
          >
            <div>
              <strong>Erreur de chargement :</strong> {error}
            </div>
            <button
              type="button"
              onClick={() => fetchLogs({ isRefresh: true })}
              style={{
                padding: "8px 14px",
                borderRadius: 8,
                border: "1px solid #fca5a5",
                background: "#fff",
                color: "#991b1b",
                fontWeight: 600,
                cursor: "pointer",
              }}
            >
              Réessayer
            </button>
          </div>
        )}

        {/* Tableau */}
        {!loading && !error && (
          <div
            style={{
              background: "#fff",
              borderRadius: 16,
              border: "1px solid #e2e8f0",
              overflowX: "auto",
              boxShadow: "0 1px 3px rgba(15,23,42,0.05)",
            }}
          >
            <table style={{ width: "100%", borderCollapse: "collapse", fontSize: 14 }}>
              <thead>
                <tr
                  style={{
                    background: "#f1f5f9",
                    textAlign: "left",
                    color: "#475569",
                    fontSize: 12,
                    textTransform: "uppercase",
                    letterSpacing: "0.04em",
                  }}
                >
                  <th style={{ padding: "12px 16px" }}>Horodatage</th>
                  <th style={{ padding: "12px 16px" }}>Acteur</th>
                  <th style={{ padding: "12px 16px" }}>Événement</th>
                  <th style={{ padding: "12px 16px" }}>Cible</th>
                  <th style={{ padding: "12px 16px" }}>Niveau</th>
                  <th style={{ padding: "12px 16px", textAlign: "right" }}>Détails</th>
                </tr>
              </thead>
              <tbody>
                {filteredLogs.map((log) => {
                  const badge = LEVEL_BADGE[log.level] || LEVEL_BADGE.info;
                  return (
                    <tr key={log.id} style={{ borderTop: "1px solid #f1f5f9" }}>
                      <td
                        style={{
                          padding: "14px 16px",
                          color: "#64748b",
                          whiteSpace: "nowrap",
                          fontSize: 13,
                        }}
                      >
                        {formatTimestamp(log.created_at)}
                      </td>
                      <td style={{ padding: "14px 16px" }}>
                        <div style={{ fontWeight: 600 }}>{log.actor_email || "Système"}</div>
                        <div style={{ fontSize: 12, color: "#64748b" }}>{log.actor_role || "—"}</div>
                      </td>
                      <td style={{ padding: "14px 16px" }}>
                        <div style={{ fontWeight: 600 }}>{log.action}</div>
                        <div style={{ fontSize: 13, color: "#475569", marginTop: 2 }}>
                          {log.description || "—"}
                        </div>
                      </td>
                      <td style={{ padding: "14px 16px" }}>
                        <span
                          style={{
                            background: "#f1f5f9",
                            padding: "4px 10px",
                            borderRadius: 8,
                            fontSize: 12,
                            fontWeight: 600,
                            whiteSpace: "nowrap",
                          }}
                        >
                          {log.target_type ? `${log.target_type}: ` : ""}
                          {log.target_id || "—"}
                        </span>
                      </td>
                      <td style={{ padding: "14px 16px" }}>
                        <span
                          style={{
                            display: "inline-flex",
                            alignItems: "center",
                            gap: 6,
                            background: badge.bg,
                            color: badge.color,
                            padding: "4px 10px",
                            borderRadius: 999,
                            fontSize: 12,
                            fontWeight: 600,
                            whiteSpace: "nowrap",
                          }}
                        >
                          <span
                            style={{
                              width: 7,
                              height: 7,
                              borderRadius: "50%",
                              background: badge.dot,
                            }}
                          />
                          {badge.label}
                        </span>
                      </td>
                      <td style={{ padding: "14px 16px", textAlign: "right" }}>
                        <button
                          type="button"
                          onClick={() => setSelectedLog(log)}
                          style={{
                            padding: "6px 12px",
                            borderRadius: 8,
                            border: "1px solid #cbd5e1",
                            background: "#fff",
                            cursor: "pointer",
                            fontSize: 13,
                            fontWeight: 500,
                          }}
                        >
                          Inspecter
                        </button>
                      </td>
                    </tr>
                  );
                })}
                {filteredLogs.length === 0 && (
                  <tr>
                    <td colSpan={6} style={{ padding: 32, textAlign: "center", color: "#64748b" }}>
                      Aucun journal ne correspond aux filtres sélectionnés.
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        )}

        {/* Modale de détail JSON */}
        {selectedLog && (
          <div
            onClick={() => setSelectedLog(null)}
            style={{
              position: "fixed",
              inset: 0,
              background: "rgba(15,23,42,0.45)",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              padding: 16,
              zIndex: 50,
            }}
          >
            <div
              onClick={(e) => e.stopPropagation()}
              style={{
                background: "#fff",
                borderRadius: 16,
                maxWidth: 560,
                width: "100%",
                padding: 20,
                boxShadow: "0 20px 40px rgba(15,23,42,0.2)",
              }}
            >
              <div
                style={{
                  display: "flex",
                  justifyContent: "space-between",
                  alignItems: "center",
                  marginBottom: 12,
                }}
              >
                <h3 style={{ margin: 0, fontSize: 18 }}>Détails du journal #{selectedLog.id}</h3>
                <button
                  type="button"
                  onClick={() => setSelectedLog(null)}
                  style={{
                    border: "none",
                    background: "#f1f5f9",
                    borderRadius: 8,
                    padding: "6px 10px",
                    cursor: "pointer",
                  }}
                >
                  Fermer
                </button>
              </div>
              <p style={{ margin: "0 0 12px", fontSize: 14, color: "#475569" }}>
                {selectedLog.description || "Aucune description détaillée."}
              </p>
              <pre
                style={{
                  background: "#0f172a",
                  color: "#e2e8f0",
                  padding: 14,
                  borderRadius: 12,
                  fontSize: 12,
                  overflowX: "auto",
                  margin: 0,
                }}
              >
                {JSON.stringify(
                  {
                    actor: selectedLog.actor_email || "Système",
                    role: selectedLog.actor_role || null,
                    ip: selectedLog.ip_address || null,
                    timestamp: selectedLog.created_at,
                    metadata: selectedLog.metadata || {},
                  },
                  null,
                  2
                )}
              </pre>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}