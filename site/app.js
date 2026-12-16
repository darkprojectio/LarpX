const nf = new Intl.NumberFormat("ru-RU");
const df = new Intl.DateTimeFormat("ru-RU", { dateStyle: "medium", timeStyle: "short" });
const dfDate = new Intl.DateTimeFormat("ru-RU", { dateStyle: "medium" });

function $(id) { return document.getElementById(id); }
function setText(id, v) { const el = $(id); if (el) el.textContent = v; }
function fmt(n) { return nf.format(Number(n || 0)); }
function safeUrl(u) { return typeof u === "string" && /^https:\/\/github\.com\//.test(u) ? u : "#"; }

function renderLatest(stats) {
  const rel = stats.latestRelease;
  if (!rel) return;
  setText("latest-tag", rel.tag || "—");
  setText("latest-name", rel.name || "");
  setText("latest-downloads", fmt(rel.downloads));
  const link = $("latest-link");
  if (link) link.href = safeUrl(rel.url);
  const meta = [];
  if (rel.publishedAt) { const d = new Date(rel.publishedAt); if (!isNaN(d)) meta.push("опубликован " + dfDate.format(d)); }
  if (Array.isArray(rel.assets) && rel.assets.length) meta.push(fmt(rel.assets.length) + " файла(ов)");
  setText("latest-meta", meta.join(" · "));
}

function renderBars(releases) {
  const box = $("release-bars");
  if (!box) return;
  const top = (releases || []).slice(0, 8);
  if (!top.length) { box.innerHTML = '<p class="hint">Релизов пока нет.</p>'; return; }
  const max = Math.max(...top.map((r) => Number(r.downloads || 0)), 1);
  box.innerHTML = top.map((r) => {
    const pct = Math.max(1, Math.round((Number(r.downloads || 0) / max) * 100));
    return `<div class="bar-row"><span class="bar-tag" title="${esc(r.name || r.tag)}">${esc(r.tag)}</span><div class="bar-track"><div class="bar-fill" style="width:${pct}%"></div></div><span class="bar-val">${fmt(r.downloads)}</span></div>`;
  }).join("");
}

function renderLangs(stats) {
  const box = $("langs");
  if (!box) return;
  const langs = Array.isArray(stats.languages) ? stats.languages : [];
  if (!langs.length) { box.innerHTML = '<p class="hint">Языки не определены.</p>'; }
  else {
    box.innerHTML = langs.slice(0, 6).map((l) => {
      const pct = Math.max(1, Math.round(Number(l.pct || 0)));
      return `<div class="lang-row"><div class="lang-top"><span>${esc(l.name)}</span><b>${Number(l.pct || 0).toFixed(1)}%</b></div><div class="lang-track"><div class="lang-fill" style="width:${pct}%"></div></div></div>`;
    }).join("");
  }
  const repo = stats.repo || {};
  const meta = [];
  if (repo.sizeKb != null) meta.push(["Размер репозитория", (Number(repo.sizeKb) / 1024).toFixed(1) + " МБ"]);
  if (repo.defaultBranch) meta.push(["Ветка", repo.defaultBranch]);
  if (repo.license) meta.push(["Лицензия", repo.license]);
  if (repo.pushedAt) { const d = new Date(repo.pushedAt); if (!isNaN(d)) meta.push(["Последний push", dfDate.format(d)]); }
  if (repo.createdAt) { const d = new Date(repo.createdAt); if (!isNaN(d)) meta.push(["Создан", dfDate.format(d)]); }
  const el = $("repo-meta");
  if (el) el.innerHTML = meta.map(([k, v]) => `<div class="meta-item"><span>${esc(k)}</span><b>${esc(v)}</b></div>`).join("");
}

function renderTable(releases) {
  const tbody = $("release-rows");
  if (!tbody) return;
  const list = releases || [];
  if (!list.length) { tbody.innerHTML = '<tr><td colspan="6" class="hint">Релизов пока нет.</td></tr>'; return; }
  tbody.innerHTML = list.map((r) => {
    let date = "—";
    if (r.publishedAt) { const d = new Date(r.publishedAt); if (!isNaN(d)) date = dfDate.format(d); }
    const url = safeUrl(r.url);
    return `<tr>
      <td class="tag">${esc(r.tag)}</td>
      <td class="name" title="${esc(r.name || "")}">${esc(r.name || "")}</td>
      <td class="date">${esc(date)}</td>
      <td class="num">${fmt(r.assetsCount != null ? r.assetsCount : (r.assets || []).length)}</td>
      <td class="num">${fmt(r.downloads)}</td>
      <td><a class="open" href="${url}" target="_blank" rel="noopener">открыть →</a></td>
    </tr>`;
  }).join("");
}

function esc(s) {
  return String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

async function loadStats() {
  try {
    const res = await fetch(`./stats.json?t=${Date.now()}`, { cache: "no-store" });
    if (!res.ok) throw new Error("HTTP " + res.status);
    const s = await res.json();
    setText("stat-downloads", fmt(s.totalDownloads));
    setText("stat-assets", fmt(s.totalAssets) + " файлов в релизах");
    setText("stat-stars", fmt(s.repo?.stars ?? s.stars));
    setText("stat-forks", fmt(s.repo?.forks ?? s.forks));
    setText("stat-issues", fmt(s.repo?.openIssues ?? s.openIssues));
    setText("stat-releases", fmt(s.releaseCount));
    setText("stat-watchers", fmt(s.repo?.watchers ?? s.watchers));
    if (s.repo && s.repo.description) setText("repo-sub", `sunsetcomp / LarpX · ${s.repo.description}`);
    renderLatest(s);
    renderBars(s.releases || []);
    renderLangs(s);
    renderTable(s.releases || []);
    const cnt = $("release-count-hint");
    if (cnt) cnt.textContent = `${fmt(s.releaseCount)} всего · показаны последние ${Math.min(30, (s.releases || []).length)}`;
    const d = new Date(s.generatedAt);
    setText("updated-at", (isNaN(d) ? "—" : "Данные собраны: " + df.format(d)) + " · последний релиз: " + (s.latestRelease?.tag || "нет"));
  } catch (e) {
    console.error(e);
    setText("updated-at", "Не удалось загрузить статистику. Попробуйте обновить страницу позже.");
    const u = $("updated-at"); if (u) u.classList.add("error");
  }
}
loadStats();
window.setInterval(loadStats, 60_000);
