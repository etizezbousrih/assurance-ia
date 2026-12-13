import './BarHistogram.css';

export default function BarHistogram({ title, subtitle, data = [], barColor = '#2563eb' }) {
  const values = data.map((item) => Number(item.value) || 0);
  const rawMax = Math.max(1, ...values);
  const ceilMax = Math.max(2, Math.ceil(rawMax * 1.25));
  const maxVal = ceilMax % 2 === 0 ? ceilMax : ceilMax + 1;
  const midVal = maxVal / 2;

  return (
    <section className="colab-hist-card">
      <header className="colab-hist-head">
        <div className="colab-hist-titles">
          <h3>{title}</h3>
          {subtitle && <p className="colab-hist-sub">{subtitle}</p>}
        </div>
        <span className="colab-hist-max">Max : {rawMax}</span>
      </header>

      <div className="colab-hist-body">
        {/* Colonne axe Y */}
        <div className="colab-y-col" aria-hidden="true">
          <div className="colab-y-spacer" />
          <div className="colab-y-ticks">
            <span>{maxVal}</span>
            <span>{midVal}</span>
            <span>0</span>
          </div>
          <div className="colab-x-spacer" />
        </div>

        {/* Zone droite : valeurs alignées + barres alignées sur la ligne 0 + labels */}
        <div className="colab-plot-col" role="img" aria-label={title}>
          {/* 1. Ligne des valeurs au-dessus (toutes alignées sur la même ligne) */}
          <div className="colab-values-row">
            {data.map((item) => {
              const val = Number(item.value) || 0;
              return (
                <div className="colab-value-cell" key={item.label}>
                  {val}
                </div>
              );
            })}
          </div>

          {/* 2. Zone des barres avec grille et base commune à 0 */}
          <div className="colab-bars-stage">
            <div className="colab-gridlines" aria-hidden="true">
              <span />
              <span />
              <span className="colab-zero-line" />
            </div>

            <div className="colab-bars-row">
              {data.map((item) => {
                const val = Number(item.value) || 0;
                const heightPct = Math.max(0, Math.min(100, (val / maxVal) * 100));

                return (
                  <div
                    className="colab-bar-col"
                    key={item.label}
                    title={`${item.label} : ${val}`}
                  >
                    {val > 0 && (
                      <div
                        className="colab-bar-rect"
                        style={{
                          height: `${heightPct}%`,
                          backgroundColor: barColor,
                        }}
                      />
                    )}
                  </div>
                );
              })}
            </div>
          </div>

          {/* 3. Labels de l'axe X */}
          <div className="colab-x-row">
            {data.map((item) => (
              <div className="colab-x-cell" key={item.label} title={item.label}>
                {item.label}
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}