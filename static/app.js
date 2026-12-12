/* Chaos Lab Frontend — Multi-Node PTY + Live Grader + 3AM Blind Mode */

const state = {
  scenarios: [],
  stats: { total_scenarios: 0, solved_count: 0, total_xp: 0, history: [] },
  active: null,
  filter: "all",
  search: "",
  category: "",
  cert: "",
  activeNodeRole: null,
  sessions: {}, // role -> { term, fitAddon, ws, slotEl }
  timerInterval: null,
  lastSessionId: null,
  pmFilename: "postmortem.md",
  previewId: null, // escenario abierto en la ficha de vista previa
  pasosOpen: {}, // laboratorio guiado: por sesión y paso, qué está desplegado ({sid: {pasoId: {cuerpo, expl}}})
  pasoFoco: null, // sesión:paso al que ya se llevó el terminal (para no robar el foco en cada refresco)
};

const $ = (id) => document.getElementById(id);

// Texto de un escenario en el idioma activo: usa i18n.en[campo] si existe y, si no, el español (campo a campo)
function L(obj, field) {
  if (currentLang() === "en") {
    const v = obj && obj.i18n && obj.i18n.en && obj.i18n.en[field];
    if (typeof v === "string" && v.trim()) return v;
  }
  return obj ? obj[field] : "";
}
const diffName = (d) => tOr("diff." + d, d);
// Tipo de escenario: averia (por defecto) · tarea · guiado
const tipoDe = (x) => (x && (x.tipo === "tarea" || x.tipo === "guiado") ? x.tipo : "averia");
// Icono de la etiqueta de tipo (trazo en currentColor: toma el color de la etiqueta y del tema)
const TIPO_ICON_BODY = {
  averia: '<path d="M14 4 11 11l3.5 3L12 20"/>',
  tarea: '<path d="m8 14 2.5 2.5L16 11"/>',
  guiado: '<path d="M8 12.5h8M8 16h5"/>',
};
const tipoIcon = (x) =>
  `<svg class="tipo-ico" viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="2.5"/><path d="M3 8.5h18"/>${TIPO_ICON_BODY[tipoDe(x)]}</svg>`;
// Portadas por categoría (se ven en la ficha de vista previa); la imagen es decorativa
const PORTADAS = Object.fromEntries(Object.entries({
  "Servicios web y TLS": "tls", "Linux Essentials · 010-160": "essentials",
  "LPIC-1 · 101-500": "lpic1-101", "LPIC-1 · 102-500": "lpic1-102", "LPIC-2 · 201-450": "lpic2-201", "LPIC-2 · 202-450": "lpic2-202",
  "IPv6 · Operación": "ipv6", "IPv6 · Scapy": "ipv6", "IPv6 · Escaneo": "ipv6",
  "Redes y routing": "redes", "DNS": "dns", "Seguridad (Blue Team)": "seguridad",
  "Sistema y permisos": "sistema", "Incidente mayor": "incidente",
}).map(([cat, f]) => [cat, `/static/img/packs/${f}`]));  // + .webp
// Pista n-ésima en el idioma activo (con respaldo al español por pista)
function hintText(active, idx, es) {
  if (currentLang() === "en") {
    const hs = active && active.i18n && active.i18n.en && active.i18n.en.hints;
    if (Array.isArray(hs) && typeof hs[idx] === "string" && hs[idx].trim()) return hs[idx];
  }
  return es;
}

// Bloque i18n.en de un escenario o del lab activo (vacío si no hay o la interfaz está en español)
const enOf = (obj) => (currentLang() === "en" && obj && obj.i18n && obj.i18n.en) || {};
const pickEn = (v, es) => (typeof v === "string" && v.trim() ? v : es);

// Etiqueta de la sonda n-ésima en el idioma activo
function checkLabel(active, idx, es) {
  const cs = enOf(active).checks;
  return pickEn(Array.isArray(cs) ? cs[idx] : "", es);
}

// Esquema con los textos en el idioma activo: qué corre en cada nodo, dónde mirar, enlaces y entrada
function topoL(topo, en) {
  if (!topo || !en || !Object.keys(en).length) return topo;
  const nodes = {};
  for (const [role, n] of Object.entries(topo.nodes || {})) {
    const e = (en.nodes || {})[role] || {};
    nodes[role] = {
      ...n,
      ...(n.runs !== undefined ? { runs: pickEn(e.runs, n.runs) } : {}),
      ...(Array.isArray(n.look) ? { look: n.look.map((x, i) => pickEn((e.look || [])[i], x)) } : {}),
    };
  }
  const links = (topo.links || []).map((l, i) => (l.via !== undefined ? { ...l, via: pickEn((en.links || [])[i], l.via) } : l));
  const ee = en.entry || {};
  const entry = topo.entry
    ? { ...topo.entry, ...(topo.entry.label !== undefined ? { label: pickEn(ee.label, topo.entry.label) } : {}),
        ...(topo.entry.via !== undefined ? { via: pickEn(ee.via, topo.entry.via) } : {}) }
    : topo.entry;
  return { ...topo, nodes, links, entry };
}

// Nombre de una categoría en el idioma activo (el valor del filtro sigue siendo el original)
const CAT_EN = {
  "IPv6 · Escaneo": "IPv6 · Scanning",
  "IPv6 · Operación": "IPv6 · Operations",
  "Incidente mayor": "Major incident",
  "Redes y routing": "Networking & routing",
  "Seguridad (Blue Team)": "Security (Blue Team)",
  "Servicios web y TLS": "Web services & TLS",
  "Sistema y permisos": "System & permissions",
};
function catName(c) {
  if (currentLang() !== "en" || !c) return c;
  return CAT_EN[c] || c.replace(/ · Redes$/, " · Networking");
}

function showToast(msg) {
  const el = $("toast");
  el.textContent = msg;
  el.classList.remove("hidden");
  clearTimeout(showToast._t);
  showToast._t = setTimeout(() => el.classList.add("hidden"), 2800);
}

function setLoading(visible, title = t("load.default")) {
  $("loading-title").textContent = title;
  $("loading-overlay").classList.toggle("hidden", !visible);
}

function fmtSeconds(sec) {
  const s = Math.max(0, Math.floor(sec || 0));
  const m = Math.floor(s / 60);
  const r = s % 60;
  return `${String(m).padStart(2, "0")}:${String(r).padStart(2, "0")}`;
}

async function api(path, opts = {}) {
  const res = await fetch(path, {
    headers: { "Content-Type": "application/json" },
    ...opts,
  });
  const data = await res.json();
  if (!res.ok || data.ok === false) {
    throw new Error(data.error || data.detail || `HTTP ${res.status}`);
  }
  return data;
}

/* -------------------- Salud e Inicialización -------------------- */

async function refreshHealth() {
  try {
    state.health = await fetch("/api/health").then((r) => r.json());
  } catch (_) {
    state.health = { offline: true };
  }
  renderHealth();
}

function renderHealth() {
  const h = state.health;
  if (!h) return;
  if (h.offline) {
    $("podman-dot").className = "dot err";
    $("podman-text").textContent = t("health.offline");
    return;
  }
  const rt = h.runtime || {};
  const panel = $("btn-panel");
  if (panel && h.panel_url) { panel.href = h.panel_url; panel.classList.remove("hidden"); }
  const motor = rt.engine === "docker" ? "Docker" : "Podman";
  $("podman-dot").className = "dot " + (rt.podman_ok ? "ok" : "err");
  $("podman-text").textContent = rt.podman_ok
    ? t("health.ok", { motor, n: rt.cached_images_count })
    : t("health.noAccess", { motor });

  const ol = h.ollama || {};
  $("ollama-dot").className = "dot " + (ol.online ? "ok" : "warn");
  $("ollama-text").textContent = ol.online
    ? t("health.ai", { model: ol.model || "Ollama" })
    : t("health.heuristic");
}

async function refreshCatalog() {
  const data = await fetch("/api/catalog").then((r) => r.json());
  state.scenarios = data.scenarios || [];
  state.stats = data.stats || state.stats;
  renderStats();
  renderScenarioList();
  if (!$("cov-modal").classList.contains("hidden")) renderCoverage();
  syncActiveView(data.active || null);
}

function renderStats() {
  $("stat-xp").textContent = state.stats.total_xp || 0;
  $("stat-solved").textContent = `${state.stats.solved_count || 0}/${state.stats.total_scenarios || 0}`;

  const histEl = $("history-list");
  const items = state.stats.history || [];
  if (!items.length) {
    histEl.innerHTML = `<p class="muted-note">${escapeHtml(t("hist.empty"))}</p>`;
    return;
  }
  histEl.innerHTML = items
    .map(
      (h) => `
      <div class="hist-item">
        <div class="hist-row">
          <span>${h.blind_mode ? "🎲 " : ""}${escapeHtml(h.title)}</span>
          <span class="badge ${h.gave_up ? "hist-gaveup" : "badge-solved"}">${escapeHtml(h.gave_up ? t("hist.gaveup") : t("hist.rank", { rank: h.rank, xp: h.xp }))}</span>
        </div>
        <div class="hist-sub">
          ⏱ ${fmtSeconds(h.elapsed_s)} · 💡 ${escapeHtml(t("hist.hints", { n: h.hints_used }))} · ${escapeHtml(h.at)}
        </div>
      </div>`
    )
    .join("");
}

function escapeHtml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

/* Texto de un briefing: se escapa PRIMERO y después se convierten `código` y **negrita** (así nada del texto llega como HTML) */
function richText(str) {
  return escapeHtml(str)
    .replace(/`([^`\n]+)`/g, "<code>$1</code>")
    .replace(/\*\*([^*\n]+)\*\*/g, "<strong>$1</strong>");
}

/* -------------------- Catálogo Lateral -------------------- */

function fillFilterSelects() {
  // Rellena los desplegables con lo que hay en el catálogo (una vez)
  const fill = (id, values) => {
    const sel = $(id);
    if (!sel || sel.options.length > 1) return;
    [...new Set(values)].sort((a, b) => a.localeCompare(b, currentLang())).forEach((v) => {
      const o = document.createElement("option");
      o.value = v; o.textContent = id === "filter-category" ? catName(v) : v; sel.appendChild(o);
    });
  };
  fill("filter-category", state.scenarios.map((s) => s.category));
  fill("filter-cert", state.scenarios.flatMap((s) => s.certs || []));
}

function renderScenarioList() {
  fillFilterSelects();
  const listEl = $("scenario-list");
  const q = state.search.trim().toLowerCase();

  const filtered = state.scenarios.filter((sc) => {
    if (state.filter === "multi" && sc.node_count < 2) return false;
    if (state.filter === "Básico" && sc.difficulty !== "Básico") return false;
    if (state.filter === "Intermedio" && sc.difficulty !== "Intermedio") return false;
    if (state.filter === "Avanzado" && !["Avanzado", "Experto"].includes(sc.difficulty)) return false;
    if (state.filter === "pending" && sc.solved) return false;
    if (state.filter === "averia" && (sc.tipo || "averia") !== "averia") return false;
    if (state.filter === "tarea" && sc.tipo !== "tarea") return false;
    if (state.filter === "guiado" && sc.tipo !== "guiado") return false;
    if (state.category && sc.category !== state.category) return false;
    if (state.cert && !(sc.certs || []).includes(state.cert)) return false;

    if (q) {
      const hay = [L(sc, "title"), sc.title, sc.category, catName(sc.category), sc.difficulty, diffName(sc.difficulty), ...(sc.tags || []), ...(sc.certs || []), ...(sc.nodes || [])]
        .join(" ")
        .toLowerCase();
      if (!hay.includes(q)) return false;
    }
    return true;
  });

  if (!filtered.length) {
    listEl.innerHTML = `<p class="muted-note empty-note">${escapeHtml(t("list.empty"))}</p>`;
    return;
  }

  const currentRealId = state.active && !state.active.blind_masked ? state.active.real_scenario_id : null;

  listEl.innerHTML = filtered
    .map((sc) => {
      const isCurrent = currentRealId === sc.id;
      const solvedBadge = sc.solved
        ? `<span class="badge badge-solved">✓ ${escapeHtml(sc.best_rank || "OK")} · ${fmtSeconds(sc.best_time_s)}</span>`
        : "";
      return `
      <div class="sc-card ${isCurrent ? "active-sc" : ""}" data-id="${escapeHtml(sc.id)}"
           role="button" tabindex="0" title="${escapeHtml(t("sc.openTip"))}">
        <div class="sc-top">
          <div class="sc-title">${escapeHtml(L(sc, "title"))}</div>
          ${solvedBadge}
        </div>
        <div class="sc-meta">
          <span class="badge diff-${escapeHtml(sc.difficulty)}">${escapeHtml(diffName(sc.difficulty))}</span>
          <span class="badge tipo-${tipoDe(sc)}">${tipoIcon(sc)}${escapeHtml(t("type." + tipoDe(sc)))}</span>
          <span>⚡ ${sc.points} XP</span>
          <span>·</span>
          <span>🖧 ${sc.node_count} ${escapeHtml(sc.node_count > 1 ? t("sc.nodes") : t("sc.node"))}</span>
          <span>·</span>
          <span>~${sc.estimated_min}m</span>
          ${sc.requiere_kvm ? `<span class="badge badge-kvm${sc.kvm_disponible ? "" : " kvm-falta"}" title="${escapeHtml(t(sc.kvm_disponible ? "kvm.ok" : "kvm.warn"))}">${escapeHtml(t("kvm.badge"))}${sc.kvm_disponible ? "" : " ⚠"}</span>` : ""}
        </div>
        <div class="sc-tags">
          ${(sc.certs || []).length ? `<span class="sc-certs">${sc.certs.map((c) => `<span class="cert">${escapeHtml(c)}</span>`).join("")}</span>` : ""}
          ${sc.solved
            ? (sc.tags || []).map((tg) => `<span class="tag">${escapeHtml(tg)}</span>`).join("")
            : `<span class="tags-locked" title="${escapeHtml(t("sc.lockedTip"))}">${escapeHtml(t("sc.locked"))}</span>`}
        </div>
        <div class="sc-actions">
          <span class="sc-cat" title="${escapeHtml(catName(sc.category))}">${escapeHtml(catName(sc.category))}</span>
          <div class="sc-buttons">
            <button class="btn-ghost-sm" onclick="event.stopPropagation(); openPreview('${sc.id}')" title="${escapeHtml(t("sc.viewTip"))}">${escapeHtml(t("sc.view"))}</button>
            ${sc.tipo === "guiado" ? "" : `<button class="btn-ghost-sm" onclick="event.stopPropagation(); launchScenario('${sc.id}', true)" title="${escapeHtml(t("sc.blindTip"))}">🎲</button>`}
            <button class="btn btn-primary btn-sm" onclick="event.stopPropagation(); launchScenario('${sc.id}', false)">${escapeHtml(t("btn.deploy"))}</button>
          </div>
        </div>
      </div>`;
    })
    .join("");
}

/* Nodo VM (QEMU): avisa si el anfitrión no tiene /dev/kvm (sin él la VM tarda mucho más en arrancar) */
function kvmNotice(x) {
  if (!x || !x.requiere_kvm) return "";
  return x.kvm_disponible
    ? `<div class="kvm-note kvm-ok">${escapeHtml(t("kvm.ok"))}</div>`
    : `<div class="kvm-note kvm-warn">⚠ ${escapeHtml(t("kvm.warn"))}</div>`;
}

/* Vista previa de un escenario dentro de su tarjeta (sin desplegar nada) */
function scenarioPreview(sc) {
  const code = (x) => richText(x || "");
  const hasDraw = (sc.machines || []).length > 1 || Object.keys(sc.networks || {}).length > 0;
  const en = enOf(sc);
  const runsOf = (m) => pickEn(((en.nodes || {})[m.role] || {}).runs, m.runs);
  const viaOf = (l, i) => pickEn((en.links || [])[i], l.via);
  const machines = hasDraw ? "" : (sc.machines || [])
    .map((m) => `<li><span class="pv-role">${escapeHtml(m.role)}</span>${m.runs ? ` <span class="pv-runs">${escapeHtml(runsOf(m))}</span>` : ""}</li>`)
    .join("");
  const links = hasDraw ? "" : (sc.links || [])
    .map((l, i) => `<li>${escapeHtml(l.from)} → ${escapeHtml(l.to)}${l.via ? ` <span class="pv-runs">· ${escapeHtml(viaOf(l, i))}</span>` : ""}</li>`)
    .join("");
  const enPasos = (enOf(sc).pasos || []);
  const pasosPv = sc.tipo === "guiado" && (sc.pasos || []).length
    ? `<div class="pv-label">${escapeHtml(t("pv.steps"))}</div><ol class="pv-list pv-steps">${sc.pasos.map((ti, i) => `<li>${escapeHtml(pickEn(enPasos[i], ti))}</li>`).join("")}</ol>`
    : "";
  const obj = (sc.objetivos_lpi || []).length
    ? `<div class="pv-obj">${escapeHtml(t("pv.obj"))} ${sc.objetivos_lpi.map((o) => `<span class="tag">${escapeHtml(o)}</span>`).join(" ")}</div>`
    : "";
  return `
        <div class="sc-preview">
          <div class="pv-label">${escapeHtml(t(sc.tipo === "tarea" ? "pv.task" : sc.tipo === "guiado" ? "pv.guided" : "pv.issue"))}</div>
          <div class="pv-brief">${PORTADAS[sc.category] ? `<img class="pv-cover" src="${PORTADAS[sc.category]}.webp" alt="" loading="lazy" />` : ""}${code(L(sc, "briefing"))}</div>
          ${kvmNotice(sc)}
          ${pasosPv}
          ${hasDraw ? `<div class="pv-label pv-label-row">${escapeHtml(t("pv.topo"))}${(sc.machines || []).length > 1 ? `<button type="button" class="btn-ghost-sm" id="btn-pv-svg">${escapeHtml(t("topo.svg"))}</button>` : ""}</div><div class="pv-topo" id="pv-topo"></div>` : ""}
          ${machines ? `<div class="pv-label">${escapeHtml(t("pv.machines"))}</div><ul class="pv-list">${machines}</ul>` : ""}
          ${links ? `<div class="pv-label">${escapeHtml(t("pv.links"))}</div><ul class="pv-list">${links}</ul>` : ""}
          ${obj}
        </div>`;
}

function openPreview(id) {
  const sc = state.scenarios.find((x) => x.id === id);
  if (!sc) return;
  state.previewId = id;
  $("pv-title").textContent = L(sc, "title");
  $("pv-meta").innerHTML = `
    <span class="badge diff-${escapeHtml(sc.difficulty)}">${escapeHtml(diffName(sc.difficulty))}</span>
    <span class="badge tipo-${tipoDe(sc)}">${tipoIcon(sc)}${escapeHtml(t("type." + tipoDe(sc)))}</span>
    <span>⚡ ${sc.points} XP</span><span>·</span><span>~${sc.estimated_min}m</span><span>·</span>
    <span>${escapeHtml(catName(sc.category))}</span>
    ${(sc.certs || []).map((c) => `<span class="cert">${escapeHtml(c)}</span>`).join("")}
    ${sc.solved ? `<span class="badge badge-solved">✓ ${escapeHtml(sc.best_rank || "OK")} · ${fmtSeconds(sc.best_time_s)}</span>` : ""}`;
  const oldBox = $("pv-topo");
  if (oldBox && oldBox._topo) oldBox._topo.destroy();
  $("pv-body").innerHTML = scenarioPreview(sc);
  $("btn-pv-blind").classList.toggle("hidden", sc.tipo === "guiado"); // un tutorial no se juega a ciegas
  $("pv-modal").classList.remove("hidden");
  $("btn-pv-svg")?.addEventListener("click", () => openSvgDiagram(id));
  const pvBox = $("pv-topo");
  if (pvBox) {
    const nodes = Object.fromEntries((sc.machines || []).map((m) => [m.role, { runs: m.runs }]));
    drawTopology(pvBox, topoL({ entry: sc.entry || null, nodes, links: sc.links || [], networks: sc.networks || {} }, enOf(sc)), { minHeight: 110, compact: true });
  }
  $("btn-pv-launch").focus();
}

function closePreview() {
  const pvBox = $("pv-topo");
  if (pvBox && pvBox._topo) pvBox._topo.destroy();
  $("pv-modal").classList.add("hidden");
  const id = state.previewId;
  state.previewId = null;
  if (!id) return;
  if (!$("cov-modal").classList.contains("hidden")) $("cov-modal").querySelector(`[data-cov-preview="${CSS.escape(id)}"]`)?.focus();
  else document.querySelector(`.sc-card[data-id="${CSS.escape(id)}"]`)?.focus();
}

/* -------------------- Lanzar / Detener / Sincronizar -------------------- */

// ¿Hay un lab en curso que se perdería? (sin resolver y con más de 1 minuto de trabajo)
function confirmReplaceActive() {
  const a = state.active;
  if (!a || a.solved || a.gave_up) return true;
  const secs = Math.max(0, Math.floor(Date.now() / 1000 - (a.started_at || 0)));
  if (secs < 60) return true;
  const name = a.blind_masked ? t("replace.blindName") : (L(a, "title") || a.title || "");
  return confirm(t("replace.confirm", { name, time: fmtSeconds(secs) }));
}

async function launchScenario(scenarioId = null, blindMode = false, opts = {}) {
  if (!opts.skipConfirm && !confirmReplaceActive()) return;
  const diff = $("blind-diff-select").value;
  setLoading(
    true,
    blindMode && !scenarioId
      ? t("load.blind")
      : t("load.deploy")
  );
  try {
    const res = await api("/api/lab/launch", {
      method: "POST",
      body: JSON.stringify({
        scenario_id: scenarioId,
        blind_mode: blindMode,
        difficulty: diff,
      }),
    });
    setMentorKey("mentor.started");
    syncActiveView(res.active);
    await refreshCatalog();
    showToast(blindMode ? t("toast.blind") : t("toast.deployed"));
  } catch (err) {
    showToast(t("toast.err", { msg: err.message }));
  } finally {
    setLoading(false);
  }
}

window.launchScenario = launchScenario;

// Salida del mentor: texto fijo traducible (data-i18n) o texto del servidor (sin data-i18n, no se retraduce)
function setMentorKey(key) {
  const el = $("mentor-output");
  el.dataset.i18n = key;
  el.textContent = t(key);
}
function setMentorText(text) {
  const el = $("mentor-output");
  delete el.dataset.i18n;
  el.textContent = text;
}

function destroyAllTerminals() {
  Object.values(state.sessions).forEach((s) => {
    try { s.ws && s.ws.close(); } catch (_) {}
    try { s.term && s.term.dispose(); } catch (_) {}
  });
  state.sessions = {};
  state.activeNodeRole = null;
  $("terminals-wrapper").innerHTML = "";
  $("node-tabs").innerHTML = "";
}

function syncActiveView(active) {
  state.active = active;
  clearInterval(state.timerInterval);

  if (!active) {
    destroyAllTerminals();
    state.lastSessionId = null;
    $("empty-arena").classList.remove("hidden");
    $("active-arena").classList.add("hidden");
    renderTopology(null);
    return;
  }

  $("empty-arena").classList.add("hidden");
  $("active-arena").classList.remove("hidden");

  $("incident-banner").classList.toggle("blind-active", Boolean(active.blind_masked));
  $("active-diff-badge").className = `badge diff-${active.difficulty}`;
  $("active-diff-badge").textContent = `${diffName(active.difficulty)} · ${active.points} XP`;
  $("active-cat-badge").textContent = active.blind_masked ? t("blind.cat") : catName(active.category);
  $("active-seed-badge").textContent = `Seed #${active.seed}`;
  $("active-title").textContent = active.blind_masked ? t("blind.title") : L(active, "title");
  // `algo` → <code>algo</code>; los saltos de línea se respetan (listas numeradas del encargo)
  $("active-desc").innerHTML = richText(L(active, "description") || "");
  $("active-desc").style.whiteSpace = "pre-line";
  $("active-desc").insertAdjacentHTML("beforeend", kvmNotice(active));
  const esTarea = active.tipo === "tarea";
  const esGuiado = active.tipo === "guiado" && Array.isArray(active.pasos);
  $("howto-averia").classList.toggle("hidden", esTarea || esGuiado);
  $("howto-tarea").classList.toggle("hidden", !esTarea);
  $("howto-guiado").classList.toggle("hidden", !esGuiado);
  // Guiado: el panel de pasos sustituye a las sondas, las pistas y el «Me rindo» global (se rinde paso a paso)
  $("pasos-card").classList.toggle("hidden", !esGuiado);
  $("checks-card").classList.toggle("hidden", esGuiado);
  $("hints-card").classList.toggle("hidden", esGuiado);

  // Línea de tiempo de señales correlacionadas (alerta de guardia en escenarios sec-*)
  const tl = active.timeline || [];
  const tlBox = $("alert-timeline");
  tlBox.classList.toggle("hidden", !tl.length);
  if (tl.length) {
    const ico = { crit: "🔴", warn: "🟠", info: "🔵" };
    tlBox.innerHTML =
      `<div class="alert-timeline-title">${escapeHtml(t("tl.title"))}</div>` +
      tl
        .map(
          (e) => `<div class="tl-row tl-${escapeHtml(e.sev)}"><span class="tl-t">${escapeHtml(e.t)}</span>` +
            `<span class="tl-ico">${ico[e.sev] || "•"}</span><span class="tl-node">[${escapeHtml(e.node)}]</span>` +
            `<span class="tl-text">${escapeHtml((currentLang() === "en" && e.text_en) || e.text)}</span></div>`
        )
        .join("");
  }

  renderTopology(active);
  renderHowtoLook(active);

  $("btn-reveal-blind").classList.toggle("hidden", !active.blind_masked);

  // Botón de rendirse: manda el servidor (can_give_up); give_up_at_s = segundos que faltan por tiempo
  const giveupBtn = $("btn-giveup");
  if (!state.giveupDeadline || state.giveupDeadline.sid !== active.session_id) {
    state.giveupDeadline = { sid: active.session_id, at: Date.now() / 1000 + (active.give_up_at_s || 0) };
  }
  const giveupDeadline = state.giveupDeadline.at;
  const updateGiveup = () => {
    const byTime = active.give_up_at_s != null && Date.now() / 1000 >= giveupDeadline;
    const ok = !active.solved && !active.gave_up && (active.can_give_up || byTime);
    giveupBtn.classList.toggle("hidden", !!active.solved || !!active.gave_up || esGuiado);
    giveupBtn.disabled = !ok;
    giveupBtn.title = ok
      ? t("giveup.tip.ready")
      : t("giveup.tip.locked", { total: active.total_hints, min: active.give_up_min });
  };
  updateGiveup();

  // Reloj en vivo
  const startedClientEpoch = Date.now() / 1000 - (active.elapsed_s || 0);
  const updateClock = () => {
    updateGiveup();
    if (active.solved || active.completado) {
      $("timer-val").textContent = fmtSeconds(active.elapsed_s);
      return;
    }
    const sec = Math.floor(Date.now() / 1000 - startedClientEpoch);
    $("timer-val").textContent = fmtSeconds(sec);
  };
  updateClock();
  if (!active.solved && !active.completado) {
    state.timerInterval = setInterval(updateClock, 1000);
  }

  // Sondas de verificación
  const passed = (active.checks || []).filter((c) => c.passed).length;
  $("check-counter").textContent = `${passed}/${(active.checks || []).length}`;
  $("checks-list").innerHTML = (active.checks || [])
    .map(
      (c, ci) => `
      <div class="check-item ${c.passed ? "passed" : ""}">
        <span class="check-icon">
          ${c.passed ? "✓" : "○"}
        </span>
        <div>
          <span class="check-node">[${escapeHtml(c.node)}]</span>
          <span>${escapeHtml(active.blind_masked ? t("blind.probe", { n: ci + 1 }) : checkLabel(active, ci, c.label))}</span>
        </div>
      </div>`
    )
    .join("");

  // Pistas
  const hints = active.hints || [];
  $("btn-unlock-hint").disabled = active.hints_used >= active.total_hints;
  $("btn-unlock-hint").textContent =
    active.hints_used >= active.total_hints
      ? t("hint.done", { used: active.hints_used, total: active.total_hints })
      : t("hint.next", { n: active.hints_used + 1, total: active.total_hints });

  if (!hints.length) {
    $("hints-list").innerHTML = `<p class="muted-note">${escapeHtml(t("hint.none", { total: active.total_hints }))}</p>`;
  } else {
    $("hints-list").innerHTML = hints
      .map((h, idx) => `<div class="hint-box"><strong>${escapeHtml(t("hint.item", { n: idx + 1 }))}</strong> ${escapeHtml(hintText(active, idx, h))}</div>`)
      .join("");
  }

  // Tarjeta de victoria (en un guiado: «tutorial completado» y «resumen» en vez de «incidente resuelto» y «causa raíz»)
  $("victory-title").textContent = t(esGuiado ? "guiado.doneTitle" : "victory.title");
  $("victory-cause").textContent = t(esGuiado ? "guiado.summary" : "victory.cause");
  $("giveup-cause").textContent = t(esGuiado ? "guiado.summary" : "victory.cause");
  if (active.solved) {
    $("victory-card").classList.remove("hidden");
    $("victory-rank").textContent = active.rank || "S";
    $("victory-meta").textContent = t("victory.meta", { xp: active.earned_xp || active.points, time: fmtSeconds(active.elapsed_s) });
    $("victory-solution").textContent = L(active, "solution_summary") || "";
  } else {
    $("victory-card").classList.add("hidden");
  }

  // Rendición: solución visible, sin victoria
  if (active.gave_up && !active.solved) {
    $("giveup-card").classList.remove("hidden");
    $("giveup-meta").textContent = esGuiado
      ? t("guiado.doneGaveUp", { n: active.pasos_rendidos })
      : t(active.passed_after_giveup ? "giveup.passed" : "giveup.note");
    $("giveup-solution").textContent = L(active, "solution_summary") || "";
  } else {
    $("giveup-card").classList.add("hidden");
  }

  if (esGuiado) renderPasos(active);

  // Inicializar terminales si es una nueva sesión
  if (state.lastSessionId !== active.session_id) {
    destroyAllTerminals();
    state.lastSessionId = active.session_id;
    setupNodeTerminals(active.nodes || []);
  } else {
    renderNodeTabs(active.nodes || []);
  }

  // Guiado: al cambiar de paso, la terminal pasa al nodo donde se trabaja (una sola vez por paso, sin robar el foco después)
  if (esGuiado && active.paso_actual != null) {
    const cur = active.pasos[active.paso_actual];
    const clave = `${active.session_id}:${cur.id}`;
    if (state.pasoFoco !== clave) {
      state.pasoFoco = clave;
      if (state.sessions[cur.nodo] && state.activeNodeRole !== cur.nodo) selectNodeTab(cur.nodo);
    }
  }
}

/* -------------------- Laboratorio guiado: panel de pasos -------------------- */

function renderPasos(active) {
  const box = $("pasos-list");
  const pasos = active.pasos || [];
  const en = enOf(active).pasos || [];
  const abiertos = (state.pasosOpen[active.session_id] ||= {});
  const hechos = pasos.filter((p) => p.estado === "ok" || p.estado === "rendido").length;
  $("pasos-counter").textContent = `${hechos}/${pasos.length}`;
  box.innerHTML = pasos
    .map((p, i) => {
      const e = en[i] || {};
      const titulo = pickEn(e.titulo, p.titulo);
      const cabecera = (ico, extra = "") =>
        `<div class="paso-head" ${extra}><span class="paso-ico">${ico}</span><span class="paso-titulo">${i + 1}. ${escapeHtml(titulo)}</span></div>`;
      if (p.estado === "bloqueado") {
        return `<div class="paso paso-bloqueado" data-paso="${escapeHtml(p.id)}" title="${escapeHtml(t("guiado.locked"))}">${cabecera("🔒")}</div>`;
      }
      const actual = p.estado === "actual";
      const ab = abiertos[p.id] || {};
      // el paso actual siempre abierto; uno rendido, abierto de entrada (para ver su solución) hasta que el alumno lo pliegue
      const desplegado = actual || (ab.cuerpo === undefined ? p.estado === "rendido" : ab.cuerpo);
      const ico = p.estado === "ok" ? "✔" : p.estado === "rendido" ? "🏳" : "▶";
      let html = `<div class="paso paso-${p.estado}${desplegado ? " abierto" : ""}" data-paso="${escapeHtml(p.id)}">`;
      html += cabecera(ico, actual ? "" : `data-act="plegar" role="button" tabindex="0" title="${escapeHtml(t("guiado.toggleTip"))}"`);
      if (desplegado) {
        const checks = (p.checks || [])
          .map((c, ci) => `<div class="check-item ${c.passed ? "passed" : ""}"><span class="check-icon">${c.passed ? "✓" : "○"}</span>` +
            `<div><span>${escapeHtml(pickEn((e.checks || [])[ci], c.label))}</span></div></div>`)
          .join("");
        html += `<div class="paso-body">
          <button type="button" class="paso-nodo" data-act="nodo" data-role="${escapeHtml(p.nodo)}" title="${escapeHtml(t("guiado.nodeTip"))}">🖥 ${escapeHtml(t("guiado.node", { node: p.nodo }))}</button>
          <div class="paso-enun">${richText(pickEn(e.enunciado, p.enunciado))}</div>
          <details class="paso-expl" data-paso="${escapeHtml(p.id)}" ${ab.expl ? "open" : ""}>
            <summary>${escapeHtml(t("guiado.explain"))}</summary>
            <div class="paso-expl-body">${richText(pickEn(e.explicacion, p.explicacion))}</div>
          </details>
          <div class="checks-list paso-checks">${checks}</div>`;
        if (p.estado === "rendido") {
          html += `<div class="paso-sol"><strong>${escapeHtml(t("guiado.solution"))}</strong><pre>${escapeHtml(p.solucion || "")}</pre></div>`;
        }
        if (actual) {
          html += `<div class="paso-acciones">
            <button type="button" class="btn btn-verify" data-act="comprobar" data-paso="${escapeHtml(p.id)}">${escapeHtml(t("guiado.check"))}</button>
            <button type="button" class="btn btn-ghost" data-act="rendirse" data-paso="${escapeHtml(p.id)}" title="${escapeHtml(t("guiado.giveupTip"))}">${escapeHtml(t("guiado.giveup"))}</button>
          </div>`;
        }
        html += `</div>`;
      }
      return html + `</div>`;
    })
    .join("");
}

async function pasoComprobar(id, btn) {
  btn.disabled = true;
  btn.textContent = t("verify.running");
  try {
    const res = await api("/api/lab/step/verify", { method: "POST", body: JSON.stringify({ step: id }) });
    syncActiveView(res.active);
    if (res.all_passed && res.active.solved) {
      showToast(t("toast.solved", { rank: res.active.rank }));
      await refreshCatalog();
    } else if (res.all_passed) {
      showToast(t("guiado.doneGaveUp", { n: res.active.pasos_rendidos }));
      await refreshCatalog();
    } else if (res.step_passed) {
      showToast(t("guiado.stepOk"));
    } else {
      showToast(t("toast.probes", { passed: res.passed_count, total: res.total_checks }));
    }
  } catch (err) {
    showToast(t("toast.err", { msg: err.message }));
    if (state.active) syncActiveView(state.active);
  }
}

async function pasoRendirse(id, btn) {
  if (!confirm(t("guiado.giveupConfirm"))) return;
  btn.disabled = true;
  try {
    const res = await api("/api/lab/step/giveup", { method: "POST", body: JSON.stringify({ step: id }) });
    syncActiveView(res.active);
    showToast(t("guiado.giveupToast"));
    if (res.active.completado) await refreshCatalog();
  } catch (err) {
    showToast(t("toast.err", { msg: err.message }));
    if (state.active) syncActiveView(state.active);
  }
}

function bindPasos() {
  const box = $("pasos-list");
  box.addEventListener("click", (e) => {
    const el = e.target.closest("[data-act]");
    if (!el || !state.active) return;
    const act = el.dataset.act;
    const paso = el.dataset.paso || ((el.closest(".paso") || {}).dataset || {}).paso;
    if (act === "comprobar") pasoComprobar(paso, el);
    else if (act === "rendirse") pasoRendirse(paso, el);
    else if (act === "nodo") selectNodeTab(el.dataset.role);
    else if (act === "plegar") {
      const ab = ((state.pasosOpen[state.active.session_id] ||= {})[paso] ||= {});
      const visible = state.active.pasos.find((x) => x.id === paso);
      ab.cuerpo = !(ab.cuerpo === undefined ? visible && visible.estado === "rendido" : ab.cuerpo);
      renderPasos(state.active);
    }
  });
  box.addEventListener("keydown", (e) => {
    if ((e.key === "Enter" || e.key === " ") && e.target.dataset.act === "plegar") { e.preventDefault(); e.target.click(); }
  });
  // «Ver explicación»: se recuerda qué está abierto aunque la lista se repinte (toggle no burbujea: captura)
  box.addEventListener("toggle", (e) => {
    const d = e.target;
    if (!d.classList || !d.classList.contains("paso-expl") || !state.active) return;
    ((state.pasosOpen[state.active.session_id] ||= {})[d.dataset.paso] ||= {}).expl = d.open;
  }, true);
}

/* -------------------- Tema claro / oscuro -------------------- */

function termTheme() {
  const light = document.documentElement.dataset.theme === "light";
  return light
    ? { background: "#ffffff", foreground: "#1f1f23", cursor: "#0369a1", cursorAccent: "#ffffff",
        selectionBackground: "rgba(3, 105, 161, 0.22)",
        black: "#1f1f23", red: "#b91c1c", green: "#15803d", yellow: "#a16207", blue: "#1d4ed8",
        magenta: "#7e22ce", cyan: "#0e7490", white: "#6b6b75",
        brightBlack: "#52525b", brightRed: "#dc2626", brightGreen: "#16a34a", brightYellow: "#b45309",
        brightBlue: "#2563eb", brightMagenta: "#9333ea", brightCyan: "#0891b2", brightWhite: "#3f3f46" }
    : { background: "#0a0a0b", foreground: "#ededef", cursor: "#38bdf8", cursorAccent: "#0a0a0b",
        selectionBackground: "rgba(56, 189, 248, 0.28)" };
}

function setTheme(theme) {
  document.documentElement.dataset.theme = theme;
  try { localStorage.setItem("chaos-theme", theme); } catch (_) {}
  const btn = $("btn-theme");
  if (btn) btn.textContent = theme === "light" ? "☾" : "☀";
  Object.values(state.sessions).forEach((s) => {
    try { s.term.options.theme = termTheme(); } catch (_) {}
  });
  restyleTopologies();
}

document.addEventListener("DOMContentLoaded", () => {
  setTheme(document.documentElement.dataset.theme === "light" ? "light" : "dark");
  const btn = $("btn-theme");
  if (btn) btn.addEventListener("click", () =>
    setTheme(document.documentElement.dataset.theme === "light" ? "dark" : "light"));
});

/* -------------------- Esquema de topología -------------------- */

function topoStatus(active, target) {
  // null = sin comprobar todavía (no se ha pulsado Verificar en esta sesión)
  const topo = active.topology || {};
  const map = topo.checks || {};
  const ids = Object.keys(map).filter((id) => map[id] === target);
  if (!ids.length) return null;
  const byId = Object.fromEntries((active.checks || []).map((c) => [c.id, c]));
  const allOk = ids.every((id) => byId[id] && byId[id].passed);
  if (allOk) return "ok";
  return state.verifiedSession === active.session_id ? "bad" : null;
}

/* ---- Dibujo con Cytoscape.js (vendor/cytoscape.min.js) ----
   drawTopology(container, topo, {ipOf, statusOf, activeRole, onNodeClick})
   topo = {entry, nodes:{rol:{runs}}, links:[{from,to,via}], networks:{corto:[roles]}}
   statusOf(target) -> "ok" | "bad" | null con target "entry" | "node:<rol>" | "link:<n>".
   Devuelve {cy, update({statusOf, activeRole}), restyle(), destroy()}. La posición de cada nodo se calcula
   aquí (layout `preset`, de izquierda a derecha), así el dibujo sale igual siempre. */

const TOPO_LIVE = new Set();   // instancias vivas, para volver a pintarlas al cambiar de tema

function topoColors() {
  const cs = getComputedStyle(document.documentElement);
  const v = (n, d) => (cs.getPropertyValue(n) || "").trim() || d;
  return {
    bg: v("--bg-1", "#111"), box: v("--bg-2", "#1a1a1d"), border: v("--border-hi", "#444"),
    text: v("--text", "#eee"), dim: v("--text-dim", "#888"), text2: v("--text-2", "#bbb"),
    green: v("--green", "#22c55e"), red: v("--red", "#ef4444"),
    accent: v("--accent", "#38bdf8"), accentSoft: v("--accent-soft", "rgba(56,189,248,.15)"),
    mono: v("--font-mono", "monospace"), sans: v("--font-sans", "sans-serif"),
  };
}

function topoStyle(c, compact) {
  const fs = compact ? 12 : 11;
  return [
    { selector: "node.n", style: {
      shape: "round-rectangle", width: "data(w)", height: "data(h)",
      "background-color": c.box, "border-width": 1.5, "border-color": c.border,
      label: "data(label)", "text-wrap": "wrap", "text-valign": "center", "text-halign": "center",
      color: c.text, "font-family": c.mono, "font-size": fs, "line-height": 1.35, "text-max-width": 300 } },
    { selector: "node.router", style: { "border-style": "double", "border-width": 4 } },
    { selector: "node.n.ok", style: { "border-color": c.green } },
    { selector: "node.n.bad", style: { "border-color": c.red } },
    { selector: "node.n.active", style: { "border-color": c.accent, "border-width": 3, "background-color": c.accent, "background-opacity": 0.14 } },
    { selector: "node.n.router.active", style: { "border-width": 5 } },
    { selector: "node.entry", style: {
      shape: "round-rectangle", width: "data(w)", height: "data(h)", label: "data(label)",
      "text-valign": "center", "text-halign": "center",
      "background-opacity": 0, "border-width": 1.5, "border-style": "dashed", "border-color": c.dim,
      color: c.text2, "font-family": c.sans, "font-size": 12 } },
    { selector: "node.net", style: {
      shape: "round-rectangle", "background-color": c.dim, "background-opacity": 0.07,
      "border-width": 1.2, "border-style": "dashed", "border-color": c.dim, padding: 16,
      label: "data(label)", "text-valign": "top", "text-halign": "center", "text-margin-y": -2,
      color: c.dim, "font-family": c.mono, "font-size": 11 } },
    { selector: "edge.l", style: {
      width: 2, "line-color": c.dim, "line-style": "dashed", "target-arrow-shape": "triangle", "target-arrow-color": c.dim,
      "arrow-scale": 1.1, "curve-style": "bezier", "control-point-step-size": 40,
      label: "data(label)", "font-size": compact ? 11 : 10.5, "font-family": c.mono, color: c.text2, "edge-text-rotation": "none",
      ...(compact ? { "text-wrap": "wrap", "text-max-width": 96 } : {}),
      "text-background-color": c.bg, "text-background-opacity": 1, "text-background-padding": 2, "text-background-shape": "roundrectangle" } },
    { selector: "edge.l.ok", style: { "line-color": c.green, "target-arrow-color": c.green, "line-style": "solid" } },
    { selector: "edge.l.bad", style: { "line-color": c.red, "target-arrow-color": c.red, "line-style": "solid" } },
    { selector: "edge.member", style: {
      width: 1, "line-color": c.border, "line-style": "dotted", "target-arrow-shape": "none", "curve-style": "straight", opacity: 0.55 } },
    { selector: "node.ghost", style: { opacity: 0, width: 2, height: 2, events: "no", label: "" } },
  ];
}

// Posiciones (centro) de nodos y entrada, de izquierda a derecha. Devuelve {pos, nets, netsOf}
function topoLayout(topo, dims) {
  const roles = Object.keys(topo.nodes || {});
  const links = topo.links || [];
  const nets = {};
  Object.entries(topo.networks || {}).forEach(([n, rs]) => {
    const own = rs.filter((r) => roles.includes(r));
    if (own.length) nets[n] = own;
  });
  const netNames = Object.keys(nets);
  const netsOf = (r) => netNames.filter((n) => nets[n].includes(r));

  // Profundidad por flujo (entrada → enlaces); lo no alcanzado cuelga de lo que sí
  const depth = {};
  const first = topo.entry && roles.includes(topo.entry.to) ? topo.entry.to
    : (roles.find((r) => !links.some((l) => l.to === r)) || roles[0]);
  let queue = [first];
  depth[first] = 0;
  const walk = () => {
    while (queue.length) {
      const r = queue.shift();
      links.filter((l) => l.from === r && depth[l.to] === undefined && roles.includes(l.to))
        .forEach((l) => { depth[l.to] = depth[r] + 1; queue.push(l.to); });
    }
  };
  walk();
  let guard = roles.length + 2;
  while (roles.some((r) => depth[r] === undefined) && guard-- > 0) {
    const hit = roles.find((r) => depth[r] === undefined && links.some((l) => l.from === r && depth[l.to] !== undefined));
    if (hit) {
      depth[hit] = Math.min(...links.filter((l) => l.from === hit && depth[l.to] !== undefined).map((l) => depth[l.to]));  // misma columna que su destino, apilado
      continue;
    }
    const orphan = roles.find((r) => depth[r] === undefined);
    depth[orphan] = Math.max(0, ...Object.values(depth)) + 1;
    queue = [orphan];
    walk();
  }
  const byDepth = (a, b) => (depth[a] - depth[b]) || (roles.indexOf(a) - roles.indexOf(b));

  // Columnas de izquierda a derecha: [{roles, extra}]
  const cols = [];
  const chunk = (arr, n) => { const o = []; for (let i = 0; i < arr.length; i += n) o.push(arr.slice(i, i + n)); return o; };
  if (netNames.length) {
    // Cada red = su(s) columna(s) de máquinas; los routers (2+ redes) van en columnas entre cajas.
    // Todo se ordena por profundidad de flujo (no por el orden de las redes en el escenario), y los
    // routers a la misma profundidad comparten columna: así un triángulo de routers sale como triángulo.
    const isRouter = (r) => netsOf(r).length > 1;
    const items = [];   // {d, k, cols}
    netNames.forEach((n, i) => {
      const own = nets[n].filter((r) => !isRouter(r)).sort(byDepth);
      if (own.length) items.push({ d: Math.min(...own.map((r) => depth[r])), k: i, cols: chunk(own, 3) });
      // Red solo con routers: columna con un hijo invisible para que su caja se dibuje igualmente
      else if (dims.node["__net:" + n]) items.push({ d: Math.max(...nets[n].map((r) => depth[r])) - 0.5, k: i, cols: [["__net:" + n]] });
    });
    const byD = {};
    roles.filter(isRouter).forEach((r) => { (byD[depth[r]] = byD[depth[r]] || []).push(r); });
    Object.entries(byD).forEach(([d, rs]) => items.push({ d: Number(d), k: 1e3, cols: [rs.sort(byDepth)] }));
    const rest = roles.filter((r) => !netsOf(r).length).sort(byDepth);
    if (rest.length) items.push({ d: Infinity, k: 0, cols: [rest] });
    items.sort((a, b) => (a.d - b.d) || (a.k - b.k));
    items.forEach((it, i) => it.cols.forEach((c, k) => cols.push({ roles: c, extra: k === 0 && i > 0 ? 34 : 0 })));
  } else {
    const min = Math.min(...roles.map((r) => depth[r]));
    const groups = {};
    roles.forEach((r) => { (groups[depth[r] - min] = groups[depth[r] - min] || []).push(r); });
    Object.keys(groups).map(Number).sort((a, b) => a - b).forEach((d) => cols.push({ roles: groups[d].sort(byDepth), extra: 0 }));
  }

  const maxVia = Math.max(0, ...links.map((l) => (l.via || "").length), ((topo.entry && topo.entry.via) || "").length);
  const gap = dims.compact ? 100 : Math.min(260, Math.max(110, maxVia * 6.3 + 44));
  const pos = {};
  const all = [];
  if (topo.entry) all.push({ entry: true, roles: [], w: dims.entryW, extra: 0 });
  cols.forEach((c) => all.push({ ...c, w: Math.max(...c.roles.map((r) => dims.node[r].w)) }));
  let x = 0, prevW = 0;
  all.forEach((c, i) => {
    x += i === 0 ? c.w / 2 : prevW / 2 + gap + (c.extra || 0) + c.w / 2;
    prevW = c.w;
    if (c.entry) { pos.__entry = { x, y: 0 }; return; }
    const total = c.roles.reduce((s, r) => s + dims.node[r].h, 0) + (c.roles.length - 1) * 42;
    let y = -total / 2;
    c.roles.forEach((r) => { pos[r] = { x, y: y + dims.node[r].h / 2 }; y += dims.node[r].h + 42; });
  });
  const tall = netNames.length > 0 || cols.some((c) => c.roles.length >= 3);
  return { pos, nets, netsOf, tall };
}

function drawTopology(container, topo, opts = {}) {
  // compact: "auto" = dibujo normal; si no cabe sin encogerse (letra < ~10 px), se rehace en compacto
  if (opts.compact === "auto") {
    const h = drawTopology(container, topo, { ...opts, compact: false });
    if (!h || container.clientWidth === 0 || h.cy.zoom() >= 0.95) return h;
    h.destroy();
    return drawTopology(container, topo, { ...opts, compact: true });
  }
  if (container._topo) container._topo.destroy();
  container.innerHTML = "";
  if (typeof cytoscape === "undefined" || !topo || !topo.nodes || !Object.keys(topo.nodes).length) return null;
  const o = { ipOf: {}, statusOf: () => null, activeRole: null, onNodeClick: null, minHeight: 0, compact: false, ...opts };
  const roles = Object.keys(topo.nodes);
  // «tú» solo si apunta a un nodo que existe
  if (topo.entry && !roles.includes(topo.entry.to)) topo = { ...topo, entry: null };
  const links = topo.links || [];
  const clip = (t, n) => (t.length > n ? t.slice(0, n - 1) + "…" : t);
  const badge = (st) => (st === "ok" ? " ✓" : st === "bad" ? " ✗" : "");

  const dims = { entryW: o.compact ? 72 : 96, node: {}, compact: o.compact };
  roles.forEach((r) => {
    const runs = clip((topo.nodes[r] || {}).runs || "", o.compact ? 22 : 42);
    const ipLines = o.ipOf[r] ? String(o.ipOf[r]).split("\n") : [];
    const lines = 1 + ipLines.length + (runs ? 1 : 0);
    const longest = Math.max(runs.length, r.length + 4, ...ipLines.map((t) => t.length));
    dims.node[r] = o.compact
      ? { w: Math.max(120, Math.min(190, Math.ceil(longest * 7.6 + 24))), h: 14 + lines * 16, runs }
      : { w: Math.max(150, Math.min(290, Math.ceil(longest * 6.4 + 30))), h: 16 + lines * 15, runs };
  });
  // Redes sin ninguna máquina propia (solo routers): hijo invisible para que la caja exista.
  // Si ya hay un enlace entre dos de sus routers (tránsito punto a punto), la caja sobra: el enlace la nombra.
  const ghostNets = Object.entries(topo.networks || {}).filter(([, rs]) => {
    const mine = rs.filter((q) => roles.includes(q));
    if (mine.length > 1 && links.some((l) => l.from !== l.to && mine.includes(l.from) && mine.includes(l.to))) return false;
    return mine.length && mine.every((q) => Object.values(topo.networks).filter((x) => x.includes(q)).length > 1);
  }).map(([n]) => n);
  ghostNets.forEach((n) => { dims.node["__net:" + n] = { w: 110, h: 30, runs: "" }; });
  const lay = topoLayout(topo, dims);

  const els = [];
  Object.keys(lay.nets).forEach((n) => {
    if (ghostNets.includes(n)) {
      els.push({ group: "nodes", data: { id: "net:" + n, label: n }, classes: "net" });
      els.push({ group: "nodes", data: { id: "ghost:" + n, parent: "net:" + n, w: 110, h: 30 }, classes: "ghost", position: lay.pos["__net:" + n] });
    } else if (lay.nets[n].some((r) => lay.netsOf(r).length === 1)) els.push({ group: "nodes", data: { id: "net:" + n, label: n }, classes: "net" });
  });
  roles.forEach((r) => {
    const nets = lay.netsOf(r);
    const router = nets.length > 1;
    els.push({
      group: "nodes", classes: "n" + (router ? " router" : ""), position: lay.pos[r],
      data: { id: "n:" + r, role: r, label: "", w: dims.node[r].w, h: dims.node[r].h, ...(nets.length === 1 ? { parent: "net:" + nets[0] } : {}) },
    });
    // El router queda fuera de las cajas: aristas finas de pertenencia hacia cada red a la que está unido
    // Solo si el router no tiene ya enlaces con máquinas de esa red (si los tiene, la pertenencia ya se ve)
    const linked = (n) => links.some((l) => (l.from === r && lay.nets[n].includes(l.to) && l.to !== r) || (l.to === r && lay.nets[n].includes(l.from) && l.from !== r));
    if (router) nets.forEach((n) => {
      if (!linked(n) && (ghostNets.includes(n) || lay.nets[n].some((q) => lay.netsOf(q).length === 1))) els.push({ group: "edges", classes: "member", data: { id: `m:${r}:${n}`, source: "n:" + r, target: "net:" + n } });
    });
  });
  if (topo.entry) {
    els.push({ group: "nodes", classes: "entry", position: lay.pos.__entry, data: { id: "entry", w: dims.entryW, h: 40, label: topo.entry.label || t("topo.you") } });
    if (roles.includes(topo.entry.to)) els.push({ group: "edges", classes: "l", data: { id: "e:entry", label: "", source: "entry", target: "n:" + topo.entry.to, via: topo.entry.via || "", tk: "entry" } });
  }
  links.forEach((l, i) => {
    if (roles.includes(l.from) && roles.includes(l.to)) els.push({ group: "edges", classes: "l", data: { id: "e:" + i, label: "", source: "n:" + l.from, target: "n:" + l.to, via: l.via || "", tk: "link:" + i } });
  });

  // Alto según el dibujo: entre 150 y 260 px
  const ys = Object.values(lay.pos).map((p) => p.y);
  const rawH = (ys.length ? Math.max(...ys) - Math.min(...ys) : 0) + 70 + (Object.keys(lay.nets).length ? 60 : 24);
  container.style.height = Math.round(Math.min(lay.tall ? 320 : 260, Math.max(o.minHeight || 150, rawH))) + "px";

  const cy = cytoscape({
    container, elements: els, layout: { name: "preset" }, style: topoStyle(topoColors(), !!o.compact),
    autoungrabify: true, boxSelectionEnabled: false, userZoomingEnabled: false,
    minZoom: 0.2, maxZoom: 2.5,
  });

  const apply = (st) => {
    cy.batch(() => {
      cy.nodes(".n").forEach((n) => {
        const r = n.data("role"), status = st.statusOf(`node:${r}`);
        const ip = o.ipOf[r];
        n.data("label", `${n.hasClass("router") ? "⇄ " : ""}${r}${badge(status)}` + (ip ? `\n${ip}` : "") + (dims.node[r].runs ? `\n${dims.node[r].runs}` : ""));
        n.removeClass("ok bad");
        if (status) n.addClass(status);
        n.toggleClass("active", st.activeRole === r);
      });
      cy.edges(".l").forEach((e) => {
        const status = st.statusOf(e.data("tk"));
        e.data("label", (e.data("via") + badge(status)).trim());
        e.removeClass("ok bad");
        if (status) e.addClass(status);
      });
    });
  };
  apply(o);

  if (o.onNodeClick) cy.on("tap", "node.n", (ev) => o.onNodeClick(ev.target.data("role")));
  cy.on("mouseover", "node.n", () => { if (o.onNodeClick) container.style.cursor = "pointer"; });
  cy.on("mouseout", "node.n", () => { container.style.cursor = ""; });

  // Zoom solo con Ctrl + rueda (la rueda sola sigue haciendo scroll de la página); doble clic = ajustar
  const onWheel = (e) => {
    if (!e.ctrlKey) return;
    e.preventDefault();
    const r = container.getBoundingClientRect();
    cy.zoom({ level: Math.min(2.5, Math.max(0.2, cy.zoom() * (e.deltaY < 0 ? 1.12 : 0.89))), renderedPosition: { x: e.clientX - r.left, y: e.clientY - r.top } });
  };
  const onDbl = () => { cy.fit(undefined, 12); if (cy.zoom() > 1.1) { cy.zoom(1.1); cy.center(); } };
  container.addEventListener("wheel", onWheel, { passive: false });
  container.addEventListener("dblclick", onDbl);

  // Ajusta al contenedor sin ampliar de más (cajas enormes en dibujos pequeños)
  const refit = () => { try { cy.resize(); cy.fit(undefined, 12); if (cy.zoom() > 1.1) { cy.zoom(1.1); cy.center(); } } catch (_) {} };
  let ro = null;
  if (typeof ResizeObserver !== "undefined") { ro = new ResizeObserver(refit); ro.observe(container); }
  refit();

  const handle = {
    cy,
    update(next) { Object.assign(o, next); apply(o); },
    restyle() { cy.style(topoStyle(topoColors(), !!o.compact)); },
    destroy() {
      TOPO_LIVE.delete(handle);
      if (ro) ro.disconnect();
      container.removeEventListener("wheel", onWheel);
      container.removeEventListener("dblclick", onDbl);
      try { cy.destroy(); } catch (_) {}
      if (container._topo === handle) container._topo = null;
    },
  };
  container._topo = handle;
  TOPO_LIVE.add(handle);
  return handle;
}

function restyleTopologies() {
  TOPO_LIVE.forEach((h) => { try { h.restyle(); } catch (_) {} });
}

function renderTopology(active) {
  const strip = $("topo-strip");
  const body = $("topo-body");
  const topo = active && topoL(active.topology, enOf(active));
  const unNodoTarea = active && active.tipo === "tarea" && topo && Object.keys(topo.nodes || {}).length < 2;
  if (!topo || !topo.nodes || !Object.keys(topo.nodes).length || unNodoTarea) {
    strip.classList.add("hidden");
    if (body._topo) body._topo.destroy();
    body._sig = null;
    return;
  }
  strip.classList.remove("hidden");
  $("btn-topo-svg").classList.toggle("hidden", Object.keys(topo.nodes).length < 2);
  let collapsed = false;
  try { collapsed = localStorage.getItem("chaos-topo-collapsed") === "1"; } catch (_) {}
  strip.classList.toggle("collapsed", collapsed);
  $("btn-topo-toggle").textContent = collapsed ? t("topo.show") : t("topo.hide");
  if (collapsed) { if (body._topo) body._topo.destroy(); body._sig = null; refreshSvgIfOpen(); return; }

  // Router con varias IPs: una línea «red ip» por red
  const ipOf = Object.fromEntries((active.nodes || []).map((n) => {
    const ips = Object.entries(n.ips || {});
    return [n.role, ips.length > 1 ? ips.map(([net, ip]) => `${net} ${ip}`).join("\n") : n.ip];
  }));
  const st = { statusOf: (t) => topoStatus(active, t), activeRole: state.activeNodeRole };
  // Misma estructura que la última vez: solo se repintan estados (se conserva el zoom/arrastre del usuario)
  const sig = JSON.stringify([active.session_id, topo.entry, topo.nodes, topo.links, topo.networks, ipOf]);
  refreshSvgIfOpen();
  if (body._topo && body._sig === sig) { body._topo.update(st); return; }
  body._sig = sig;
  drawTopology(body, topo, { ipOf, ...st, compact: "auto", onNodeClick: (role) => selectNodeTab(role) });
}

// Ventana del esquema SVG abierta y cambia el resultado del corrector: repintar
function refreshSvgIfOpen() {
  const m = $("svg-modal");
  if (!m || m.classList.contains("hidden") || !state.active || svgCatalogId) return;
  if ($("svg-body").dataset.estado !== svgEstado()) openSvgDiagram();
}

function renderHowtoLook(active) {
  const topo = active && topoL(active.topology, enOf(active));
  const box = $("howto-look");
  const toolsOf = Object.fromEntries(((active && active.nodes) || []).map((n) => [n.role, n.tools || []]));
  const tools = (role) => (toolsOf[role] && toolsOf[role].length)
    ? `<div class="look-tools">${escapeHtml(t("look.tools"))} ${toolsOf[role].map((tl) => `<code>${escapeHtml(tl)}</code>`).join("")}</div>`
    : "";
  if (!topo || !topo.nodes) {
    // Sin esquema: al menos las herramientas de cada nodo
    box.innerHTML = Object.keys(toolsOf).map((role) =>
      `<div class="look-node"><b>${escapeHtml(role)}</b>${tools(role)}</div>`).join("");
    return;
  }
  box.innerHTML = Object.entries(topo.nodes)
    .map(([role, n]) =>
      `<div class="look-node">` +
      ((n.look && n.look.length)
        ? escapeHtml(t("look.where", { role: "\u0001" })).replace("\u0001", `<b>${escapeHtml(role)}</b>`) + "<br>" + n.look.map((x) => `<code>${escapeHtml(x)}</code>`).join("")
        : `<b>${escapeHtml(role)}</b>`) +
      tools(role) + `</div>`)
    .join("");
}

/* ---- Esquema de red en SVG (servidor: /api/lab/diagram.svg, motor diagramas_red) ---- */
function svgEstado() {
  // Mismos colores que el esquema de arriba: «node:<rol>» / «link:<n>» → ok | bad (tras «Verificar»)
  const a = state.active;
  const targets = [...new Set(Object.values(((a && a.topology) || {}).checks || {}))];
  return targets.map((tg) => [tg, topoStatus(a, tg)]).filter(([, s]) => s)
    .map(([tg, s]) => `${tg}=${s}`).join(",");
}
// Origen del esquema abierto: null = lab activo (con colores del corrector); un id = vista previa del catálogo
let svgCatalogId = null;
function svgUrl() {
  const theme = document.documentElement.dataset.theme === "light" ? "light" : "dark";
  if (svgCatalogId) return `/api/catalog/${encodeURIComponent(svgCatalogId)}/diagram.svg?theme=${theme}`;
  const estado = svgEstado();
  $("svg-body").dataset.estado = estado;
  return `/api/lab/diagram.svg?theme=${theme}${estado ? `&estado=${encodeURIComponent(estado)}` : ""}&t=${Date.now()}`;
}
function openSvgDiagram(catalogId) {
  svgCatalogId = typeof catalogId === "string" ? catalogId : (catalogId === undefined ? svgCatalogId : null);
  if (!svgCatalogId && !state.active) return;
  const url = svgUrl();
  const body = $("svg-body");
  body.classList.remove("zoom");
  body.innerHTML = "";
  const img = new Image();
  img.alt = t("svg.title");
  img.onerror = () => { if (body.contains(img)) body.textContent = t("svg.error"); };
  img.onclick = () => body.classList.toggle("zoom");
  img.src = url;
  body.appendChild(img);
  $("svg-open").href = url;
  $("svg-download").href = url;
  $("svg-download").setAttribute("download", svgCatalogId ? `esquema-${svgCatalogId}.svg` : "esquema-red.svg");
  $("svg-modal").classList.remove("hidden");
}
function closeSvgDiagram() { $("svg-modal").classList.add("hidden"); }

document.addEventListener("DOMContentLoaded", () => {
  $("btn-topo-svg").addEventListener("click", () => openSvgDiagram(null));
  $("btn-close-svg").addEventListener("click", closeSvgDiagram);
  $("svg-modal").addEventListener("click", (e) => { if (e.target.id === "svg-modal") closeSvgDiagram(); });
  // En fase de captura: con la vista previa debajo, Escape cierra solo el esquema
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && !$("svg-modal").classList.contains("hidden")) {
      e.stopImmediatePropagation();
      closeSvgDiagram();
    }
  }, true);
  // Cambiar de tema con la ventana abierta: repintar con el tema nuevo
  new MutationObserver(() => { if (!$("svg-modal").classList.contains("hidden")) openSvgDiagram(); })
    .observe(document.documentElement, { attributes: true, attributeFilter: ["data-theme"] });
});

document.addEventListener("DOMContentLoaded", () => {
  const btn = $("btn-topo-toggle");
  if (btn) btn.addEventListener("click", () => {
    const strip = $("topo-strip");
    const now = !strip.classList.contains("collapsed");
    try { localStorage.setItem("chaos-topo-collapsed", now ? "1" : "0"); } catch (_) {}
    if (state.active) renderTopology(state.active);
    // el terminal cambia de alto: reajustar
    const s = state.sessions[state.activeNodeRole];
    if (s) requestAnimationFrame(() => { try { s.fitAddon.fit(); } catch (_) {} });
  });
});

/* -------------------- Terminales PTY Multi-Nodo -------------------- */

/* -------------------- Teclado del terminal: copiar/pegar, cambiar de nodo, letra -------------------- */

// Copiar que funciona también por HTTP en otra IP (allí navigator.clipboard no existe)
async function copyText(txt) {
  if (!txt) return;
  try {
    if (navigator.clipboard && window.isSecureContext) { await navigator.clipboard.writeText(txt); return; }
  } catch (_) {}
  const ta = document.createElement("textarea");
  ta.value = txt;
  ta.setAttribute("readonly", "");
  ta.style.cssText = "position:fixed;top:-1000px;left:-1000px;opacity:0";
  document.body.appendChild(ta);
  ta.select();
  try { document.execCommand("copy"); } catch (_) {}
  ta.remove();
}

function termFontSize() {
  let v = 13.5;
  try { v = parseFloat(localStorage.getItem("chaos-term-font")) || 13.5; } catch (_) {}
  return Math.min(24, Math.max(9, v));
}

function setTermFontSize(v) {
  v = Math.min(24, Math.max(9, v));
  try { localStorage.setItem("chaos-term-font", String(v)); } catch (_) {}
  Object.values(state.sessions).forEach((s) => { try { s.term.options.fontSize = v; } catch (_) {} });
  refitActive();
}

function refitActive() {
  const s = state.sessions[state.activeNodeRole];
  if (!s) return;
  requestAnimationFrame(() => {
    try {
      s.fitAddon.fit();
      if (s.ws && s.ws.readyState === WebSocket.OPEN) {
        s.ws.send(JSON.stringify({ type: "resize", cols: s.term.cols, rows: s.term.rows }));
      }
    } catch (_) {}
  });
}

function cycleNode(step) {
  const roles = ((state.active && state.active.nodes) || []).map((n) => n.role);
  if (roles.length < 2) return false;
  const i = roles.indexOf(state.activeNodeRole);
  selectNodeTab(roles[(i + step + roles.length) % roles.length]);
  return true;
}

// Devuelve false = xterm no procesa la tecla
function termKeyHandler(e, term) {
  const k = e.key;
  const down = e.type === "keydown";
  const nodes = (state.active && state.active.nodes) || [];
  // Shift+Tab: siguiente nodo (solo con 2 o más nodos)
  if (k === "Tab" && e.shiftKey && !e.ctrlKey && !e.altKey && nodes.length > 1) {
    if (down) { e.preventDefault(); cycleNode(1); }
    return false;
  }
  // Alt+1..9: ir a ese nodo
  if (e.altKey && !e.ctrlKey && !e.shiftKey && /^Digit[1-9]$/.test(e.code) && nodes.length > 1) {
    const n = nodes[parseInt(e.code.slice(5), 10) - 1];
    if (!n) return true;
    if (down) { e.preventDefault(); selectNodeTab(n.role); }
    return false;
  }
  if (e.ctrlKey && e.shiftKey && !e.altKey) {
    // Ctrl+Shift+C: copiar la selección
    if (e.code === "KeyC") {
      if (down) {
        e.preventDefault();
        if (term.hasSelection()) copyText(term.getSelection()).then(() => { term.focus(); showToast(t("toast.copied")); });
      }
      return false;
    }
    // Ctrl+Shift+V: lo pega el navegador (evento paste nativo, funciona también por HTTP)
    if (e.code === "KeyV") return false;
  }
  // Ctrl+= / Ctrl++ / Ctrl+- / Ctrl+0: tamaño de letra del terminal (no el zoom de la página)
  if (e.ctrlKey && !e.altKey && (k === "+" || k === "=" || k === "-" || k === "0")) {
    if (down) {
      e.preventDefault();
      setTermFontSize(k === "0" ? 13.5 : termFontSize() + (k === "-" ? -1 : 1));
    }
    return false;
  }
  return true;
}

function setupNodeTerminals(nodes) {
  const wrapper = $("terminals-wrapper");
  nodes.forEach((n, idx) => {
    const slot = document.createElement("div");
    slot.className = "term-slot" + (idx === 0 ? "" : " hidden-slot");
    wrapper.appendChild(slot);

    const term = new window.Terminal({
      cursorBlink: true,
      fontSize: termFontSize(),
      fontFamily: '"JetBrains Mono", "Fira Code", monospace',
      scrollback: 3000,
      theme: termTheme(),
    });
    const fitAddon = new window.FitAddon.FitAddon();
    term.loadAddon(fitAddon);
    term.open(slot);
    term.attachCustomKeyEventHandler((e) => termKeyHandler(e, term));
    // Seleccionar con el ratón = copiar (como en Linux)
    slot.addEventListener("mouseup", () => {
      if (term.hasSelection()) copyText(term.getSelection()).then(() => term.focus());
    });
    // Clic derecho: con selección copia; sin ella pega (si el navegador deja leer el portapapeles)
    slot.addEventListener("contextmenu", (e) => {
      if (term.hasSelection()) {
        e.preventDefault();
        copyText(term.getSelection()).then(() => { term.clearSelection(); term.focus(); showToast(t("toast.copied")); });
      } else if (navigator.clipboard && navigator.clipboard.readText && window.isSecureContext) {
        e.preventDefault();
        navigator.clipboard.readText().then((txt) => { if (txt) term.paste(txt); term.focus(); }).catch(() => {});
      } // si no, se queda el menú del navegador (tiene «Pegar»)
    });

    state.sessions[n.role] = { term, fitAddon, ws: null, slotEl: slot, node: n };
    connectNodeWs(n.role);
  });

  if (nodes.length > 0) {
    selectNodeTab(nodes[0].role);
  }
}

function connectNodeWs(role) {
  const sess = state.sessions[role];
  if (!sess) return;
  if (sess.ws) {
    try { sess.ws.close(); } catch (_) {}
  }

  const proto = location.protocol === "https:" ? "wss:" : "ws:";
  const ws = new WebSocket(`${proto}//${location.host}/ws/terminal/${encodeURIComponent(role)}?lang=${currentLang()}`);
  sess.ws = ws;

  ws.onopen = () => {
    try {
      sess.fitAddon.fit();
      ws.send(JSON.stringify({ type: "resize", cols: sess.term.cols, rows: sess.term.rows }));
    } catch (_) {}
  };

  ws.onmessage = (ev) => {
    try {
      const msg = JSON.parse(ev.data);
      if (msg.type === "output") {
        sess.term.write(msg.data);
      }
    } catch (_) {}
  };

  if (!sess._boundInput) {
    sess._boundInput = true;
    sess.term.onData((data) => {
      if (sess.ws && sess.ws.readyState === WebSocket.OPEN) {
        sess.ws.send(JSON.stringify({ type: "input", data }));
      }
    });
  }
}

function selectNodeTab(role) {
  state.activeNodeRole = role;
  Object.entries(state.sessions).forEach(([r, s]) => {
    const active = r === role;
    s.slotEl.classList.toggle("hidden-slot", !active);
    if (active) {
      requestAnimationFrame(() => {
        try {
          s.fitAddon.fit();
          if (s.ws && s.ws.readyState === WebSocket.OPEN) {
            s.ws.send(JSON.stringify({ type: "resize", cols: s.term.cols, rows: s.term.rows }));
          }
          s.term.focus();
        } catch (_) {}
      });
    }
  });
  if (state.active) {
    renderNodeTabs(state.active.nodes || []);
    renderTopology(state.active);
  }
}

function renderNodeTabs(nodes) {
  $("node-tabs").innerHTML = nodes
    .map(
      (n) => `
      <button class="node-tab ${state.activeNodeRole === n.role ? "active" : ""}" data-role="${escapeHtml(n.role)}">
        <span class="dot ok"></span>
        <span>${escapeHtml(n.role)}</span>
        <span class="node-ip">${escapeHtml(n.ip)}</span>
      </button>`
    )
    .join("") +
    `<span class="term-keys" title="${escapeHtml(t("term.keysTip"))}">${escapeHtml(t(nodes.length > 1 ? "term.keysMulti" : "term.keys"))}</span>`;

  $("node-tabs").querySelectorAll(".node-tab").forEach((btn) => {
    btn.addEventListener("click", () => selectNodeTab(btn.dataset.role));
  });
}

window.addEventListener("resize", () => {
  if (!state.activeNodeRole) return;
  const s = state.sessions[state.activeNodeRole];
  if (s) {
    try {
      s.fitAddon.fit();
      if (s.ws && s.ws.readyState === WebSocket.OPEN) {
        s.ws.send(JSON.stringify({ type: "resize", cols: s.term.cols, rows: s.term.rows }));
      }
    } catch (_) {}
  }
});

/* -------------------- Acciones de Usuario -------------------- */

async function runVerify() {
  const btn = $("btn-verify");
  btn.disabled = true;
  btn.textContent = t("verify.running");
  try {
    const res = await api("/api/lab/verify", { method: "POST" });
    if (res.active) state.verifiedSession = res.active.session_id;
    syncActiveView(res.active);
    if (res.all_passed && res.active && res.active.gave_up && !res.active.solved) {
      showToast(t("giveup.passed"));
    } else if (res.all_passed) {
      showToast(t("toast.solved", { rank: res.active.rank }));
      await refreshCatalog();
    } else {
      showToast(t("toast.probes", { passed: res.passed_count, total: res.total_checks }));
    }
  } catch (err) {
    showToast(t("toast.err", { msg: err.message }));
  } finally {
    btn.disabled = false;
    btn.textContent = t("btn.verify");
  }
}

async function openPostMortem() {
  try {
    const res = await api(`/api/lab/postmortem?lang=${currentLang()}`);
    state.pmFilename = res.filename || "postmortem.md";
    $("pm-textarea").value = res.markdown || "";
    $("pm-modal").classList.remove("hidden");
  } catch (err) {
    showToast(t("toast.err", { msg: err.message }));
  }
}

function bindEvents() {
  // Ficha de vista previa: se cierra con ✕, Esc o clic fuera; desde ella se puede desplegar
  $("btn-close-pv").addEventListener("click", closePreview);
  $("pv-modal").addEventListener("click", (e) => { if (e.target.id === "pv-modal") closePreview(); });
  document.addEventListener("keydown", (e) => { if (e.key === "Escape" && state.previewId) closePreview(); });
  $("btn-pv-launch").addEventListener("click", () => { const id = state.previewId; closePreview(); closeCoverage(); launchScenario(id, false); });
  $("btn-pv-blind").addEventListener("click", () => { const id = state.previewId; closePreview(); closeCoverage(); launchScenario(id, true); });
  // Clic (o Enter/Espacio) en una tarjeta del catálogo: abre su ficha sin desplegar nada
  const scList = $("scenario-list");
  scList.addEventListener("click", (e) => {
    if (e.target.closest("button, a")) return;
    const card = e.target.closest(".sc-card");
    if (card) openPreview(card.dataset.id);
  });
  scList.addEventListener("keydown", (e) => {
    if ((e.key === "Enter" || e.key === " ") && e.target.classList.contains("sc-card")) {
      e.preventDefault();
      openPreview(e.target.dataset.id);
    }
  });
  $("btn-blind-launch").addEventListener("click", () => launchScenario(null, true));
  $("btn-empty-blind").addEventListener("click", () => launchScenario(null, true));
  $("btn-empty-first").addEventListener("click", () => launchScenario("net-nginx-bad-gateway", false));

  $("search-input").addEventListener("input", (e) => {
    state.search = e.target.value;
    renderScenarioList();
  });

  $("filter-category")?.addEventListener("change", (e) => { state.category = e.target.value; renderScenarioList(); });
  $("filter-cert")?.addEventListener("change", (e) => { state.cert = e.target.value; renderScenarioList(); });

  $("filter-chips").querySelectorAll(".chip").forEach((chip) => {
    chip.addEventListener("click", () => {
      $("filter-chips").querySelectorAll(".chip").forEach((c) => c.classList.remove("active"));
      chip.classList.add("active");
      state.filter = chip.dataset.filter;
      renderScenarioList();
    });
  });

  $("btn-toggle-history").addEventListener("click", () => $("history-drawer").classList.remove("hidden"));
  $("btn-close-history").addEventListener("click", () => $("history-drawer").classList.add("hidden"));
  $("btn-import-progress").addEventListener("click", () => $("input-import-progress").click());
  $("input-import-progress").addEventListener("change", async (ev) => {
    const file = ev.target.files && ev.target.files[0];
    ev.target.value = "";
    if (!file) return;
    if (file.size > 1_000_000) {
      alert(t("import.fail", { msg: t("import.tooBig") }));
      return;
    }
    if (!confirm(t("import.confirm", { name: file.name }))) return;
    try {
      const r = await api("/api/progress/import", { method: "POST", body: await file.text() });
      await refreshCatalog();
      alert(t("import.ok", { solved: r.solved, xp: r.total_xp }));
    } catch (err) {
      alert(t("import.fail", { msg: err.message }));
    }
  });

  $("btn-verify").addEventListener("click", runVerify);
  bindPasos();

  $("btn-unlock-hint").addEventListener("click", async () => {
    try {
      const res = await api("/api/lab/hint", { method: "POST" });
      syncActiveView(res.active);
    } catch (err) {
      showToast(t("toast.err", { msg: err.message }));
    }
  });

  $("btn-reveal-blind").addEventListener("click", async () => {
    try {
      const res = await api("/api/lab/reveal", { method: "POST" });
      syncActiveView(res.active);
      renderScenarioList();
      showToast(t("toast.revealed"));
    } catch (err) {
      showToast(t("toast.err", { msg: err.message }));
    }
  });

  $("btn-giveup").addEventListener("click", async () => {
    if (!confirm(t("giveup.confirm"))) return;
    $("btn-giveup").disabled = true;
    try {
      const res = await api("/api/lab/giveup", { method: "POST" });
      syncActiveView(res.active);
      await refreshCatalog();
      showToast(t("toast.giveup"));
    } catch (err) {
      showToast(t("toast.err", { msg: err.message }));
      if (state.active) syncActiveView(state.active);
    }
  });

  $("btn-remutate").addEventListener("click", () => {
    if (!state.active) return;
    const realId = state.active.real_scenario_id;
    launchScenario(realId, state.active.blind_mode, { skipConfirm: true });  // re-mutar es rehacer el mismo a propósito
  });

  $("btn-stop-lab").addEventListener("click", async () => {
    setLoading(true, t("load.stop"));
    try {
      await api("/api/lab/stop", { method: "POST" });
      syncActiveView(null);
      renderScenarioList();
      showToast(t("toast.stopped"));
    } catch (err) {
      showToast(t("toast.err", { msg: err.message }));
    } finally {
      setLoading(false);
    }
  });

  $("btn-ask-mentor").addEventListener("click", async () => {
    const btn = $("btn-ask-mentor");
    btn.disabled = true;
    setMentorKey("mentor.analyzing");
    try {
      const q = $("mentor-input").value;
      const res = await api("/api/lab/mentor", {
        method: "POST",
        body: JSON.stringify({ question: q, lang: currentLang() }),
      });
      const tag = $("mentor-source-tag");
      delete tag.dataset.i18n;
      tag.textContent = res.source || t("mentor.fallback");
      setMentorText(res.advice || "");
      $("mentor-input").value = "";
    } catch (err) {
      setMentorText(t("mentor.error", { msg: err.message }));
    } finally {
      btn.disabled = false;
    }
  });

  $("btn-copy-cli").addEventListener("click", async () => {
    if (!state.active || !state.activeNodeRole) return;
    const n = (state.active.nodes || []).find((x) => x.role === state.activeNodeRole);
    if (n && n.cli_attach) {
      await copyText(n.cli_attach);
      showToast(t("toast.cli"));
    }
  });

  $("btn-reconnect-tty").addEventListener("click", () => {
    if (state.activeNodeRole) {
      connectNodeWs(state.activeNodeRole);
      showToast(t("toast.reconnected", { role: state.activeNodeRole }));
    }
  });

  $("btn-clear-tty").addEventListener("click", () => {
    const s = state.sessions[state.activeNodeRole];
    if (s && s.term) s.term.clear();
  });

  $("btn-postmortem").addEventListener("click", openPostMortem);
  $("btn-victory-pm").addEventListener("click", openPostMortem);
  $("btn-close-pm").addEventListener("click", () => $("pm-modal").classList.add("hidden"));

  $("btn-copy-pm").addEventListener("click", async () => {
    await copyText($("pm-textarea").value);
    showToast(t("toast.pmCopied"));
  });

  $("btn-vault-pm")?.addEventListener("click", async () => {
    try {
      const res = await api(`/api/lab/export-vault?lang=${currentLang()}`, { method: "POST" });
      showToast(t("toast.pmSaved", { path: res.path }));
    } catch (err) {
      showToast(t("toast.err", { msg: err.message }));
    }
  });

  $("btn-download-pm").addEventListener("click", () => {
    const blob = new Blob([$("pm-textarea").value], { type: "text/markdown;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = state.pmFilename;
    a.click();
    URL.revokeObjectURL(url);
  });
}


/* -------------------- Mapa de cobertura LPI -------------------- */
// Cruza objetivos_lpi.json (peso oficial) con los escenarios del catálogo y lo que ya has resuelto.
const cov = { data: null, exam: null, open: null, loadError: false };

async function loadCoverageData() {
  if (cov.data) return;
  try {
    const r = await fetch("/api/lpi-objectives");
    if (!r.ok) throw new Error(r.status);
    cov.data = await r.json();
    cov.loadError = false;
    if (!cov.exam) cov.exam = cov.data.examenes[0].id;
  } catch (_) {
    cov.loadError = true;
  }
}

// Por objetivo: escenarios que lo practican y cuántos están resueltos
function coverageIndex() {
  const idx = {};
  for (const sc of state.scenarios) {
    for (const o of new Set(sc.objetivos_lpi || [])) (idx[o] = idx[o] || []).push(sc);
  }
  return idx;
}

function covStats(o, idx) {
  const list = idx[o.id] || [];
  const solved = list.filter((s) => s.solved).length;
  const status = !list.length ? "gap" : solved ? "done" : "todo";
  return { list, solved, status };
}

const covPct = (a, b) => (b ? Math.round((100 * a) / b) : 0);

function renderCoverage() {
  const body = $("cov-body");
  if (!cov.data) {
    body.innerHTML = `<p class="muted-note">${escapeHtml(t(cov.loadError ? "cov.error" : "cov.loading"))}</p>`;
    return;
  }
  const en = currentLang() === "en";
  const idx = coverageIndex();
  const name = (x) => (en ? x.en : x.es);
  const blind = Boolean(state.active && state.active.blind_masked);

  // «Qué practicar ahora»: de todos los exámenes, los de más peso sin practicar que sí tienen escenarios
  const todo = [];
  for (const e of cov.data.examenes)
    for (const tm of e.temas)
      for (const o of tm.objetivos) {
        const st = covStats(o, idx);
        if (st.status === "todo") todo.push({ o, st, exam: e.id });
      }
  todo.sort((a, b) => b.o.peso - a.o.peso || a.o.id.localeCompare(b.o.id));
  const next = todo.slice(0, 5);
  const nextHtml = next.length
    ? `<ul>${next.map(({ o, st }) => {
        // Sugerimos el escenario resoluble más corto del objetivo; su ficha es la vista previa de siempre
        const sc = [...st.list].sort((a, b) => (a.estimated_min || 0) - (b.estimated_min || 0))[0];
        return `<li><span class="cov-id">${escapeHtml(o.id)}</span><span>${escapeHtml(name(o))}</span>
          <span class="cov-meta">${escapeHtml(t("cov.w", { n: o.peso }))}</span>
          <button class="btn-ghost-sm" data-cov-preview="${escapeHtml(sc.id)}">${escapeHtml(t("cov.view"))}: ${escapeHtml(L(sc, "title"))}</button></li>`;
      }).join("")}</ul>`
    : `<p class="cov-note">${escapeHtml(t("cov.nextNone"))}</p>`;

  const tabs = cov.data.examenes
    .map((e) => `<button class="cov-tab" role="tab" data-cov-exam="${escapeHtml(e.id)}" aria-selected="${e.id === cov.exam}">${escapeHtml(e.id)}</button>`)
    .join("");

  const exam = cov.data.examenes.find((e) => e.id === cov.exam) || cov.data.examenes[0];
  let total = 0, withSc = 0, practiced = 0;
  const topics = exam.temas.map((tm) => {
    const rows = tm.objetivos.map((o) => {
      const st = covStats(o, idx);
      total += o.peso;
      if (st.list.length) withSc += o.peso;
      if (st.solved) practiced += o.peso;
      const open = cov.open === o.id;
      const detail = !open ? "" : `<div class="cov-detail">${
        st.list.length
          ? st.list.map((sc) => `<div class="cov-sc"><span class="badge diff-${escapeHtml(sc.difficulty)}">${escapeHtml(diffName(sc.difficulty))}</span>
              <span>${escapeHtml(L(sc, "title"))}</span>${sc.solved ? `<span class="badge badge-solved">✓ ${escapeHtml(sc.best_rank || "OK")}</span>` : ""}
              <button class="btn-ghost-sm" data-cov-preview="${escapeHtml(sc.id)}">${escapeHtml(t("cov.view"))}</button></div>`).join("")
          : `<span class="cov-note">${escapeHtml(t("cov.noScenarios"))}</span>`}</div>`;
      const n = st.list.length;
      return `<button class="cov-row cov-${st.status}" data-cov-obj="${escapeHtml(o.id)}" aria-expanded="${open}">
          <span class="cov-id">${escapeHtml(o.id)}</span><span>${escapeHtml(name(o))}</span>
          <span class="cov-meta">${escapeHtml(t("cov.w", { n: o.peso }))} · ${escapeHtml(n === 1 ? t("cov.sc1") : t("cov.sc", { n }))} · ${escapeHtml(t("cov.solved", { a: st.solved, b: n }))}</span>
          <span class="cov-st cov-st-${st.status}">${escapeHtml(t("cov.st." + st.status))}</span></button>${detail}`;
    }).join("");
    return `<section class="cov-topic"><h4>${escapeHtml(tm.id)} · ${escapeHtml(name(tm))}</h4>${rows}</section>`;
  }).join("");

  const bar = (label, pct, cls) => `<div><div class="cov-bar-label"><span>${escapeHtml(label)}</span><strong>${pct}%</strong></div>
    <div class="cov-bar ${cls}"><span style="width:${pct}%"></span></div></div>`;

  body.innerHTML = `
    <div class="cov-next"><h4>🎯 ${escapeHtml(t("cov.next"))}</h4><p class="cov-note">${escapeHtml(t("cov.nextNote"))}</p>${nextHtml}</div>
    ${blind ? `<p class="cov-note">${escapeHtml(t("cov.hidden"))}</p>` : ""}
    <div class="cov-tabs" role="tablist">${tabs}</div>
    <div class="cov-bars">${bar(`${t("cov.catalog")} (${t("cov.exam", { id: exam.id })})`, covPct(withSc, total), "")}
      ${bar(`${t("cov.practiced")} (${t("cov.exam", { id: exam.id })})`, covPct(practiced, total), "cov-bar-user")}</div>
    ${topics}`;
}

async function openCoverage() {
  $("cov-modal").classList.remove("hidden");
  renderCoverage();
  if (!cov.data) {
    await loadCoverageData();
    renderCoverage();
  }
  $("btn-close-cov").focus();
}

function closeCoverage() {
  $("cov-modal").classList.add("hidden");
  $("btn-coverage").focus();
}

function bindCoverage() {
  $("btn-coverage").addEventListener("click", openCoverage);
  $("btn-close-cov").addEventListener("click", closeCoverage);
  $("cov-modal").addEventListener("click", (e) => { if (e.target.id === "cov-modal") closeCoverage(); });
  document.addEventListener("keydown", (e) => {
    // Esc cierra primero la ficha de vista previa (si está encima) y luego el mapa
    if (e.key === "Escape" && !state.previewId && !$("cov-modal").classList.contains("hidden")) closeCoverage();
  });
  $("cov-body").addEventListener("click", (e) => {
    const pv = e.target.closest("[data-cov-preview]");
    if (pv) return openPreview(pv.dataset.covPreview);
    const tab = e.target.closest("[data-cov-exam]");
    if (tab) { cov.exam = tab.dataset.covExam; cov.open = null; return renderCoverage(); }
    const row = e.target.closest("[data-cov-obj]");
    if (row) { cov.open = cov.open === row.dataset.covObj ? null : row.dataset.covObj; renderCoverage(); }
  });
}

// Cambio de idioma: textos estáticos (data-i18n) y todo lo que pinta JS, sin recargar
function rerenderLang() {
  I18N.applyI18n();
  document.querySelectorAll("#filter-category option").forEach((o) => { if (o.value) o.textContent = catName(o.value); });
  renderHealth();
  renderStats();
  renderScenarioList();
  if (!$("cov-modal").classList.contains("hidden")) renderCoverage();
  if (state.active) syncActiveView(state.active);
  if (!$("pv-modal").classList.contains("hidden") && state.previewId) {
    const id = state.previewId;
    closePreview();
    openPreview(id);
  }
}

(async function init() {
  document.querySelectorAll("#lang-toggle [data-lang]").forEach((b) =>
    b.addEventListener("click", () => {
      if (b.dataset.lang === currentLang()) return;
      I18N.setLang(b.dataset.lang);
      rerenderLang();
    }));
  bindCoverage(); // antes que bindEvents: su Esc debe ver la ficha aún abierta
  bindEvents();
  await refreshHealth();
  await refreshCatalog();
  setInterval(refreshHealth, 20000);
})();
