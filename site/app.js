// LarpX Next — сайт проекта: живые данные GitHub API + резервный stats.json
(function () {
  "use strict";

  document.documentElement.classList.add("js");

  const OWNER = "sunsetcomp";
  const REPO = "LarpX";
  const API = "https://api.github.com/repos/" + OWNER + "/" + REPO;
  const SITE_URL = "https://sunsetcomp.github.io/LarpX/";
  const FLUXER_URL = "https://fluxer.gg/lwgea7Sl";
  const REPO_URL = "https://github.com/" + OWNER + "/" + REPO;
  const REFRESH_MS = 5 * 60 * 1000;
  const PAGE_SIZE = 12;
  const SHARE_TEXT = "LarpX Next — бесплатный лаунчер GTA VI Recomp для Windows: ИИ-помощник, онлайн-чат, оверлей и автообновление. Скачай и загляни в Fluxer:";

  const nf = new Intl.NumberFormat("ru-RU");
  const dfDate = new Intl.DateTimeFormat("ru-RU", { dateStyle: "medium" });
  const dfDateTime = new Intl.DateTimeFormat("ru-RU", { dateStyle: "medium", timeStyle: "short" });
  const $ = (sel, root) => (root || document).querySelector(sel);
  const $$ = (sel, root) => Array.from((root || document).querySelectorAll(sel));
  const fmt = (n) => nf.format(Number(n || 0));
  const esc = (s) => String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const safeGitHubUrl = (u) => (typeof u === "string" && /^https:\/\/github\.com\//.test(u) ? u : "#");
  const fmtDate = (iso) => {
    if (!iso) return "—";
    const d = new Date(iso);
    return isNaN(d) ? "—" : dfDate.format(d);
  };

  function toast(msg) {
    const el = $("#site-toast");
    if (!el) return;
    el.textContent = msg;
    el.classList.add("show");
    window.clearTimeout(toast._t);
    toast._t = window.setTimeout(() => el.classList.remove("show"), 3600);
  }

  function setBind(key, value) {
    $$('[data-bind="' + key + '"]').forEach((el) => { el.textContent = value; });
  }
  function setHrefBind(key, url) {
    $$('[data-bind-href="' + key + '"]').forEach((el) => { if (url) el.href = url; });
  }
  function setTele(key, value) {
    $$('[data-tele="' + key + '"]').forEach((el) => { el.textContent = value; });
  }
  function setLive(source, warn) {
    ["#live-pill", "#live-pill-2"].forEach((sel) => {
      const pill = $(sel);
      if (pill) pill.classList.toggle("warn", !!warn);
    });
    ["#live-text", "#live-text-2"].forEach((sel) => {
      const text = $(sel);
      if (text) text.textContent = source;
    });
  }

  // ---------- Theme ----------
  const THEME_KEY = "larpx-site-theme";
  function applyTheme(theme) {
    if (theme === "light") document.documentElement.setAttribute("data-theme", "light");
    else document.documentElement.removeAttribute("data-theme");
    const meta = $('meta[name="theme-color"]');
    if (meta) meta.setAttribute("content", theme === "light" ? "#f4f7fc" : "#05070f");
  }
  let savedTheme = null;
  try { savedTheme = localStorage.getItem(THEME_KEY); } catch { /* ignore */ }
  applyTheme(savedTheme === "light" ? "light" : "dark");
  $("#theme-toggle")?.addEventListener("click", () => {
    const next = document.documentElement.getAttribute("data-theme") === "light" ? "dark" : "light";
    applyTheme(next);
    try { localStorage.setItem(THEME_KEY, next); } catch { /* ignore */ }
    toast(next === "light" ? "Включена светлая тема" : "Включена тёмная тема");
  });

  // ---------- Header / navigation ----------
  const menuBtn = $("#menu-btn");
  const mobileNav = $("#mobile-nav");
  function closeMenu() {
    if (!menuBtn || !mobileNav) return;
    mobileNav.hidden = true;
    menuBtn.setAttribute("aria-expanded", "false");
    menuBtn.setAttribute("aria-label", "Открыть меню");
  }
  menuBtn?.addEventListener("click", () => {
    if (!mobileNav) return;
    const open = mobileNav.hidden;
    mobileNav.hidden = !open;
    menuBtn.setAttribute("aria-expanded", String(open));
    menuBtn.setAttribute("aria-label", open ? "Закрыть меню" : "Открыть меню");
  });
  $$("#mobile-nav a").forEach((a) => a.addEventListener("click", closeMenu));

  function updateScrollUI() {
    const doc = document.documentElement;
    const max = Math.max(1, doc.scrollHeight - window.innerHeight);
    const ratio = Math.min(1, Math.max(0, window.scrollY / max));
    const bar = $("#scroll-progress");
    if (bar) bar.style.transform = "scaleX(" + ratio.toFixed(4) + ")";
  }
  let scrollTicking = false;
  window.addEventListener("scroll", () => {
    if (scrollTicking) return;
    scrollTicking = true;
    requestAnimationFrame(() => { updateScrollUI(); scrollTicking = false; });
  }, { passive: true });
  updateScrollUI();

  // Active nav link
  const navSections = ["features", "screens", "stats", "download", "releases", "faq"];
  if ("IntersectionObserver" in window) {
    const navObserver = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        $$(".main-nav a").forEach((a) => a.classList.toggle("active", a.getAttribute("href") === "#" + entry.target.id));
      });
    }, { rootMargin: "-35% 0px -55% 0px", threshold: 0 });
    navSections.forEach((id) => { const el = document.getElementById(id); if (el) navObserver.observe(el); });
  }

  // Reveal
  const revealEls = $$(".reveal");
  if ("IntersectionObserver" in window && !window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
    const revealObserver = new IntersectionObserver((entries, obs) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        entry.target.classList.add("in");
        obs.unobserve(entry.target);
      });
    }, { threshold: 0.07, rootMargin: "0px 0px -30px 0px" });
    revealEls.forEach((el) => revealObserver.observe(el));
  } else {
    revealEls.forEach((el) => el.classList.add("in"));
  }

  // ---------- Gallery + lightbox ----------
  const thumbs = $$(".gallery-thumb");
  const galleryItems = thumbs.map((btn) => ({
    src: btn.getAttribute("data-gallery") || "",
    caption: btn.getAttribute("data-caption") || "",
  }));
  let galleryIndex = 0;
  let lightboxIndex = 0;

  function setGallery(index) {
    if (!galleryItems.length) return;
    galleryIndex = (index + galleryItems.length) % galleryItems.length;
    const item = galleryItems[galleryIndex];
    const mainImg = $("#gallery-main-img");
    const caption = $("#gallery-caption");
    const mainBtn = $("#gallery-main-btn");
    if (mainImg) { mainImg.src = item.src; mainImg.alt = item.caption; }
    if (caption) caption.textContent = item.caption;
    if (mainBtn) { mainBtn.setAttribute("data-lightbox", item.src.replace(/^\.\//, "")); mainBtn.setAttribute("data-caption", item.caption); }
    thumbs.forEach((btn, i) => {
      const active = i === galleryIndex;
      btn.classList.toggle("active", active);
      btn.setAttribute("aria-selected", String(active));
    });
  }
  thumbs.forEach((btn, i) => btn.addEventListener("click", () => setGallery(i)));

  const lightbox = $("#lightbox");
  const lightboxImg = $("#lightbox-img");
  const lightboxCaption = $("#lightbox-caption");
  function renderLightbox() {
    const item = galleryItems[lightboxIndex];
    if (!item || !lightboxImg) return;
    lightboxImg.src = item.src;
    lightboxImg.alt = item.caption;
    if (lightboxCaption) lightboxCaption.textContent = item.caption;
  }
  function openLightbox(src, caption) {
    const norm = String(src || "").replace(/^\.\//, "");
    let idx = galleryItems.findIndex((g) => g.src.replace(/^\.\//, "") === norm);
    if (idx < 0) idx = 0;
    lightboxIndex = idx;
    renderLightbox();
    if (lightbox) lightbox.hidden = false;
    document.body.classList.add("no-scroll");
    $("#lightbox-close")?.focus();
  }
  function closeLightbox() {
    if (lightbox) lightbox.hidden = true;
    document.body.classList.remove("no-scroll");
  }
  function moveLightbox(dir) {
    if (!galleryItems.length) return;
    lightboxIndex = (lightboxIndex + dir + galleryItems.length) % galleryItems.length;
    renderLightbox();
  }
  document.addEventListener("click", (e) => {
    const trigger = e.target.closest("[data-lightbox]");
    if (trigger) {
      e.preventDefault();
      openLightbox(trigger.getAttribute("data-lightbox"), trigger.getAttribute("data-caption"));
    }
  });
  $("#lightbox-close")?.addEventListener("click", closeLightbox);
  $("#lightbox-prev")?.addEventListener("click", () => moveLightbox(-1));
  $("#lightbox-next")?.addEventListener("click", () => moveLightbox(1));
  lightbox?.addEventListener("click", (e) => { if (e.target === lightbox) closeLightbox(); });
  document.addEventListener("keydown", (e) => {
    if (lightbox && !lightbox.hidden) {
      if (e.key === "Escape") closeLightbox();
      else if (e.key === "ArrowLeft") moveLightbox(-1);
      else if (e.key === "ArrowRight") moveLightbox(1);
      return;
    }
    if (e.key === "Escape" && mobileNav && !mobileNav.hidden) closeMenu();
  });

  // ---------- Share ----------
  async function copyText(text, okMsg) {
    try {
      if (navigator.clipboard && window.isSecureContext) {
        await navigator.clipboard.writeText(text);
      } else {
        const ta = document.createElement("textarea");
        ta.value = text;
        ta.setAttribute("readonly", "");
        ta.style.position = "fixed";
        ta.style.opacity = "0";
        document.body.appendChild(ta);
        ta.select();
        const ok = document.execCommand("copy");
        ta.remove();
        if (!ok) throw new Error("copy failed");
      }
      const shareToast = $("#share-toast");
      if (shareToast) shareToast.textContent = okMsg;
      toast(okMsg);
    } catch {
      const msg = "Не удалось скопировать. Скопируйте вручную: " + text;
      const shareToast = $("#share-toast");
      if (shareToast) shareToast.textContent = msg;
      toast(msg);
    }
  }
  function initShare() {
    const tg = $("#share-telegram");
    if (tg) tg.href = "https://t.me/share/url?url=" + encodeURIComponent(SITE_URL) + "&text=" + encodeURIComponent(SHARE_TEXT);
    const vk = $("#share-vk");
    if (vk) vk.href = "https://vk.com/share.php?url=" + encodeURIComponent(SITE_URL) + "&title=" + encodeURIComponent(SHARE_TEXT);
    $("#share-copy")?.addEventListener("click", () => copyText(SITE_URL, "Ссылка скопирована — отправьте её друзьям 🎉"));
    $("#share-native")?.addEventListener("click", async () => {
      if (navigator.share) {
        try {
          await navigator.share({ title: "LarpX Next", text: SHARE_TEXT, url: SITE_URL });
          const shareToast = $("#share-toast");
          if (shareToast) shareToast.textContent = "Спасибо, что делитесь LarpX Next 💚";
        } catch (e) {
          if (e && e.name !== "AbortError") copyText(SITE_URL, "Ссылка скопирована 🎉");
        }
      } else {
        copyText(SITE_URL, "Ссылка скопирована — отправьте её друзьям 🎉");
      }
    });
  }
  initShare();

  // ---------- Stats rendering ----------
  let allReleases = [];
  let latestTag = "";
  const releaseState = { query: "", filter: "all", sort: "newest", limit: PAGE_SIZE, open: new Set() };

  function buildStats(repo, releases, languages, contributors, commitActivity) {
    const published = (releases || [])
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
        downloads: assets.reduce((sum, a) => sum + a.downloads, 0),
        assetsCount: assets.length,
        assets,
        publishedAt: r.published_at || r.created_at,
        prerelease: !!r.prerelease,
      };
    });
    const totalLangBytes = Object.values(languages || {}).reduce((sum, v) => sum + v, 0) || 1;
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
      stableRelease: mapped.find((r) => !r.prerelease) || latest,
      totalDownloads: mapped.reduce((sum, r) => sum + r.downloads, 0),
      totalAssets: mapped.reduce((sum, r) => sum + r.assetsCount, 0),
      releases: mapped.slice(0, 30),
      languages: langList,
      contributors: (Array.isArray(contributors) ? contributors : [])
        .map((c) => ({ login: c.login, avatar: c.avatar_url, contributions: c.contributions || 0 }))
        .slice(0, 12),
      commitActivity: Array.isArray(commitActivity)
        ? commitActivity.slice(-12).map((w) => ({ week: w.week, total: w.total }))
        : [],
    };
  }

  function assetUrl(release, asset) {
    if (asset && asset.browser_download_url) return asset.browser_download_url;
    if (release && release.tag && asset && asset.name) {
      return REPO_URL + "/releases/download/" + encodeURIComponent(release.tag) + "/" + encodeURIComponent(asset.name);
    }
    return safeGitHubUrl(release && release.url);
  }

  function renderHeroAndDownload(s, latest) {
    setBind("downloads", fmt(s.totalDownloads));
    setBind("stars", fmt(s.repo?.stars ?? s.stars));
    setBind("forks", fmt(s.repo?.forks ?? s.forks));
    setBind("watchers", fmt(s.repo?.watchers ?? s.watchers));
    setBind("issues", fmt(s.repo?.openIssues ?? s.openIssues));
    setBind("releases-count", fmt(s.releaseCount));
    setBind("languages-count", fmt((s.languages || []).length));
    setBind("latest-tag", latest ? latest.tag : "—");
    setBind("latest-name", latest ? latest.name : "Загрузка…");
    setBind("latest-date", fmtDate(latest && latest.publishedAt));
    setBind("latest-downloads", fmt(latest ? latest.downloads : 0));
    setBind("latest-assets", fmt(latest ? (latest.assetsCount ?? (latest.assets || []).length) : 0));

    const latestUrl = safeGitHubUrl(latest && latest.url);
    setHrefBind("latest-url", latestUrl);
    const assets = (latest && latest.assets) || [];
    const winZip = assets.find((a) => /win64\.zip$/i.test(a.name)) || assets.find((a) => /\.zip$/i.test(a.name) && !/source/i.test(a.name));
    const downloadUrl = winZip ? assetUrl(latest, winZip) : latestUrl;
    const heroDl = $("#hero-download");
    if (heroDl && downloadUrl !== "#") heroDl.href = downloadUrl;
    const dlLatest = $("#download-latest");
    if (dlLatest && downloadUrl !== "#") dlLatest.href = downloadUrl;
    const sourceAsset = assets.find((a) => /source/i.test(a.name));
    const sumsAsset = assets.find((a) => /sha256/i.test(a.name));
    const dlSource = $("#download-source");
    const dlSums = $("#download-sums");
    if (dlSource) dlSource.href = sourceAsset ? assetUrl(latest, sourceAsset) : (latestUrl !== "#" ? latestUrl : REPO_URL + "/releases");
    if (dlSums) dlSums.href = sumsAsset ? assetUrl(latest, sumsAsset) : (latestUrl !== "#" ? latestUrl : REPO_URL + "/releases");
  }

  function renderTeleBars(id, list) {
    const box = document.getElementById(id);
    if (!box) return;
    const rows = (list || []).slice(0, 6);
    if (!rows.length) { box.innerHTML = '<p class="hint">Пока нет данных.</p>'; return; }
    const max = Math.max(1, ...rows.map((r) => Number(r.n || 0)));
    box.innerHTML = rows.map((r) =>
      '<div class="tele-row"><span title="' + esc(r.k) + '">' + esc(r.k) + '</span><i><b style="width:' +
      Math.max(3, Math.round((Number(r.n || 0) / max) * 100)) + '%"></b></i><em>' + fmt(r.n) + '</em></div>'
    ).join("");
  }

  function renderTelemetry(t) {
    const hint = $("#tele-hint");
    if (!t || !t.available) {
      if (hint) hint.textContent = "данные появятся после первых запусков";
      ["unique", "installs", "opens", "today", "online"].forEach((k) => setTele(k, "—"));
      const daysBox = $("#tele-days");
      if (daysBox) daysBox.innerHTML = '<p class="hint">Телеметрия пока недоступна.</p>';
      const hoursBox = $("#tele-hours");
      if (hoursBox) hoursBox.innerHTML = '<p class="hint">—</p>';
      return;
    }
    const perDay = Array.isArray(t.perDay) ? t.perDay : [];
    const days = Array.isArray(t.days) ? t.days : 14;
    const hourList = Array.isArray(t.onlineHours) ? t.onlineHours : [];
    const today = perDay.length ? Number(perDay[perDay.length - 1].users || 0) : 0;
    setTele("unique", fmt(t.totalUnique));
    setTele("installs", fmt(t.installs));
    setTele("opens", fmt(t.opens));
    setTele("today", fmt(today));
    setTele("online", fmt(hourList.length));
    if (hint) hint.textContent = "анонимная телеметрия · " + days + " дней · обновляется вместе с сайтом";

    const daysBox = $("#tele-days");
    if (daysBox) {
      if (!perDay.length) {
        daysBox.innerHTML = '<p class="hint">Пока нет данных по дням.</p>';
      } else {
        const maxUsers = Math.max(1, ...perDay.map((d) => Number(d.users || 0)));
        const maxInst = Math.max(1, ...perDay.map((d) => Number(d.newInstalls || 0)));
        const max = Math.max(maxUsers, maxInst);
        const now = Date.now();
        const labels = ["вс", "пн", "вт", "ср", "чт", "пт", "сб"];
        daysBox.innerHTML = perDay.map((d, idx) => {
          const dt = new Date(now - (perDay.length - 1 - idx) * 86400000);
          const users = Number(d.users || 0);
          const inst = Number(d.newInstalls || 0);
          const tip = dt.toLocaleDateString("ru-RU") + " · устройств: " + fmt(users) + " · новых установок: " + fmt(inst);
          return '<div class="day-col" title="' + esc(tip) + '"><div class="day-bars">' +
            '<i class="bar-users" style="height:' + Math.max(3, Math.round((users / max) * 100)) + '%"></i>' +
            '<i class="bar-installs" style="height:' + Math.max(3, Math.round((inst / max) * 100)) + '%"></i>' +
            '</div><span>' + labels[dt.getDay()] + '</span></div>';
        }).join("");
      }
    }

    const hoursBox = $("#tele-hours");
    if (hoursBox) {
      if (!hourList.length) {
        hoursBox.innerHTML = '<p class="hint">Пока нет данных по часам.</p>';
      } else {
        const byHour = new Array(24).fill(0);
        hourList.forEach((entry) => {
          const h = Number(entry.h);
          if (Number.isFinite(h) && h >= 0 && h < 24) byHour[h] += Number(entry.n || 0);
        });
        const max = Math.max(1, ...byHour);
        hoursBox.innerHTML = byHour.map((n, h) => {
          const tip = String(h).padStart(2, "0") + ":00 UTC · активность: " + fmt(n);
          const showLabel = h % 6 === 0 ? String(h) : "";
          return '<div class="hour-col" title="' + esc(tip) + '"><i style="height:' +
            Math.max(3, Math.round((n / max) * 100)) + '%"></i><span>' + showLabel + '</span></div>';
        }).join("");
      }
    }
    renderTeleBars("tele-versions", t.versions);
    renderTeleBars("tele-platforms", t.platforms);
    renderTeleBars("tele-runners", t.runners);
    renderTeleBars("tele-events", t.events);
  }

  function renderLangsAndMeta(s) {
    const box = $("#langs");
    const langs = Array.isArray(s.languages) ? s.languages : [];
    if (box) {
      if (!langs.length) box.innerHTML = '<p class="hint">Языки не определены.</p>';
      else {
        box.innerHTML = langs.slice(0, 9).map((l) => {
          const pct = Math.max(1, Math.round(Number(l.pct || 0)));
          return '<div class="lang-row"><div class="lang-top"><span>' + esc(l.name) + '</span><b>' +
            Number(l.pct || 0).toFixed(1) + '%</b></div><div class="lang-track"><div class="lang-fill" style="width:' +
            pct + '%"></div></div></div>';
        }).join("");
      }
    }
    const repo = s.repo || {};
    const meta = [];
    if (repo.sizeKb != null) meta.push(["Размер репозитория", (Number(repo.sizeKb) / 1024).toFixed(1) + " МБ"]);
    if (repo.defaultBranch) meta.push(["Ветка", repo.defaultBranch]);
    if (repo.license) meta.push(["Лицензия", repo.license]);
    if (repo.pushedAt) meta.push(["Последний push", fmtDate(repo.pushedAt)]);
    if (repo.createdAt) meta.push(["Создан", fmtDate(repo.createdAt)]);
    meta.push(["Скачиваний", fmt(s.totalDownloads)]);
    meta.push(["Файлов в релизах", fmt(s.totalAssets)]);
    const el = $("#repo-meta");
    if (el) el.innerHTML = meta.map(([k, v]) => '<div class="meta-item"><span>' + esc(k) + '</span><b>' + esc(v) + '</b></div>').join("");
  }

  function renderContributors(list) {
    const box = $("#contributors");
    if (!box) return;
    const items = (list || []).slice(0, 6);
    if (!items.length) { box.innerHTML = '<p class="hint">Список участников пока пуст.</p>'; return; }
    box.innerHTML = items.map((c) => {
      const login = c.login || "contributor";
      const avatar = /^https:\/\/avatars\.githubusercontent\.com\//.test(c.avatar || "")
        ? c.avatar
        : "https://github.com/" + encodeURIComponent(login) + ".png?size=64";
      return '<a class="contributor" href="https://github.com/' + encodeURIComponent(login) + '" target="_blank" rel="noopener">' +
        '<img src="' + esc(avatar) + '" alt="" width="28" height="28" loading="lazy">' +
        '<b>' + esc(login) + '</b><span>' + fmt(c.contributions || 0) + ' коммитов</span></a>';
    }).join("");
  }

  function renderCommitActivity(weeks) {
    const box = $("#commit-activity");
    if (!box) return;
    const list = Array.isArray(weeks) ? weeks : [];
    if (!list.length) { box.innerHTML = '<p class="hint">Нет данных об активности коммитов.</p>'; return; }
    const max = Math.max(1, ...list.map((w) => Number(w.total || 0)));
    box.innerHTML = list.map((w) => {
      const d = new Date(Number(w.week || 0) * 1000);
      const label = isNaN(d) ? "" : String(d.getDate()).padStart(2, "0") + "." + String(d.getMonth() + 1).padStart(2, "0");
      return '<div class="week-col" title="' + esc(label + " · коммитов: " + fmt(w.total)) + '"><i style="height:' +
        Math.max(3, Math.round((Number(w.total || 0) / max) * 100)) + '%"></i><span>' + esc(label) + '</span></div>';
    }).join("");
  }

  function versionParts(v) {
    return String(v || "").replace(/^v/i, "").split(/[^0-9]+/).filter(Boolean).map(Number);
  }
  function compareVersions(a, b) {
    const pa = versionParts(a);
    const pb = versionParts(b);
    const len = Math.max(pa.length, pb.length);
    for (let i = 0; i < len; i++) {
      const diff = (pa[i] || 0) - (pb[i] || 0);
      if (diff) return diff;
    }
    return String(a).localeCompare(String(b));
  }

  function filteredReleases() {
    const q = releaseState.query.trim().toLowerCase();
    let list = allReleases.filter((r) => {
      if (releaseState.filter === "stable" && r.prerelease) return false;
      if (releaseState.filter === "prerelease" && !r.prerelease) return false;
      if (!q) return true;
      return (String(r.tag || "") + " " + String(r.name || "")).toLowerCase().includes(q);
    });
    if (releaseState.sort === "downloads") list = list.slice().sort((a, b) => Number(b.downloads || 0) - Number(a.downloads || 0));
    else if (releaseState.sort === "version") list = list.slice().sort((a, b) => compareVersions(b.tag, a.tag));
    else list = list.slice().sort((a, b) => new Date(b.publishedAt || 0) - new Date(a.publishedAt || 0));
    return list;
  }

  function renderReleases() {
    const tbody = $("#release-rows");
    if (!tbody) return;
    const list = filteredReleases();
    const hint = $("#release-count-hint");
    if (hint) {
      hint.textContent = list.length
        ? "Показано " + Math.min(releaseState.limit, list.length) + " из " + fmt(list.length) + " релизов"
        : "Ничего не найдено";
    }
    const moreBtn = $("#release-more");
    if (moreBtn) moreBtn.hidden = list.length <= releaseState.limit;

    if (!list.length) {
      tbody.innerHTML = '<tr><td colspan="6"><div class="hint" style="padding:14px 4px">Релизы не найдены. Измените запрос или фильтр.</div></td></tr>';
      return;
    }
    const shown = list.slice(0, releaseState.limit);
    tbody.innerHTML = shown.map((r) => {
      const isLatest = latestTag && r.tag === latestTag;
      const open = releaseState.open.has(r.tag);
      const assets = r.assets || [];
      const badges = (isLatest ? '<span class="badge badge-latest">последний</span>' : '') +
        (r.prerelease ? '<span class="badge badge-beta">beta</span>' : '');
      const assetsHtml = assets.length
        ? assets.map((a) => {
            const url = assetUrl(r, a);
            return '<div class="asset-row"><b>' + esc(a.name) + '</b>' +
              (a.sizeMb ? '<span class="asset-size">' + Number(a.sizeMb).toFixed(1) + ' МБ</span>' : '') +
              '<span class="asset-size">⬇ ' + fmt(a.downloads) + '</span>' +
              '<a href="' + esc(url) + '" target="_blank" rel="noopener">Скачать ↗</a></div>';
          }).join("")
        : '<p class="hint">В этом релизе нет прикреплённых файлов.</p>';
      return '<tr class="rel-row" data-tag="' + esc(r.tag) + '" tabindex="0" aria-expanded="' + String(open) + '">' +
        '<td class="tag-cell">' + esc(r.tag) + '<span class="rel-badges">' + badges + '</span></td>' +
        '<td class="name-cell" title="' + esc(r.name || "") + '">' + esc(r.name || "") + '</td>' +
        '<td class="date-cell">' + esc(fmtDate(r.publishedAt)) + '</td>' +
        '<td class="num-cell">' + fmt(r.assetsCount != null ? r.assetsCount : assets.length) + '</td>' +
        '<td class="num-cell">' + fmt(r.downloads) + '</td>' +
        '<td><div class="row-actions">' +
        '<button class="copy-btn" type="button" data-copy-url="' + esc(safeGitHubUrl(r.url)) + '" title="Скопировать ссылку на релиз" aria-label="Скопировать ссылку на ' + esc(r.tag) + '">⧉</button>' +
        '<button class="row-toggle' + (open ? ' open' : '') + '" type="button" data-toggle-tag="' + esc(r.tag) + '" aria-label="Показать файлы релиза ' + esc(r.tag) + '" aria-expanded="' + String(open) + '">▾</button>' +
        '</div></td></tr>' +
        (open ? '<tr class="detail-row"><td colspan="6"><div class="asset-box"><h5>Файлы релиза ' + esc(r.tag) + '</h5>' + assetsHtml + '</div></td></tr>' : '');
    }).join("");
  }

  function toggleRelease(tag) {
    if (!tag) return;
    if (releaseState.open.has(tag)) releaseState.open.delete(tag);
    else releaseState.open.add(tag);
    renderReleases();
  }

  function bindReleaseControls() {
    $("#release-search")?.addEventListener("input", (e) => {
      releaseState.query = e.target.value || "";
      releaseState.limit = PAGE_SIZE;
      renderReleases();
    });
    $("#release-filter")?.addEventListener("change", (e) => {
      releaseState.filter = e.target.value || "all";
      releaseState.limit = PAGE_SIZE;
      renderReleases();
    });
    $("#release-sort")?.addEventListener("change", (e) => {
      releaseState.sort = e.target.value || "newest";
      releaseState.limit = PAGE_SIZE;
      renderReleases();
    });
    $("#release-more")?.addEventListener("click", () => {
      releaseState.limit += PAGE_SIZE;
      renderReleases();
    });
    const tbody = $("#release-rows");
    if (!tbody) return;
    tbody.addEventListener("click", (e) => {
      const copyBtn = e.target.closest("[data-copy-url]");
      if (copyBtn) {
        e.stopPropagation();
        const url = copyBtn.getAttribute("data-copy-url");
        if (url && url !== "#") copyText(url, "Ссылка на релиз скопирована");
        return;
      }
      const directLink = e.target.closest("a");
      if (directLink) return;
      const toggleBtn = e.target.closest("[data-toggle-tag]");
      if (toggleBtn) {
        e.stopPropagation();
        toggleRelease(toggleBtn.getAttribute("data-toggle-tag"));
        return;
      }
      const row = e.target.closest("tr.rel-row");
      if (row) toggleRelease(row.getAttribute("data-tag"));
    });
    tbody.addEventListener("keydown", (e) => {
      if (e.key !== "Enter" && e.key !== " ") return;
      const row = e.target.closest("tr.rel-row");
      if (!row || e.target.closest("button") || e.target.closest("a")) return;
      e.preventDefault();
      toggleRelease(row.getAttribute("data-tag"));
    });
  }

  function render(s) {
    const latest = s.latestRelease || s.stableRelease || (s.releases && s.releases[0]) || null;
    latestTag = latest ? latest.tag : "";
    renderHeroAndDownload(s, latest);
    allReleases = Array.isArray(s.releases) ? s.releases : [];
    renderReleases();
    renderTelemetry(s.telemetry);
    renderLangsAndMeta(s);
    renderContributors(s.contributors || []);
    renderCommitActivity(s.commitActivity || []);
    const d = new Date(s.generatedAt);
    const updated = isNaN(d) ? "—" : dfDateTime.format(d);
    const footer = $("#updated-at");
    if (footer) {
      footer.classList.remove("error");
      footer.textContent = "Данные получены: " + updated + " · последний релиз: " + (latest ? latest.tag : "нет");
    }
    const heroUpd = $("#hero-updated");
    if (heroUpd) heroUpd.textContent = "обновлено " + updated;
  }

  async function fetchAstatsJson() {
    const res = await fetch("./stats.json?t=" + Date.now(), { cache: "no-store" });
    if (!res.ok) throw new Error("stats.json HTTP " + res.status);
    return res.json();
  }

  async function loadStats() {
    try {
      const [repo, releases, languages] = await Promise.all([
        fetch(API, { headers: { Accept: "application/vnd.github+json" }, cache: "no-store" }).then((r) => {
          if (!r.ok) throw new Error("GitHub API " + r.status);
          return r.json();
        }),
        fetch(API + "/releases?per_page=100", { headers: { Accept: "application/vnd.github+json" }, cache: "no-store" }).then((r) => {
          if (!r.ok) throw new Error("GitHub releases " + r.status);
          return r.json();
        }),
        fetch(API + "/languages", { headers: { Accept: "application/vnd.github+json" }, cache: "no-store" }).then((r) => {
          if (!r.ok) throw new Error("GitHub languages " + r.status);
          return r.json();
        }),
      ]);
      const [contributors, commitActivity] = await Promise.all([
        fetch(API + "/contributors?per_page=100", { headers: { Accept: "application/vnd.github+json" }, cache: "no-store" })
          .then((r) => (r.ok ? r.json() : [])).catch(() => []),
        fetch(API + "/stats/commit_activity", { headers: { Accept: "application/vnd.github+json" }, cache: "no-store" })
          .then((r) => (r.ok ? r.json() : null)).catch(() => null),
      ]);
      const stats = buildStats(repo, releases, languages, contributors, commitActivity);
      try {
        const publicStats = await fetchAstatsJson();
        if (publicStats && publicStats.telemetry) stats.telemetry = publicStats.telemetry;
      } catch { /* telemetry is optional */ }
      render(stats);
      setLive("LIVE · GitHub API", false);
    } catch (e) {
      console.warn("GitHub API недоступен, беру stats.json:", e);
      try {
        const s = await fetchAstatsJson();
        render(s);
        setLive("резерв · stats.json", true);
      } catch (e2) {
        console.error(e2);
        setLive("нет связи", true);
        const u = $("#updated-at");
        if (u) { u.classList.add("error"); u.textContent = "Не удалось загрузить статистику. Попробуйте обновить страницу позже."; }
        const heroUpd = $("#hero-updated");
        if (heroUpd) heroUpd.textContent = "нет связи с GitHub";
        const rows = $("#release-rows");
        if (rows) rows.innerHTML = '<tr><td colspan="6"><div class="hint" style="padding:14px 4px">Не удалось загрузить релизы. Попробуйте позже.</div></td></tr>';
      }
    }
  }

  bindReleaseControls();
  loadStats();
  window.setInterval(() => { if (!document.hidden) loadStats(); }, REFRESH_MS);
})();
