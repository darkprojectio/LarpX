// LarpX Next — мониторинг репозитория: живые данные GitHub API + фолбэк на stats.json
const OWNER = "sunsetcomp";
const REPO = "LarpX";
const API = `https://api.github.com/repos/${OWNER}/${REPO}`;
const REFRESH_MS = 5 * 60 * 1000;

const nf = new Intl.NumberFormat("ru-RU");
const df = new Intl.DateTimeFormat("ru-RU", { dateStyle: "medium", timeStyle: "short" });
const dfDate = new Intl.DateTimeFormat("ru-RU", { dateStyle: "medium" });

const $ = (id) => document.getElementById(id);
const setText = (id, v) => { const el = $(id); if (el) el.textContent = v; };
const fmt = (n) => nf.format(Number(n || 0));
const esc = (s) => String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const safeUrl = (u) => (typeof u === "string" && /^https:\/\/github\.com\//.test(u) ? u : "#");

async function ghJson(url) {
  const res = await fetch(url, { headers: { Accept: "application/vnd.github+json" }, cache: "no-store" });
  if (!res.ok) {
    const err = new Error(`GitHub API ${res.status}`);
    err.status = res.status;
    throw err;
  }
  return res.json();
}

function buildStats(repo, releases, languages) {
  const published = releases
    .filter((r) => !r.draft)
    .sort((a, b) => new Date(b.published_at || b.created_at) - new Date(a.published_at || a.created_at));
  const mapped = published.map((r) => {
    const assets = (r.assets || []).map((a) => ({
      name: a.name,
      downloads: a.download_count || 0,
      sizeMb: Math.round(((a.size || 0) / 1048576) * 10) / 10,
    }));
    return {
      tag: r.tag_name,
      name: r.name || r.tag_name,
      url: r.html_url,
      downloads: assets.reduce((s, a) => s + a.downloads, 0),
      assetsCount: assets.length,
      assets,
      publishedAt: r.published_at,
    };
  });
  const totalLangBytes = Object.values(languages || {}).reduce((s, v) => s + v, 0) || 1;
  const langList = Object.entries(languages || {})
    .map(([name, bytes]) => ({ name, bytes, pct: Math.round((bytes / totalLangBytes) * 1000) / 10 }))
    .sort((a, b) => b.bytes - a.bytes);
  const latest = mapped[0] || null;
  return {
    generatedAt: new Date().toISOString(),
    repo: {
      fullName: repo.full_name,
      description: repo.description || "",
      htmlUrl: repo.html_url,
      stars: repo.stargazers_count,
      forks: repo.forks_count,
      watchers: repo.subscribers_count ?? repo.watchers_count ?? 0,
      openIssues: repo.open_issues_count,
      sizeKb: repo.size,
      defaultBranch: repo.default_branch,
      license: repo.license?.spdx_id || repo.license?.name || null,
      createdAt: repo.created_at,
      pushedAt: repo.pushed_at,
    },
    releaseCount: mapped.length,
    latestRelease: latest,
    totalDownloads: mapped.reduce((s, r) => s + r.downloads, 0),
    totalAssets: mapped.reduce((s, r) => s + r.assetsCount, 0),
    releases: mapped.slice(0, 30),
    languages: langList,
  };
}

function setLive(source, warn) {
  const pill = $("live-pill");
  const text = $("live-text");
  if (pill) pill.classList.toggle("warn", !!warn);
  if (text) text.textContent = source;
}

function renderHero(s) {
  const latest = s.latestRelease;
  setText("hero-tag", latest ? latest.tag : "—");
  setText("hero-downloads", fmt(s.totalDownloads));
  setText("hero-stars", fmt(s.repo?.stars ?? s.stars));
  const dl = $("hero-download");
  if (dl && latest && latest.url) dl.href = safeUrl(latest.url);
}

function renderLatest(s) {
  const rel = s.latestRelease;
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
    const pct = Math.max(2, Math.round((Number(r.downloads || 0) / max) * 100));
    return `<div class="bar-row"><span class="bar-tag" title="${esc(r.name || r.tag)}">${esc(r.tag)}</span><div class="bar-track"><div class="bar-fill" style="width:${pct}%"></div></div><span class="bar-val">${fmt(r.downloads)}</span></div>`;
  }).join("");
}

function renderLangs(s) {
  const box = $("langs");
  if (!box) return;
  const langs = Array.isArray(s.languages) ? s.languages : [];
  if (!langs.length) { box.innerHTML = '<p class="hint">Языки не определены.</p>'; }
  else {
    box.innerHTML = langs.slice(0, 6).map((l) => {
      const pct = Math.max(1, Math.round(Number(l.pct || 0)));
      return `<div class="lang-row"><div class="lang-top"><span>${esc(l.name)}</span><b>${Number(l.pct || 0).toFixed(1)}%</b></div><div class="lang-track"><div class="lang-fill" style="width:${pct}%"></div></div></div>`;
    }).join("");
  }
  const repo = s.repo || {};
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
    return `<tr>
      <td class="tag">${esc(r.tag)}</td>
      <td class="name" title="${esc(r.name || "")}">${esc(r.name || "")}</td>
      <td class="date">${esc(date)}</td>
      <td class="num">${fmt(r.assetsCount != null ? r.assetsCount : (r.assets || []).length)}</td>
      <td class="num">${fmt(r.downloads)}</td>
      <td><a class="open" href="${safeUrl(r.url)}" target="_blank" rel="noopener">открыть →</a></td>
    </tr>`;
  }).join("");
}

function teleBars(list) {
  const rows = (list || []).slice(0, 6);
  if (!rows.length) return '<p class="hint">Пока нет данных.</p>';
  const max = Math.max(1, ...rows.map((r) => Number(r.n || 0)));
  return rows.map((r) => `<div class="tele-row"><span>${esc(r.k)}</span><i><b style="width:${Math.max(3, Math.round((Number(r.n || 0) / max) * 100))}%"></b></i><em>${fmt(r.n)}</em></div>`).join("");
}

function renderTelemetry(t) {
  if (!t || !t.available) {
    const h = $("tele-hint"); if (h) h.textContent = "данные появятся после первых запусков";
    return;
  }
  setText("tele-unique", fmt(t.totalUnique));
  setText("tele-installs", fmt(t.installs));
  setText("tele-opens", fmt(t.opens));
  const days = Array.isArray(t.perDay) ? t.perDay : [];
  setText("tele-day", fmt(days.length ? days[days.length - 1].users : 0));
  const box = $("tele-days");
  if (box) {
    const max = Math.max(1, ...days.map((d) => Number(d.users || 0)));
    const labels = ["вс", "пн", "вт", "ср", "чт", "пт", "сб"];
    box.innerHTML = days.map((d) => {
      const pct = Math.max(4, Math.round((Number(d.users || 0) / max) * 100));
      const n = days.length;
      const idx = days.indexOf(d);
      const dt = new Date(Date.now() - (n - 1 - idx) * 86400000);
      const tip = `${dt.toLocaleDateString("ru-RU")} · устройств: ${fmt(d.users)} · новых установок: ${fmt(d.newInstalls)}`;
      return `<div class="tele-col" title="${esc(tip)}"><b style="height:${pct}%"></b><span>${labels[dt.getDay()]}</span></div>`;
    }).join("");
  }
  const set = (id, list) => { const el = $(id); if (el) el.innerHTML = teleBars(list); };
  set("tele-versions", t.versions);
  set("tele-platforms", t.platforms);
  set("tele-runners", t.runners);
}

function render(s) {
  renderHero(s);
  renderLatest(s);
  renderBars(s.releases || []);
  renderLangs(s);
  renderTable(s.releases || []);
  if (s.telemetry) renderTelemetry(s.telemetry);
  setText("stat-downloads", fmt(s.totalDownloads));
  setText("stat-assets", fmt(s.totalAssets) + " файлов в релизах");
  setText("stat-stars", fmt(s.repo?.stars ?? s.stars));
  setText("stat-forks", fmt(s.repo?.forks ?? s.forks));
  setText("stat-issues", fmt(s.repo?.openIssues ?? s.openIssues));
  setText("stat-releases", fmt(s.releaseCount));
  setText("stat-watchers", fmt(s.repo?.watchers ?? s.watchers));
  const cnt = $("release-count-hint");
  if (cnt) cnt.textContent = `${fmt(s.releaseCount)} всего · показаны последние ${Math.min(30, (s.releases || []).length)}`;
  const d = new Date(s.generatedAt);
  const updated = $("updated-at");
  if (updated) { updated.classList.remove("error"); updated.textContent = (isNaN(d) ? "—" : "Данные получены: " + df.format(d)) + " · последний релиз: " + (s.latestRelease?.tag || "нет"); }
}

async function refreshTelemetry(stats) {
  try {
    const res = await fetch(`./stats.json?t=${Date.now()}`, { cache: "no-store" });
    if (!res.ok) return;
    const j = await res.json();
    const t = (j && j.telemetry) || null;
    if (t) { renderTelemetry(t); stats.telemetry = t; }
  } catch { /* ignore */ }
}

async function loadStats(manual) {
  const btn = $("refresh-btn");
  if (btn) btn.classList.add("spin");
  try {
    const [repo, releases, languages] = await Promise.all([
      ghJson(API),
      ghJson(`${API}/releases?per_page=100`),
      ghJson(`${API}/languages`),
    ]);
    const stats = buildStats(repo, releases, languages);
    render(stats);
    setLive("LIVE · GitHub API", false);
    refreshTelemetry(stats);
  } catch (e) {
    console.warn("GitHub API недоступен, беру stats.json:", e);
    try {
      const res = await fetch(`./stats.json?t=${Date.now()}`, { cache: "no-store" });
      if (!res.ok) throw new Error("stats.json HTTP " + res.status);
      const s = await res.json();
      render(s);
      setLive("резерв · stats.json", true);
    } catch (e2) {
      console.error(e2);
      const u = $("updated-at");
      if (u) { u.classList.add("error"); u.textContent = "Не удалось загрузить статистику. Попробуйте позже."; }
      setLive("нет связи", true);
    }
  } finally {
    if (btn) btn.classList.remove("spin");
  }
}

const SHARE_URL = "https://sunsetcomp.github.io/LarpX/";
const SHARE_TEXT = "LarpX Next — бесплатный лаунчер GTA VI Recomp для Windows: ИИ-помощник, онлайн-чат, оверлей и автообновление. Скачай и загляни в Fluxer:";

function showShareToast(msg) {
  const el = $("share-toast");
  if (!el) return;
  el.textContent = msg;
  window.clearTimeout(showShareToast._t);
  showShareToast._t = window.setTimeout(() => { if (el.textContent === msg) el.textContent = ""; }, 4000);
}

async function copyShareLink() {
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(SHARE_URL);
    } else {
      const ta = document.createElement("textarea");
      ta.value = SHARE_URL;
      ta.setAttribute("readonly", "");
      ta.style.position = "fixed";
      ta.style.opacity = "0";
      document.body.appendChild(ta);
      ta.select();
      const ok = document.execCommand("copy");
      ta.remove();
      if (!ok) throw new Error("copy failed");
    }
    showShareToast("Ссылка скопирована — отправь её друзьям или в чат 🎉");
  } catch {
    showShareToast("Не удалось скопировать. Скопируй вручную: " + SHARE_URL);
  }
}

function initShare() {
  const tg = $("share-telegram");
  if (tg) tg.href = "https://t.me/share/url?url=" + encodeURIComponent(SHARE_URL) + "&text=" + encodeURIComponent(SHARE_TEXT);
  const vk = $("share-vk");
  if (vk) vk.href = "https://vk.com/share.php?url=" + encodeURIComponent(SHARE_URL) + "&title=" + encodeURIComponent(SHARE_TEXT);

  $("share-copy")?.addEventListener("click", copyShareLink);
  $("share-native")?.addEventListener("click", async () => {
    if (navigator.share) {
      try {
        await navigator.share({ title: "LarpX Next", text: SHARE_TEXT, url: SHARE_URL });
        showShareToast("Спасибо, что делишься LarpX Next 💚");
      } catch (e) {
        if (e && e.name !== "AbortError") copyShareLink();
      }
    } else {
      await copyShareLink();
    }
  });
}

initShare();
$("refresh-btn")?.addEventListener("click", () => loadStats(true));
loadStats();
window.setInterval(() => { if (!document.hidden) loadStats(); }, REFRESH_MS);
