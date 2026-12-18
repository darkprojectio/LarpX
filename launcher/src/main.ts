import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";
import { getCurrentWindow } from "@tauri-apps/api/window";
import { open as openDialog } from "@tauri-apps/plugin-dialog";
import { t, setLang, getLang, LANG_ORDER, LANG_SHORT, LANG_NAMES, type Lang } from "./i18n";
import "./style.css";
import "./vodka.css";
import "./americas.css";
import { PAID_MODELS, DAILY_PAID_LIMIT, MODEL_LABELS, AUTO_ANY_MODELS, resolveAiProvider, paidDailyKey } from "./aiConfig";

type Any = Record<string, any>;

const VERSION_FALLBACK = "4.1.1";
const URL_DLSS5 = "https://www.nvidia.com/en-us/geforce/technologies/dlss";
const URL_VODKA = "https://officialnetleek.netlify.app";
const URL_BUILDWATCH = "https://buildwatch.online/";
const URL_MODS = "https://gtavimods.org/ru/u/sunsetcomp";
const OWNER_NICK = "sunset";
const OWNER_ALIASES = ["sunset", "sunsetcomp"];
function isOwnerNick(n: string): boolean { return OWNER_ALIASES.includes(String(n || "").toLowerCase()); }
const UCHAT = { main: "larpx_uchat_main_2026", pres: "larpx_uchat_pres_2026", typ: "larpx_uchat_typ_2026" };
function L(ru: string, en: string, de: string, es: string): string {
  const l = getLang();
  return l === "en" ? en : l === "de" ? de : l === "es" ? es : ru;
}

const FLUXER_URL = "https://fluxer.gg/lwgea7Sl";
let cfg: Any = { lang: "en", theme: "vice", skin: "larpx", sound: true, video: true, notify: true, overlay: false, overlay_autostart: true, launch_priority: false, ai_provider: "auto", runtime: "", launches: 0, sessions: 0, profile: "s", fluxer: FLUXER_URL, telemetry: true };
function isVodkaSkin(): boolean { return cfg && cfg.skin === "vodka"; }
function isAmericasSkin(): boolean { return cfg && cfg.skin === "americas"; }
function currentSkin(): string { return cfg && ["vodka", "americas"].includes(cfg.skin) ? cfg.skin : "larpx"; }
function applySkin() {
  const sk = currentSkin();
  document.documentElement.dataset.design = sk;
  try { localStorage.setItem("larpx.skin", sk); } catch { /* ignore */ }
}
let amFamily: "larp" | "darner" = "larp";
let amRunnerSel = "";
let version = VERSION_FALLBACK;
let runners: Any[] = [];
let runtime = "";
let runtimeKind = "none";
let gameDir = "";
let profile: Any = { profile: "s", fps: "60", budget: 4200, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "full", res: "default", extra: {} };
let gameState = "ready";
let running = false;
let page = "home";
let booted = false;
let overlayVisible = false;
let ovSelected = new Set<string>();
let chatMsgs: ChatMsg[] = loadChat();
let chatBusy = false;
let chatWait = 0;
let aiProvider = "auto";
let lastQ = "";
let lastA = "";
let lastProvider = "";
let chatSettingsOpen = false;
let customPalette: { accent: string; accent2: string; bg: string } = loadPalette();

function loadPalette(): { accent: string; accent2: string; bg: string } {
  try {
    const p = JSON.parse(localStorage.getItem("larpx.palette") || "");
    if (p && p.accent) return { accent: String(p.accent), accent2: String(p.accent2 || p.accent), bg: String(p.bg || "#0b0910") };
  } catch { /* ignore */ }
  return { accent: "#ff7a1a", accent2: "#ff4d2e", bg: "#0b0910" };
}
function savePalette() { try { localStorage.setItem("larpx.palette", JSON.stringify(customPalette)); } catch { /* ignore */ } }
function hexRgba(hex: string, a: number): string {
  const m = /^#?([0-9a-f]{6})$/i.exec(hex || "");
  if (!m) return `rgba(255,122,26,${a})`;
  const n = parseInt(m[1], 16);
  return `rgba(${(n >> 16) & 255},${(n >> 8) & 255},${n & 255},${a})`;
}
const CHAT_EMOJI = ["👍", "❤️", "🔥", "😂", "😮", "👎"];

let tweaks: Any[] = [];
let tweakMap = new Map<string, Any>();
let selectedTweaks = new Set<string>();
let tweakQuery = "";
let tweakRisk = "all";
let setups: Any[] = [];

let shaderData: Any[] = [];
let integrity: Any[] = [];
let diskData: Any | null = null;
let procItems: Any[] = [];
let procSelected = new Set<number>();
let overlayItems: Any[] = [];
let vaultFiles: string[] = [];
let vaultDir = "";
let crashData: Any | null = null;
let crashLog: string[] = [];
let statsData: Any | null = null;
let ownerPc = false;
let uniqueUsers: Any | null = null;
let uniqueLoading = false;
let statsLoading = false;
let teleSummary: Any | null = null;
let teleLoading = false;
let teleEvents: Any[] = [];
let teleError = "";
let diagData: Any | null = null;
let extraData: Any | null = null;
let extraOutput = "";
let onlineNow = 0;
let lastAutoTuneHint = "";
let logText = "";
let logPath = "";
let appLogText = "";
let updateInfo: Any = { kind: "idle", latest: "", url: "", has: false };
let shaderLog = "";
let busy = false;

const GROUP: Record<string, string[]> = {
  "Безопасность": ["Безопасность", "Security", "Sicherheit", "Seguridad"],
  "Ввод": ["Ввод", "Input", "Eingabe", "Entrada"],
  "Графика": ["Графика", "Graphics", "Grafik", "Gráficos"],
  "Диск": ["Диск", "Disk", "Datenträger", "Disco"],
  "Звук": ["Звук", "Sound", "Sound", "Sonido"],
  "Игры": ["Игры", "Gaming", "Spiele", "Juegos"],
  "Магазин": ["Магазин", "Store", "Store", "Tienda"],
  "Питание": ["Питание", "Power", "Energie", "Energía"],
  "Поиск": ["Поиск", "Search", "Suche", "Búsqueda"],
  "Приватность": ["Приватность", "Privacy", "Datenschutz", "Privacidad"],
  "Проводник": ["Проводник", "Explorer", "Explorer", "Explorador"],
  "Сеть": ["Сеть", "Network", "Netzwerk", "Red"],
  "Система": ["Система", "System", "System", "Sistema"],
};
const LANG_I: Record<Lang, number> = { ru: 0, en: 1, de: 2, es: 3 };

function groupName(g: string): string {
  const row = GROUP[g];
  return row ? row[LANG_I[getLang()]] : g;
}
function kindText(kind: string): string {
  if (kind === "larp") return "launch.ps1 · series-s/x";
  if (kind === "vodka") return "vodka-launcher.exe";
  if (kind === "direct") return "bin\\larp.exe";
  return "—";
}
function runnerKindLabel(kind: string): string {
  return kindText(kind);
}

function esc(v: any): string {
  return String(v ?? "").replace(/[&<>"']/g, (c) =>
    c === "&" ? "&amp;" : c === "<" ? "&lt;" : c === ">" ? "&gt;" : c === '"' ? "&quot;" : "&#39;"
  );
}
const $ = <T extends Element = HTMLElement>(sel: string): T | null => document.querySelector(sel) as T | null;

function flagSvg(lang: Lang): string {
  const open = `<svg viewBox="0 0 22 15" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">`;
  let inner = "";
  if (lang === "ru") {
    inner = `<rect width="22" height="5" fill="#ffffff"/><rect y="5" width="22" height="5" fill="#0039a6"/><rect y="10" width="22" height="5" fill="#d52b1e"/>`;
  } else if (lang === "en") {
    inner = `<rect width="22" height="15" fill="#012169"/><path d="M0 0 22 15M22 0 0 15" stroke="#ffffff" stroke-width="3"/><path d="M0 0 22 15M22 0 0 15" stroke="#c8102e" stroke-width="1.3"/><path d="M11 0V15M0 7.5H22" stroke="#ffffff" stroke-width="5"/><path d="M11 0V15M0 7.5H22" stroke="#c8102e" stroke-width="3"/>`;
  } else if (lang === "de") {
    inner = `<rect width="22" height="5" fill="#141414"/><rect y="5" width="22" height="5" fill="#dd0000"/><rect y="10" width="22" height="5" fill="#ffce00"/>`;
  } else {
    inner = `<rect width="22" height="15" fill="#aa151b"/><rect y="3.75" width="22" height="7.5" fill="#f1bf00"/><rect x="7.4" y="5" width="3.6" height="5" rx=".7" fill="#aa151b"/><rect x="8.2" y="5.9" width="2" height="3.2" rx=".4" fill="#f1bf00"/>`;
  }
  return `${open}${inner}</svg>`;
}

function sleep(ms: number) { return new Promise((r) => setTimeout(r, ms)); }

// ---------- sound ----------
let audioCtx: AudioContext | null = null;
function playCue(kind: "ok" | "start" | "error" | "warn" | "click") {
  if (!cfg.sound) return;
  try {
    if (!audioCtx) audioCtx = new AudioContext();
    const ctx = audioCtx;
    const now = ctx.currentTime;
    const tone = (freq: number, start: number, dur: number, type: OscillatorType = "sine", vol = 0.06) => {
      const o = ctx.createOscillator();
      const g = ctx.createGain();
      o.type = type;
      o.frequency.value = freq;
      g.gain.setValueAtTime(0, now + start);
      g.gain.linearRampToValueAtTime(vol, now + start + 0.01);
      g.gain.exponentialRampToValueAtTime(0.0001, now + start + dur);
      o.connect(g).connect(ctx.destination);
      o.start(now + start);
      o.stop(now + start + dur + 0.02);
    };
    if (kind === "ok") { tone(660, 0, 0.12); tone(990, 0.08, 0.16); }
    else if (kind === "start") { tone(440, 0, 0.12, "triangle"); tone(660, 0.09, 0.16, "triangle"); tone(880, 0.18, 0.22, "triangle"); }
    else if (kind === "error") { tone(220, 0, 0.18, "sawtooth", 0.05); tone(160, 0.14, 0.24, "sawtooth", 0.05); }
    else if (kind === "warn") { tone(420, 0, 0.14, "square", 0.04); tone(330, 0.12, 0.18, "square", 0.04); }
    else { tone(720, 0, 0.05, "sine", 0.035); }
  } catch { /* ignore */ }
}

function toast(text: string, kind: "info" | "ok" | "warn" | "error" = "info") {
  const box = $("#toasts");
  if (!box) return;
  const el = document.createElement("div");
  el.className = "toast " + kind;
  el.innerHTML = `<span class="toast-dot"></span><span>${esc(text)}</span>`;
  box.appendChild(el);
  requestAnimationFrame(() => el.classList.add("show"));
  setTimeout(() => {
    el.classList.remove("show");
    setTimeout(() => el.remove(), 300);
  }, 4200);
}

function confirmModal(message: string): Promise<boolean> {
  return new Promise((resolve) => {
    const modal = $("#modal") as HTMLElement;
    const box = $("#modalBox") as HTMLElement;
    box.innerHTML = `<div class="modal-text">${esc(message)}</div>
      <div class="modal-actions">
        <button class="btn ghost" id="mCancel">${esc(t("nav.settings")) ? esc(cancelLabel()) : ""}</button>
        <button class="btn primary" id="mOk">${esc(okLabel())}</button>
      </div>`;
    modal.classList.add("open");
    const done = (v: boolean) => {
      modal.classList.remove("open");
      resolve(v);
    };
    $("#mOk")?.addEventListener("click", () => { playCue("click"); done(true); });
    $("#mCancel")?.addEventListener("click", () => { done(false); });
    modal.onclick = (e: MouseEvent) => { if (e.target === modal) done(false); };
  });
}
function cancelLabel(): string {
  return getLang() === "ru" ? "Отмена" : getLang() === "de" ? "Abbrechen" : getLang() === "es" ? "Cancelar" : "Cancel";
}
function okLabel(): string {
  return getLang() === "ru" ? "Продолжить" : getLang() === "de" ? "Fortfahren" : getLang() === "es" ? "Continuar" : "Continue";
}

// ---------- backend calls ----------
async function call<T = Any>(cmd: string, args?: Any): Promise<T> {
  return invite<T>(cmd, args);
}
async function invite<T = Any>(cmd: string, args?: Any): Promise<T> {
  return invoke<T>(cmd, args);
}

type ChatMsg = { role: "user" | "assistant"; text: string; time: number; reactions: Record<string, { n: number; mine: boolean }>; model?: string; provider?: string; rating?: number };

function loadChat(): ChatMsg[] {
  try {
    const raw = localStorage.getItem("larpx.chat.v1");
    if (!raw) return [];
    const arr = JSON.parse(raw);
    if (!Array.isArray(arr)) return [];
    return arr.filter((m: Any) => m && (m.role === "user" || m.role === "assistant") && typeof m.text === "string").slice(-80).map((m: Any) => ({
      role: m.role, text: String(m.text), time: Number(m.time) || Date.now(), model: m.model ? String(m.model) : undefined,
      provider: m.provider ? String(m.provider) : undefined, rating: m.rating ? Number(m.rating) : undefined,
      reactions: (m.reactions && typeof m.reactions === "object") ? m.reactions : {},
    }));
  } catch { return []; }
}
function saveChat() {
  try { localStorage.setItem("larpx.chat.v1", JSON.stringify(chatMsgs.slice(-80))); } catch { /* ignore */ }
}

async function persist(patch: Any) {
  Object.assign(cfg, patch);
  try { await invite("save_settings", { patch }); } catch { /* ignore */ }
}

async function openUrl(url: string) {
  try { await invite("open_url", { url }); } catch { /* ignore */ }
}

function applyTheme() {
  const th = cfg.theme || "vice";
  document.documentElement.dataset.theme = th;
  const r = document.documentElement.style;
  if (th === "custom") {
    r.setProperty("--accent", customPalette.accent);
    r.setProperty("--accent2", customPalette.accent2);
    r.setProperty("--accent-soft", hexRgba(customPalette.accent, 0.18));
    r.setProperty("--accent2-soft", hexRgba(customPalette.accent2, 0.16));
    r.setProperty("--bg", customPalette.bg);
  } else {
    ["--accent", "--accent2", "--accent-soft", "--accent2-soft", "--bg"].forEach((k) => r.removeProperty(k));
  }
  try { localStorage.setItem("larpx.theme", th); localStorage.setItem("larpx.palette", JSON.stringify(customPalette)); } catch { /* ignore */ }
  applySkin();
}

function updateVideo() {
  const v = $("#bgVideo") as HTMLVideoElement | null;
  if (!v) return;
  if (isAmericasSkin()) { try { v.pause(); } catch { /* ignore */ } v.classList.add("hidden"); return; }
  const app = $("#appRoot");
  const on = !!cfg.video;
  v.classList.toggle("hidden", !on);
  app?.classList.toggle("video-on", on);
  if (!on) { v.pause(); app?.classList.remove("no-video"); return; }
  app?.classList.remove("no-video");
  v.muted = true;
  v.defaultMuted = true;
  v.loop = true;
  v.playsInline = true;
  const tryPlay = () => {
    const pr = v.play();
    if (pr && typeof pr.catch === "function") pr.catch(() => {});
  };
  if (v.readyState >= 2) tryPlay();
  else {
    v.addEventListener("loadeddata", tryPlay, { once: true });
    v.addEventListener("canplay", tryPlay, { once: true });
    tryPlay();
  }
}

async function toggleOverlay(force?: boolean) {
  const show = typeof force === "boolean" ? force : !overlayVisible;
  try {
    const res = await invite<Any>("overlay_toggle", { show });
    overlayVisible = !!res.visible;
    $("#btnOverlayTop")?.classList.toggle("on", overlayVisible);
    document.querySelectorAll<HTMLElement>("[data-overlay-btn]").forEach((b) => {
      b.textContent = t(overlayVisible ? "ov.hide" : "ov.show");
      if (b.classList.contains("primary") || b.classList.contains("ghost")) {
        b.classList.toggle("primary", overlayVisible);
        b.classList.toggle("ghost", !overlayVisible);
      }
    });
    if (typeof force !== "boolean") {
      toast(t(overlayVisible ? "t.overlay_on" : "t.overlay_off"), "info");
      playCue("click");
    }
  } catch (e) {
    toast(String(e), "error");
  }
}

// ---------- state UI ----------
function updateStateUI() {
  const st = $("#statePill");
  const txt = $("#stateText");
  if (st && txt) {
    st.dataset.state = gameState;
    const key = gameState === "running" ? "state.running" : gameState === "stopped" ? "state.stopped" : gameState === "closed" ? "state.closed" : "state.ready";
    txt.textContent = t(key);
  }
  const top = $("#btnLaunchTop");
  if (top) top.textContent = running ? t("stop") : (runtimeKind === "vodka" ? t("open_vodka") : t("btn.start_game"));
  const big = $("#btnLaunchBig");
  if (big) big.textContent = running ? t("stop") : t("btn.start_game");
  const vkp = $("#vkPlay .vk-play-txt");
  if (vkp) vkp.textContent = running ? t("stop") : L("Играть", "Play", "Spielen", "Jugar");
  const vkc = $("#vkTopCard .vk-title");
  if (vkc) vkc.textContent = "LARPX";
}

function trackPlayStart() {
  try {
    const now = Date.now();
    localStorage.setItem("larpx.playStart", String(now));
    localStorage.setItem("larpx.lastLaunch", String(now));
    localStorage.setItem("larpx.lastRunner", runtime);
  } catch { /* ignore */ }
}
function trackPlayEnd() {
  try {
    const s = Number(localStorage.getItem("larpx.playStart") || 0);
    if (s > 0) {
      const cur = Number(localStorage.getItem("larpx.playMs") || 0) + Math.max(0, Date.now() - s);
      localStorage.setItem("larpx.playMs", String(cur));
      localStorage.removeItem("larpx.playStart");
    }
  } catch { /* ignore */ }
}
function amPlayStats(): { totalMin: number; last: number; runner: string } {
  try {
    return { totalMin: Math.round(Number(localStorage.getItem("larpx.playMs") || 0) / 60000), last: Number(localStorage.getItem("larpx.lastLaunch") || 0), runner: localStorage.getItem("larpx.lastRunner") || "" };
  } catch { return { totalMin: 0, last: 0, runner: "" }; }
}

async function handleGameStatus(gs: Any) {
  if (!gs) return;
  if (gs.running && !running) {
    running = true;
    gameState = "running";
    if (!localStorage.getItem("larpx.playStart")) trackPlayStart();
    updateStateUI();
  } else if (!gs.running && running) {
    running = false;
    gameState = gs.error_line ? "closed" : "stopped";
    trackPlayEnd();
    updateStateUI();
    if (gs.error_line) {
      toast(t("t.game_exited_err", { e: gs.error_line }), "error");
      playCue("error");
    } else {
      toast(t("t.game_exited"), "warn");
      playCue("warn");
    }
    if (page === "home" || page === "logs") refreshLog();
  } else if (!gs.running) {
    // Launcher was closed while a session was active: close the stale timer so play time is not inflated.
    try { if (localStorage.getItem("larpx.playStart")) trackPlayEnd(); } catch { /* ignore */ }
  }
}

async function startOrStop() {
  if (running) {
    try { await invite("stop_game"); } catch { /* ignore */ }
    trackPlayEnd();
    running = false;
    gameState = "stopped";
    updateStateUI();
    toast(t("t.stopped"), "warn");
    playCue("click");
    return;
  }
  if (!runtime || runtimeKind === "none") {
    toast(t("t.no_runner"), "warn");
    playCue("warn");
    return;
  }
  try {
    const res = await invite("launch_game_cmd", { gameDir, turbo: !!cfg.launch_priority });
    if (res.ok) {
      running = true;
      gameState = "running";
      updateStateUI();
      if (res.kind === "vodka") {
        toast(t("t.vodka_opened"), "ok");
      } else {
        toast(t("t.game_started"), "ok");
      }
      playCue("start");
      trackPlayStart();
      telemetryEvent("launch", runtimeKind || "none", String(res.kind || ""));
      if (cfg.overlay_autostart && !overlayVisible) await toggleOverlay(true);
      if (page === "home" || page === "logs") refreshLog();
    } else {
      const map: Record<string, string> = {
        no_game: "t.no_game", not_runner: "t.no_runner", no_runtime: "t.no_runner", broken_dirs: "int.j_broken", no_exe: "int.bin_noexe",
      };
      const key = map[res.error] || "";
      toast(key ? t(key) : String(res.error || "error"), "error");
      telemetryEvent("error", runtimeKind || "none", String(res.error || "launch"));
      playCue("error");
    }
  } catch (e) {
    toast(String(e), "error");
    playCue("error");
  }
}

// ---------- data loaders ----------
async function refreshRunners(deep = false) {
  try {
    const res = await invite("scan_runners_cmd", { deep });
    runners = res.runners || [];
    runtime = res.runtime || "";
    runtimeKind = res.runtime_kind || "none";
    if (runtime && !runners.find((r) => r.path === runtime)) {
      runners = [{ path: runtime, name: runtime.split(/[\\/]/).pop() || runtime, kind: runtimeKind === "none" ? "direct" : runtimeKind }, ...runners];
    }
  } catch { /* ignore */ }
}

async function refreshGameDir() {
  try {
    const res = await invite("find_game_dir_cmd");
    gameDir = res.game_dir || gameDir;
  } catch { /* ignore */ }
}

async function refreshLog() {
  try {
    const res = await invite("read_play_log_cmd");
    logText = res.text || "";
    logPath = res.path || "";
    const boxes = document.querySelectorAll<HTMLElement>(".logbox");
    boxes.forEach((b) => {
      b.textContent = logText || t("log.empty");
      b.scrollTop = b.scrollHeight;
    });
  } catch { /* ignore */ }
}

function renderLogBox(id: string): string {
  return `<pre class="logbox" id="${id}">${esc(logText || t("log.empty"))}</pre>`;
}

// ---------- shell ----------
function refreshOwnerNav() {
  document.querySelectorAll<HTMLElement>('.nav-item[data-page="stats"]').forEach((b) => { b.classList.remove("owner-only"); b.style.display = "flex"; });
}
function buildShell() {
  const app = $("#app") as HTMLElement;
  const nav: [string, string, string, string][] = [
    ["home", "⌂", "nav.home", ""],
    ["runners", "▤", "nav.runners", "play"],
    ["settings", "⚙", "nav.settings", "library"],
    ["tools", "🛠", "nav.tools", "library"],
    ["tweaks", "✦", "nav.tweaks", "library"],
    ["chat", "💬", "nav.chat", "community"],
    ["uchat", "👥", "nav.uchat", "community"],
    ["news", "📰", "nav.news", "community"],
    ["stats", "📊", "nav.stats", "community"],
    ["logs", "≡", "nav.logs", "community"],
  ];
  if (isAmericasSkin()) {
    app.innerHTML = americasShellHtml();
    applyTheme();
    updateVideo();
    updateStateUI();
    bindShell();
    refreshOwnerNav();
    renderSideUpdate();
    updateAmericasChrome();
    return;
  }
  const navSections: [string, string][] = [["", ""], ["play", L("Игра", "Play", "Spielen", "Jugar")], ["library", L("Библиотека", "Library", "Bibliothek", "Biblioteca")], ["community", L("Сообщество", "Community", "Community", "Comunidad")]];
  const navHtml = navSections.map(([sec, label]) => {
    const items = nav.filter((n) => n[3] === sec).map(([pid, ic, k]) => `<button class="nav-item ${pid === page ? "active" : ""}" data-page="${pid}"><span class="nav-ic">${ic}</span><span>${esc(t(k))}</span></button>`).join("");
    if (!items) return "";
    return `${label ? `<div class="nav-sec">${esc(label)}</div>` : ""}${items}`;
  }).join("");
  app.innerHTML = `
  <div class="app" id="appRoot">
    <div class="vk-top" data-tauri-drag-region>
      <div class="vk-brand" data-tauri-drag-region>
        <span class="vk-word" data-tauri-drag-region>LARPX</span>
        <span class="vk-by" data-tauri-drag-region>by sunsetcomp</span>
      </div>
      <div class="vk-win">
        <button class="vk-wbtn" id="vkMin" title="Minimize">${"&#8212;"}</button>
        <button class="vk-wbtn" id="vkMax" title="Maximize">&#9633;</button>
        <button class="vk-wbtn close" id="vkClose" title="Close">&#10005;</button>
      </div>
    </div>
    <aside class="vk-rail" id="vkNav">
      <div class="vk-rail-nav">
        ${nav.filter(([pid]) => ["home", "runners", "settings", "tools", "tweaks", "chat", "uchat"].includes(pid)).map(([pid, , k]) => `<button class="nav-item vk-nav-btn ${pid === page ? "active" : ""}" data-page="${pid}" title="${esc(t(k))}">${vkIcon(pid)}</button>`).join("")}
        <button class="vk-nav-btn vk-more" id="vkMore" title="${esc(L("Ещё", "More", "Mehr", "Más"))}">&#8943;</button>
      </div>
      <div class="vk-more-menu" id="vkMoreMenu">
        ${nav.filter(([pid]) => ["news", "stats", "logs"].includes(pid)).map(([pid, , k]) => `<button class="nav-item vk-more-item ${pid === page ? "active" : ""}" data-page="${pid}"><span class="nav-ic">${vkIcon(pid)}</span><span>${esc(t(k))}</span></button>`).join("")}
      </div>
      <div class="vk-rail-bottom">
        <button class="vk-tile vk-tile-blue" id="vkFluxer" title="Fluxer"><img src="/media/fluxer.png" alt="" /></button>
        <button class="vk-tile vk-tile-light" id="vkGithub" title="GitHub"><img src="/media/github.png" alt="" /></button>
        <button class="vk-tile vk-tile-white" id="sideUpdate" title="LarpX"><span class="vk-tile-arr">&#8681;</span><b id="vkVer">v${esc(version)}</b></button>
        <div class="vk-rail-ver">${esc(t("version", { v: version }))}</div>
      </div>
    </aside>
    <video id="bgVideo" class="bg-video" src="/media/trailer.mp4" autoplay muted loop playsinline preload="auto"></video>
    <div class="aurora" aria-hidden="true"><i></i><i></i><i></i></div>
    <div class="bg-veil"></div>
    <header class="titlebar" id="titlebar" data-tauri-drag-region>
      <div class="tb-left" data-tauri-drag-region>
        <img class="tb-logo" src="/media/avatar-small.png" alt="LarpX" />
        <span class="tb-title">LarpX Next</span>
        <span class="tb-sub">v${esc(version)}</span>
      </div>
      <div class="tb-right">
        <div class="state-pill" id="statePill" data-state="${gameState}"><span class="dot"></span><span id="stateText"></span></div>
        <button class="tbtn lang" id="btnLang" title="${esc(t("hint.lang"))}"><span class="flag">${flagSvg(getLang())}</span><span>${LANG_SHORT[getLang()]}</span></button>
        <button class="tbtn" id="btnTheme" title="${esc(t("hint.theme"))}">◑</button>
        <button class="tbtn" id="btnSound" title="${esc(t("hint.sound"))}">♪</button>
        <button class="tbtn" id="btnVideo" title="${esc(t("hint.video"))}">▦</button>
        <button class="tbtn" id="btnOverlayTop" title="${esc(t("ov.show"))}">◈</button>
        <span class="tb-sep"></span>
        <button class="tbtn win" id="btnMin" title="Minimize">—</button>
        <button class="tbtn win" id="btnMax" title="Maximize">▢</button>
        <button class="tbtn win close" id="btnClose" title="Close">✕</button>
      </div>
    </header>
    <div class="body">
      <aside class="sidebar">
        <div class="side-brand">
          <img class="avatar" src="/media/avatar.png" alt="LarpX" />
          <div>
            <div class="brand">larpx</div>
            <div class="brand-sub">GTA VI LAUNCHER · NEXT</div>
          </div>
        </div>
        <nav class="nav" id="nav">
          ${navHtml}
        </nav>
        <div class="side-tools">
          <button class="side-link fluxer" id="sideFluxer"><img src="/media/fluxer.png" alt="" /><span>Fluxer</span></button>
          <button class="side-link gh" id="sideGithub"><img src="/media/github.png" alt="" /><span>GitHub</span></button>
          <button class="side-upd" id="sideUpdate">…</button>
          <div class="side-ver" id="sideVer">${esc(t("version", { v: version }))}</div>
        </div>
      </aside>
      <main class="content" id="view"></main>
    </div>
    <div class="vk-bottom" id="vktBottom">
      <div class="vk-menu" id="vkMenu">
        <button data-vk-act="turbo">TURBO</button>
        <button data-vk-act="folder">${esc(L("Папка игры", "Game folder", "Spielordner", "Carpeta del juego"))}</button>
        <button data-vk-act="overlay">${esc(L("Оверлей", "Overlay", "Overlay", "Superposición"))}</button>
        <button data-vk-act="update">${esc(L("Обновление", "Update", "Update", "Actualización"))}</button>
      </div>
      <div class="vk-home">
        <button class="vk-play-lg" id="vkPlay"><span class="vk-play-txt">${esc(L("Играть", "Play", "Spielen", "Jugar"))}</span></button>
        <button class="vk-play-more" id="vkPlayMore" title="${esc(L("Дополнительно", "More", "Mehr", "Más"))}">&#8963;</button>
      </div>
    </div>
    <div class="toasts" id="toasts"></div>
    <div class="modal" id="modal"><div class="modal-box" id="modalBox"></div></div>
  </div>`;
  applyTheme();
  updateVideo();
  updateStateUI();
  $("#btnOverlayTop")?.classList.toggle("on", overlayVisible);
  bindShell();
  refreshOwnerNav();
  renderSideUpdate();
}

function amIcon(name: string): string {
  const p: Record<string, string> = {
    home: `<path d="M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-5v-6h-4v6H5a1 1 0 0 1-1-1z"/>`,
    play: `<path d="M8 5.5v13l10-6.5z" fill="currentColor" stroke="none"/>`,
    save: `<path d="M5 5h11l3 3v11H5z"/><path d="M8 5v5h8V5"/><rect x="8" y="13" width="8" height="4"/>`,
    mods: `<path d="M10 4h4v3a2 2 0 1 0 4 2v4h-3a2 2 0 1 0-4 2v3H7v-3a2 2 0 1 0-4-2v-4h3a2 2 0 1 0 4-2z"/>`,
    runtime: `<path d="M4 20l5-1 9-9-4-4-9 9z"/><path d="M13 5l3-2 4 4-2 3"/>`,
    game: `<path d="M12 4v11"/><path d="M8 11l4 4 4-4"/><path d="M5 19h14"/>`,
    notes: `<path d="M6 3h9l4 4v14H6z"/><path d="M14 3v5h5"/><path d="M9 12h6M9 16h6"/>`,
    status: `<rect x="4" y="4" width="16" height="16" rx="2"/><path d="M8 14l2-2 2 2 3-4"/>`,
    settings: `<line x1="4" y1="7" x2="20" y2="7"/><line x1="4" y1="12" x2="20" y2="12"/><line x1="4" y1="17" x2="20" y2="17"/><circle cx="9" cy="7" r="2" fill="currentColor"/><circle cx="15" cy="12" r="2" fill="currentColor"/><circle cx="8" cy="17" r="2" fill="currentColor"/>`,
    coffee: `<path d="M4 9h12v6a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4z"/><path d="M16 10h2a2 2 0 0 1 0 4h-2"/><path d="M7 3v2M11 3v2"/>`,
    tools: `<path d="M4 7a2 2 0 0 1 2-2h4l2 2h6a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z"/>`,
    tweaks: `<path d="M12 3l7 3v5c0 4.4-3 7.9-7 10-4-2.1-7-5.6-7-10V6z"/><path d="M9 12l2 2 4-4"/>`,
    chat: `<rect x="3" y="4" width="18" height="16" rx="2.2"/><path d="M7 9l3 3-3 3"/><line x1="12" y1="15" x2="17" y2="15"/>`,
    uchat: `<circle cx="9" cy="8" r="3"/><path d="M3 20c0-3.3 2.7-6 6-6s6 2.7 6 6"/><circle cx="17" cy="9" r="2.2"/><path d="M16 14c2.8 0 5 2.2 5 5"/>`,
    stats: `<line x1="6" y1="20" x2="6" y2="12"/><line x1="12" y1="20" x2="12" y2="6"/><line x1="18" y1="20" x2="18" y2="10"/>`,
    logs: `<line x1="5" y1="7" x2="19" y2="7"/><line x1="5" y1="12" x2="19" y2="12"/><line x1="5" y1="17" x2="14" y2="17"/>`,
    github: `<path d="M9 19c-4 1.5-4-2-6-2m12 4v-3.5c0-1 .1-1.4-.5-2 2.8-.3 5.5-1.4 5.5-6a4.6 4.6 0 0 0-1.3-3.2 4.3 4.3 0 0 0-.1-3.2s-1.1-.3-3.5 1.3a12 12 0 0 0-6.2 0C6.5 4.8 5.4 5.1 5.4 5.1a4.3 4.3 0 0 0-.1 3.2A4.6 4.6 0 0 0 4 11.5c0 4.6 2.7 5.7 5.5 6-.6.6-.6 1.2-.5 2V21"/>`,
    headset: `<path d="M4 14v-2a8 8 0 0 1 16 0v2"/><rect x="3" y="13" width="4" height="6" rx="2"/><rect x="17" y="13" width="4" height="6" rx="2"/><path d="M19 19a3 3 0 0 1-3 3h-3"/>`,
    power: `<path d="M12 3v9"/><path d="M7 6a7 7 0 1 0 10 0"/>`,
    folder: `<path d="M4 7a2 2 0 0 1 2-2h4l2 2h6a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z"/>`,
    gear: `<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1"/>`,
    down: `<path d="M12 5v14"/><path d="M7 14l5 5 5-5"/>`,
    wifi: `<path d="M4 9a12 12 0 0 1 16 0"/><path d="M7 12.5a8 8 0 0 1 10 0"/><circle cx="12" cy="17" r="1.5" fill="currentColor"/>`,
    info: `<circle cx="12" cy="12" r="9"/><path d="M12 11v6"/><circle cx="12" cy="7.5" r="1" fill="currentColor"/>`,
  };
  return `<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p[name] || p.home}</svg>`;
}

function americasShellHtml(): string {
  const item = (pid: string, icon: string, label: string) => `<button class="nav-item am-item ${page === pid ? "active" : ""}" data-page="${pid}">${amIcon(icon)}<span>${esc(label)}</span></button>`;
  return `
  <div class="app am-app" id="appRoot">
    <video id="bgVideo" class="bg-video hidden" src="/media/trailer.mp4" autoplay muted loop playsinline preload="auto"></video>
    <div class="am-shell">
      <aside class="am-side" id="amNav">
        <div class="am-brand">
          <div class="am-logo">AL</div>
          <div class="am-brand-txt"><b>LarpX Launcher</b><small>v${esc(version)}</small></div>
          <button class="am-burger" id="amBurger" title="Menu">&#9776;</button>
        </div>
        <div class="am-scroll">
          ${item("home", "home", "Home")}
          <div class="am-sec">Play</div>
          <button class="am-item am-launch-toggle ${page === "play" ? "active" : ""}" id="amLaunchToggle">${amIcon("play")}<span>Launch</span><i class="am-chev">&#8963;</i></button>
          <div class="am-sub ${page === "play" ? "open" : ""}" id="amSub">
            <button class="am-sub-item" data-am-play="larp">Larp Based</button>
            <button class="am-sub-item" data-am-play="darner">Darner</button>
          </div>
          <div class="am-sec">Library</div>
          <button class="am-item" data-am-act="saves">${amIcon("save")}<span>Save</span></button>
          <button class="am-item" data-am-act="mods">${amIcon("mods")}<span>Mods</span></button>
          ${item("runners", "runtime", "Runtime")}
          <button class="am-item" data-am-act="game">${amIcon("game")}<span>Game</span></button>
          <div class="am-sec">More</div>
          ${item("news", "notes", "Release Notes")}
          ${item("tools", "status", "Port Status")}
          ${item("settings", "settings", "Settings")}
          <button class="am-item am-coffee" data-am-act="support">${amIcon("coffee")}<span>Support the project</span></button>
          <div class="am-sec">Extra</div>
          ${item("tweaks", "tweaks", "Tweaks")}
          ${item("chat", "chat", "AI Chat")}
          ${item("uchat", "uchat", "General Chat")}
          ${item("stats", "stats", "Statistics")}
          ${item("logs", "logs", "Logs")}
        </div>
        <div class="am-side-foot">
          <button class="am-icbtn" data-am-act="github" title="GitHub">${amIcon("github")}</button>
          <button class="am-icbtn" data-am-act="fluxer" title="Fluxer">${amIcon("headset")}</button>
          <button class="am-support" data-am-act="fluxer"><i>&#9679;</i><span>Fluxer</span></button>
          <button class="am-icbtn" data-am-act="quit" title="Close">${amIcon("power")}</button>
        </div>
      </aside>
      <div class="am-body">
        <header class="am-titlebar" id="amTitlebar" data-tauri-drag-region>
          <div class="am-tb-title" data-tauri-drag-region><span class="am-tb-logo">AL</span><span>LarpX Launcher - <b id="amTbPage">Home</b></span></div>
          <div class="am-win">
            <button class="am-wbtn" id="amMin" title="Minimize">&#8212;</button>
            <button class="am-wbtn" id="amMax" title="Maximize">&#9633;</button>
            <button class="am-wbtn close" id="amClose" title="Close">&#10005;</button>
          </div>
        </header>
        <main class="am-content" id="view"></main>
      </div>
    </div>
    <div class="toasts" id="toasts"></div>
    <div class="modal" id="modal"><div class="modal-box" id="modalBox"></div></div>
  </div>`;
}

function amPageTitle(): string {
  if (page === "play") return amFamily === "darner" ? "Darner" : "Larp Based";
  const map: Record<string, string> = { home: "Home", runners: "Runtime", settings: "Settings", tools: "Port Status", tweaks: "Tweaks", chat: "AI Chat", uchat: "General Chat", news: "Release Notes", stats: "Statistics", logs: "Logs" };
  return map[page] || "Home";
}

function updateAmericasChrome() {
  if (!isAmericasSkin()) return;
  const tb = $("#amTbPage");
  if (tb) tb.textContent = amPageTitle();
  document.querySelectorAll<HTMLElement>("#amSub .am-sub-item").forEach((b) => {
    const fam = b.dataset.amPlay || "";
    b.classList.toggle("active", page === "play" && fam === amFamily);
  });
  document.querySelector("#amSub")?.classList.toggle("open", page === "play");
  document.querySelector("#amLaunchToggle")?.classList.toggle("active", page === "play");
}

function bindShell() {
  // window controls
  const win = getCurrentWindow();
  $("#btnMin")?.addEventListener("click", () => { win.minimize().catch(() => {}); });
  $("#btnMax")?.addEventListener("click", () => { win.toggleMaximize().catch(() => {}); });
  $("#btnClose")?.addEventListener("click", () => { win.close().catch(() => {}); });
  $("#vkMin")?.addEventListener("click", () => { win.minimize().catch(() => {}); });
  $("#vkMax")?.addEventListener("click", () => { win.toggleMaximize().catch(() => {}); });
  $("#vkClose")?.addEventListener("click", () => { win.close().catch(() => {}); });
  $("#amMin")?.addEventListener("click", () => { win.minimize().catch(() => {}); });
  $("#amMax")?.addEventListener("click", () => { win.toggleMaximize().catch(() => {}); });
  $("#amClose")?.addEventListener("click", () => { win.close().catch(() => {}); });
  const amTb = $("#amTitlebar");
  amTb?.addEventListener("mousedown", (e: MouseEvent) => {
    if ((e.target as HTMLElement).closest("button")) return;
    if (e.button === 0) win.startDragging().catch(() => {});
  });
  $("#amBurger")?.addEventListener("click", () => { $("#appRoot")?.classList.toggle("am-side-mini"); });
  $("#amNav")?.addEventListener("click", async (e: MouseEvent) => {
    const tgt = e.target as HTMLElement;
    const playBtn = tgt.closest("[data-am-play]") as HTMLElement | null;
    if (playBtn) {
      amFamily = playBtn.dataset.amPlay === "darner" ? "darner" : "larp";
      amRunnerSel = "";
      playCue("click");
      await navigate("play");
      return;
    }
    if (tgt.closest("#amLaunchToggle")) {
      $("#amSub")?.classList.toggle("open");
      playCue("click");
      return;
    }
    const actBtn = tgt.closest("[data-am-act]") as HTMLElement | null;
    if (actBtn) {
      const act = actBtn.dataset.amAct || "";
      playCue("click");
      if (act === "saves") savesFlow();
      else if (act === "mods") openUrl(URL_MODS);
      else if (act === "game") await pickGameFolder();
      else if (act === "support" || act === "fluxer") openUrl(FLUXER_URL);
      else if (act === "github") openUrl("https://github.com/sunsetcomp/LarpX");
      else if (act === "quit") { const ok = await confirmModal(L("Закрыть LarpX?", "Close LarpX?", "LarpX schließen?", "¿Cerrar LarpX?")); if (ok) win.close().catch(() => {}); }
    }
  });
  $("#vkHome")?.addEventListener("click", () => { if (booted) { playCue("click"); navigate("home"); } });
  $("#vkPlay")?.addEventListener("click", () => { if (booted) startOrStop(); });
  $("#vkPlayMore")?.addEventListener("click", () => { if (booted) { $("#vktBottom")?.classList.toggle("open"); playCue("click"); } });
  $("#vkMenu")?.addEventListener("click", async (e: MouseEvent) => {
    const b = (e.target as HTMLElement).closest("[data-vk-act]") as HTMLElement | null;
    if (!b) return;
    $("#vktBottom")?.classList.remove("open");
    const act = b.dataset.vkAct || "";
    if (act === "turbo") turboFlow();
    else if (act === "folder") pickGameFolder();
    else if (act === "overlay") toggleOverlay();
    else if (act === "update") { if (updateInfo.has) showUpdateModal(); else await checkUpdates(true); if (updateInfo.has) showUpdateModal(); }
  });
  const vkTop = $("#appRoot .vk-top");
  vkTop?.addEventListener("mousedown", (e: MouseEvent) => {
    if ((e.target as HTMLElement).closest("button")) return;
    if (e.button === 0) win.startDragging().catch(() => {});
  });
  const tb = $("#titlebar");
  tb?.addEventListener("mousedown", (e: MouseEvent) => {
    if ((e.target as HTMLElement).closest("button")) return;
    if (e.button === 0) win.startDragging().catch(() => {});
  });
  $("#btnLang")?.addEventListener("click", async () => {
    const i = LANG_ORDER.indexOf(getLang());
    const next = LANG_ORDER[(i + 1) % LANG_ORDER.length];
    await persist({ lang: next } as Any);
    setLang(next);
    playCue("click");
    booted && await remount();
  });
  $("#btnTheme")?.addEventListener("click", async () => {
    const order = ["vice", "ember", "violet", "ice", "custom"];
    const next = order[(order.indexOf(cfg.theme || "vice") + 1) % order.length];
    await persist({ theme: next });
    applyTheme();
    if (page === "settings") paint(false);
    playCue("click");
  });
  $("#btnSound")?.addEventListener("click", async () => {
    await persist({ sound: !cfg.sound });
    const b = $("#btnSound") as HTMLElement;
    b.classList.toggle("off", !cfg.sound);
    if (cfg.sound) playCue("ok");
  });
  $("#btnVideo")?.addEventListener("click", async () => {
    await persist({ video: !cfg.video });
    updateVideo();
    ($("#btnVideo") as HTMLElement).classList.toggle("off", !cfg.video);
    playCue("click");
  });
  $("#btnOverlayTop")?.addEventListener("click", () => toggleOverlay());
  const vid = $("#bgVideo") as HTMLVideoElement | null;
  if (vid) {
    vid.addEventListener("error", () => {
      vid.classList.add("hidden");
      $("#appRoot")?.classList.add("no-video");
    });
  }
  ($("#btnSound") as HTMLElement)?.classList.toggle("off", !cfg.sound);
  ($("#btnVideo") as HTMLElement)?.classList.toggle("off", !cfg.video);

  // nav
  const onNavClick = (e: MouseEvent) => {
    const b = (e.target as HTMLElement).closest(".nav-item") as HTMLElement | null;
    if (!b) return;
    const p = b.dataset.page || "home";
    playCue("click");
    navigate(p);
  };
  $("#nav")?.addEventListener("click", onNavClick);
  $("#vkNav")?.addEventListener("click", onNavClick);
  $("#amNav")?.addEventListener("click", onNavClick);
  $("#vkMore")?.addEventListener("click", (e: MouseEvent) => {
    e.stopPropagation();
    playCue("click");
    $("#vkMoreMenu")?.classList.toggle("open");
  });
  $("#sideFluxer")?.addEventListener("click", () => openUrl(FLUXER_URL));
  $("#sideGithub")?.addEventListener("click", () => openUrl("https://github.com/sunsetcomp/LarpX"));
  $("#vkFluxer")?.addEventListener("click", () => openUrl(FLUXER_URL));
  $("#vkGithub")?.addEventListener("click", () => openUrl("https://github.com/sunsetcomp/LarpX"));
  $("#sideUpdate")?.addEventListener("click", async () => {
    if (updateInfo.has) { showUpdateModal(); return; }
    await checkUpdates(true);
    if (updateInfo.has) showUpdateModal();
  });
}

function renderSideUpdate() {
  const el = $("#sideUpdate");
  if (!el) return;
  if (el.classList.contains("vk-tile")) {
    el.classList.remove("has-update", "err");
    el.classList.toggle("has-update", updateInfo.kind === "done" && !!updateInfo.has);
    el.title = updateInfo.has ? t("update_available", { v: updateInfo.latest }) : t("up_to_date");
    const vkVer = $("#vkVer");
    if (vkVer) vkVer.textContent = "v" + version;
    return;
  }
  el.classList.remove("has-update", "err");
  if (updateInfo.kind === "checking") {
    el.textContent = t("st.loading");
  } else if (updateInfo.kind === "done") {
    if (updateInfo.has) {
      el.textContent = t("update_available", { v: updateInfo.latest });
      el.classList.add("has-update");
    } else {
      el.textContent = t("up_to_date");
    }
  } else if (updateInfo.kind === "error") {
    el.textContent = t("t.check_update_err") || t("check_update");
    el.classList.add("err");
  } else {
    el.textContent = t("check_update");
  }
  const ver = $("#sideVer");
  if (ver) ver.textContent = t("version", { v: version });
  const vkVer = $("#vkVer");
  if (vkVer) vkVer.textContent = "v" + version;
  const vkUpd = $("#vkUpdate");
  if (vkUpd) {
    vkUpd.classList.toggle("has", !!updateInfo.has);
    vkUpd.textContent = updateInfo.has ? "v" + version : "v" + version;
  }
}

async function checkUpdates(showToast = false) {
  const keep = updateInfo || {};
  updateInfo = { kind: "checking", has: !!keep.has, latest: keep.latest || "", url: keep.url || "", asset: keep.asset || "", body: keep.body || "" };
  renderSideUpdate();
  try {
    const r = await invite("check_update");
    if (r && r.ok) {
      updateInfo = { kind: "done", has: !!r.has_update, latest: r.latest || "", url: r.url || "", asset: r.asset || "", body: r.body || "" };
      if (showToast) {
        if (r.has_update) toast(t("update_available", { v: r.latest }), "ok");
        else toast(t("up_to_date"), "info");
      }
    } else {
      updateInfo = { kind: "error" };
      if (showToast) toast(t("st.error", { c: r && r.code ? r.code : "?" }), "warn");
    }
  } catch (e) {
    updateInfo = { kind: "error" };
    if (showToast) toast(String(e), "warn");
  }
  renderSideUpdate();
}

// ---------- navigation & painting ----------
const LOADED: Record<string, boolean> = {};

async function navigate(p: string, section?: string) {
  page = p;
  if (p === "settings" && section) settingsSection = section;
  document.querySelectorAll<HTMLElement>(".nav-item").forEach((b) => b.classList.toggle("active", b.dataset.page === p));
  document.querySelector("#vkMore")?.classList.toggle("active", ["news", "stats", "logs"].includes(p));
  document.querySelector("#vkMoreMenu")?.classList.remove("open");
  updateAmericasChrome();
  await preload(p);
  paint();
}

async function preload(p: string) {
  try {
    if (p === "home") {
      await refreshLog();
    } else if (p === "runners") {
      await refreshRunners(false);
    } else if (p === "settings") {
      await loadProfileFromBackend();
    } else if (p === "tools") {
      await Promise.all([loadShaders(), loadVault(), loadDisk(), loadOverlays(), loadVramProcs(), loadDiag(), loadExtra()]);
    } else if (p === "tweaks") {
      if (tweaks.length === 0) await loadTweaks();
      await loadSetups();
    } else if (p === "play") {
      await refreshRunners(false);
    } else if (p === "stats") {
      const jobs: Promise<any>[] = [];
      if (!statsData || !statsData.ok) jobs.push(loadStats());
      if (!teleSummary || !teleSummary.ok) jobs.push(loadTelemetry());
      if (jobs.length) {
        teleLoading = !teleSummary || !teleSummary.ok;
        statsLoading = !statsData || !statsData.ok;
        Promise.allSettled(jobs).then(() => { if (page === "stats") paint(false); });
      }
    } else if (p === "logs") {
      await refreshLog();
      try { appLogText = (await invite("app_log")).text || ""; } catch { /* ignore */ }
    }
  } catch (e) {
    toast(String(e), "error");
  }
}

async function loadProfileFromBackend() {
  try {
    const p = await invite<any>("get_profile");
    if (p) profile = { ...profile, ...p };
    if (!profile.extra || typeof profile.extra !== "object") profile.extra = {};
  } catch { /* ignore */ }
}

async function loadTweaks() {
  try {
    const arr = await invite<Any[]>("get_tweaks");
    tweaks = Array.isArray(arr) ? arr : [];
    tweakMap = new Map(tweaks.map((x) => [x.id, x]));
  } catch { /* ignore */ }
}

async function loadSetups() {
  try { setups = (await invite("setups_list")).items || []; } catch { setups = []; }
}
async function loadShaders() {
  try { shaderData = (await invite("shaders_scan")).items || []; } catch { shaderData = []; }
}
async function loadVault() {
  try { const r = await invite("vault_list"); vaultFiles = r.items || []; vaultDir = r.dir || ""; } catch { vaultFiles = []; }
}
async function loadDisk() {
  try { diskData = await invite("disk_report"); } catch { diskData = null; }
}
async function loadOverlays() {
  try { overlayItems = (await invite("overlays_scan")).items || []; } catch { overlayItems = []; }
}
async function loadVramProcs() {
  try { procItems = (await invite("vram_candidates")).items || []; } catch { procItems = []; }
}
async function loadExtra() {
  try { extraData = await invite("extra_status"); } catch { extraData = null; }
}
function extraHtml(): string {
  if (!extraData) return `<div class="hint">${esc(L("Нажми «Проверить», чтобы найти дополнительные модули.", "Click Check to detect extra modules.", "Klicke Prüfen, um Extra-Module zu finden.", "Pulsa Comprobar para detectar módulos extra."))}</div>`;
  const comps: Any[] = Array.isArray(extraData.components) ? extraData.components : [];
  const rows = comps.map((c: Any) => `<div class="row ${c.available ? "ok" : "bad"}">
    <span class="row-mark">${c.available ? "●" : "○"}</span>
    <span class="row-name">${esc(c.name || c.id)} <small style="opacity:.65">${esc(c.language || "")}</small></span>
    <span class="row-val">${esc(c.purpose || "")}</span>
    <button class="btn small" data-extra="${esc(c.id)}" ${c.available ? "" : "disabled"}>${esc(L("Запустить", "Run", "Starten", "Ejecutar"))}</button>
  </div>`).join("");
  const plugins: Any[] = Array.isArray(extraData.plugins) ? extraData.plugins : [];
  const pluginRows = plugins.map((p: Any) => `<div class="row"><span class="row-mark">◆</span><span class="row-name">${esc(p.name)}.lua</span><span class="row-val">${fmtBytes(Number(p.size) || 0)}</span><button class="btn small" data-extra-plugin="${esc(p.name)}">${esc(L("Запустить", "Run", "Starten", "Ejecutar"))}</button></div>`).join("");
  return `${rows}${pluginRows}`;
}
function deviceId(): string {
  try {
    let id = localStorage.getItem("larpx.uid");
    if (!id || id.length < 8) {
      id = "u" + Math.random().toString(36).slice(2, 10) + Date.now().toString(36);
      localStorage.setItem("larpx.uid", id);
    }
    return id;
  } catch {
    return "u" + Math.random().toString(36).slice(2, 10) + Date.now().toString(36);
  }
}
async function loadStats() {
  statsLoading = true;
  uniqueLoading = true;
  const liveUsers = uchatUsers.size;
  const [sRes, uRes]: any[] = await Promise.allSettled([
    invite("stats_cmd"),
    liveUsers > 0 ? Promise.resolve({ ok: true, count: liveUsers }) : invite("register_user", { user_id: deviceId() }),
  ]);
  statsData = sRes && sRes.status === "fulfilled" ? sRes.value : { ok: false, code: 0, error: String(sRes && sRes.reason) };
  const reg = uRes && uRes.status === "fulfilled" ? uRes.value : null;
  const regCount = reg && reg.ok ? Number(reg.count || 0) : 0;
  const teleCount = teleSummary && teleSummary.ok ? Number(teleSummary.total_unique || 0) : 0;
  const liveCount = Math.max(uchatUsers.size, regCount, teleCount);
  uniqueUsers = liveCount > 0 ? { ok: true, count: liveCount } : (reg || { ok: false, error: String(uRes && uRes.reason) });
  statsLoading = false;
  uniqueLoading = false;
}

let paintTimer: number | null = null;
function paint(animate = true) {
  const view = $("#view");
  if (!view) return;
  refreshOwnerNav();
  if (page !== "uchat" && uchatTimer) { clearInterval(uchatTimer); uchatTimer = null; }
  let html = "";
  switch (page) {
    case "home": html = renderHome(); break;
    case "play": html = renderPlayAmericas(); break;
    case "runners": html = renderRunners(); break;
    case "settings": html = renderSettings(); break;
    case "tools": html = renderTools(); break;
    case "tweaks": html = renderTweaks(); break;
    case "chat": html = renderChat(); break;
    case "uchat": html = renderUchat(); break;
    case "news": html = renderNews(); break;
    case "stats": html = renderStats(); break;
    case "logs": html = renderLogs(); break;
    default: html = renderHome();
  }
  view.innerHTML = html;
  view.classList.remove("in");
  void view.offsetWidth;
  if (animate) view.classList.add("in");
  bindPage();
  updateStateUI();
  updateAmericasChrome();
}

function bindPage() {
  if (page === "home") bindHome();
  else if (page === "play") bindPlayAmericas();
  else if (page === "runners") bindRunners();
  else if (page === "settings") bindSettings();
  else if (page === "tools") bindTools();
  else if (page === "tweaks") bindTweaks();
  else if (page === "chat") bindChat();
  else if (page === "uchat") bindUchat();
  else if (page === "news") bindNews();
  else if (page === "stats") bindStats();
  else if (page === "logs") bindLogs();
}

async function remount() {
  buildShell();
  await navigate(page);
}

// ---------- HOME ----------
function portInfo(r: Any): { title: string; pct: number; cls: string } {
  const n = String(r.name || "").toLowerCase();
  const p = String(r.path || "").toLowerCase();
  if (n.includes("cnf") || p.includes("cnf")) return { title: "CNF Larp", pct: 90, cls: "c-yellow" };
  if (n.includes("vodka") || p.includes("vodka") || n.includes("pivo") || p.includes("pivo")) return { title: "VODKA", pct: 94, cls: "c-green" };
  if (n.includes("larp") || p.includes("larp")) return { title: "larpcity", pct: 92, cls: "c-green" };
  return { title: r.name || String(r.path || "").split(/[\\/]/).pop() || "Port", pct: 90, cls: "c-green" };
}

function runnerPathKey(p: string): string { return String(p || "").replace(/[\\/]+$/, "").toLowerCase().replace(/[\\/]([^\\/]+?)\s*\(\d+\)$/, "\\$1"); }
function sameRunnerPath(a: string, b: string): boolean { return runnerPathKey(a) === runnerPathKey(b); }
function dedupRunners(list: Any[]): Any[] {
  const norm = (p: string) => String(p || "").replace(/\\+$/, "").toLowerCase();
  const paths = new Set(list.map((r) => norm(r.path)));
  return list.filter((r) => {
    const p = String(r.path || "");
    const leaf = p.split(/[\\/]/).pop() || "";
    const m = /^(.*?)\s*\(\d+\)$/.exec(leaf);
    if (m && m[1]) {
      const orig = p.replace(/[\\/][^\\/]*$/, "\\" + m[1]);
      if (paths.has(norm(orig))) return false;
    }
    return true;
  });
}
function portAvatar(r: Any): string {
  const hay = (String(r && r.path || "") + " " + String(r && r.name || "")).toLowerCase();
  if (hay.includes("pivo")) return "/media/ports/pivo.svg";
  if (hay.includes("vodka")) return "/media/ports/vodka.png";
  if (hay.includes("cnf")) return "/media/ports/cnf.svg";
  if (hay.includes("larp")) return "/media/ports/larpcity.svg";
  return "/media/ports/generic.svg";
}

function runnerCard(r: Any): string {
  const active = sameRunnerPath(r.path, runtime);
  const kind = r.kind || "larp";
  const info = portInfo(r);
  return `<button class="runner-card ${info.cls} ${active ? "active" : ""}" data-path="${esc(r.path)}">
    <img class="rc-avatar" src="${esc(portAvatar(r))}" alt="" draggable="false" />
    <span class="rc-info">
      <span class="rc-top">
        <span class="rc-name">${esc(info.title)}</span>
        ${active ? `<span class="rc-badge">${esc(t("active_badge"))}</span>` : ""}
      </span>
      <span class="rc-kind">${esc(runnerKindLabel(kind))}</span>
    </span>
  </button>`;
}

type AmRunner = { id: string; path: string; name: string; sub: string; gpu: string; installed: boolean; family: string; desc: string; kind: string };
const AM_PLACEHOLDER_DESC = "Black: Runner is not built yet. You can follow the current status of building the emulator at the links below.";

function amRunnerDisplayName(s: string): string {
  const l = s.toLowerCase();
  if (l.includes("vodka")) return "Vodka";
  if (l.includes("cnf")) return "Original CNF";
  if (l.includes("larpcity") || /(^|[\\/])larp([\\/]|$)/i.test(s)) return "Larpcity (Community)";
  return s;
}

function amRunnerList(family: string = "larp"): AmRunner[] {
  const cards = dedupRunners(runners.filter((r) => r && r.kind !== "none"));
  const hasVodka = cards.some((r) => /vodka/i.test(String(r.path)) && !/pivo/i.test(String(r.path)));
  const real: AmRunner[] = cards.filter((r) => !(hasVodka && /pivo/i.test(String(r.path)))).map((r) => {
    const path = String(r.path || "");
    const title = amRunnerDisplayName(portInfo(r).title || String(r.name || ""));
    const lower = (title + " " + path).toLowerCase();
    const fam = lower.includes("darner") ? "darner" : "larp";
    return {
      id: path,
      path,
      name: title,
      sub: title.startsWith("Larpcity") ? "" : "",
      gpu: lower.includes("vodka") ? "nvidia" : lower.includes("darner") ? "amd" : "any",
      installed: true,
      family: fam,
      desc: `${runnerKindLabel(r.kind || "larp")} · ${path}`,
      kind: String(r.kind || "larp"),
    };
  });
  const hasReal = (re: RegExp) => real.some((r) => re.test(r.name) || re.test(r.path));
  const placeholders: AmRunner[] = family === "darner"
    ? [
        { id: "ph:darner", path: "", name: "Darner", sub: "AMD Only", gpu: "amd", installed: false, family: "darner", desc: AM_PLACEHOLDER_DESC, kind: "" },
        { id: "ph:darner-old", path: "", name: "Darner (Old Nvidia-VIctory)", sub: "AMD Only", gpu: "amd", installed: false, family: "darner", desc: AM_PLACEHOLDER_DESC, kind: "" },
        { id: "ph:sandbar", path: "", name: "VIctory - SandBar", sub: "", gpu: "any", installed: false, family: "darner", desc: AM_PLACEHOLDER_DESC, kind: "" },
      ]
    : [
        ...(hasReal(/larpcity/i) ? [] : [{ id: "ph:larpcity", path: "", name: "Larpcity (Community)", sub: "", gpu: "any", installed: false, family: "larp", desc: AM_PLACEHOLDER_DESC, kind: "" } as AmRunner]),
        ...(hasReal(/vodka/i) ? [] : [{ id: "ph:vodka", path: "", name: "Vodka", sub: "", gpu: "nvidia", installed: false, family: "larp", desc: AM_PLACEHOLDER_DESC, kind: "" } as AmRunner]),
        ...(hasReal(/larp-amd/i) ? [] : [{ id: "ph:larp-amd", path: "", name: "Larp-AMD", sub: "", gpu: "amd", installed: false, family: "larp", desc: AM_PLACEHOLDER_DESC, kind: "" } as AmRunner]),
        ...(hasReal(/gimzzy/i) ? [] : [{ id: "ph:gimzzy", path: "", name: "Gimzzy", sub: "", gpu: "nvidia", installed: false, family: "larp", desc: AM_PLACEHOLDER_DESC, kind: "" } as AmRunner]),
        ...(hasReal(/original cnf|cnf/i) ? [] : [{ id: "ph:cnf", path: "", name: "Original CNF", sub: "", gpu: "any", installed: false, family: "larp", desc: AM_PLACEHOLDER_DESC, kind: "" } as AmRunner]),
        { id: "ph:minixs", path: "", name: "MiniXS", sub: "", gpu: "any", installed: false, family: "larp", desc: AM_PLACEHOLDER_DESC, kind: "" },
      ];
  const orderedReal = [...real].sort((a, b) => (/vodka/i.test(b.name) ? 1 : 0) - (/vodka/i.test(a.name) ? 1 : 0));
  return [...orderedReal.filter((r) => r.family === family), ...placeholders];
}

function renderHomeAmericas(): string {
  const list = amRunnerList("larp");
  const real = list.filter((r) => r.installed);
  const active = real.find((r) => sameRunnerPath(r.path, runtime)) || null;
  const ps = amPlayStats();
  const gpu = sysGpuName || (sysChipCache ? sysChipCache.split(" · ")[0] : "");
  const chip = (name: string, match: string) => `<button type="button" class="am-chip" data-am-chip="${esc(name)}" data-am-match="${esc(match)}">${esc(name)}</button>`;
  const nvChips = [
    chip("Vodka in Larp Based", "vodka"),
    chip("Larpcity in Larp Based", "larpcity|larp"),
    chip("Original CNF in Larp Based", "cnf"),
    chip("Gimzzy in Larp Based", "gimzzy"),
    chip("MiniXS", "minixs"),
  ].join("");
  const amdChips = [
    chip("Larpcity in Larp Based", "larpcity|larp"),
    chip("Larp-AMD in Larp Based", "larp-amd"),
    chip("MiniXS", "minixs"),
  ].join("");
  const lastTxt = ps.last ? new Date(ps.last).toLocaleDateString(getLang() === "ru" ? "ru-RU" : getLang() === "de" ? "de-DE" : getLang() === "es" ? "es-ES" : "en-US") : "—";
  const lastRunnerName = ps.runner ? amRunnerDisplayName(ps.runner.split(/[\\/]/).filter(Boolean).pop() || "") : (active ? active.name : "—");
  return `<section class="page am-page am-home-page" id="amHomePage">
    <div class="am-home-grid">
      <div class="am-home-main">
        <div class="am-hero">
          <video class="am-hero-vid" src="/media/trailer.mp4" autoplay muted loop playsinline preload="auto"></video>
          <div class="am-hero-shade"></div>
          <button class="am-hero-gear" id="amHeroGear" title="${esc(L("Настройки", "Settings", "Einstellungen", "Ajustes"))}">${amIcon("gear")}</button>
          <div class="am-hero-body">
            <span class="am-chip-gray">${esc(L("Ваш прогресс", "Your progress", "Dein Fortschritt", "Tu progreso"))}</span>
            <h1 class="am-hero-title">${esc(L("Quick Play", "Quick Play", "Quick Play", "Quick Play"))}</h1>
            <div class="am-hero-sub">${esc(L("Настройтесь один раз: выберите раннер и его настройки. После этого — только Проверить обновления, Собрать и Играть.", "Set up once: pick a runner and its settings. After that it is just Check Update, Build and Play.", "Einmal einrichten: Runner und Einstellungen wählen. Danach nur noch Update prüfen, bauen und spielen.", "Configura una vez: elige un runner y sus ajustes. Después solo actualizar, compilar y jugar."))}</div>
            <div class="am-hero-hint">${esc(L("Картинка игры появится здесь после быстрой настройки.", "The game picture will show here after the Quick Play setup.", "Das Spielbild erscheint hier nach dem Quick-Play-Setup.", "La imagen del juego aparecerá aquí después de la configuración rápida."))}</div>
            <button class="am-blue" id="amStartSetup">${esc(L("Начать настройку", "Start setup", "Setup starten", "Iniciar configuración"))}</button>
          </div>
        </div>
        <div class="am-rec">
          <div class="am-rec-head">${esc(L("Рекомендуемые раннеры", "Recommended Runners for now", "Empfohlene Runner", "Runners recomendados"))}</div>
          <div class="am-rec-row"><span class="am-dot green"></span><b>NVIDIA</b><div class="am-chips">${nvChips}</div></div>
          <div class="am-rec-row"><span class="am-dot red"></span><b>AMD</b><div class="am-chips">${amdChips}</div></div>
        </div>
        <div class="am-footer-note">${esc(L("Установите раннер, выберите настройки и запустите свою копию игры. Лаунчер бесплатный и всегда останется бесплатным.", "Install a runner, choose your settings and launch your own copy of the game. The Launcher is free and will always remain free.", "Installiere einen Runner, wähle deine Einstellungen und starte deine eigene Spielkopie. Der Launcher ist kostenlos und bleibt es immer.", "Instala un runner, elige tus ajustes y lanza tu propia copia del juego. El lanzador es gratis y siempre lo seguirá siendo."))}</div>
      </div>
      <aside class="am-home-side">
        <div class="am-card am-playtime">
          <div class="am-playtime-head"><h3>${esc(L("Время в игре", "Play time", "Spielzeit", "Tiempo de juego"))}</h3><span ${gpu ? `title="${esc(gpu)}"` : ""}>${esc(L("Всего", "In all", "Gesamt", "Total"))}: ${ps.totalMin} ${esc(L("мин", "min", "Min.", "min"))}</span></div>
          <div class="am-playtime-body">
            ${running ? `<div class="am-playtime-live"><i></i>${esc(t("state.running"))}</div>` : ""}
            <div class="am-pt-runner"><b>${esc(lastRunnerName)}</b><span>${ps.totalMin} ${esc(L("мин", "min", "Min.", "min"))} · ${esc(L("последний запуск", "Last played", "Zuletzt gespielt", "Última partida"))} ${esc(lastTxt)}</span></div>
          </div>
          <button class="am-darkbtn" id="amMeasurePerf">${esc(L("Замерить производительность", "Measure performance", "Leistung messen", "Medir rendimiento"))}</button>
        </div>
        <div class="am-card am-planned">
          <h3>${esc(L("Планы / будущие обновления", "Planned / Future Updates", "Geplante Updates", "Planes / próximas actualizaciones"))}</h3>
          <div class="am-plan"><span class="am-plan-ic">${amIcon("mods")}</span><p>${esc(L("В будущем будет добавлено больше раннеров.", "More runners will be added in the future.", "In Zukunft werden weitere Runner hinzugefügt.", "Se añadirán más runners en el futuro."))}</p></div>
          <div class="am-plan"><span class="am-plan-ic">${amIcon("info")}</span><p>${esc(L("Хотите новый язык в лаунчере? Напишите об этом в нашей Fluxer-команде — ссылка внизу слева.", "Want a new language in the launcher? Send your language request to our Fluxer community — link in the bottom left.", "Neue Sprache im Launcher? Schick uns deinen Wunsch über Fluxer — Link unten links.", "¿Quieres un nuevo idioma? Envía tu solicitud a nuestra comunidad de Fluxer — enlace abajo a la izquierda."))}</p></div>
          <div class="am-plan"><span class="am-plan-ic">${amIcon("logs")}</span><p>${esc(L("Раздел модов будет доработан, список модов — расширен.", "The Mods section will be improved and its mod list expanded.", "Der Mods-Bereich wird verbessert und die Mod-Liste erweitert.", "La sección de mods se mejorará y su lista se ampliará."))}</p></div>
        </div>
      </aside>
    </div>
  </section>`;
}

function bindAmericasHome() {
  const page = $("#amHomePage");
  if (!page) return;
  page.addEventListener("click", async (e: MouseEvent) => {
    const tgt = e.target as HTMLElement;
    if (tgt.closest("#amHeroGear") || tgt.closest("#amStartSetup")) { playCue("click"); await navigate("play"); return; }
    if (tgt.closest("#amMeasurePerf")) { playCue("click"); turboFlow(); return; }
    const chipBtn = tgt.closest("[data-am-chip]") as HTMLElement | null;
    if (chipBtn) {
      const label = chipBtn.dataset.amChip || "";
      const re = new RegExp(chipBtn.dataset.amMatch || "", "i");
      const found = dedupRunners(runners.filter((r) => r && r.kind !== "none")).find((r) => re.test(String(r.path || "")) || re.test(String(r.name || "")));
      if (found) { playCue("click"); await setRuntimeFromCard(String(found.path)); }
      else { playCue("warn"); toast(`${label} · ${L("не установлен на этом ПК", "is not installed on this PC", "ist auf diesem PC nicht installiert", "no está instalado en este PC")}`, "warn"); }
    }
  });
}

function renderPlayAmericas(): string {
  const entries = amRunnerList(amFamily);
  const real = dedupRunners(runners.filter((r) => r && r.kind !== "none"));
  let sel = entries.find((r) => r.id === amRunnerSel);
  if (!sel) sel = entries.find((r) => r.installed && sameRunnerPath(r.path, runtime));
  if (!sel) sel = entries.find((r) => r.installed);
  if (!sel) sel = entries[0];
  if (!sel) sel = { id: "ph:none", path: "", name: "Runner", sub: "", gpu: "any", installed: false, family: amFamily, desc: AM_PLACEHOLDER_DESC, kind: "" };
  const gpuLabel = sel.gpu === "nvidia" ? "NVIDIA Only" : sel.gpu === "amd" ? "AMD Only" : "All GPUs";
  const subText = amFamily === "darner" ? L("AMD Based", "AMD Based", "AMD-basiert", "Basado en AMD") : L("Larp Based", "Larp Based", "Larp-basiert", "Basado en Larp");
  const cardsHtml = entries.map((r) => `<button type="button" class="am-runner-card ${sel && sel.id === r.id ? "active" : ""}" data-am-runner="${esc(r.id)}">
      <span class="am-rc-logo">${esc((r.name[0] || "?").toUpperCase())}</span>
      <span class="am-rc-txt"><b>${esc(r.name)}</b>${r.sub ? `<em>${esc(r.sub)}</em>` : ""}</span>
      <span class="am-pill ${r.installed ? "in" : "out"}">${r.installed ? esc(L("Установлен", "Installed", "Installiert", "Instalado")) : esc(L("Не установлен", "Not installed", "Nicht installiert", "No instalado"))}</span>
    </button>`).join("");
  const desc = sel.installed
    ? `${sel.desc}`
    : sel.desc;
  const cmdHint = L("Введите команду (help, launch, settings, update, runtime)…", "Type a command (help, launch, settings, update, runtime)…", "Befehl eingeben (help, launch, settings, update, runtime)…", "Escribe un comando (help, launch, settings, update, runtime)…");
  return `<section class="page am-page am-play-page" id="amPlayPage">
    <div class="am-play-grid">
      <aside class="am-runner-list" id="amRunnerList">
        ${cardsHtml || `<div class="am-empty">${esc(L("Раннеры не найдены", "No runners found", "Keine Runner gefunden", "No se encontraron runners"))}</div>`}
      </aside>
      <div class="am-detail">
        <div class="am-detail-top">
          <div class="am-detail-title"><span class="am-detail-logo">${esc((sel.name[0] || "?").toUpperCase())}</span><h1>${esc(sel.name)}</h1></div>
          <div class="am-detail-badges"><span class="am-pill ghost">${esc(gpuLabel)}</span><span class="am-pill ${sel.installed ? "in" : "out"}">${sel.installed ? esc(L("Установлен", "Installed", "Installiert", "Instalado")) : esc(L("Не установлен", "Not installed", "Nicht installiert", "No instalado"))}</span></div>
        </div>
        <p class="am-detail-desc">${esc(desc)}</p>
        <div class="am-console-line">
          <span class="am-lbl">Console</span>
          <div class="am-seg"><button type="button" class="${profile.profile === "s" ? "on" : ""}" data-am-console="s">Series S</button><button type="button" class="${profile.profile === "x" ? "on" : ""}" data-am-console="x">Series X</button></div>
          <button type="button" class="am-link" data-am-goto="settings">Game Settings</button>
        </div>
        <button type="button" class="am-launch-game ${sel.installed ? "" : "disabled"}" id="amLaunchGame" ${sel.installed ? "" : "disabled"}>${running ? esc(L("Остановить игру", "Stop Game", "Spiel stoppen", "Detener juego")) : esc(L("Запустить игру", "Launch Game", "Spiel starten", "Iniciar juego"))}</button>
        <div class="am-block">
          <div class="am-block-h">Runtime</div>
          <div class="am-row"><button type="button" class="am-darkbtn" id="amRuntimeBtn">Runtime</button><span class="am-mut">${esc(subText)}</span></div>
        </div>
        <div class="am-block">
          <div class="am-block-h">${esc(L("Источник установки", "Install Source", "Installationsquelle", "Fuente de instalación"))}</div>
          <div class="am-row">
            <span class="am-gh">${amIcon("github")} GitHub</span>
            <button type="button" class="am-link" data-am-url="repo">${esc(L("Репозиторий", "Repository", "Repository", "Repositorio"))}</button>
            <button type="button" class="am-darkbtn" id="amCheckUpd">${esc(L("Проверить обновления", "Check for updates", "Nach Updates suchen", "Buscar actualizaciones"))}</button>
          </div>
        </div>
        <div class="am-row am-version-row">
          <span class="am-lbl">${esc(L("Версия эмулятора:", "Emulator version:", "Emulator-Version:", "Versión del emulador:"))}</span>
          <b>${sel.installed ? esc(L("установлен", "installed", "installiert", "instalado")) : esc(L("не установлен", "not installed", "nicht installiert", "no instalado"))}</b>
          <button type="button" class="am-link" data-am-url="repo">GitHub</button>
        </div>
        <div class="am-have">
          <div class="am-block-h">${esc(L("Уже есть?", "Already have it?", "Schon vorhanden?", "¿Ya lo tienes?"))}</div>
          <p class="am-mut">${esc(L("Если раннер уже есть на ПК, лаунчер может найти его сам или указать путь вручную.", "If you already have a runner, you can let the launcher find it or specify the path to it yourself.", "Wenn du bereits einen Runner hast, kann der Launcher ihn finden oder du gibst den Pfad selbst an.", "Si ya tienes un runner, el lanzador puede encontrarlo o puedes indicar la ruta manualmente."))}</p>
          <div class="am-have-btns">
            <button type="button" class="am-darkbtn" id="amFind">${esc(L("Найти за меня", "Find it for me", "Für mich finden", "Encontrar por mí"))}</button>
            <button type="button" class="am-darkbtn" id="amChoose">${esc(L("Выбрать папку", "Choose folder", "Ordner wählen", "Elegir carpeta"))}</button>
            <button type="button" class="am-darkbtn" id="amManage">${esc(L("Управление", "Manage", "Verwalten", "Gestionar"))}</button>
          </div>
        </div>
        <div class="am-warn">${esc(L("Перед использованием консоли скачайте игровой конфиг и необходимую прошивку для вашего поколения консоли.", "Before using console download the Game Config and the required firmware for your console generation.", "Lade vor der Konsolennutzung die Spielkonfiguration und die nötige Firmware für deine Konsolengeneration herunter.", "Antes de usar la consola descarga la configuración del juego y el firmware necesario para tu generación."))}</div>
        <div class="am-cmd">
          <span class="am-prompt">&#8250;</span>
          <input id="amCmdInput" autocomplete="off" spellcheck="false" placeholder="${esc(cmdHint)}" />
          <button type="button" class="am-blue am-cmd-send" id="amCmdSend">${esc(L("Отправить", "Send", "Senden", "Enviar"))}</button>
        </div>
      </div>
    </div>
  </section>`;
}

function bindPlayAmericas() {
  const root = $("#amPlayPage");
  if (!root) return;
  const entries = amRunnerList(amFamily);
  const real = dedupRunners(runners.filter((r) => r && r.kind !== "none"));
  root.addEventListener("click", async (e: MouseEvent) => {
    const tgt = e.target as HTMLElement;
    const card = tgt.closest("[data-am-runner]") as HTMLElement | null;
    if (card) { amRunnerSel = card.dataset.amRunner || ""; playCue("click"); paint(false); return; }
    const cons = tgt.closest("[data-am-console]") as HTMLElement | null;
    if (cons) { profile.profile = cons.dataset.amConsole === "x" ? "x" : "s"; playCue("click"); if (runtime) await saveProfileFlow(true); paint(false); return; }
    const goto = tgt.closest("[data-am-goto]") as HTMLElement | null;
    if (goto) { playCue("click"); await navigate(goto.dataset.amGoto || "settings"); return; }
    if (tgt.closest("[data-am-url='repo']")) { playCue("click"); openUrl("https://github.com/sunsetcomp/LarpX"); return; }
    if (tgt.closest("#amRuntimeBtn") || tgt.closest("#amManage")) { playCue("click"); await navigate("runners"); return; }
    if (tgt.closest("#amCheckUpd")) { playCue("click"); await checkUpdates(true); return; }
    if (tgt.closest("#amChoose")) { playCue("click"); addPortFlow(); return; }
    if (tgt.closest("#amFind")) {
      playCue("click");
      await refreshRunners(true);
      const n = dedupRunners(runners.filter((r) => r && r.kind !== "none")).length;
      toast(n ? L(`Найдено раннеров: ${n}`, `Runners found: ${n}`, `Runner gefunden: ${n}`, `Runners encontrados: ${n}`) : L("Раннеры не найдены", "No runners found", "Keine Runner gefunden", "No se encontraron runners"), n ? "ok" : "warn");
      paint(false);
      return;
    }
    if (tgt.closest("#amLaunchGame")) {
      const selId = root.querySelector(".am-runner-card.active")?.getAttribute("data-am-runner") || "";
      const sel = entries.find((r) => r.id === selId);
      if (!sel || !sel.installed) { playCue("warn"); toast(L("Этот раннер не установлен", "This runner is not installed", "Dieser Runner ist nicht installiert", "Este runner no está instalado"), "warn"); return; }
      playCue("click");
      if (sel.path && !sameRunnerPath(sel.path, runtime)) await setRuntimeFromCard(sel.path);
      await startOrStop();
      paint(false);
      return;
    }
  });
  const selId = root.querySelector(".am-runner-card.active")?.getAttribute("data-am-runner") || entries[0]?.id || "";
  const sel = entries.find((r) => r.id === selId) || entries[0];
  const runCmd = async () => {
    const inp = $("#amCmdInput") as HTMLInputElement | null;
    const raw = (inp?.value || "").trim();
    if (!raw) return;
    if (inp) inp.value = "";
    const cmd = raw.toLowerCase().split(/\s+/)[0];
    playCue("click");
    if (["launch", "play", "start", "играть"].includes(cmd)) {
      if (!sel || !sel.installed) { toast(L("Раннер не установлен", "Runner is not installed", "Runner ist nicht installiert", "Runner no instalado"), "warn"); return; }
      if (sel.path && !sameRunnerPath(sel.path, runtime)) await setRuntimeFromCard(sel.path);
      await startOrStop();
    } else if (cmd === "settings") { await navigate("settings"); }
    else if (cmd === "update") { await checkUpdates(true); }
    else if (["runtime", "runners"].includes(cmd)) { await navigate("runners"); }
    else if (cmd === "home") { await navigate("home"); }
    else if (cmd === "clear" && inp) { inp.value = ""; }
    else if (cmd === "help") { toast(L("Команды: help, launch, settings, update, runtime, home, clear", "Commands: help, launch, settings, update, runtime, home, clear", "Befehle: help, launch, settings, update, runtime, home, clear", "Comandos: help, launch, settings, update, runtime, home, clear"), "info"); }
    else { toast(L("Неизвестная команда. Введите help", "Unknown command. Type help", "Unbekannter Befehl. Gib help ein", "Comando desconocido. Escribe help"), "warn"); }
  };
  $("#amCmdSend")?.addEventListener("click", runCmd);
  $("#amCmdInput")?.addEventListener("keydown", (e: KeyboardEvent) => { if (e.key === "Enter") { e.preventDefault(); runCmd(); } });
  void real;
}

function renderHome(): string {
  if (isAmericasSkin()) return renderHomeAmericas();
  if (isVodkaSkin()) return renderHomeVodka();
  const allCards = dedupRunners(runners.filter((r) => r && r.kind !== "none"));
  const hasVodka = allCards.some((r) => /vodka/i.test(String(r.path)) && !/pivo/i.test(String(r.path)));
  const cards = allCards.filter((r) => !(hasVodka && /pivo/i.test(String(r.path))));
  const gpu = buildSysChip();
  const active = cards.find((r) => sameRunnerPath(r.path, runtime)) || null;
  const ai = active ? portInfo(active) : null;
  const stLabel = running ? t("state.running") : (gameState === "closed" ? t("state.closed") : t("state.ready"));
  const pr = profile;
  return `<section class="page home-page">
    <div class="home-layout">
      <aside class="card runner-rail">
        <div class="card-head"><h3>${esc(t("nav.runners"))}</h3><span class="rail-count">${cards.length}</span></div>
        ${cards.length === 0
          ? `<div class="card empty">${esc(t("no_runners"))}</div>`
          : `<div class="runner-list" id="runnerCards">${cards.map(runnerCard).join("")}</div>`}
        <button class="btn blue rail-add" id="btnAddPort">${esc(t("btn.add_port"))}</button>
      </aside>
      <div class="home-main">
        <div class="card home-hero">
          <div class="hero-top">
            <div class="chips">
              <span class="chip ${running ? "accent" : "ok"}">${esc(stLabel)}</span>
              <span class="chip accent">${esc(t("home.active", { n: cards.length }))}</span>
              <span class="chip" id="chipSys">${esc(gpu)}</span>
              <span class="chip ${gameDir ? "ok" : "warn"}">${esc(t(gameDir ? "home.game_found" : "home.game_missing"))}</span>
            </div>
          </div>
          <div class="hero-content">
            <div class="hero-info">
              <div class="hero-kicker">${esc(t("home.title"))}</div>
              <h1 class="hero-title">${esc(ai ? ai.title : t("runtime.none"))}</h1>
              <div class="hero-sub">${active ? esc(runnerKindLabel(active.kind || "larp")) : esc(t("no_runners"))}</div>
              <div class="hero-pills">
                <span class="hero-pill"><b>${pr.profile === "x" ? "Series X" : "Series S"}</b></span>
                <span class="hero-pill"><b>${esc(String(pr.fps || "60"))}</b> FPS</span>
                <span class="hero-pill"><b>${esc(String(pr.budget || "4200"))}</b> MB</span>
                <span class="hero-pill"><b>${esc(String(pr.upscaler || "dlss").toUpperCase())}</b> · ${esc(String(pr.mode || "quality"))}</span>
                <span class="hero-pill">FG <b>${esc(String(pr.fg || "2x"))}</b></span>
              </div>
              <div class="hero-actions">
                <button class="btn primary glow launch hero-launch" id="btnLaunchTop">${esc(running ? t("stop") : (runtimeKind === "vodka" ? t("open_vodka") : t("btn.start_game")))}</button>
                <button class="btn turbo glow2" id="btnTurbo" title="${esc(t("btn.turbo_hint"))}">${esc(t("btn.turbo"))}</button>
                <button class="btn ghost" id="btnGameFolder">${esc(t("btn.game_folder"))}</button>
                <button class="btn ${overlayVisible ? "primary" : "ghost"}" id="btnOverlayHome" data-overlay-btn>${esc(t(overlayVisible ? "ov.hide" : "ov.show"))}</button>
              </div>
            </div>
            <div class="hero-art" aria-hidden="true">
              <img src="/media/avatar.png" alt="" />
              <span>LarpX Next</span>
            </div>
          </div>
        </div>
        <div class="card log-card">
          <div class="card-head"><h3>${esc(t("log.title"))}</h3><button class="btn small" id="btnOpenLog">${esc(t("logs.open"))}</button></div>
          ${renderLogBox("homeLog")}
        </div>
        <div class="card links-card">
          <div class="card-head"><h3>${esc(t("links.title"))}</h3></div>
          <div class="links-row">
            <button class="btn link-btn dl5" id="btnDlss5" title="${esc(t("dl5.hint"))}"><span class="dl5-badge">DLSS</span><span class="dl5-num">5</span></button>
            <button class="btn link-btn" id="btnDlVodka">${esc(t("dl.vodka"))}</button>
            <button class="btn link-btn" id="btnDlLarp">${esc(t("dl.larp"))}</button>
            <button class="btn link-btn cyan" id="btnSaves">${esc(t("btn.saves"))}</button>
            <button class="btn link-btn cyan" id="btnPorts">${esc(t("btn.ports"))}</button>
            <button class="btn link-btn violet" id="btnMods">${esc(t("btn.mods"))}</button>
          </div>
        </div>
      </div>
    </div>
  </section>`;
}

function buildSysChip(): string {
  return sysChipCache || "";
}
let sysChipCache = "";
let sysGpuName = "";
let sysVramGb = 0;

function vkIcon(name: string): string {
  const p: Record<string, string> = {
    home: `<path d="M8 5.5v13l10-6.5z" fill="currentColor" stroke="none"/>`,
    runners: `<rect x="4" y="4" width="7" height="7" rx="1.6"/><rect x="13" y="4" width="7" height="7" rx="1.6"/><rect x="4" y="13" width="7" height="7" rx="1.6"/><rect x="13" y="13" width="7" height="7" rx="1.6"/>`,
    settings: `<line x1="4" y1="7" x2="20" y2="7"/><line x1="4" y1="12" x2="20" y2="12"/><line x1="4" y1="17" x2="20" y2="17"/><circle cx="9" cy="7" r="2.1" fill="currentColor"/><circle cx="15" cy="12" r="2.1" fill="currentColor"/><circle cx="8" cy="17" r="2.1" fill="currentColor"/>`,
    tools: `<path d="M4 7a2 2 0 0 1 2-2h4l2 2h6a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z"/>`,
    tweaks: `<path d="M12 3l7 3v5c0 4.4-3 7.9-7 10-4-2.1-7-5.6-7-10V6z"/><path d="M9 12l2 2 4-4"/>`,
    chat: `<rect x="3" y="4" width="18" height="16" rx="2.2"/><path d="M7 9l3 3-3 3"/><line x1="12" y1="15" x2="17" y2="15"/>`,
    uchat: `<circle cx="9" cy="8" r="3"/><path d="M3 20c0-3.3 2.7-6 6-6s6 2.7 6 6"/><circle cx="17" cy="9" r="2.2"/><path d="M16 14c2.8 0 5 2.2 5 5"/>`,
    news: `<rect x="4" y="5" width="16" height="14" rx="2.2"/><line x1="8" y1="9" x2="16" y2="9"/><line x1="8" y1="13" x2="16" y2="13"/><line x1="8" y1="17" x2="13" y2="17"/>`,
    stats: `<line x1="6" y1="20" x2="6" y2="12"/><line x1="12" y1="20" x2="12" y2="6"/><line x1="18" y1="20" x2="18" y2="10"/>`,
    logs: `<line x1="5" y1="7" x2="19" y2="7"/><line x1="5" y1="12" x2="19" y2="12"/><line x1="5" y1="17" x2="14" y2="17"/>`,
  };
  return `<svg viewBox="0 0 24 24" width="23" height="23" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p[name] || p.home}</svg>`;
}

let vkUpdateHidden = false;

function renderHomeVodka(): string {
  const allCards = dedupRunners(runners.filter((r) => r && r.kind !== "none"));
  const hasVodka = allCards.some((r) => /vodka/i.test(String(r.path)) && !/pivo/i.test(String(r.path)));
  const cards = allCards.filter((r) => !(hasVodka && /pivo/i.test(String(r.path))));
  const active = cards.find((r) => sameRunnerPath(r.path, runtime)) || null;
  const pr = profile;
  const presets: Record<string, Any> = {
    speed: { fps: "60", budget: 2200, upscaler: "dlss", mode: "performance", fg: "2x", gen: "dlss", reflex: "boost", tex: "2 levels down" },
    balance: { fps: "40", budget: 3000, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "1 level down" },
    quality: { fps: "60", budget: 5000, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "full" },
  };
  const curPreset = Object.keys(presets).find((k) => ["fps", "budget", "upscaler", "mode", "tex"].every((f) => String(pr[f]) === String(presets[k][f]))) || "";
  const presetLabel = curPreset === "speed" ? L("Производительность", "Performance", "Leistung", "Rendimiento")
    : curPreset === "quality" ? L("Качество", "Quality", "Qualität", "Calidad")
    : curPreset === "balance" ? L("Баланс", "Balanced", "Ausgewogen", "Equilibrado")
    : L("Свой вариант", "Custom", "Benutzerdefiniert", "Personalizado");
  const gpuName = sysGpuName || (sysChipCache ? sysChipCache.split(" · ")[0] : "GPU");
  const vramText = sysVramGb > 0 ? `${sysVramGb.toFixed(1).replace(".", ",")} ${L("ГиБ", "GiB", "GiB", "GiB")}` : "—";
  const gpuLine = `${gpuName} · ${L("видеопамять", "VRAM", "VRAM", "VRAM")}: ${vramText}`;
  const shaderOk = shaderData.length > 0;
  const dots = [
    { ok: !!gameDir, label: L("Папка игры", "Game folder", "Spielordner", "Carpeta del juego") },
    { ok: runtimeKind !== "none", label: L("Компоненты проверены", "Components verified", "Komponenten geprüft", "Componentes verificados") },
    { ok: shaderOk, label: shaderOk ? L("Шейдеры · Проверены", "Shaders · Verified", "Shader · Geprüft", "Shaders · Verificados") : L("Шейдеры · Не проверены", "Shaders · Not verified", "Shader · Nicht geprüft", "Shaders · Sin verificar") },
    { ok: true, label: `${L("Рекомендации для ПК", "PC recommendations", "PC-Empfehlungen", "Recomendaciones para PC")} · 0` },
  ].map((d) => `<span class="vk-st ${d.ok ? "ok" : "warn"}"><i></i>${esc(d.label)}</span>`).join("");
  const chip = (field: string, opts: [string, string][]) => `<div class="vk-seg">${opts.map(([v, l]) => `<button type="button" class="${String(pr[field] ?? "") === v ? "on" : ""}" data-vk-set="${field}" data-vk-val="${esc(v)}">${esc(l)}</button>`).join("")}</div>`;
  const row = (title: string, desc: string, ctrl: string) => `<div class="vk-row"><div class="vk-row-l"><div class="vk-row-t">${esc(title)}</div>${desc ? `<div class="vk-row-d">${esc(desc)}</div>` : ""}</div><div class="vk-row-r">${ctrl}</div></div>`;
  const resOpts = ["default", "1280x720", "1920x1080", "2560x1440", "3840x2160"];
  const curRes = String(pr.res || "default");
  if (!resOpts.includes(curRes)) resOpts.push(curRes);
  const resSel = `<select class="vk-select" data-vk-field="res">${resOpts.map((r) => `<option value="${esc(r)}" ${curRes === r ? "selected" : ""}>${esc(r === "default" ? L("По умолчанию", "Default", "Standard", "Predeterminado") : r)}</option>`).join("")}</select>`;
  const modeOpts: [string, string][] = [["native", "Native"], ["quality", "Quality"], ["balanced", "Balanced"], ["performance", "Performance"]];
  const upVals: [string, string][] = [["dlss", "DLSS"], ["fsr", "FSR"], ["xess", "XeSS"], ["taau", "TAAU"]];
  const curUp = upVals.some(([v]) => v === String(pr.upscaler || "")) ? String(pr.upscaler) : "dlss";
  const upRow = `<div class="vk-row vk-row-top"><div class="vk-row-l"><div class="vk-row-t">${esc(L("Апскейлер", "Upscaler", "Upscaler", "Upscaler"))}</div><div class="vk-row-d">${esc(L("Апскейлер", "Upscaler", "Upscaler", "Upscaler"))}</div></div><div class="vk-row-r vk-row-col"><div class="vk-seg">${upVals.map(([v, l]) => `<button type="button" class="${curUp === v ? "on" : ""}" data-vk-set="upscaler" data-vk-val="${v}">${esc(l)}</button>`).join("")}</div></div></div>
    <div class="vk-row vk-row-sub"><div class="vk-row-r vk-row-col"><select class="vk-select" data-vk-field="mode">${modeOpts.map(([v, l]) => `<option value="${v}" ${String(pr.mode || "quality") === v ? "selected" : ""}>${l}</option>`).join("")}</select></div></div>`;
  const texOpts: [string, string][] = [["full", L("Полные", "Full", "Voll", "Completa")], ["1 level down", L("На уровень ниже", "1 level down", "1 Stufe niedriger", "1 nivel menos")], ["2 levels down", L("На 2 уровня ниже", "2 levels down", "2 Stufen niedriger", "2 niveles menos")]];
  const ports = cards.map((r) => {
    const act = sameRunnerPath(r.path, runtime);
    return `<button type="button" class="vk-port ${act ? "on" : ""}" data-vk-runner="${esc(r.path)}" title="${esc(r.path)}">${esc(portInfo(r).title)}</button>`;
  }).join("");
  const banner = updateInfo.has && !vkUpdateHidden ? `<div class="vk-update">
      <span class="vk-update-ic">&#8681;</span>
      <div class="vk-update-txt"><b>${esc(L("Доступна версия LarpX", "LarpX update available", "LarpX-Update verfügbar", "Actualización de LarpX disponible"))} ${esc(String(updateInfo.latest || "").replace(/^v/, ""))}</b><span>${esc(String(updateInfo.body || "").replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim().slice(0, 120))}</span></div>
      <button type="button" class="vk-later" data-vk-dismiss="1">${esc(L("Позже", "Later", "Später", "Después"))}</button>
      <button type="button" class="vk-update-go" id="vkUpdateGo">${esc(L("Обновить", "Update", "Aktualisieren", "Actualizar"))}</button>
    </div>` : "";
  return `<section class="page vk-page" id="vkHomePage">
    <div class="vk-head-row"><h1 class="vk-h1">${esc(L("Играть", "Play", "Spielen", "Jugar"))}</h1><div class="vk-ports">${ports}</div></div>
    <div class="vk-gpu">${esc(gpuLine)}</div>
    <div class="vk-status-row">${dots}</div>
    ${banner}
    <div class="vk-sec-head"><span class="vk-sec">${esc(L("ГРАФИКА", "GRAPHICS", "GRAFIK", "GRÁFICOS"))}</span><button type="button" class="vk-link" data-vk-goto="settings">${esc(L("Все настройки", "All settings", "Alle Einstellungen", "Todos los ajustes"))} &#8594;</button></div>
    <div class="vk-rows">
      ${row(L("Профиль", "Profile", "Profil", "Perfil"), presetLabel, `<div class="vk-seg">${[["speed", L("Производительность", "Performance", "Leistung", "Rendimiento")], ["balance", L("Баланс", "Balanced", "Ausgewogen", "Equilibrado")], ["quality", L("Качество", "Quality", "Qualität", "Calidad")]].map(([v, l]) => `<button type="button" class="${curPreset === v ? "on" : ""}" data-vk-preset="${v}">${esc(l)}</button>`).join("")}</div>`)}
      ${row(L("Профиль консоли", "Console profile", "Konsolenprofil", "Perfil de consola"), L("Series S требует меньше видеопамяти. Series X показывает больше деталей.", "Series S uses less VRAM. Series X shows more detail.", "Series S braucht weniger VRAM. Series X zeigt mehr Details.", "Series S usa menos VRAM. Series X muestra más detalle."), chip("profile", [["s", "Series S"], ["x", "Series X"]]))}
      ${row(L("Разрешение", "Resolution", "Auflösung", "Resolución"), "", resSel)}
      ${upRow}
      ${row(L("Текстуры", "Textures", "Texturen", "Texturas"), "", `<select class="vk-select" data-vk-field="tex">${texOpts.map(([v, l]) => `<option value="${v}" ${String(pr.tex || "full") === v ? "selected" : ""}>${l}</option>`).join("")}</select>`)}
      ${row(L("Генерация кадров", "Frame generation", "Framegenerierung", "Generación de fotogramas"), "DLSS Frame Generation", `<div class="vk-seg">${[["off", "Off"], ["2x", "2x"], ["3x", "3x"], ["4x", "4x"]].map(([v, l]) => `<button type="button" class="${String(pr.fg || "2x") === v ? "on" : ""}" data-vk-set="fg" data-vk-val="${v}">${l}</button>`).join("")}</div>`)}
      ${row("Reflex", "NVIDIA Reflex", `<select class="vk-select" data-vk-field="reflex">${[["off", "Off"], ["on", "On"], ["boost", "Boost"]].map(([v, l]) => `<option value="${v}" ${String(pr.reflex || "boost") === v ? "selected" : ""}>${l}</option>`).join("")}</select>`)}
      ${row(L("Лимит кадров", "Frame rate", "Bildrate", "Fotogramas"), L("Плавность и нагрузка на систему", "Smoothness and system load", "Flüssigkeit und Systemlast", "Suavidad y carga del sistema"), chip("fps", [["30", "30"], ["40", "40"], ["60", "60"]]))}
      ${row(L("Порт и запуск", "Port & launch", "Port & Start", "Puerto e inicio"), active ? `${runnerKindLabel(active.kind || "larp")} · ${runtime}` : L("Раннер не выбран", "No runner selected", "Kein Runner gewählt", "Runner no seleccionado"), `<button type="button" class="vk-select vk-add-port" data-vk-goto="runners">${esc(L("Выбрать порт", "Choose port", "Port wählen", "Elegir puerto"))}</button>`)}
    </div>
    <div class="vk-reco">
      <span class="vk-reco-ic">&#9733;</span>
      <div class="vk-reco-txt"><b>${esc(L("Рекомендации для вашего ПК: 0", "PC recommendations: 0", "PC-Empfehlungen: 0", "Recomendaciones para tu PC: 0"))}</b><span>${esc(L("LarpX проверит настройки графики и подскажет, что изменить — как в VODKA.", "LarpX checks your graphics settings and suggests what to change — like VODKA.", "LarpX prüft die Grafikeinstellungen und schlägt Änderungen vor — wie VODKA.", "LarpX revisa tus ajustes gráficos y sugiere cambios — como VODKA."))}</span></div>
    </div>
  </section>`;
}

function bindVodkaHome() {
  const page = $("#vkHomePage");
  if (!page) return;
  page.addEventListener("click", async (e: MouseEvent) => {
    const tgt = e.target as HTMLElement;
    const runner = tgt.closest("[data-vk-runner]") as HTMLElement | null;
    if (runner && runner.dataset.vkRunner) { await setRuntimeFromCard(runner.dataset.vkRunner); return; }
    const presetBtn = tgt.closest("[data-vk-preset]") as HTMLElement | null;
    if (presetBtn) {
      const sets: Record<string, Any> = {
        speed: { fps: "60", budget: 2200, upscaler: "dlss", mode: "performance", fg: "2x", gen: "dlss", reflex: "boost", tex: "2 levels down" },
        balance: { fps: "40", budget: 3000, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "1 level down" },
        quality: { fps: "60", budget: 5000, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "full" },
      };
      const key = presetBtn.dataset.vkPreset || "";
      if (sets[key]) {
        Object.assign(profile, sets[key]);
        await saveProfileFlow(true);
        telemetryEvent("autotune", runtimeKind || "none", key);
        playCue("ok");
        paint(false);
      }
      return;
    }
    const setBtn = tgt.closest("[data-vk-set]") as HTMLElement | null;
    if (setBtn) {
      const f = setBtn.dataset.vkSet || "";
      profile[f] = setBtn.dataset.vkVal || "";
      playCue("click");
      if (runtime) await saveProfileFlow(true);
      paint(false);
      return;
    }
    const goto = tgt.closest("[data-vk-goto]") as HTMLElement | null;
    if (goto) { playCue("click"); navigate(goto.dataset.vkGoto || "settings", goto.dataset.vkGoto === "settings" ? "look" : undefined); return; }
    if (tgt.closest("[data-vk-dismiss]")) { vkUpdateHidden = true; paint(false); return; }
    if (tgt.closest("#vkUpdateGo")) { playCue("click"); showUpdateModal(); return; }
  });
  page.querySelectorAll<HTMLSelectElement>("select[data-vk-field]").forEach((sel) => {
    sel.addEventListener("change", async () => {
      profile[sel.dataset.vkField || ""] = sel.value;
      playCue("click");
      if (runtime) await saveProfileFlow(true);
      paint(false);
    });
  });
}

function bindHome() {
  $("#btnLaunchTop")?.addEventListener("click", startOrStop);
  $("#runnerCards")?.addEventListener("click", async (e: MouseEvent) => {
    const card = (e.target as HTMLElement).closest(".runner-card") as HTMLElement | null;
    if (!card || !card.dataset.path) return;
    setRuntimeFromCard(card.dataset.path);
  });
  $("#btnAddPort")?.addEventListener("click", addPortFlow);
  $("#btnGameFolder")?.addEventListener("click", pickGameFolder);
  $("#btnOverlayHome")?.addEventListener("click", () => toggleOverlay());
  $("#btnOpenLog")?.addEventListener("click", () => openFolder(runtime ? runtime + "\\logs" : ""));
  $("#btnTurbo")?.addEventListener("click", turboFlow);
  $("#btnDlss5")?.addEventListener("click", () => openUrl(URL_DLSS5));
  $("#btnDlVodka")?.addEventListener("click", () => openUrl(URL_VODKA));
  $("#btnDlLarp")?.addEventListener("click", () => openUrl(URL_VODKA));
  $("#btnPorts")?.addEventListener("click", () => openUrl(URL_BUILDWATCH));
  $("#btnMods")?.addEventListener("click", () => openUrl(URL_MODS));
  $("#btnSaves")?.addEventListener("click", savesFlow);
  if (isVodkaSkin()) bindVodkaHome();
  if (isAmericasSkin()) bindAmericasHome();
}

async function setRuntimeFromCard(path: string) {
  try {
    const res = await invite("set_runtime_cmd", { path });
    if (res.ok) {
      runtime = path;
      runtimeKind = res.kind;
      if (res.profile) profile = { ...profile, ...res.profile };
      playCue("click");
      if (page === "home") paint(false); else paint(false);
      toast(t("t.port_added", { n: path.split(/[\\/]/).pop() || path }), "ok");
    } else {
      toast(t("t.not_runner"), "warn");
    }
  } catch (e) { toast(String(e), "error"); }
}

async function addPortFlow() {
  try {
    const sel = await openDialog({ directory: true, multiple: false, title: t("btn.add_port") });
    if (!sel || Array.isArray(sel)) return;
    const res = await invite("add_runner_folder", { folder: sel });
    if (res.ok) {
      if (res.kind === "runtime") {
        runtime = res.path;
        runtimeKind = res.runner_kind || "larp";
        await refreshRunners(false);
        toast(t("t.port_added", { n: res.name || res.path }), "ok");
      } else {
        gameDir = res.path;
        toast(t("t.game_dir_set", { p: res.path }), "ok");
      }
      playCue("ok");
      if (page === "home") paint(false);
    } else {
      toast(t("t.not_runner"), "warn");
      playCue("warn");
    }
  } catch (e) { toast(String(e), "error"); }
}

async function pickGameFolder() {
  try {
    const sel = await openDialog({ directory: true, multiple: false, title: t("btn.game_folder") });
    if (!sel || Array.isArray(sel)) return;
    const res = await invite("add_runner_folder", { folder: sel });
    if (res.ok && res.kind === "game") {
      gameDir = res.path;
      toast(t("t.game_dir_set", { p: res.path }), "ok");
      playCue("ok");
      if (page === "home") paint(false);
    } else if (res.ok && res.kind === "runtime") {
      // picked a runner folder: treat its parent Game if exists
      const maybeGame = String(res.path).replace(/[\\/][^\\/]+$/, "\\Game");
      const res2 = await invite("add_runner_folder", { folder: maybeGame });
      if (res2.ok && res2.kind === "game") {
        gameDir = res2.path;
        toast(t("t.game_dir_set", { p: res2.path }), "ok");
        if (page === "home") paint(false);
      } else {
        toast(t("t.not_runner"), "warn");
      }
    } else {
      toast(t("no_game"), "warn");
    }
  } catch (e) { toast(String(e), "error"); }
}

async function turboFlow() {
  if (busy) return;
  busy = true;
  try {
    let cands: Any[] = [];
    try { cands = (await invite("vram_candidates")).items || []; } catch { /* ignore */ }
    let closeApps = false;
    if (cands.length > 0) {
      const list = cands.slice(0, 6).map((c) => `${c.name} (${c.mb} MB)`).join(", ");
      const ok = await confirmModal(t("t.turbo_confirm", { l: list }));
      if (!ok) { busy = false; return; }
      closeApps = true;
    }
    const res = await invite("turbo_cmd", { gameDir, closeApps });
    if (res && res.ok) {
      if (res.profile) { profile = { ...profile, ...res.profile }; profile.profile = "s"; }
      const labels: string[] = [];
      for (const a of res.actions || []) {
        if (a === "preset") labels.push(t("t.turbo_preset"));
        else if (a.startsWith("tweaks:")) labels.push(t("t.turbo_tweaks", { t: a.slice(7) }));
        else if (a === "vodka_rt") labels.push(t("t.turbo_vodka"));
        else if (a.startsWith("apps:")) labels.push(t("t.turbo_apps", { n: a.slice(5) }));
        else if (a === "priority") labels.push(t("t.turbo_prio"));
      }
      toast(t("t.turbo_done", { a: labels.join("; ") }), "ok");
      playCue("ok");
      if (page === "home") paint(false);
    }
  } catch (e) {
    toast(String(e), "error");
    playCue("error");
  }
  busy = false;
}

async function savesFlow() {
  if (busy) return;
  busy = true;
  toast(t("t.saves_wait"), "info");
  try {
    const res = await invite("saves_install");
    if (res.ok) { toast(t("t.saves_done"), "ok"); playCue("ok"); }
    else {
      const err = res.error === "no_data" ? t("int.folder") : res.error;
      toast(t("t.saves_err", { e: err }), "error");
      playCue("error");
    }
  } catch (e) { toast(t("t.saves_err", { e: String(e) }), "error"); }
  busy = false;
}

async function openFolder(path: string) {
  try { await invite("open_folder", { path: path || "" }); } catch { /* ignore */ }
}

// ---------- RUNNERS ----------
function renderRunners(): string {
  const list = dedupRunners(runners.filter((r) => r && r.kind !== "none"));
  return `<section class="page">
    <div class="page-head">
      <div>
        <h1 class="page-title">${esc(t("nav.runners"))}</h1>
        <div class="page-sub">${esc(t("runners.hint"))}</div>
      </div>
      <div class="head-actions">
        <button class="btn ghost" id="btnDeepScan">${esc(t("deep_scan"))}</button>
        <button class="btn ghost" id="btnRescan">${esc(t("refresh"))}</button>
      </div>
    </div>
    <div class="chips">
      <span class="chip ${runtime ? "ok" : "warn"}">${esc(runtime ? runtime + " · " + kindText(runtimeKind) : t("runtime.none"))}</span>
    </div>
    ${list.length === 0 ? `<div class="card empty">${esc(t("nothing_found"))}</div>` : `<div class="runners-list">${list.map((r) => {
      const active = sameRunnerPath(r.path, runtime);
      return `<div class="runner-row ${active ? "active" : ""}">
        <img class="rr-avatar" src="${esc(portAvatar(r))}" alt="" draggable="false" />
        <div class="rr-main">
          <div class="rr-name">${esc(r.name)} ${active ? `<span class="rc-badge">${esc(t("active_badge"))}</span>` : ""}</div>
          <div class="rr-kind">${esc(runnerKindLabel(r.kind))}</div>
          <div class="rr-path">${esc(r.path)}</div>
        </div>
        <button class="btn ${active ? "ghost" : "primary"}" data-use="${esc(r.path)}" ${active ? "disabled" : ""}>${esc(t("set_active"))}</button>
      </div>`;
    }).join("")}</div>`}
  </section>`;
}

function bindRunners() {
  $("#btnDeepScan")?.addEventListener("click", async () => {
    $("#btnDeepScan")!.setAttribute("disabled", "1");
    toast(t("st.loading"), "info");
    await refreshRunners(true);
    paint(false);
  });
  $("#btnRescan")?.addEventListener("click", async () => {
    await refreshRunners(false);
    paint(false);
  });
  document.querySelectorAll<HTMLElement>("[data-use]").forEach((b) => {
    b.addEventListener("click", async () => {
      if (b.dataset.use) await setRuntimeFromCard(b.dataset.use);
      paint(false);
    });
  });
}

// ---------- SETTINGS ----------
function seg(field: string, value: string, opts: [string, string][]): string {
  return `<div class="seg" data-field="${field}">${opts.map(([v, label]) =>
    `<button type="button" data-val="${esc(v)}" class="${value === v ? "on" : ""}">${esc(label)}</button>`).join("")}</div>`;
}

function extraDefs(): { field: string; label: string; opts: [string, string][] }[] {
  const q: [string, string][] = [["low", t("opt.low")], ["medium", t("opt.medium")], ["high", t("opt.high")], ["ultra", t("opt.ultra")]];
  const q3: [string, string][] = q.slice(0, 3);
  return [
    { field: "gfx_preset", label: "set.x.gfx", opts: [["0", t("opt.low")], ["1", t("opt.medium")], ["2", t("opt.high")], ["3", t("opt.ultra")]] },
    { field: "dir_shadow", label: "set.x.dir", opts: q },
    { field: "gi", label: "set.x.gi", opts: q },
    { field: "lighting", label: "set.x.lighting", opts: q },
    { field: "local_shadow", label: "set.x.local_shadow", opts: q },
    { field: "reflection", label: "set.x.reflection", opts: q },
    { field: "particle", label: "set.x.particle", opts: q },
    { field: "volumetrics", label: "set.x.volumetrics", opts: q },
    { field: "water", label: "set.x.water", opts: q },
    { field: "mirror", label: "set.x.mirror", opts: q },
    { field: "bvh", label: "set.x.bvh", opts: q },
    { field: "texture_q", label: "set.x.tex", opts: q },
    { field: "hair", label: "set.x.hair", opts: q3 },
    { field: "lod_bias", label: "set.x.lod", opts: [["0", "0"], ["1", "1"]] },
    { field: "hd_count", label: "set.x.hd", opts: [["0", "0"], ["4", "4"], ["8", "8"]] },
    { field: "first_person", label: "set.x.fpv", opts: [["off", t("opt.off")], ["on", t("opt.on")]] },
    { field: "sharpening", label: "set.x.sharp", opts: [["0", "0"], ["1", "1"], ["2", "2"], ["3", "3"]] },
  ];
}

function folderEntries(): { key: string; path: string }[] {
  const list = runners.filter((r) => r && r.kind !== "none");
  const find = (re: RegExp, not?: RegExp) => {
    const hit = list.find((r) => {
      const hay = String(r.path || "") + " " + String(r.name || "");
      return re.test(hay) && (!not || !not.test(hay));
    });
    return hit ? String(hit.path || "") : "";
  };
  const larp = find(/larp/i, /cnf/i) || (runtimeKind === "larp" ? runtime : "");
  return [
    { key: "folder.game", path: gameDir || "" },
    { key: "folder.larp", path: larp },
    { key: "folder.cnf", path: find(/cnf/i) },
    { key: "folder.vodka", path: find(/vodka/i) },
  ];
}

function folderRowsHtml(): string {
  const rows = folderEntries().map((e) => {
    const has = !!e.path;
    return `<div class="folder-row ${has ? "" : "miss"}">
      <div class="folder-info">
        <div class="folder-name">${esc(t(e.key))}</div>
        <div class="folder-path" title="${esc(e.path)}">${esc(has ? e.path : t("folder.missing"))}</div>
      </div>
      <button class="btn small ${has ? "primary" : "ghost"}" data-open-folder="${esc(e.path)}" ${has ? "" : "disabled"}>${esc(t("btn.open_folder"))}</button>
    </div>`;
  }).join("");
  const dataRow = `<div class="folder-row">
      <div class="folder-info">
        <div class="folder-name">${esc(t("folder.data"))}</div>
        <div class="folder-path">ui.json · tweaks.json · logs</div>
      </div>
      <button class="btn small ghost" id="btnOpenDataFolder">${esc(t("btn.open_folder"))}</button>
    </div>`;
  return rows + dataRow;
}

let settingsSection = "game";
function renderSettings(): string {
  const pr = profile;
  const ex = (pr.extra && typeof pr.extra === "object") ? pr.extra : {};
  const fpsOpts: [string, string][] = [["30", "30"], ["40", "40"], ["60", "60"]];
  const upOpts: [string, string][] = [["dlss", "DLSS"], ["fsr", "FSR"], ["off", "Off"]];
  const modeOpts: [string, string][] = [["native", "Native"], ["quality", "Quality"], ["balanced", "Balanced"], ["performance", "Performance"]];
  const fgOpts: [string, string][] = [["off", "Off"], ["2x", "2x"], ["3x", "3x"], ["4x", "4x"]];
  const refOpts: [string, string][] = [["off", "Off"], ["on", "On"], ["boost", "Boost"]];
  const texOpts: [string, string][] = [["full", t("tex.full")], ["1 level down", t("tex.1")], ["2 levels down", t("tex.2")]];
  const themes: [string, string][] = [["vice", t("theme.vice")], ["ember", t("theme.ember")], ["violet", t("theme.violet")], ["ice", t("theme.ice")], ["custom", t("theme.custom")]];
  const curTheme = cfg.theme || "vice";
  const curLang = getLang();
  const vkTabs: [string, string][] = [
    ["game", L("Профиль игры", "Game profile", "Spielprofil", "Perfil de juego")],
    ["quick", L("Быстрые пресеты", "Quick presets", "Schnellprofile", "Ajustes rápidos")],
    ["look", L("Интерфейс", "Interface", "Oberfläche", "Interfaz")],
    ["folders", L("Папки", "Folders", "Ordner", "Carpetas")],
    ["extra", L("Дополнительно", "Extra settings", "Erweiterte Einstellungen", "Ajustes extra")],
  ];
  const tabsHtml = isVodkaSkin()
    ? vkTabs.map(([id, label]) => `<button type="button" class="settings-tab ${settingsSection === id ? "active" : ""}" data-settings-tab="${id}"><span>${esc(label)}</span></button>`).join("")
    : `<button type="button" class="settings-tab ${settingsSection === "game" ? "active" : ""}" data-settings-tab="game"><span class="settings-tab-ic">🎮</span><span>${esc(L("Game profile", "Game profile", "Spielprofil", "Perfil de juego"))}</span></button>
       <button type="button" class="settings-tab ${settingsSection === "quick" ? "active" : ""}" data-settings-tab="quick"><span class="settings-tab-ic">⚡</span><span>${esc(L("Quick presets", "Quick presets", "Schnellprofile", "Ajustes rápidos"))}</span></button>
       <button type="button" class="settings-tab ${settingsSection === "look" ? "active" : ""}" data-settings-tab="look"><span class="settings-tab-ic">🎨</span><span>${esc(L("Interface", "Interface", "Oberfläche", "Interfaz"))}</span></button>
       <button type="button" class="settings-tab ${settingsSection === "folders" ? "active" : ""}" data-settings-tab="folders"><span class="settings-tab-ic">📁</span><span>${esc(L("Folders", "Folders", "Ordner", "Carpetas"))}</span></button>
       <button type="button" class="settings-tab ${settingsSection === "extra" ? "active" : ""}" data-settings-tab="extra"><span class="settings-tab-ic">⚙</span><span>${esc(L("Extra settings", "Extra settings", "Erweiterte Einstellungen", "Ajustes extra"))}</span></button>`;
  const gameCard = `<div class="card">
        <div class="card-head"><h3>${esc(t("set.profile"))}</h3></div>
        ${seg("profile", pr.profile, [["s", "Series S"], ["x", "Series X"]])}
        <div class="field"><label>${esc(t("set.fps"))}</label>${seg("fps", pr.fps, fpsOpts)}</div>
        <div class="field"><label>${esc(t("set.budget"))}</label>
          <div class="range-row"><input type="range" id="budgetRange" min="1500" max="8000" step="100" value="${esc(pr.budget)}" /><span class="range-val" id="budgetVal">${esc(pr.budget)}</span></div>
          <div class="hint">${esc(t("set.budget_hint"))}</div>
        </div>
        <div class="field"><label>${esc(t("set.upscaler"))}</label>${seg("upscaler", pr.upscaler, upOpts)}</div>
        <div class="field"><label>${esc(t("set.mode"))}</label>${seg("mode", pr.mode, modeOpts)}</div>
        <div class="field"><label>${esc(t("set.fg"))}</label>${seg("fg", pr.fg, fgOpts)}</div>
        <div class="field"><label>${esc(t("set.reflex"))}</label>${seg("reflex", pr.reflex, refOpts)}</div>
        <div class="field"><label>${esc(t("set.tex"))}</label>${seg("tex", pr.tex, texOpts)}</div>
        <div class="field"><label>${esc(t("set.res"))}</label><input class="input" id="resInput" value="${esc(pr.res)}" placeholder="default" /></div>
        <div class="row-end"><button class="btn primary glow" id="btnSaveProfile">${esc(t("btn.apply_profile"))}</button></div>
      </div>`;
  const quickCard = `<div class="card">
          <div class="card-head"><h3>${esc(t("quick.title"))}</h3></div>
          <div class="quick-list">
            <button class="qbtn" data-q="speed"><b>${esc(t("quick.max"))}</b><span>60 fps · 2200 MB · DLSS performance · −2</span></button>
            <button class="qbtn" data-q="balance"><b>${esc(t("quick.bal"))}</b><span>40 fps · 3000 MB · DLSS quality · −1</span></button>
            <button class="qbtn" data-q="quality"><b>${esc(t("quick.qual"))}</b><span>60 fps · 5000 MB · DLSS quality · full</span></button>
          </div>
          <div class="row-btns" style="margin-top:12px">
            <button class="btn primary glow" id="btnAutoTune" title="${esc(L("Подберёт пресет по видеокарте и оперативной памяти", "Picks a preset from your GPU and RAM", "Wählt ein Preset anhand von GPU und RAM", "Elige un preset según tu GPU y RAM"))}">⚡ ${esc(L("Автопилот настроек", "Auto-tune settings", "Auto-Tuning", "Ajuste automático"))}</button>
          </div>
          <div class="hint" id="autoTuneHint" style="margin-top:8px">${esc(lastAutoTuneHint || "")}</div>
          <div class="hint" style="margin-top:6px">${esc(t("profile.note"))}</div>
        </div>`;
  const curSkin = currentSkin();
  const lookCard = `<div class="card behavior-card">
          <div class="card-head"><h3>${esc(isVodkaSkin() ? L("Интерфейс и поведение", "Interface & behavior", "Oberfläche & Verhalten", "Interfaz y comportamiento") : t("set.behavior"))}</h3></div>
          <div class="field"><label>${esc(L("Дизайн интерфейса", "Interface design", "Oberflächendesign", "Diseño de interfaz"))}</label>
            <div class="seg" id="segSkin">
              <button type="button" data-skin-val="larpx" class="${curSkin === "larpx" ? "on" : ""}">LarpX</button>
              <button type="button" data-skin-val="vodka" class="${curSkin === "vodka" ? "on" : ""}">VODKA</button>
              <button type="button" data-skin-val="americas" class="${curSkin === "americas" ? "on" : ""}">Americas</button>
            </div>
            <div class="hint" style="margin-top:8px">${esc(L("Режим VODKA полностью перестраивает интерфейс в стиль VODKA, сохраняя название LarpX и все функции", "VODKA mode completely rebuilds the interface in VODKA style while keeping the LarpX name and all features", "Der VODKA-Modus baut die gesamte Oberfläche im VODKA-Stil um und behält den Namen LarpX sowie alle Funktionen", "El modo VODKA reconstruye toda la interfaz al estilo VODKA y mantiene el nombre LarpX y todas las funciones"))}</div>
          </div>
          <div class="field"><label>${esc(t("set.theme_l"))}</label>
            <div class="seg" id="segTheme">${themes.map(([v, l]) => `<button type="button" data-theme-val="${v}" class="${curTheme === v ? "on" : ""}">${esc(l)}</button>`).join("")}</div>
          </div>
          <div class="field"><label>${esc(t("set.palette"))}</label>
            <div class="palette-row">
              <label class="pal-item"><input type="color" id="palAccent" value="${esc(customPalette.accent)}"/><span>${esc(t("set.pal_acc"))}</span></label>
              <label class="pal-item"><input type="color" id="palAccent2" value="${esc(customPalette.accent2)}"/><span>${esc(t("set.pal_acc2"))}</span></label>
              <label class="pal-item"><input type="color" id="palBg" value="${esc(customPalette.bg)}"/><span>${esc(t("set.pal_bg"))}</span></label>
            </div>
          </div>
          <div class="field"><label>${esc(t("set.lang_l"))}</label>
            <div class="lang-grid" id="langGrid">${LANG_ORDER.map((l) => `<button type="button" class="lang-btn ${curLang === l ? "on" : ""}" data-lang-val="${l}"><span class="flag">${flagSvg(l)}</span><span>${esc(LANG_NAMES[l])}</span></button>`).join("")}</div>
          </div>
          <label class="checkline"><input type="checkbox" id="chkSound" ${cfg.sound ? "checked" : ""}/> <span>${esc(t("set.sound_on"))}</span></label>
          <label class="checkline"><input type="checkbox" id="chkVideo" ${cfg.video ? "checked" : ""}/> <span>${esc(t("set.video_on"))}</span></label>
          <label class="checkline"><input type="checkbox" id="chkOvAuto" ${cfg.overlay_autostart ? "checked" : ""}/> <span>${esc(t("set.overlay_auto"))}</span></label>
          <label class="checkline"><input type="checkbox" id="chkPriority" ${cfg.launch_priority ? "checked" : ""}/> <span>${esc(t("set.priority"))}</span></label>
          <label class="checkline"><input type="checkbox" id="chkNotify" ${cfg.notify !== false ? "checked" : ""}/> <span>${esc(t("hint.notify"))}</span></label>
          <label class="checkline"><input type="checkbox" id="chkTelemetry" ${cfg.telemetry !== false ? "checked" : ""}/> <span>${esc(L("Отправлять анонимную статистику (версия, ОС, раннер)", "Send anonymous statistics (version, OS, runner)", "Anonyme Statistik senden (Version, OS, Runner)", "Enviar estadísticas anónimas (versión, SO, runner)"))}</span></label>
          <div class="row-btns" style="justify-content:flex-start;margin-top:12px">
            <button class="btn ${overlayVisible ? "primary" : "ghost"}" id="btnOverlaySettings" data-overlay-btn>${esc(t(overlayVisible ? "ov.hide" : "ov.show"))}</button>
          </div>
          <div class="hint" style="margin-top:8px">${esc(t("set.overlay_hint"))}</div>
        </div>`;
  const foldersCard = `<div class="card folders-card">
      <div class="card-head"><h3>${esc(t("set.folders"))}</h3><button class="btn small ghost" id="btnRescanAll">${esc(t("btn.rescan_all"))}</button></div>
      <div class="hint">${esc(t("set.folders_hint"))}</div>
      <div class="folder-grid">${folderRowsHtml()}</div>
    </div>`;
  const extraCard = `<div class="card">
      <div class="card-head"><h3>${esc(t("set.extra"))}</h3><button class="btn small primary" id="btnSaveProfile2">${esc(t("set.extra_save"))}</button></div>
      <div class="hint">${esc(t("set.extra_hint"))}</div>
      <div class="extra-grid">${extraDefs().map((d) => `<div class="field compact"><label>${esc(t(d.label))}</label><select class="input select wide" data-xfield="${d.field}">${d.opts.map(([v, l]) => `<option value="${esc(v)}" ${String(ex[d.field] ?? "") === v ? "selected" : ""}>${esc(l)}</option>`).join("")}</select></div>`).join("")}</div>
    </div>`;
  const panel = settingsSection === "quick" ? quickCard : settingsSection === "look" ? lookCard : settingsSection === "folders" ? foldersCard : settingsSection === "extra" ? extraCard : gameCard;
  return `<section class="page settings-page">
    <div class="page-head"><div><h1 class="page-title">${esc(t("nav.settings"))}</h1><div class="page-sub">${esc(t("profile.note"))}</div></div></div>
    <div class="settings-layout">
      <aside class="settings-nav">
        ${tabsHtml}
      </aside>
      <div class="settings-panel">${panel}</div>
    </div>
  </section>`;
}

function syncSegUI() {
  document.querySelectorAll<HTMLElement>(".seg").forEach((s) => {
    const f = s.dataset.field || "";
    const v = String((profile as Any)[f] ?? "");
    s.querySelectorAll<HTMLElement>("button").forEach((b) => b.classList.toggle("on", b.dataset.val === v));
  });
}

async function saveProfileFlow(silent = false) {
  if (!runtime) { toast(t("t.no_runner"), "warn"); return; }
  try {
    const copy: Any = { ...profile };
    const rangeEl = $("#budgetRange") as HTMLInputElement | null;
    if (rangeEl) {
      const r = parseInt(rangeEl.value || String(profile.budget || 4200), 10);
      profile.budget = r;
      copy.budget = r;
    }
    const res = await invite("save_profile", { profile: copy });
    if (res && res.ok) {
      await persist({ profile: copy.profile, runtime } as Any);
      if (!silent) { toast(t("profile.saved"), "ok"); playCue("ok"); }
    }
  } catch (e) { toast(String(e), "error"); }
}

function bindSettings() {
  document.querySelectorAll<HTMLElement>("[data-settings-tab]").forEach((b) => {
    b.addEventListener("click", () => {
      settingsSection = b.dataset.settingsTab || "game";
      playCue("click");
      paint(false);
    });
  });
  document.querySelectorAll<HTMLElement>(".seg button").forEach((b) => {
    b.addEventListener("click", () => {
      const segEl = b.closest(".seg") as HTMLElement;
      const f = segEl.dataset.field || "";
      profile[f] = b.dataset.val || "";
      syncSegUI();
      playCue("click");
    });
  });
  const range = $("#budgetRange") as HTMLInputElement | null;
  range?.addEventListener("input", () => {
    profile.budget = parseInt(range.value, 10);
    const lab = $("#budgetVal");
    if (lab) lab.textContent = range.value;
  });
  $("#resInput")?.addEventListener("input", (e: Event) => { profile.res = (e.target as HTMLInputElement).value.trim(); });
  $("#btnSaveProfile")?.addEventListener("click", () => saveProfileFlow(false));
  $("#btnSaveProfile2")?.addEventListener("click", () => saveProfileFlow(false));
  document.querySelectorAll<HTMLElement>("#segTheme button").forEach((b) => {
    b.addEventListener("click", async () => {
      await persist({ theme: b.dataset.themeVal || "vice" });
      applyTheme();
      playCue("click");
      paint(false);
    });
  });
  document.querySelectorAll<HTMLElement>("#segSkin button").forEach((b) => {
    b.addEventListener("click", async () => {
      const val = b.dataset.skinVal || "larpx";
      if (val === (cfg.skin || "larpx")) return;
      await persist({ skin: val });
      applySkin();
      playCue("ok");
      await remount();
    });
  });
  document.querySelectorAll<HTMLElement>(".lang-btn").forEach((b) => {
    b.addEventListener("click", async () => {
      const l = b.dataset.langVal as Lang;
      if (!l || l === getLang()) return;
      await persist({ lang: l });
      setLang(l);
      playCue("click");
      await remount();
    });
  });
  const bindChk = (id: string, key: string, after?: (v: boolean) => void) => {
    const el = $(id) as HTMLInputElement | null;
    el?.addEventListener("change", async () => {
      await persist({ [key]: el.checked });
      if (after) after(el.checked);
      playCue("click");
    });
  };
  bindChk("#chkSound", "sound", (v) => { $("#btnSound")?.classList.toggle("off", !v); });
  bindChk("#chkVideo", "video", () => updateVideo());
  bindChk("#chkOvAuto", "overlay_autostart");
  bindChk("#chkPriority", "launch_priority");
  bindChk("#chkNotify", "notify");
  bindChk("#chkTelemetry", "telemetry", (v) => { if (v) { teleBooted = false; telemetryBoot(); telemetryHeartbeat(); } else { telemetryStop(); } });
  const bindPal = (id: string, key: "accent" | "accent2" | "bg") => {
    const el = $(id) as HTMLInputElement | null;
    el?.addEventListener("input", async () => {
      customPalette[key] = el.value;
      savePalette();
      if (cfg.theme !== "custom") { await persist({ theme: "custom" }); }
      applyTheme();
    });
  };
  bindPal("#palAccent", "accent");
  bindPal("#palAccent2", "accent2");
  bindPal("#palBg", "bg");
  document.querySelectorAll<HTMLElement>("[data-open-folder]").forEach((b) => {
    b.addEventListener("click", () => {
      const p = b.dataset.openFolder || "";
      if (p) { openFolder(p); playCue("click"); }
    });
  });
  $("#btnOpenDataFolder")?.addEventListener("click", async () => { try { await invite("open_data_folder"); } catch { /* ignore */ } });
  $("#btnRescanAll")?.addEventListener("click", async () => {
    if (busy) return;
    busy = true;
    const b = $("#btnRescanAll") as HTMLButtonElement | null;
    if (b) { b.disabled = true; b.textContent = t("st.loading"); }
    toast(t("splash.runners"), "info");
    await refreshRunners(true);
    await refreshGameDir();
    busy = false;
    playCue("ok");
    const found = runners.filter((r) => r && r.kind !== "none").length;
    toast(t("notify.runners_found", { l: found ? runners.filter((r) => r && r.kind !== "none").map((r) => portInfo(r).title).join(", ") : "—" }), found ? "ok" : "warn");
    if (gameDir) toast(t("notify.game_found", { p: gameDir }), "ok");
    paint(false);
  });
  $("#btnOverlaySettings")?.addEventListener("click", async () => { await toggleOverlay(); });
  $("#btnAutoTune")?.addEventListener("click", async () => {
    try {
      const info = await invite("system_info");
      const g = info.gpu || {};
      const vram = g.ok ? Number(g.vram_gb || 0) : 0;
      const ram = Number(info.ram_total_gb || 0);
      const sets: Record<string, Any> = {
        speed: { fps: "60", budget: 2200, upscaler: "dlss", mode: "performance", fg: "2x", gen: "dlss", reflex: "boost", tex: "2 levels down" },
        balance: { fps: "40", budget: 3000, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "1 level down" },
        quality: { fps: "60", budget: 5000, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "full" },
      };
      let key: "speed" | "balance" | "quality" = "balance";
      if (vram >= 11 && ram >= 30) key = "quality";
      else if (vram >= 7 && ram >= 14) key = "balance";
      else if (vram > 0 || ram > 0) key = "speed";
      else key = "balance";
      Object.assign(profile, sets[key]);
      await saveProfileFlow(true);
      telemetryEvent("autotune", runtimeKind || "none", key);
      const label = key === "speed" ? t("quick.max") : key === "balance" ? t("quick.bal") : t("quick.qual");
      const hint = `${L("Видеокарта", "GPU", "Grafikkarte", "GPU")}: ${g.ok ? g.name : "—"} · VRAM ${vram ? vram + " GB" : "—"} · RAM ${ram ? ram + " GB" : "—"} → ${label}`;
      lastAutoTuneHint = hint;
      toast(L("Автопилот: применён пресет ", "Auto-tune: preset applied ", "Auto-Tuning: Preset angewendet ", "Ajuste automático: preset aplicado ") + label, "ok");
      playCue("ok");
      paint(false);
      const h = $("#autoTuneHint"); if (h) h.textContent = hint;
    } catch (e) { toast(String(e), "error"); }
  });
  document.querySelectorAll<HTMLSelectElement>("select[data-xfield]").forEach((sel) => {
    sel.addEventListener("change", () => {
      if (!profile.extra || typeof profile.extra !== "object") profile.extra = {};
      profile.extra[sel.dataset.xfield || ""] = sel.value;
      playCue("click");
    });
  });
  document.querySelectorAll<HTMLElement>(".qbtn").forEach((b) => {
    b.addEventListener("click", async () => {
      const q = b.dataset.q;
      const sets: Record<string, Any> = {
        speed: { fps: "60", budget: 2200, upscaler: "dlss", mode: "performance", fg: "2x", gen: "dlss", reflex: "boost", tex: "2 levels down" },
        balance: { fps: "40", budget: 3000, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "1 level down" },
        quality: { fps: "60", budget: 5000, upscaler: "dlss", mode: "quality", fg: "2x", gen: "dlss", reflex: "boost", tex: "full" },
      };
      if (q && sets[q]) {
        Object.assign(profile, sets[q]);
        await saveProfileFlow(true);
        toast(t("profile.saved") + " · " + t(q === "speed" ? "quick.max" : q === "balance" ? "quick.bal" : "quick.qual"), "ok");
        playCue("ok");
        paint(false);
      }
    });
  });
}

// ---------- TOOLS ----------
function fmtBytes(b: number): string {
  if (b >= 1073741824) return (b / 1073741824).toFixed(2) + " GB";
  if (b >= 1048576) return Math.round(b / 1048576) + " MB";
  return Math.round(b / 1024) + " KB";
}
function shaderLine(s: Any): string {
  const name = s.key === "current" ? "LarpX" : s.label;
  if (!s.ok) return `${name} — ${t("sh.nofolder")}`;
  return `${name} — ${t("sh.files", { n: s.files, sz: fmtBytes(s.bytes || 0) })} · ${t("sh.detail", { a: s.shaders, b: s.pipelines })}`;
}

function integrityLabel(it: Any): [string, string] {
  const k = it.k;
  const sub = it.sub;
  const d = it.d || "";
  if (k === "game") return [t("int.game"), sub === "present" ? t("int.present") : t("int.missing")];
  if (k === "runner") return [t("int.runner"), sub === "ok" ? d : t("int.runner_broken")];
  if (k === "bin") {
    if (sub === "no_exe") return [t("int.bin"), t("int.bin_noexe")];
    if (sub === "ok_dlss") return [t("int.bin"), t("int.bin_ok", { n: d })];
    if (sub === "no_dlss") return [t("int.bin"), t("int.bin_nodlss")];
    return [t("int.bin"), t("int.bin_unused")];
  }
  if (k === "junction") return [t("int.junction"), sub === "ok" ? t("int.j_ok") : t("int.j_broken", { d })];
  return [t("int.folder"), sub === "ok" ? d : t("int.f_notset")];
}

function renderTools(): string {
  const diskKeys: Record<string, string> = { logs: "disk.logs", reports: "disk.reports", setups: "disk.setups", backup: "disk.backup", cache: "disk.cache" };
  const clearKey: Record<string, string> = { logs: "disk.clear_logs", reports: "disk.clear_reports", cache: "disk.clear_cache" };
  const disks: Any[] = (diskData && Array.isArray(diskData.drives)) ? diskData.drives : [];
  const drivesHtml = disks.length > 0
    ? disks.map((d: Any) => {
        const used = Number(d.used_gb) || 0;
        const total = Number(d.total_gb) || 0;
        const free = Number(d.free_gb) || 0;
        const pct = total > 0 ? Math.min(100, (used / total) * 100) : 0;
        return `<div class="drive-row ${d.active ? "active" : ""}">
          <div class="drive-head">
            <span class="drive-letter">${esc(d.drive || "")}${d.active ? ` <em>${esc(t("disk.active"))}</em>` : ""}</span>
            <span class="drive-free">${esc(t("disk.free_full", { f: free, t: total }))}</span>
          </div>
          <div class="drive-bar"><span style="width:${pct.toFixed(1)}%"></span></div>
          <div class="drive-used">${esc(t("disk.used", { u: used }))}</div>
        </div>`;
      }).join("")
    : `<div class="hint">${diskData ? esc(t("disk.free_full", { f: diskData.free_gb ?? 0, t: diskData.total_gb ?? 0 })) : "…"}</div>`;
  const diskHtml = !diskData ? `<div class="hint">…</div>` : `
    <div class="drive-list">${drivesHtml}</div>
    ${(diskData.items || []).map((d: Any) => `<div class="row">
      <span class="row-name">${esc(t(diskKeys[d.key] || d.key))}</span>
      <span class="row-val">${d.files} · ${fmtBytes(d.bytes || 0)}</span>
      ${clearKey[d.key] ? `<button class="btn small" data-clear="${d.key}">${esc(t(clearKey[d.key]))}</button>` : ""}
    </div>`).join("")}`;
  const intHtml = integrity.length === 0 ? `<div class="hint">${esc(t("int.check"))}</div>` : integrity.map((it) => {
    const [name, detail] = integrityLabel(it);
    return `<div class="row ${it.ok ? "ok" : "bad"}"><span class="row-mark">${it.ok ? "✔" : "✖"}</span><span class="row-name">${esc(name)}</span><span class="row-val">${esc(detail)}</span></div>`;
  }).join("");
  const procHtml = procItems.length === 0 ? `<div class="hint">${esc(t("proc.hint"))}</div>` : procItems.map((p: Any) =>
    `<label class="row proc-row"><input type="checkbox" data-pid="${p.pid}" ${procSelected.has(p.pid) ? "checked" : ""}/><span class="row-name">${esc(p.name)}</span><span class="row-val">${p.mb} MB</span><span class="row-pid">#${p.pid}</span></label>`).join("");
  const ovHtml = overlayItems.length === 0 ? `<div class="hint">${esc(t("ov.none"))}</div>` : overlayItems.map((o: Any) => {
    const noteKey = o.id === "discord" ? "ov.discord" : o.id === "nvidia" ? "ov.nvidia" : o.id === "gamebar" ? "ov.gamebar" : o.id === "rtss" ? "ov.rtss" : "ov.obs";
    const hits = (o.hits || []).map((h: Any) => h.name).join(", ");
    const sel = ovSelected.has(o.id);
    return `<label class="row ov-row ${o.running ? "bad" : "ok"} ${sel ? "sel" : ""}">
      <input type="checkbox" data-ov="${esc(o.id)}" ${sel ? "checked" : ""} />
      <span class="row-name">${esc(o.label)}</span>
      <span class="row-val">${o.running ? esc(hits) : "—"} · ${esc(t(noteKey))}</span>
    </label>`;
  }).join("");
  const vaultHtml = vaultFiles.length === 0 ? `<div class="hint">${esc(t("vault.none"))}</div>` : vaultFiles.map((f) => `
    <div class="row"><span class="row-name">${esc(f)}</span><button class="btn small primary" data-vault="${esc(f)}">${esc(t("set_active"))}</button></div>`).join("");
  const crashHtml = crashData ? `
    ${(crashData.errors && crashData.errors.length ? `<div class="err-list">${crashData.errors.map((e: string) => `<div>• ${esc(e)}</div>`).join("")}</div>` : `<div class="row ok"><span class="row-mark">✔</span><span>${esc(t("crash.ok"))}</span></div>`)}
    ${(crashData.hotspots && crashData.hotspots.length ? `<div class="warn-block"><b>${esc(t("crash.hot"))}</b>${crashData.hotspots.map((h: string) => `<div>• ${esc(h)}</div>`).join("")}</div>` : "")}
    ${(crashData.empty_dlls && crashData.empty_dlls.length ? `<div class="warn-block"><b>${esc(t("crash.dlls"))}</b> ${esc(crashData.empty_dlls.join(", "))}</div>` : "")}` : "";
  const crashLogHtml = crashLog.length ? `<pre class="logbox small-box">${esc(crashLog.join("\r\n"))}</pre>` : "";
  return `<section class="page">
    <div class="page-head"><div><h1 class="page-title">${esc(t("tools.title"))}</h1></div></div>
    ${renderDiagCard()}
    <div class="grid-2 tools-grid">
      <div class="card">
        <div class="card-head"><h3>${esc(t("sh.title"))}</h3><div class="row-btns">
          <button class="btn small" id="btnShRescan">${esc(t("sh.rescan"))}</button>
          <button class="btn small primary" id="btnShImport">${esc(t("sh.import_larp"))}</button>
          <button class="btn small" id="btnShCnf">${esc(t("sh.import_cnf"))}</button>
        </div></div>
        <div class="hint">${esc(t("sh.intro"))}</div>
        ${shaderData.map((s) => `<div class="row"><span class="row-name">${esc(shaderLine(s))}</span></div>`).join("")}
        <label class="checkline"><input type="checkbox" id="chkDstorage" checked/> <span>${esc(t("sh.dstorage"))}</span></label>
        ${shaderLog ? `<pre class="logbox small-box" id="shaderLog">${esc(shaderLog)}</pre>` : ""}
      </div>
      <div class="card">
        <div class="card-head"><h3>${esc(t("int.title"))}</h3><div class="row-btns">
          <button class="btn small primary" id="btnIntCheck">${esc(t("int.check"))}</button>
          <button class="btn small" id="btnIntFix">${esc(t("int.fix"))}</button>
        </div></div>
        <div id="intList">${intHtml}</div>
      </div>
      <div class="card">
        <div class="card-head"><h3>${esc(t("disk.title"))}</h3><button class="btn small" id="btnDiskRefresh">${esc(t("refresh"))}</button></div>
        ${diskHtml}
      </div>
      <div class="card">
        <div class="card-head"><h3>${esc(t("proc.title"))}</h3><div class="row-btns">
          <button class="btn small" id="btnProcRefresh">${esc(t("proc.refresh"))}</button>
          <button class="btn small danger" id="btnProcClose">${esc(t("proc.close"))}</button>
        </div></div>
        <div class="hint">${esc(t("proc.hint"))}</div>
        <div class="proc-list">${procHtml}</div>
      </div>
      <div class="card">
        <div class="card-head"><h3>${esc(t("ov.title"))}</h3><div class="row-btns">
          <button class="btn small" id="btnOvScan">${esc(t("sh.rescan"))}</button>
          <button class="btn small danger" id="btnOvDisable">${esc(t("ov.disable"))}</button>
        </div></div>
        <div class="proc-list">${ovHtml}</div>
      </div>
      <div class="card">
        <div class="card-head"><h3>${esc(t("vault.title"))}</h3><button class="btn small" id="btnVaultOpen">${esc(t("vault.open"))}</button></div>
        ${vaultHtml}
      </div>
      <div class="card">
        <div class="card-head"><h3>${esc(t("crash.title"))}</h3><div class="row-btns">
          <button class="btn small primary" id="btnCrashRun">${esc(t("crash.run"))}</button>
          <button class="btn small" id="btnCrashFix">${esc(t("crash.fix"))}</button>
        </div></div>
        ${crashHtml}${crashLogHtml}
      </div>
      <div class="card">
        <div class="card-head"><h3>${esc(t("report.title"))}</h3></div>
        <div class="hint">${esc(t("report.desc"))}</div>
        <div class="row-btns wrap">
          <button class="btn small primary" id="btnReport">${esc(t("report.make"))}</button>
          <button class="btn small" id="btnWarm" title="${esc(t("warm.hint"))}">${esc(t("warm.btn"))}</button>
          <button class="btn small" id="btnDataFolder">${esc(t("data_folder"))}</button>
        </div>
      </div>
      <div class="card" id="extraCard">
        <div class="card-head"><h3>${esc(L("Дополнительные модули", "Extra modules", "Extra-Module", "Módulos extra"))}</h3><div class="row-btns">
          <button class="btn small" id="btnExtraCheck">${esc(L("Проверить", "Check", "Prüfen", "Comprobar"))}</button>
          <button class="btn small primary" id="btnExtraRunAll">${esc(L("Запустить все", "Run all", "Alle starten", "Ejecutar todo"))}</button>
        </div></div>
        <div class="hint">${esc(L("Модули LarpX Next: Rust, C++, C#, Go, Python и Lua.", "LarpX Next modules: Rust, C++, C#, Go, Python and Lua.", "LarpX Next Module: Rust, C++, C#, Go, Python und Lua.", "Módulos de LarpX Next: Rust, C++, C#, Go, Python y Lua."))}</div>
        <div id="extraList">${extraHtml()}</div>
        ${extraOutput ? `<pre class="logbox small-box" id="extraOut">${esc(extraOutput)}</pre>` : ""}
      </div>
    </div>
  </section>`;
}

function bindTools() {
  const rerender = () => paint(false);
  bindDiag();
  $("#btnShRescan")?.addEventListener("click", async () => { await loadShaders(); rerender(); });
  const importShaders = async (which: string) => {
    const ds = ($("#chkDstorage") as HTMLInputElement | null)?.checked ?? true;
    shaderLog = t("sh.copying", { src: which === "cnf" ? "CNF-Larp" : "Larp" });
    rerender();
    try {
      const res = await invite("shaders_import", { which, dstorage: ds });
      if (res.ok) {
        shaderLog = t("sh.done") + "\r\n" + (res.log || "");
        toast(t("sh.done"), "ok");
        playCue("ok");
      } else {
        shaderLog = t("sh.error", { e: res.error || res.code || "?" });
        toast(shaderLog, "error");
        playCue("error");
      }
    } catch (e) { shaderLog = t("sh.error", { e: String(e) }); toast(shaderLog, "error"); }
    await loadShaders();
    await rerender();
  };
  $("#btnShImport")?.addEventListener("click", () => importShaders("larp"));
  $("#btnShCnf")?.addEventListener("click", () => importShaders("cnf"));

  $("#btnIntCheck")?.addEventListener("click", async () => {
    try { integrity = (await invite("integrity_cmd", { gameDir })).items || []; } catch { integrity = []; }
    rerender();
  });
  $("#btnIntFix")?.addEventListener("click", async () => {
    try {
      const res = await invite("integrity_fix");
      const n = (res.fixed || []).length;
      toast(n ? res.fixed.join("; ") : t("int.j_ok"), n ? "ok" : "info");
      integrity = (await invite("integrity_cmd", { gameDir })).items || [];
      rerender();
    } catch (e) { toast(String(e), "error"); }
  });

  $("#btnDiskRefresh")?.addEventListener("click", async () => { await loadDisk(); rerender(); });
  document.querySelectorAll<HTMLElement>("[data-clear]").forEach((b) => {
    b.addEventListener("click", async () => {
      const what = b.dataset.clear || "";
      if (what === "cache") {
        const ok = await confirmModal(t("confirm.clear_cache"));
        if (!ok) return;
      }
      try {
        const res = await invite("disk_clear", { kind: what });
        toast(t("disk.cleared", { n: res.removed || 0, sz: fmtBytes(res.bytes || 0) }), "ok");
        await loadDisk();
        rerender();
      } catch (e) { toast(String(e), "error"); }
    });
  });

  document.querySelectorAll<HTMLInputElement>("input[data-ov]").forEach((cb) => {
    cb.addEventListener("change", () => {
      const id = cb.dataset.ov || "";
      if (cb.checked) ovSelected.add(id); else ovSelected.delete(id);
      cb.closest(".ov-row")?.classList.toggle("sel", cb.checked);
    });
  });
  document.querySelectorAll<HTMLInputElement>(".proc-row input[type=checkbox]").forEach((cb) => {
    cb.addEventListener("change", () => {
      const pid = parseInt(cb.dataset.pid || "0", 10);
      if (cb.checked) procSelected.add(pid); else procSelected.delete(pid);
    });
  });
  $("#btnProcRefresh")?.addEventListener("click", async () => { await loadVramProcs(); rerender(); });
  $("#btnProcClose")?.addEventListener("click", async () => {
    const pids = Array.from(procSelected);
    if (pids.length === 0) { toast(t("tw.nothing"), "warn"); return; }
    try {
      const res = await invite("close_pids", { pids });
      toast(t("proc.closed", { n: res.closed || 0, mb: res.freed_mb || 0 }), "ok");
      procSelected.clear();
      await loadVramProcs();
      rerender();
    } catch (e) { toast(String(e), "error"); }
  });

  $("#btnOvScan")?.addEventListener("click", async () => { await loadOverlays(); rerender(); });
  $("#btnOvDisable")?.addEventListener("click", async () => {
    const ids = overlayItems.map((o: Any) => o.id as string).filter((id) => ovSelected.has(id));
    if (ids.length === 0) { toast(t("t.ov_none"), "warn"); return; }
    try {
      const res = await invite<any>("overlays_disable", { ids });
      toast(t("ov.closed", { n: (res.closed || []).length }), "ok");
      playCue("ok");
      ovSelected.clear();
      await loadOverlays();
      rerender();
    } catch (e) { toast(String(e), "error"); }
  });

  $("#btnVaultOpen")?.addEventListener("click", () => openFolder(vaultDir));
  document.querySelectorAll<HTMLElement>("[data-vault]").forEach((b) => {
    b.addEventListener("click", async () => {
      const f = b.dataset.vault || "";
      try {
        const res = await invite("vault_apply", { file: f });
        if (res.ok) { toast(t("vault.done", { f, n: res.applied || 0 }), "ok"); playCue("ok"); }
        else {
          const key = res.error === "no_settings" ? "vault.no_settings" : res.error === "not_found" ? "vault.none" : "";
          toast(key ? t(key) : String(res.error || "error"), "warn");
        }
      } catch (e) { toast(String(e), "error"); }
    });
  });

  $("#btnCrashRun")?.addEventListener("click", async () => {
    try {
      crashData = await invite("crash_diag", { gameDir });
      crashLog = [];
      rerender();
    } catch (e) { toast(String(e), "error"); }
  });
  $("#btnCrashFix")?.addEventListener("click", async () => {
    try {
      const res = await invite("crash_fix");
      crashLog = res.log || [];
      toast(crashLog.join("\n") || t("sh.done"), "ok");
      rerender();
    } catch (e) { toast(String(e), "error"); }
  });
  $("#btnReport")?.addEventListener("click", async () => {
    try {
      const res = await invite("report_cmd", { gameDir });
      if (res.ok) { toast(t("report.done", { p: res.path }), "ok"); playCue("ok"); }
      else toast(String(res.error), "error");
    } catch (e) { toast(String(e), "error"); }
  });
  $("#btnWarm")?.addEventListener("click", async () => {
    try {
      const res = await invite("warm_shaders_cmd", { gameDir });
      if (res.ok) { toast(t("warm.started"), "ok"); playCue("start"); running = true; gameState = "running"; updateStateUI(); }
      else toast(t("t.no_game"), "warn");
    } catch (e) { toast(String(e), "error"); }
  });
  $("#btnDataFolder")?.addEventListener("click", async () => { try { await invite("open_data_folder"); } catch { /* ignore */ } });
  bindExtraTools();
}

function bindExtraTools() {
  const rerender = () => paint(false);
  const runExtra = async (component: string) => {
    extraOutput = (L("Запуск", "Running", "Starte", "Ejecutando")) + ": " + component + "…";
    rerender();
    try {
      const res = await invite("extra_run", { component });
      extraOutput = JSON.stringify(res, null, 2);
      playCue(res && res.ok ? "ok" : "warn");
    } catch (e) { extraOutput = String(e); playCue("error"); toast(String(e), "error"); }
    rerender();
  };
  $("#btnExtraCheck")?.addEventListener("click", async () => { await loadExtra(); rerender(); });
  $("#btnExtraRunAll")?.addEventListener("click", async () => {
    if (!extraData) await loadExtra();
    const comps: Any[] = (extraData && extraData.components) || [];
    const results: Any[] = [];
    let failed = 0;
    for (const c of comps) {
      if (!c.available) { results.push({ component: c.id, skipped: true, reason: "not available" }); continue; }
      try { results.push(await invite("extra_run", { component: c.id })); }
      catch (e) { failed++; results.push({ component: c.id, ok: false, error: String(e) }); }
    }
    extraOutput = JSON.stringify(results, null, 2);
    playCue(failed ? "warn" : "ok");
    if (failed) toast(L(`${failed} модул(ей) завершились с ошибкой`, `${failed} module(s) failed`, `${failed} Modul(e) mit Fehler`, `${failed} módulo(s) con error`), "warn");
    rerender();
  });
  document.querySelectorAll<HTMLElement>("[data-extra]").forEach((b) => {
    b.addEventListener("click", () => runExtra(b.dataset.extra || ""));
  });
  document.querySelectorAll<HTMLElement>("[data-extra-plugin]").forEach((b) => {
    b.addEventListener("click", async () => {
      try {
        const res = await invite("extra_run_plugin", { name: b.dataset.extraPlugin || "" });
        extraOutput = JSON.stringify(res, null, 2);
        playCue("ok");
      } catch (e) { extraOutput = String(e); playCue("error"); toast(String(e), "error"); }
      rerender();
    });
  });
}

// ---------- TWEAKS ----------
function tweakName(tw: Any): string {
  return getLang() === "ru" ? (tw.ru || tw.en || "") : (tw.en || tw.ru || "");
}

function filteredTweaks(): Any[] {
  const q = tweakQuery.trim().toLowerCase();
  return tweaks.filter((tw) => {
    if (tweakRisk !== "all" && tw.risk !== tweakRisk) return false;
    if (!q) return true;
    const hay = [tw.ru, tw.en, tw.group, groupName(tw.group), tw.path, tw.name].join(" ").toLowerCase();
    return hay.includes(q);
  });
}

function tweaksListHtml(): string {
  const list = filteredTweaks();
  if (list.length === 0) return `<div class="hint">${esc(t("nothing_found"))}</div>`;
  return list.map((tw) => {
    const risk = tw.risk || "safe";
    return `<label class="tw-row risk-${esc(risk)} ${selectedTweaks.has(tw.id) ? "sel" : ""}" title="${esc(tw.path + "\\" + tw.name + " = " + tw.value)}">
      <input type="checkbox" data-tw="${esc(tw.id)}" ${selectedTweaks.has(tw.id) ? "checked" : ""}/>
      <span class="tw-name">${esc(tweakName(tw))}</span>
      <span class="tw-group">${esc(groupName(tw.group || ""))}</span>
      <span class="tw-risk">${esc(t("tw.risk." + risk))}</span>
    </label>`;
  }).join("");
}

function renderTweaks(): string {
  const list = filteredTweaks();
  const riskOpts: [string, string][] = [["all", t("tw.risk.all")], ["safe", t("tw.risk.safe")], ["warn", t("tw.risk.warn")], ["danger", t("tw.risk.danger")]];
  const setupsHtml = setups.length === 0 ? `<div class="hint">${esc(t("tw.setup_none"))}</div>` : setups.map((s: Any) => {
    const name = typeof s === "string" ? s : s.file || s.name;
    return `<div class="row"><span class="row-name">${esc(name)}</span>
      <span class="row-btns"><button class="btn small primary" data-setup-apply="${esc(name)}">${esc(t("tw.setup_apply"))}</button>
      <button class="btn small" data-setup-del="${esc(name)}">${esc(t("tw.setup_del"))}</button></span></div>`;
  }).join("");
  return `<section class="page">
    <div class="page-head"><div><h1 class="page-title">${esc(t("tw.title"))}</h1></div></div>
    <div class="card">
      <div class="tw-toolbar">
        <input class="input grow" id="twSearch" placeholder="${esc(t("tw.search"))}" value="${esc(tweakQuery)}"/>
        <select class="input select" id="twRisk">${riskOpts.map(([v, l]) => `<option value="${v}" ${tweakRisk === v ? "selected" : ""}>${esc(l)}</option>`).join("")}</select>
        <button class="btn primary" id="twApply">${esc(t("tw.apply"))}</button>
        <button class="btn ghost" id="twRollback">${esc(t("tw.rollback"))}</button>
        <span class="hint" id="twCount">${esc(t("tw.count", { a: tweaks.length, b: list.length }))}</span>
      </div>
      <div class="tw-list" id="twList">${tweaksListHtml()}</div>
    </div>
    <div class="card">
      <div class="card-head"><h3>${esc(t("tw.setups"))}</h3></div>
      <div class="tw-toolbar">
        <input class="input" id="setupName" placeholder="${esc(t("tw.setup_name"))}"/>
        <button class="btn primary" id="setupSave">${esc(t("tw.setup_save"))}</button>
      </div>
      <div id="setupList">${setupsHtml}</div>
    </div>
  </section>`;
}

function bindTweakList() {
  const listEl = $("#twList");
  if (!listEl) return;
  listEl.querySelectorAll<HTMLInputElement>("input[data-tw]").forEach((cb) => {
    cb.addEventListener("change", () => {
      const id = cb.dataset.tw || "";
      if (cb.checked) selectedTweaks.add(id); else selectedTweaks.delete(id);
      const row = cb.closest(".tw-row");
      row?.classList.toggle("sel", cb.checked);
    });
  });
  const cnt = $("#twCount");
  if (cnt) cnt.textContent = t("tw.count", { a: tweaks.length, b: filteredTweaks().length });
}

async function applySelectedTweaks(silent = false): Promise<boolean> {
  const ids = Array.from(selectedTweaks);
  if (ids.length === 0) { toast(t("tw.nothing"), "warn"); return false; }
  const danger = ids.filter((id) => tweakMap.get(id)?.risk === "danger").length;
  if (danger > 0) {
    const ok = await confirmModal(t("tw.danger_confirm", { n: danger }));
    if (!ok) return false;
  }
  try {
    const res = await invite("apply_tweaks", { ids });
    if (!silent) toast(t("tw.applied", { ok: res.ok, fail: res.fail }), res.fail ? "warn" : "ok");
    playCue(res.fail ? "warn" : "ok");
    return true;
  } catch (e) { toast(String(e), "error"); return false; }
}

function bindSetups() {
  $("#setupList")?.querySelectorAll<HTMLElement>("[data-setup-apply]").forEach((b) => {
    b.addEventListener("click", async () => {
      const file = b.dataset.setupApply || "";
      try {
        const res = await invite("setup_apply", { file });
        if (!res.ok) { toast(t("nothing_found"), "warn"); return; }
        const ids: string[] = Array.isArray(res.tweaks) ? res.tweaks : [];
        selectedTweaks = new Set(ids);
        if (res.game && runtime) {
          profile = { ...profile, ...res.game, profile: profile.profile };
          try { await invite("save_profile", { profile }); } catch { /* ignore */ }
        }
        await applySelectedTweaks(false);
        paint(false);
      } catch (e) { toast(String(e), "error"); }
    });
  });
  $("#setupList")?.querySelectorAll<HTMLElement>("[data-setup-del]").forEach((b) => {
    b.addEventListener("click", async () => {
      const file = b.dataset.setupDel || "";
      const ok = await confirmModal(t("tw.setup_confirm", { n: file }));
      if (!ok) return;
      try { await invite("setup_delete", { file }); await loadSetups(); paint(false); } catch { /* ignore */ }
    });
  });
}

function bindTweaks() {
  bindTweakList();
  $("#twSearch")?.addEventListener("input", (e: Event) => {
    tweakQuery = (e.target as HTMLInputElement).value;
    const l = $("#twList");
    if (l) l.innerHTML = tweaksListHtml();
    bindTweakList();
  });
  $("#twRisk")?.addEventListener("change", (e: Event) => {
    tweakRisk = (e.target as HTMLSelectElement).value;
    const l = $("#twList");
    if (l) l.innerHTML = tweaksListHtml();
    bindTweakList();
  });
  $("#twApply")?.addEventListener("click", async () => { await applySelectedTweaks(false); });
  $("#twRollback")?.addEventListener("click", async () => {
    try {
      const res = await invite("rollback_tweaks");
      if (res.ok) { toast(t("tw.restored", { n: res.restored || 0 }), "ok"); playCue("ok"); }
      else toast(t("tw.no_backup"), "warn");
    } catch (e) { toast(String(e), "error"); }
  });
  $("#setupSave")?.addEventListener("click", async () => {
    const nameEl = $("#setupName") as HTMLInputElement | null;
    const name = (nameEl?.value || "").trim() || ("setup-" + new Date().toISOString().slice(0, 16).replace(/[-:T]/g, ""));
    try {
      const res = await invite("setup_save", { name, ids: Array.from(selectedTweaks), game: { ...profile } });
      if (res.ok) {
        toast(t("tw.setup_saved", { n: name }), "ok");
        if (nameEl) nameEl.value = "";
        await loadSetups();
        paint(false);
      }
    } catch (e) { toast(String(e), "error"); }
  });
  bindSetups();
}

// ---------- TELEMETRY (продуктовая статистика) ----------
function teleNum(n: any): string { const v = Number(n || 0); try { return v.toLocaleString(getLang()); } catch { return String(v); } }

function teleBar(rows: { k: string; n: number }[], iKey: string): string {
  if (!rows || !rows.length) return `<div class="hint">${esc(L("Пока нет данных — появятся по мере запусков.", "No data yet — it appears as users run the launcher.", "Noch keine Daten — sie erscheinen mit den Starts.", "Aún no hay datos — aparecen con los inicios."))}</div>`;
  const top = rows.slice(0, 8);
  const max = Math.max(1, ...top.map((r) => r.n));
  return top.map((r) => `<div class="tele-bar"><span class="tele-k">${esc(String(r.k).split("|")[0])}</span><span class="tele-track"><i style="width:${Math.max(3, Math.round((r.n / max) * 100))}%"></i></span><b>${esc(teleNum(r.n))}</b></div>`).join("");
}

function renderTelemetryCard(): string {
  onlineNow = uchatOnlineCount();
  if (teleLoading && !teleSummary) return `<div class="card tele-card"><div class="hint">${esc(t("st.loading"))}</div></div>`;
  if (!teleSummary || !teleSummary.ok) {
    return `<div class="card tele-card"><div class="card-head"><h3>${esc(L("Продуктовая статистика", "Product telemetry", "Produkt-Telemetrie", "Telemetría de producto"))}</h3></div>
      <div class="warn-block">${esc(teleError || L("Сводка временно недоступна.", "Summary is temporarily unavailable.", "Zusammenfassung vorübergehend nicht verfügbar.", "Resumen no disponible temporalmente."))}</div></div>`;
  }
  const T = teleSummary;
  const kpi = (label: string, val: any, sub = "") => `<div class="tele-kpi"><div class="tele-kpi-v">${esc(teleNum(val))}</div><div class="tele-kpi-k">${esc(label)}</div>${sub ? `<div class="tele-kpi-s">${esc(sub)}</div>` : ""}</div>`;
  const kpis = [
    kpi(L("Уникальных устройств", "Unique devices", "Geräte insgesamt", "Dispositivos únicos"), T.total_unique, L("за всё время", "all time", "gesamt", "histórico")),
    kpi("DAU", T.dau, L("активных сегодня", "active today", "heute aktiv", "activos hoy")),
    kpi("WAU", T.wau, L("за 7 дней", "last 7 days", "7 Tage", "7 días")),
    kpi("MAU", T.mau, L("за 30 дней", "last 30 days", "30 Tage", "30 días")),
    kpi(L("Установок", "Installs", "Installationen", "Instalaciones"), T.total_installs, L("устройств с установкой", "devices installed", "Geräte", "dispositivos")),
    kpi(L("Запусков лаунчера", "Launcher opens", "Starts des Launchers", "Aperturas"), T.opens, L("за период", "in period", "im Zeitraum", "en el período")),
    kpi(L("Пик онлайн/час", "Peak online/hour", "Spitzen online/Std.", "Pico en línea/h"), T.peak_hour, L("по heartbeat", "by heartbeat", "per Heartbeat", "por heartbeat")),
    kpi(L("Онлайн сейчас", "Online now", "Jetzt online", "En línea ahora"), onlineNow, L("присутствие в чате", "chat presence", "Chat-Präsenz", "presencia en chat")),
  ].join("");
  const days: Any[] = T.per_day || [];
  const maxD = Math.max(1, ...days.map((d) => Number(d.users || 0)));
  const dayBars = days.map((d, i) => {
    const showLabel = days.length <= 14 || i % 5 === 0 || i === days.length - 1;
    return `<div class="tele-day" title="${esc(d.date)} · ${esc(teleNum(d.users))} · ${esc(teleNum(d.opens))}">
      <div class="tele-day-bar" style="height:${Math.max(4, Math.round((Number(d.users || 0) / maxD) * 100))}%"></div>
      <span>${showLabel ? esc(String(d.date || "").slice(8, 10)) : ""}</span></div>`;
  }).join("");
  const series: Any[] = (T.online_series || []).slice(-24);
  const maxS = Math.max(1, ...series.map((x) => Number(x.n || 0)));
  const spark = series.length > 0
    ? `<svg class="tele-spark" viewBox="0 0 240 48" preserveAspectRatio="none">${(() => {
        const n = series.length;
        const y1 = 46 - (Number(series[0].n || 0) / maxS) * 42;
        const pts = n === 1
          ? `0,${y1} 240,${y1}`
          : series.map((x, i) => `${(i / (n - 1)) * 240},${46 - (Number(x.n || 0) / maxS) * 42}`).join(" ");
        return `<polyline points="${pts}" fill="none" stroke="currentColor" stroke-width="1.6" vector-effect="non-scaling-stroke" /><polygon points="0,48 ${pts} 240,48" fill="currentColor" opacity="0.12" />`;
      })()}</svg>`
    : `<div class="hint">${esc(L("График появится после первого heartbeat.", "The chart appears after the first heartbeat.", "Das Diagramm erscheint nach dem ersten Heartbeat.", "El gráfico aparece tras el primer heartbeat."))}</div>`;
  return `<div class="card tele-card">
    <div class="card-head"><h3>${esc(L("Продуктовая статистика", "Product telemetry", "Produkt-Telemetrie", "Telemetría de producto"))}</h3>
      <span class="tele-chip">${esc(L("анонимно", "anonymous", "anonym", "anónimo"))}</span></div>
    <div class="tele-kpis">${kpis}</div>
    <div class="tele-grid">
      <div class="tele-panel"><div class="tele-title">${esc(L("Активные устройства по дням", "Active devices per day", "Aktive Geräte pro Tag", "Dispositivos activos por día"))}</div><div class="tele-days">${dayBars || `<div class="hint">—</div>`}</div></div>
      <div class="tele-panel"><div class="tele-title">${esc(L("Heartbeat по часам (последние 24 ч)", "Hourly heartbeats (last 24 h)", "Heartbeats pro Stunde (24 h)", "Heartbeats por hora (24 h)"))}</div>${spark}
        <div class="tele-broker">${esc("MQTT")}: <b class="${T.broker && T.broker.connected ? "ok" : "bad"}">${T.broker && T.broker.connected ? L("подключён", "connected", "verbunden", "conectado") : L("офлайн", "offline", "offline", "sin conexión")}</b> · ${esc(L("отправлено", "sent", "gesendet", "enviados"))}: ${esc(teleNum(T.broker && T.broker.sent))}</div></div>
      <div class="tele-panel"><div class="tele-title">${esc(L("Версии", "Versions", "Versionen", "Versiones"))}</div>${teleBar(T.versions || [], "v")}</div>
      <div class="tele-panel"><div class="tele-title">${esc(L("Платформы", "Platforms", "Plattformen", "Plataformas"))}</div>${teleBar(T.platforms || [], "o")}</div>
      <div class="tele-panel"><div class="tele-title">${esc(L("События", "Events", "Ereignisse", "Eventos"))}</div>${teleBar((T.events || []).slice(0, 12), "e")}</div>
      <div class="tele-panel"><div class="tele-title">${esc(L("Раннеры (запуски)", "Runners (launches)", "Runner (Starts)", "Runners (inicios)"))}</div>${teleBar(T.runners || [], "r")}</div>
    </div>
    <div class="hint">${esc(L("Собирается только случайный equipment-tag и агрегаты (версия, ОС, раннер, события). Отправку можно выключить в Настройках → Телеметрия.", "Only a random equipment tag and aggregates are collected (version, OS, runner, events). You can disable sending in Settings → Telemetry.", "Erfasst werden nur ein zufälliges Geräte-Tag und Aggregate (Version, OS, Runner, Ereignisse). Abschalten unter Einstellungen → Telemetrie.", "Solo se recogen un tag aleatorio del equipo y agregados (versión, SO, runner, eventos). Se puede desactivar en Ajustes → Telemetría."))}</div>
  </div>`;
}

// ---------- STATS ----------
function renderStats(): string {
  let body = "";
  if (statsLoading || !statsData) {
    body = `<div class="hint">${esc(t("st.loading"))}</div>`;
  } else if (!statsData.ok) {
    body = `<div class="warn-block">${esc(t("st.error", { c: statsData.code || statsData.error || "?" }))}</div>`;
  } else {
    const rows = (statsData.rows || []).map((r: Any) => {
      const when = r.when ? String(r.when).replace("T", " ").slice(0, 16) : "";
      const assets = (r.assets || []).map((a: Any) => `<div class="stat-asset">└ ${esc(a.name)} · ${a.mb} MB · ${a.count}</div>`).join("");
      return `<div class="stat-row"><div class="stat-head"><span class="stat-tag">${esc(r.tag)}</span><span class="stat-count">${r.count} ${esc(t("st.downloads"))}</span><span class="stat-when">${esc(when)}</span></div>${assets}</div>`;
    }).join("");
    body = `<div class="stat-total">${esc(t("st.total", { n: statsData.total || 0 }))}</div>
      <div class="hint">${esc(t("st.repo", { s: statsData.stars, f: statsData.forks, i: statsData.issues }))}</div>
      <div class="stats-list">${rows}</div>`;
  }
  const uniq = uniqueLoading ? "…" : (uniqueUsers && uniqueUsers.ok ? String(uniqueUsers.count) : (teleSummary && teleSummary.ok ? teleNum(teleSummary.total_unique) : "—"));
  body = `<div class="stat-total stat-users">${esc(t("st.unique", { n: uniq }))}</div><div class="hint">${esc(t("st.unique_hint"))}</div>` + body;
  return `<section class="page">
    <div class="page-head"><div><h1 class="page-title">${esc(t("st.title"))}</h1><div class="page-sub">${esc(t("st.hint"))}</div></div>
      <div class="head-actions"><button class="btn primary" id="btnStatsRefresh">${esc(t("st.refresh"))}</button></div></div>
    ${renderTelemetryCard()}
    <div class="card">${body}
      <div class="hint">${esc(t("st.local", { l: cfg.launches || 0, s: cfg.sessions || 0 }))}</div>
    </div>
  </section>`;
}

async function loadTelemetry(force = false) {
  if (cfg.telemetry === false) { teleSummary = { ok: false }; teleError = L("Телеметрия выключена в настройках.", "Telemetry is disabled in settings.", "Telemetrie ist deaktiviert.", "La telemetría está desactivada."); return; }
  teleLoading = true;
  try {
    teleSummary = await invite("telemetry_summary", { days: 30, force });
    teleError = "";
  } catch (e) {
    teleError = String(e);
    if (!teleSummary || !teleSummary.ok) teleSummary = { ok: false };
  }
  teleLoading = false;
}

function bindStats() {
  $("#btnStatsRefresh")?.addEventListener("click", async () => {
    paint(false);
    await Promise.all([loadStats(), loadTelemetry(true)]);
    paint(false);
  });
}

// ---------- ТЕЛЕМЕТРИЯ: отправка ----------
let teleBooted = false;
let teleHeartbeatTimer: any = null;
async function telemetrySend(cmd: string, args: Any): Promise<Any> {
  if (!cfg || cfg.telemetry === false) return {};
  try { return await invite(cmd, args); } catch { return {}; }
}
async function telemetryBoot() {
  if (teleBooted) return;
  teleBooted = true;
  if (cfg.telemetry === false) return;
  const tag = deviceId();
  const first = (() => { try { const f = localStorage.getItem("larpx.tele.installed") === "1"; if (!f) localStorage.setItem("larpx.tele.installed", "1"); return !f; } catch { return false; } })();
  const r = await telemetrySend("telemetry_register", { tag, appVersion: version, os: platformOs(), arch: "x64", first });
  if (r && r.ok) {
    try { localStorage.setItem("larpx.tele.installed", "1"); } catch { /* ignore */ }
    uniqueUsers = { ok: true, count: Number(r.total || 0) };
  }
  if (teleHeartbeatTimer) clearInterval(teleHeartbeatTimer);
  teleHeartbeatTimer = setInterval(() => { if (!document.hidden && cfg.telemetry !== false) telemetryHeartbeat(); }, 10 * 60 * 1000);
}
function telemetryHeartbeat() {
  if (!cfg || cfg.telemetry === false) return;
  telemetrySend("telemetry_heartbeat", { tag: deviceId(), appVersion: version, os: "", arch: "x64" });
}
function telemetryStop() { if (teleHeartbeatTimer) { clearInterval(teleHeartbeatTimer); teleHeartbeatTimer = null; } }
function telemetryEvent(name: string, runner = "", extra = "") {
  if (!cfg || cfg.telemetry === false) return;
  telemetrySend("telemetry_event", { tag: deviceId(), name, runner, extra: extra || null });
}
function platformOs(): string { return ""; }

// ---------- ДИАГНОСТИКА УСТАНОВКИ ----------
function renderDiagCard(): string {
  const d = diagData;
  if (!d) return "";
  if (!d.ok) return `<div class="card diag-card"><div class="card-head"><h3>${esc(L("Диагностика установки", "Install diagnostics", "Installationsdiagnose", "Diagnóstico"))}</h3></div><div class="warn-block">${esc(String(d.error || "?"))}</div></div>`;
  const checks = (d.checks || []).map((c: Any) => `<span class="diag-chip ${c.ok ? "ok" : "bad"}">${c.ok ? "✓" : "✕"} ${esc(c.name)}</span>`).join("");
  const copyBtn = `<button class="btn ghost" id="btnDiagCopy">${esc(L("Скопировать отчёт", "Copy report", "Bericht kopieren", "Copiar informe"))}</button>`;
  return `<div class="card diag-card">
    <div class="card-head"><h3>${esc(L("Диагностика установки", "Install diagnostics", "Installationsdiagnose", "Diagnóstico de instalación"))}</h3>${copyBtn}</div>
    <div class="diag-row"><span>${esc(L("Версия", "Version", "Version", "Versión"))}</span><b>v${esc(d.version || version)}</b></div>
    <div class="diag-row"><span>${esc(L("Система", "System", "System", "Sistema"))}</span><b>${esc(d.os || "")}</b></div>
    <div class="diag-row"><span>${esc(L("Раннер", "Runner", "Runner", "Runner"))}</span><b>${esc(d.runtime_kind || "none")} · ${esc(d.runtime || "—")}</b></div>
    <div class="diag-row"><span>${esc(L("Папка игры", "Game folder", "Spielordner", "Carpeta del juego"))}</span><b>${esc(d.game_dir || "—")} ${d.game_ok ? "✓" : "✕"}</b></div>
    <div class="diag-chips">${checks}</div>
    <div class="hint">${esc(L("Отчёт содержит только пути и версии — без личных данных.", "The report contains only paths and versions — no personal data.", "Der Bericht enthält nur Pfade und Versionen — keine persönlichen Daten.", "El informe solo contiene rutas y versiones — sin datos personales."))}</div>
  </div>`;
}
function bindDiag() {
  $("#btnDiagCopy")?.addEventListener("click", async () => {
    const d = diagData; if (!d) return;
    const text = JSON.stringify({ version: d.version, os: d.os, arch: d.arch, runtime_kind: d.runtime_kind, runtime: d.runtime, game_dir: d.game_dir, game_ok: d.game_ok, checks: d.checks, data: d.data }, null, 2);
    try { await navigator.clipboard.writeText(text); toast(L("Отчёт скопирован в буфер обмена.", "Report copied to clipboard.", "Bericht in die Zwischenablage kopiert.", "Informe copiado al portapapeles."), "ok"); }
    catch (e) { toast(String(e), "error"); }
  });
}
async function loadDiag() {
  try { diagData = await invite("self_diagnostics"); } catch (e) { diagData = { ok: false, error: String(e) }; }
}

// ---------- LOGS ----------
function renderLogs(): string {
  return `<section class="page">
    <div class="page-head"><div><h1 class="page-title">${esc(t("nav.logs"))}</h1><div class="page-sub">${esc(logPath || "")}</div></div>
      <div class="head-actions"><button class="btn ghost" id="btnLogRefresh">${esc(t("refresh"))}</button><button class="btn ghost" id="btnLogOpen">${esc(t("logs.open"))}</button></div></div>
    <div class="card">${renderLogBox("logsBox")}</div>
    <div class="card"><div class="card-head"><h3>app.log</h3></div><pre class="logbox small-box" id="appLogBox">${esc(appLogText || "—")}</pre></div>
  </section>`;
}

function bindLogs() {
  $("#btnLogRefresh")?.addEventListener("click", async () => {
    await refreshLog();
    try { appLogText = (await invite("app_log")).text || ""; } catch { /* ignore */ }
    paint(false);
  });
  $("#btnLogOpen")?.addEventListener("click", () => {
    const dir = logPath ? logPath.replace(/[\\/][^\\/]+$/, "") : (runtime ? runtime + "\\logs" : "");
    openFolder(dir);
  });
}

// ---------- system chip ----------
async function pollSystem() {
  try {
    const info = await invite("system_info");
    const g = info.gpu || {};
    const vram = g.ok ? `${g.vram_used_gb ?? 0}/${g.vram_gb} GB VRAM` : "VRAM —";
    sysChipCache = `${g.ok ? g.name : "GPU"} · ${vram} · CPU ${info.cpu_pct ?? 0}% · RAM ${info.ram_used_gb ?? 0}/${info.ram_total_gb ?? 0} GB`;
    if (g.ok) { sysGpuName = String(g.name || "GPU"); sysVramGb = Number(g.vram_gb || 0); }
    const el = $("#chipSys");
    if (el) el.textContent = sysChipCache;
  } catch { /* ignore */ }
}

// ---------- CHAT ----------
function chatTime(ts: number): string {
  try { return new Date(ts).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" }); } catch { return ""; }
}

function mdLite(src: string): string {
  const codes: string[] = [];
  let s = esc(src);
  s = s.replace(/```[a-zA-Z0-9_-]*\n?([\s\S]*?)```/g, (_m, c) => {
    const i = codes.length;
    codes.push(`<pre class="chat-code">${String(c).replace(/\n$/, "")}</pre>`);
    return `\u0001${i}\u0001`;
  });
  s = s.replace(/`([^`\n]+)`/g, `<code class="chat-inline">$1</code>`);
  s = s.replace(/\*\*([^*]+)\*\*/g, `<b>$1</b>`);
  s = s.replace(/^#{1,4}\s?(.+)$/gm, `<b class="chat-h">$1</b>`);
  s = s.replace(/^\s*[-•*]\s+(.+)$/gm, `<div class="chat-li">• $1</div>`);
  s = s.replace(/^\s*(\d+[.)])\s+(.+)$/gm, `<div class="chat-li">$1 $2</div>`);
  s = s.replace(/\n{2,}/g, `<div class="chat-gap"></div>`);
  s = s.replace(/\n/g, `<br>`);
  s = s.replace(/\u0001(\d+)\u0001/g, (_m, i) => codes[Number(i)] || "");
  return s;
}

function aiProviderLabel(): string {
  return MODEL_LABELS[aiProvider] || t("ai.auto");
}
function chatMsgsHtml(): string {
  const parts: string[] = [];
  if (chatMsgs.length === 0) {
    parts.push(`<div class="msg assistant"><div class="msg-avatar ai">AI</div><div class="msg-body"><div class="msg-bubble">${mdLite(t("chat.welcome"))}</div></div></div>`);
  }
  chatMsgs.forEach((m, i) => {
    const reacts = CHAT_EMOJI.map((e) => {
      const r = (m.reactions || {})[e];
      const n = r && r.n ? r.n : 0;
      return `<button class="react ${r && r.mine ? "mine" : ""}" data-react="${i}" data-emoji="${e}" title="${e}">${e}${n > 0 ? `<b>${n}</b>` : ""}</button>`;
    }).join("");
    const avatar = m.role === "assistant" ? `<div class="msg-avatar ai">AI</div>` : `<div class="msg-avatar user"><img src="/media/avatar-small.png" alt=""/></div>`;
    const rate = m.role === "assistant" ? (m.rating
      ? `<div class="msg-rate"><span class="rated">★ ${m.rating}/10</span></div>`
      : `<div class="msg-rate"><span class="rate-lbl">${esc(t("rating.title"))}</span><span class="rate-btns">${Array.from({ length: 10 }, (_, k) => `<button class="rate-btn" data-rate="${i}" data-val="${k + 1}">${k + 1}</button>`).join("")}</span></div>`) : "";
    parts.push(`<div class="msg ${m.role}">
      ${avatar}
      <div class="msg-body">
        <div class="msg-bubble">${mdLite(m.text)}</div>
        <div class="msg-meta"><span>${esc(chatTime(m.time))}</span>${m.model ? `<span class="msg-model">· ${esc(m.model)}</span>` : ""}<button class="msg-copy" data-copy="${i}" title="copy">⧉</button></div>
        <div class="msg-reactions">${reacts}</div>
        ${rate}
      </div>
    </div>`);
  });
  if (chatBusy) {
    parts.push(`<div class="msg assistant typing"><div class="msg-avatar ai">AI</div><div class="msg-body"><div class="msg-bubble"><span class="typing-dots"><i></i><i></i><i></i></span> ${esc(chatWait > 0 ? t("chat.wait", { s: chatWait }) : t("chat.thinking"))}</div></div></div>`);
  }
  return parts.join("");
}
function renderChatMessages() {
  const box = $("#chatScroll");
  if (!box) return;
  box.innerHTML = chatMsgsHtml();
  scrollChat();
}

function scrollChat() {
  const s = $("#chatScroll");
  if (!s) return;
  const stick = () => { s.scrollTop = s.scrollHeight; };
  stick();
  requestAnimationFrame(stick);
  setTimeout(stick, 120);
  if (typeof ResizeObserver !== "undefined") {
    if (!(s as any).__ro) {
      const ro = new ResizeObserver(() => stick());
      ro.observe(s);
      (s as any).__ro = ro;
    }
  }
}

function aiSettingsHtml(): string {
  if (!chatSettingsOpen) return "";
  const provs: [string, string][] = [["auto", t("ai.auto")], ["am/laguna-xs-2.1", MODEL_LABELS["am/laguna-xs-2.1"]], ["am/nemotron-3.5-lightning-30b-a3b", MODEL_LABELS["am/nemotron-3.5-lightning-30b-a3b"]], ["am/nemotron-3-nano-omni-30b-a3b-reasoning", MODEL_LABELS["am/nemotron-3-nano-omni-30b-a3b-reasoning"]], ["ag/gemini-2.5-flash-lite", MODEL_LABELS["ag/gemini-2.5-flash-lite"]], ["ag/gemini-3.5-flash-lite", MODEL_LABELS["ag/gemini-3.5-flash-lite"]], ["cc/claude-haiku-5-5", MODEL_LABELS["cc/claude-haiku-5-5"]], ["am/nemotron-3-ultra-550b-a55b", MODEL_LABELS["am/nemotron-3-ultra-550b-a55b"]], ["pollinations", "GPT-6 Luna"]];
  return `<div class="ai-panel">
    <div class="ai-panel-head"><b>${esc(t("ai.settings"))}</b><span class="hint">${esc(t("ai.provider"))}</span></div>
    <div class="ai-prov-grid">${provs.map(([v, k]) => `<button class="ai-prov ${aiProvider === v ? "on" : ""}" data-provider="${v}">${esc(k)}</button>`).join("")}</div>
    <div class="hint" style="margin-top:6px">${esc(L("Бесплатные модели — без лимита. Платные (Gemini, Claude): " + paidUsed() + "/" + DAILY_PAID_LIMIT + " за сегодня", "Free models — unlimited. Paid (Gemini, Claude): " + paidUsed() + "/" + DAILY_PAID_LIMIT + " today", "Kostenlose Modelle — unbegrenzt. Kostenpflichtig (Gemini, Claude): " + paidUsed() + "/" + DAILY_PAID_LIMIT + " heute", "Modelos gratis — sin límite. De pago (Gemini, Claude): " + paidUsed() + "/" + DAILY_PAID_LIMIT + " hoy"))}</div>
    <div class="hint vpn-note">${esc(t("ai.vpn_hint"))}</div>
  </div>`;
}

function renderChat(): string {
  const quick = ["chat.q1", "chat.q2", "chat.q3", "chat.q4", "chat.q5", "chat.q6", "chat.q7", "chat.q8", "chat.q9", "chat.q10", "chat.q11", "chat.q12", "chat.q13", "chat.q14"];
  return `<section class="page chat-page">
    <div class="page-head">
      <div>
        <h1 class="page-title">${esc(t("chat.title"))}</h1>
        <div class="page-sub">${esc(t("chat.sub"))}</div>
      </div>
      <div class="head-actions">
        <span class="chip accent chat-model-chip">✦ ${esc(aiProviderLabel())}</span>
        <button class="btn ghost small" id="btnChatAiSettings">⚙ ${esc(t("ai.settings"))}</button>
        <button class="btn ghost small" id="btnChatClear">${esc(t("chat.clear"))}</button>
      </div>
    </div>
    <div class="card chat-card">
      ${aiSettingsHtml()}
      <div class="chat-scroll" id="chatScroll">${chatMsgsHtml()}</div>
      <div class="chat-quick">${quick.map((k) => `<button class="chat-q" data-chat-q="${k}">${esc(t(k))}</button>`).join("")}</div>
      <div class="chat-input-row">
        <textarea class="chat-input" id="chatInput" rows="1" placeholder="${esc(t("chat.placeholder"))}"></textarea>
        <button class="btn primary chat-send" id="btnChatSend">${esc(t("chat.send"))}</button>
      </div>
      <div class="hint chat-note">${esc(t("chat.context_note"))}</div>
    </div>
  </section>`;
}
function bindChat() {
  scrollChat();
  const send = async () => {
    const inp = $("#chatInput") as HTMLTextAreaElement | null;
    const text = (inp?.value || "").trim();
    if (!text || chatBusy) return;
    if (inp) inp.value = "";
    await sendChat(text);
  };
  $("#btnChatSend")?.addEventListener("click", send);
  const inp = $("#chatInput") as HTMLTextAreaElement | null;
  inp?.addEventListener("keydown", (e: KeyboardEvent) => {
    if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); send(); }
  });
  inp?.addEventListener("input", () => {
    inp.style.height = "auto";
    inp.style.height = Math.min(120, inp.scrollHeight) + "px";
  });
  document.querySelectorAll<HTMLElement>(".chat-q").forEach((b) => {
    b.addEventListener("click", () => {
      const k = b.dataset.chatQ || "";
      if (k) sendChat(t(k));
    });
  });
  $("#btnChatAiSettings")?.addEventListener("click", () => {
    chatSettingsOpen = !chatSettingsOpen;
    playCue("click");
    paint(false);
  });
  document.querySelectorAll<HTMLElement>(".ai-prov").forEach((b) => {
    b.addEventListener("click", async () => {
      const v = b.dataset.provider || "auto";
      aiProvider = v;
      await persist({ ai_provider: v });
      playCue("click");
      paint(false);
    });
  });
  $("#chatScroll")?.addEventListener("click", async (e: MouseEvent) => {
    const el = e.target as HTMLElement;
    const rateBtn = el.closest(".rate-btn") as HTMLElement | null;
    if (rateBtn) {
      const i = parseInt(rateBtn.dataset.rate || "-1", 10);
      const val = parseInt(rateBtn.dataset.val || "0", 10);
      const m = chatMsgs[i];
      if (!m || m.rating || val < 1) return;
      m.rating = Math.min(10, Math.max(1, val));
      saveChat();
      renderChatMessages();
      playCue("ok");
      const q = [...chatMsgs.slice(0, i)].reverse().find((x) => x.role === "user")?.text || "";
      try {
        const res: any = await invite("feedback_send", { rating: m.rating, comment: "", question: q, answer: m.text, provider: m.provider || m.model || "" });
        if (res && res.remote) toast(t("rating.thanks"), "ok"); else toast(t("rating.local"), "warn");
      } catch { toast(t("rating.local"), "warn"); }
      return;
    }
    const reactBtn = el.closest(".react") as HTMLElement | null;
    if (reactBtn) {
      const i = parseInt(reactBtn.dataset.react || "-1", 10);
      const emoji = reactBtn.dataset.emoji || "";
      const m = chatMsgs[i];
      if (!m || !emoji) return;
      if (!m.reactions) m.reactions = {};
      const r = m.reactions[emoji] || { n: 0, mine: false };
      if (r.mine) { r.n = Math.max(0, r.n - 1); r.mine = false; }
      else { r.n += 1; r.mine = true; }
      if (r.n <= 0) delete m.reactions[emoji]; else m.reactions[emoji] = r;
      playCue("click");
      saveChat();
      renderChatMessages();
      return;
    }
    const copyBtn = el.closest(".msg-copy") as HTMLElement | null;
    if (copyBtn) {
      const i = parseInt(copyBtn.dataset.copy || "-1", 10);
      const m = chatMsgs[i];
      if (m) {
        try { await navigator.clipboard.writeText(m.text); toast(t("t.copied"), "ok"); } catch { /* ignore */ }
      }
    }
  });
  $("#btnChatClear")?.addEventListener("click", async () => {
    const ok = await confirmModal(t("chat.clear") + "?");
    if (!ok) return;
    chatMsgs = [];
    saveChat();
    renderChatMessages();
  });
}
async function buildPcContext(): Promise<string> {
  const lines: string[] = [];
  try {
    const info: Any = await invite("system_info");
    const g: Any = info.gpu || {};
    lines.push(g.ok ? `GPU: ${g.name}, ${g.util}%, ${g.temp}C, VRAM ${g.vram_used_gb}/${g.vram_gb}GB` : "GPU: nvidia-smi недоступен");
    lines.push(`CPU ${info.cpu_pct}%, RAM ${info.ram_used_gb}/${info.ram_total_gb}GB`);
  } catch { /* ignore */ }
  try {
    const d: Any = await invite("disk_report");
    const ds = (d.drives || []).map((x: Any) => `${x.drive} ${x.free_gb}/${x.total_gb}GB${x.active ? "*" : ""}`).join(" ");
    if (ds) lines.push(`Диски(свободно/всего): ${ds}`);
  } catch { /* ignore */ }
  try {
    const gs: Any = await invite("game_status");
    lines.push(`Игра: ${gs.running ? "запущена pid " + (gs.pid || "?") : "не запущена"}${gs.error_line ? "; ошибка: " + String(gs.error_line).slice(0, 120) : ""}`);
  } catch { /* ignore */ }
  lines.push(`Игра в: ${gameDir || "нет"}; раннер: ${runtime || "нет"} (${runtimeKind})`);
  if (runners.length) lines.push(`Раннеры: ${runners.map((r: Any) => `${r.name}[${r.kind}]`).join(", ")}`);
  lines.push(`Настройки: ${profile.profile || "?"} fps=${profile.fps || "?"} budget=${profile.budget || "?"} upscaler=${profile.upscaler || "?"} fg=${profile.fg || "?"}; оверлей=${!!overlayVisible}`);
  try {
    const v: Any = await invite("vram_candidates");
    const it = (v.items || []).slice(0, 5).map((p: Any) => `${p.name} ${p.mb}MB`).join(", ");
    if (it) lines.push(`Топ VRAM/RAM: ${it}`);
  } catch { /* ignore */ }
  try {
    const c: Any = await invite("crash_diag", { gameDir });
    const errs: string[] = (c.errors || []).slice(0, 3), hot: string[] = (c.hotspots || []).slice(0, 3), dlls: string[] = (c.empty_dlls || []).slice(0, 4);
    if (errs.length || hot.length || dlls.length) lines.push((`Краши: ${errs.join(" | ") || "нет"}${hot.length ? "; места: " + hot.join(" | ") : ""}${dlls.length ? "; пустые DLL: " + dlls.join(",") : ""}`).slice(0, 420));
  } catch { /* ignore */ }
  try {
    const lg: Any = await invite("read_play_log_cmd");
    const raw = String(lg.text || "").split(/\r?\n/).map((s) => s.trim()).filter(Boolean);
    const imp = raw.filter((s) => /(error|err\b|fail|crash|exception|fatal|warn|assert|d3d|gpu|vulkan)/i.test(s));
    const uniq = Array.from(new Set([...imp.slice(-5), ...raw.slice(-5)])).slice(-8).join(" | ");
    if (uniq) lines.push(("Лог (важное): " + uniq).slice(0, 650));
  } catch { /* ignore */ }
  return lines.join("\n").slice(0, 1800);
}

function localAdvice(): string {
  const out: string[] = [];
  if (sysChipCache) out.push(`• ${sysChipCache}`);
  const ds: Any[] = (diskData && Array.isArray(diskData.drives)) ? diskData.drives : [];
  if (ds.length) out.push(`• ${t("disk.drives")}: ` + ds.map((d) => `${d.drive} ${d.free_gb}/${d.total_gb} GB`).join(", "));
  out.push(`• ${gameDir ? t("notify.game_found", { p: gameDir }) : t("notify.game_missing")}`);
  out.push(`• ${t("chat.off_1")}`);
  out.push(`• ${t("chat.off_2")}`);
  out.push(`• ${t("chat.off_3")}`);
  return out.join("\n");
}

function offlineDiagnostics(err: string): string {
  return t("chat.offline", { e: err }) + "\n\n" + localAdvice();
}

async function requestAI(msgs: any[]): Promise<any> {
  const clean = msgs.map((m) => ({ role: m.role, content: m.content }));
  let last: any = { ok: false, error: "no_provider" };
  const anyModel = async (model: string) => {
    try {
      const res: any = await invite("anymodel_chat", { messages: clean, model });
      if (res && res.ok && res.reply) return { ...res, provider: "anymodel", model: res.model || model };
      last = { ...(res || { ok: false }), provider: "anymodel", model };
    } catch (e) { last = { ok: false, error: String(e), provider: "anymodel", model }; }
    return null;
  };
  const pollinations = async () => {
    const r = await pollinationsChat(msgs);
    if (r) return r;
    last = { ...lastErrPoll, anymodel_error: last && last.provider === "anymodel" ? (last.error || "") : "" };
    return null;
  };
  if (aiProvider === "pollinations") return (await pollinations()) || last;
  if (Object.prototype.hasOwnProperty.call(MODEL_LABELS, aiProvider)) {
    const r = await anyModel(aiProvider);
    return r || last;
  }
  for (const m of AUTO_ANY_MODELS) {
    const r = await anyModel(m);
    if (r) return r;
  }
  return (await pollinations()) || last;
}

async function pollinationsChat(msgs: any[]): Promise<any> {
  let res: any = null;
  for (let attempt = 0; attempt < 3; attempt++) {
    res = await invite("chat_send", { messages: msgs, model: "openai" });
    if (res && res.ok) break;
    if (res && res.rate && attempt < 2) {
      const waitSec = Math.min(90, Math.max(1, Number(res.retry_after) || 45));
      for (let left = waitSec; left > 0; left--) {
        chatWait = left;
        renderChatMessages();
        scrollChat();
        await sleep(1000);
      }
      chatWait = 0;
      renderChatMessages();
      continue;
    }
    break;
  }
  if (res && res.ok && res.reply) return { ...res, provider: "pollinations", model: res.model || "gpt-6-luna" };
  lastErrPoll = { ...(res || { ok: false, error: "error" }), provider: "pollinations", vpn: true };
  return null;
}
let lastErrPoll: any = { ok: false, error: "error", provider: "pollinations" };
const chatTimes: number[] = [];
function paidKey(): string { return paidDailyKey(new Date()); }
function paidUsed(): number { try { return parseInt(localStorage.getItem(paidKey()) || "0", 10) || 0; } catch { return 0; } }
function bumpPaid(): void { try { localStorage.setItem(paidKey(), String(paidUsed() + 1)); } catch { /* ignore */ } }
const OFFTOPIC_RE = /(домашк|гдз|реши\s+задач|помоги\s+с\s+урок|сочинен|реферат|эссе|стих|анекдот|шутк|столиц[аеы]\s+росси|2\s*\+\s*2|сколько\s+будет\s+\d|переведи|translate|погод|гороскоп|рецепт|сериал|фильм|музык|песн|порно|секс|ставк|казино|крипт|заработ|президент|политик|выбор[ыа]|войн|теракт|религи|любов|свидан|кто\s+ты|сколько\s+тебе\s+лет|напиши\s+программ|сделай\s+сайт)/i;
const TECH_RE = /(fps|пк|комп|видеокарт|gpu|cpu|ram|vram|озу|процессор|gta|гта|лаунчер|larpx|краш|вылет|ошибк|тормоз|лаг|фриз|производительн|настройк|раннер|larp|vodka|мод|шейдер|оверлей|драйвер|диск|память|виндовс|windows|игр[ауые]|запуск|скач|обнов|стрим|dlss|fsr|разрешени|температур|перегрев|монитор|интернет|сеть|ping|пинг)/i;
function chatGuard(q: string): string | null {
  const now = Date.now();
  while (chatTimes.length && now - chatTimes[0] > 60000) chatTimes.shift();
  if (chatTimes.length && now - chatTimes[chatTimes.length - 1] < 2000) return L("Слишком часто! Подожди пару секунд и повтори.", "Too fast! Wait a couple of seconds and try again.", "Zu schnell! Warte kurz.", "¡Demasiado rápido! Espera un par de segundos.");
  if (chatTimes.length >= 10) return L("Слишком много сообщений за минуту. Перерыв 30 секунд.", "Too many messages in a minute. Pause for 30 seconds.", "Zu viele Nachrichten pro Minute. 30 Sekunden Pause.", "Demasiados mensajes por minuto. Pausa 30 segundos.");
  const s = q.toLowerCase().trim();
  if (s.length > 600) return L("Слишком длинное сообщение — до 600 символов.", "Message too long — max 600 characters.", "Nachricht zu lang — max. 600 Zeichen.", "Mensaje demasiado largo — máx. 600 caracteres.");
  const prevUser = [...chatMsgs].reverse().find((m) => m.role === "user");
  if (prevUser && String(prevUser.text).trim().toLowerCase() === s && now - prevUser.time < 20000) return L("Ты только что отправил это же сообщение. Не флуди 🙂", "You just sent the same message. Please don't spam 🙂", "Du hast gerade dieselbe Nachricht gesendet. Kein Spam 🙂", "Acabas de enviar el mismo mensaje. Sin spam 🙂");
  const mathOnly = /^[\d\s()+*\-\/=.,?]+$/.test(s);
  if (mathOnly || (OFFTOPIC_RE.test(s) && !TECH_RE.test(s))) return L("Я помогаю только с лаунчером LarpX, GTA VI, компьютером и производительностью. Школьные задачи, политика, рецепты, переводы и прочий оффтоп — не ко мне 🙂", "I only help with the LarpX launcher, GTA VI, computers and performance. Homework, politics, recipes, translations and other off-topic stuff are outside my scope 🙂", "Ich helfe nur bei LarpX, GTA VI, PC und Performance. Hausaufgaben, Politik, Rezepte, Übersetzungen und anderes Off-Topic — nicht bei mir 🙂", "Solo ayudo con LarpX, GTA VI, PC y rendimiento. Deberes, política, recetas, traducciones y otros temas fuera de lugar — no conmigo 🙂");
  chatTimes.push(now);
  return null;
}
async function sendChat(rawText: string) {
  const q = rawText.trim();
  if (!q || chatBusy) return;
  const guard = chatGuard(q);
  if (guard) {
    chatMsgs.push({ role: "user", text: q, time: Date.now(), reactions: {} });
    chatMsgs.push({ role: "assistant", text: guard, time: Date.now(), reactions: {} });
    if (chatMsgs.length > 80) chatMsgs = chatMsgs.slice(-80);
    saveChat(); renderChatMessages(); scrollChat(); playCue("warn"); return;
  }
  if (PAID_MODELS.includes(aiProvider) && paidUsed() >= DAILY_PAID_LIMIT) {
    chatMsgs.push({ role: "user", text: q, time: Date.now(), reactions: {} });
    chatMsgs.push({ role: "assistant", text: L("Дневной лимит платных моделей исчерпан (" + DAILY_PAID_LIMIT + "/" + DAILY_PAID_LIMIT + "). Выбери бесплатную модель или попробуй завтра.", "Daily limit for paid models is used up (" + DAILY_PAID_LIMIT + "/" + DAILY_PAID_LIMIT + "). Pick a free model or try tomorrow.", "Tageslimit für kostenpflichtige Modelle erreicht (" + DAILY_PAID_LIMIT + "/" + DAILY_PAID_LIMIT + "). Wähle ein kostenloses Modell oder versuche es morgen.", "Límite diario de modelos de pago agotado (" + DAILY_PAID_LIMIT + "/" + DAILY_PAID_LIMIT + "). Elige un modelo gratis o inténtalo mañana."), time: Date.now(), reactions: {} });
    if (chatMsgs.length > 80) chatMsgs = chatMsgs.slice(-80);
    saveChat(); renderChatMessages(); scrollChat(); playCue("warn"); return;
  }
  chatMsgs.push({ role: "user", text: q, time: Date.now(), reactions: {} });
  saveChat();
  chatBusy = true;
  chatWait = 0;
  renderChatMessages();
  scrollChat();
  playCue("click");
  let reply = "";
  let modelNote = "";
  let providerNote = "";
  try {
    const ctx = await buildPcContext();
    const sys = `Ты — ИИ-помощник лаунчера LarpX Next для GTA VI (PC-рекомпилятор; раннеры Larp/larpcity, CNF-Larp, VODKA). Отвечай кратко, по делу, на языке пользователя, списками. Используй только реальные данные ниже, не выдумывай цифры. Помогай только с лаунчером, игрой, ПК и производительностью; на оффтоп вежливо откажи. Настройки: профиль Series S/X, бюджет стриминга, пресеты, settings.ini, оверлей, твики, инструменты (шейдеры, диск, VRAM, краш-диагностика).\nДАННЫЕ ПК:\n${ctx}`;
    const msgs = [
      { role: "system", content: sys },
      ...chatMsgs.slice(-4).map((m) => ({ role: m.role, content: m.text })),
    ];
    const res: any = await requestAI(msgs);
    chatWait = 0;
    if (res && res.ok && res.reply) {
      reply = String(res.reply);
      modelNote = res.model ? String(res.model) : "";
      providerNote = res.provider ? String(res.provider) : "";
      if (PAID_MODELS.includes(aiProvider)) bumpPaid();
      playCue("ok");
    } else {
      const err = String(res && res.error ? res.error : "unknown");
      const prov = res && res.provider ? res.provider : "";
      if (res && res.rate) {
        reply = t("chat.rate_still", { s: res.retry_after || 45 }) + "\n\n" + localAdvice();
      } else if (prov === "pollinations" && res && res.vpn) {
        reply = `${t("chat.offline", { e: (res && res.anymodel_error) || err })}\n\n${t("ai.vpn_hint")}\n\n${localAdvice()}`;
      } else {
        reply = `${t("chat.no_provider")}\n\n${localAdvice()}`;
      }
      playCue("warn");
    }
  } catch (e) {
    chatWait = 0;
    reply = offlineDiagnostics(String(e));
  }
  chatBusy = false;
  lastQ = q;
  lastA = reply;
  lastProvider = providerNote || modelNote;
  chatMsgs.push({ role: "assistant", text: reply, time: Date.now(), reactions: {}, model: modelNote || undefined, provider: providerNote || undefined });
  if (chatMsgs.length > 80) chatMsgs = chatMsgs.slice(-80);
  saveChat();
  renderChatMessages();
  scrollChat();
}
// ---------- splash & startup notifications ----------
function splashSet(key: string, pct: number) {
  const s = $("#splashStatus");
  if (s) s.textContent = t(key);
  const b = $("#splashProgress") as HTMLElement | null;
  if (b) b.style.width = `${pct}%`;
}
function hideSplash() {
  const el = $("#splash");
  if (!el) return;
  el.classList.add("done");
  setTimeout(() => el.remove(), 700);
}

function showFluxerModal() {
  const modal = $("#modal") as HTMLElement | null;
  const box = $("#modalBox") as HTMLElement | null;
  if (!modal || !box) return;
  box.innerHTML = `<div class="tg-modal">
    <div class="tg-icon"><img src="/media/fluxer.png" alt=""/></div>
    <div class="tg-title">${esc(t("notify.fluxer_title"))}</div>
    <div class="tg-text">${esc(t("notify.fluxer_text"))}</div>
    <div class="modal-actions">
      <button class="btn ghost" id="fxLater">${esc(t("notify.later"))}</button>
      <button class="btn tg-go" id="fxGo">${esc(t("notify.fluxer_btn"))}</button>
    </div>
  </div>`;
  modal.classList.add("open");
  const close = () => { modal.classList.remove("open"); };
  $("#fxLater")?.addEventListener("click", () => { playCue("click"); close(); });
  $("#fxGo")?.addEventListener("click", () => { openUrl(FLUXER_URL); playCue("ok"); close(); });
  modal.onclick = (e: MouseEvent) => { if (e.target === modal) close(); };
}

function startupNotifications() {
  if (cfg.notify === false) return;
  const list = runners.filter((r) => r && r.kind !== "none");
  if (gameDir) toast(t("notify.game_found", { p: gameDir }), "ok");
  else toast(t("notify.game_missing"), "warn");
  setTimeout(() => {
    if (list.length) toast(t("notify.runners_found", { l: list.map((r) => portInfo(r).title).join(", ") }), "ok");
    else toast(t("notify.runners_none"), "warn");
  }, 500);
  setTimeout(() => { if (!chatBusy) showFluxerModal(); }, 1300);
}


// ---------- UPDATE MODAL ----------
function showUpdateModal() {
  const modal = $("#modal") as HTMLElement | null;
  const box = $("#modalBox") as HTMLElement | null;
  if (!modal || !box) return;
  const ver = updateInfo.latest || "";
  box.innerHTML = `<div class="upd-modal">
    <div class="upd-ic">⬆</div>
    <div class="upd-title">${esc(L("Вышла новая версия", "New version available", "Neue Version verfügbar", "Nueva versión disponible"))} ${esc(ver)}</div>
    <div class="upd-text">${esc(L("Чтобы играть и пользоваться ИИ без ошибок, обнови LarpX Next. Лаунчер скачает и установит обновление сам.", "Update LarpX Next so everything keeps working. The launcher will download and install the update automatically.", "Aktualisiere LarpX Next, damit alles funktioniert. Der Launcher lädt und installiert das Update selbst.", "Actualiza LarpX Next para que todo funcione. El launcher descargará e instalará la actualización solo."))}</div>
    <div class="upd-bar"><i id="updBar"></i></div>
    <div class="upd-status" id="updStatus">${esc(L("Текущая версия: ", "Current version: ", "Aktuelle Version: ", "Versión actual: "))}${esc(version)}</div>
    <div class="modal-actions">
      <button class="btn ghost" id="btnUpdateGithub">GitHub</button>
      <button class="btn primary" id="btnInstallUpdate">${esc(L("Обновить сейчас", "Update now", "Jetzt aktualisieren", "Actualizar ahora"))}</button>
    </div>
  </div>`;
  modal.classList.add("open");
  modal.onclick = null;
  $("#btnUpdateGithub")?.addEventListener("click", () => { if (updateInfo.url) openUrl(updateInfo.url); });
  $("#btnInstallUpdate")?.addEventListener("click", async () => {
    let url = updateInfo.asset || "";
    if (!url) {
      try { const rr: Any = await invite("check_update"); if (rr && rr.ok && rr.asset) { url = String(rr.asset); updateInfo.asset = url; updateInfo.latest = rr.latest || updateInfo.latest; } } catch { /* ignore */ }
    }
    if (!url && updateInfo.latest) {
      const tag = String(updateInfo.latest).trim();
      const ver = tag.replace(/^v/, "");
      if (ver) url = `https://github.com/sunsetcomp/LarpX/releases/download/v${ver}/LarpXNext-${ver}-win64.zip`;
    }
    const st = $("#updStatus"); const bar = $("#updBar");
    if (!url) { if (st) st.textContent = L("Не найден файл обновления — открой GitHub.", "Update file not found — open GitHub.", "Update-Datei nicht gefunden — öffne GitHub.", "No se encontró el archivo — abre GitHub."); return; }
    const btn = $("#btnInstallUpdate") as HTMLButtonElement | null; if (btn) btn.disabled = true;
    if (st) st.textContent = L("Скачиваю обновление…", "Downloading update…", "Lade Update herunter…", "Descargando actualización…");
    let pct = 8; const iv = setInterval(() => { pct = Math.min(90, pct + 4); if (bar) (bar as HTMLElement).style.width = pct + "%"; }, 900);
    try {
      const res: Any = await invite("install_update", { url });
      clearInterval(iv);
      if (res && res.ok) {
        if (bar) (bar as HTMLElement).style.width = "100%";
        if (st) st.textContent = L("Устанавливаю и перезапускаю…", "Installing and restarting…", "Installiere und starte neu…", "Instalando y reiniciando…");
      } else {
        if (st) st.textContent = L("Ошибка: ", "Error: ", "Fehler: ", "Error: ") + String(res && res.error ? res.error : "?");
        if (btn) btn.disabled = false;
      }
    } catch (e) {
      clearInterval(iv);
      if (st) st.textContent = L("Ошибка: ", "Error: ", "Fehler: ", "Error: ") + String(e);
      if (btn) btn.disabled = false;
    }
  });
}

// ---------- NEWS ----------
const NEWS: Any[] = [
  { v: "3.9.0", d: "17.12.2026", items: [
    L("Продуктовая телеметрия: установки, уникальные устройства, DAU/WAU/MAU, онлайн по часам, версии, платформы, раннеры и события — на странице «Статистика»", "Product telemetry: installs, unique devices, DAU/WAU/MAU, hourly online, versions, platforms, runners and events on the Statistics page", "Produkt-Telemetrie: Installationen, eindeutige Geräte, DAU/WAU/MAU, Online pro Stunde, Versionen, Plattformen, Runner und Ereignisse auf der Statistikseite", "Telemetría de producto: instalaciones, dispositivos únicos, DAU/WAU/MAU, en línea por hora, versiones, plataformas, runners y eventos en Estadísticas"),
    L("Отправку статистики можно выключить в Настройках → Интерфейс; собираются только анонимный тег и агрегаты", "Telemetry can be turned off in Settings → Interface; only an anonymous tag and aggregates are collected", "Telemetrie ist abschaltbar unter Einstellungen → Oberfläche; erfasst werden nur ein anonymes Tag und Aggregate", "La telemetría se puede desactivar en Ajustes → Interfaz; solo se recogen un tag anónimo y agregados"),
    L("Диагностика установки в «Инструментах»: проверка файлов, пути, версия Windows и копирование отчёта одним кликом", "Install diagnostics in Tools: file checks, paths, Windows version and one-click report copy", "Installationsdiagnose in Werkzeuge: Dateiprüfung, Pfade, Windows-Version und Bericht mit einem Klick kopieren", "Diagnóstico de instalación en Herramientas: comprobación de archivos, rutas, versión de Windows y copia del informe en un clic"),
    L("Автопилот настроек: подбор пресета по видеокарте и объёму ОЗУ; починен запуск VODKA (не учитывался в статистике запусков), сетевой слой для ИИ и отзывов, стабильность MQTT", "Auto-tune settings: preset picked from GPU and RAM; fixed VODKA launches not counted in stats, unified network layer for AI/feedback, MQTT reconnect stability", "Auto-Tuning: Preset nach GPU und RAM; VODKA-Starts werden gezählt, einheitliche Netzwerkschicht für KI/Feedback, stabile MQTT-Verbindung", "Ajuste automático: preset según GPU y RAM; corregidos los inicios de VODKA en las estadísticas, capa de red unificada para IA/feedback y estabilidad MQTT")
  ] },
  { v: "3.8.0", d: "17.12.2026", items: [
    L("Новый интерфейс в духе Americas Launcher: сайдбар с секциями Play / Library / Community, главная с лентой раннеров и крупной карточкой активного раннера", "New interface inspired by Americas Launcher: sidebar with Play / Library / Community sections, a home page with a runner rail and a large active-runner hero card", "Neue Oberfläche im Stil von Americas Launcher: Seitenleiste mit Play / Library / Community, Startseite mit Runner-Leiste und großer Hero-Karte des aktiven Runners", "Nueva interfaz inspirada en Americas Launcher: barra lateral con secciones Play / Library / Community, inicio con lista de runners y gran tarjeta del runner activo"),
    L("Настройки переехали в левое меню разделов: Game profile, Quick presets, Interface, Folders, Extra settings", "Settings now use a left section menu: Game profile, Quick presets, Interface, Folders, Extra settings", "Einstellungen mit linkem Bereichsmenü: Game profile, Quick presets, Interface, Folders, Extra settings", "Ajustes con menú de secciones a la izquierda: Game profile, Quick presets, Interface, Folders, Extra settings"),
    L("Окно лаунчера по умолчанию 1120×640 (минимум 980×560) — целиком помещается на экране", "The launcher window now defaults to 1120×640 (minimum 980×560) and fits comfortably on screen", "Das Launcher-Fenster ist standardmäßig 1120×640 (Minimum 980×560) und passt bequem auf den Bildschirm", "La ventana del launcher ahora es de 1120×640 por defecto (mínimo 980×560) y cabe cómodamente en pantalla")
  ] },
  { v: "3.7.0", d: "17.12.2026", items: [
    L("Английский язык теперь по умолчанию у всех; при обновлении язык один раз переключается на английский, RU/DE/ES можно выбрать в настройках", "English is now the default language for everyone; after updating it switches to English once, and you can pick RU/DE/ES in Settings anytime", "Englisch ist jetzt die Standardsprache für alle; nach dem Update wird einmalig auf Englisch umgestellt, RU/DE/ES sind jederzeit in den Einstellungen wählbar", "El inglés ahora es el idioma predeterminado para todos; tras actualizar se cambia una vez al inglés y puedes elegir RU/DE/ES en Ajustes"),
    L("Улучшен английский перевод интерфейса и чата", "Improved English translation across the interface and chat", "Englische Übersetzung für Oberfläche und Chat verbessert", "Mejorada la traducción al inglés de la interfaz y el chat")
  ] },
  { v: "3.6.3", d: "16.12.2026", items: [
    L("Исправлен общий чат: онлайн-счётчик и сообщения теперь работают в реальном времени", "Fixed community chat: online counter and messages now work in real time", "Community-Chat behoben: Online-Zähler und Nachrichten funktionieren jetzt in Echtzeit", "Chat general corregido: contador en línea y mensajes funcionan en tiempo real"),
    L("История сообщений чата сохраняется после перезапуска и обновления лаунчера", "Chat history is kept after restart and launcher update", "Chat-Verlauf bleibt nach Neustart und Launcher-Update erhalten", "El historial del chat se conserva tras reiniciar y actualizar el launcher")
  ] },
  { v: "3.6.1", d: "16.12.2026", items: [
    L("Исправлено автообновление: ссылка на файл больше не теряется, установка стала надёжнее", "Fixed in-app update: the download link is no longer lost and installation is more reliable", "In-App-Update behoben: Download-Link geht nicht mehr verloren, Installation zuverlässiger", "Actualización corregida: el enlace de descarga ya no se pierde y la instalación es más fiable")
  ] },
  { v: "3.6.0", d: "16.12.2026", items: [
    L("Общий чат: антифлуд — кулдаун 1.5 с, не более 5 сообщений за 10 с и 15 в минуту, защита от повторов и спама одинаковыми символами", "Community chat: anti-flood — 1.5 s cooldown, max 5 messages per 10 s and 15 per minute, protection against repeated messages and character spam", "Community-Chat: Anti-Flood — 1,5 s Abklingzeit, max. 5 Nachrichten pro 10 s und 15 pro Minute, Schutz vor Wiederholungen", "Chat general: antiflood — espera de 1,5 s, máx. 5 mensajes cada 10 s y 15 por minuto, protección contra repeticiones"),
    L("Флудеры на приёме автоматически игнорируются на 30 секунд у всех участников", "Flooders are automatically ignored for 30 seconds by all participants", "Flooder werden von allen Teilnehmern automatisch 30 Sekunden lang ignoriert", "Los flooders se ignoran automáticamente durante 30 segundos")
  ] },
  { v: "3.5.0", d: "16.12.2026", items: [
    L("Общий чат переведён на реальное время (MQTT): сообщения, реакции, ответы, онлайн и «печатает…» приходят мгновенно, без опроса раз в 4 секунды", "Community chat is now real-time (MQTT): messages, reactions, replies, online status and “typing…” arrive instantly without 4-second polling", "Community-Chat auf Echtzeit (MQTT): Nachrichten, Reaktionen, Antworten, Online und Tippen kommen sofort", "Chat general en tiempo real (MQTT): mensajes, reacciones, respuestas, en línea y escribiendo llegan al instante"),
    L("История чата хранится на брокере, модерация и закрытие чата работают мгновенно для всех", "Chat history is stored on the broker; moderation and closing the chat apply instantly for everyone", "Chat-Verlauf wird auf dem Broker gespeichert; Moderation und Schließen wirken sofort", "El historial se guarda en el broker; moderación y cierre se aplican al instante")
  ] },
  { v: "3.3.0", d: "16.12.2026", items: [
    L("Новая архитектура: сетевой слой net.rs, модули community.rs и update.rs с юнит-тестами", "New architecture: net.rs network layer, community.rs and update.rs modules with unit tests", "Neue Architektur: net.rs-Netzwerkschicht, Module community.rs und update.rs mit Unit-Tests", "Nueva arquitectura: capa net.rs, módulos community.rs y update.rs con pruebas"),
    L("Конфигурация ИИ вынесена в aiConfig.ts; добавлены CI, скрипты сборки/версии/проверки i18n", "AI config moved to aiConfig.ts; added CI, build/version/i18n scripts", "KI-Konfiguration in aiConfig.ts; CI, Build-/Versions-/i18n-Skripte", "Configuración de IA en aiConfig.ts; CI y scripts de compilación/versión/i18n"),
    L("Документация ARCHITECTURE.md, CONTRIBUTING.md, SECURITY.md и шаблоны issue", "Documentation: ARCHITECTURE.md, CONTRIBUTING.md, SECURITY.md and issue templates", "Dokumentation ARCHITECTURE.md, CONTRIBUTING.md, SECURITY.md und Issue-Vorlagen", "Documentación ARCHITECTURE.md, CONTRIBUTING.md, SECURITY.md y plantillas de issues")
  ] },
  { v: "3.2.2", d: "16.12.2026", items: [
    L("Новый дизайн общего чата в стиле Telegram: группировка сообщений, пузырьки, даты, плавающая панель действий и выбор реакций", "New Telegram-style design for the community chat: grouped messages, bubbles, dates, a floating action bar and a reaction picker", "Neues Telegram-Design für den Community-Chat: Nachrichtengruppen, Blasen, Datum, Aktionsleiste und Reaktionsauswahl", "Nuevo diseño del chat general estilo Telegram: mensajes agrupados, burbujas, fechas, barra de acciones y selector de reacciones"),
    L("Мини-профиль с количеством сообщений, баном и удалением сообщений прямо из профиля", "Mini profile with message count, ban and delete buttons right from the profile", "Mini-Profil mit Nachrichtenzahl, Bann und Löschen direkt aus dem Profil", "Mini perfil con número de mensajes, ban y borrar directamente"),
    L("Сворачиваемая админ-панель, исправлен сброс прокрутки чата при обновлении", "Collapsible admin panel; fixed the chat scroll position resetting on refresh", "Einklappbares Admin-Panel, Chat-Scrollen beim Aktualisieren behoben", "Panel de admin plegable, corregido el desplazamiento al actualizar")
  ] },
  { v: "3.2.2", d: "16.12.2026", items: [
    L("ИИ: добавлена модель Claude Haiku 5.5", "AI: added Claude Haiku 5.5", "KI: Claude Haiku 5.5 hinzugefügt", "IA: añadido Claude Haiku 5.5"),
    L("Антиспам, антифлуд и фильтр оффтопа в ИИ-чате", "Anti-spam, anti-flood and off-topic filter in AI chat", "Anti-Spam, Anti-Flood und Off-Topic-Filter im KI-Chat", "Antispam, antiflood y filtro de temas en el chat IA"),
    L("Экономия токенов: сжаты данные ПК, профиль и лог игры", "Token saving: PC data, game profile and game log are compressed", "Token sparen: PC-Daten, Profil und Spiel-Log kompakter", "Ahorro de tokens: datos del PC, perfil y registro compactos"),
    L("Лимит платных моделей — 12 сообщений в день на пользователя; бесплатные без лимита", "Paid models are limited to 12 messages per day per user; free models have no limit", "Limit für kostenpflichtige Modelle — 12 Nachrichten/Tag; kostenlose unbegrenzt", "Límite de modelos de pago — 12 mensajes/día; gratis sin límite"),
    L("Общий чат: ники, аватары, реакции, ответы, онлайн, набор текста, модерация", "Community chat: nicknames, avatars, reactions, replies, online presence, typing indicator, moderation", "Community-Chat: Nicknames, Avatare, Reaktionen, Antworten, Online, Tippen, Moderation", "Chat comunitario: nicks, avatares, reacciones, respuestas, en línea, escribiendo, moderación"),
    L("Лента новостей и больше готовых вопросов", "News feed and more quick questions", "News-Feed und mehr Schnellfragen", "Noticias y más preguntas rápidas"),
    L("Обновление прямо из лаунчера: скачивание и установка новой версии", "In-app updates: download and install a new version right inside the launcher", "In-App-Update: neue Version direkt im Launcher herunterladen und installieren", "Actualización dentro del launcher: descarga e instalación automática")
  ] },
  { v: "3.2.2", d: "15.12.2026", items: [L("Бесплатные и дешёвые модели AnyModel, убраны Ollama и GigaChat", "Free and low-cost AnyModel models; removed Ollama and GigaChat", "Kostenlose und günstige AnyModel-Modelle, Ollama und GigaChat entfernt", "Modelos gratis y baratos de AnyModel, eliminados Ollama y GigaChat")] },
  { v: "3.1.0", d: "14.12.2026", items: [L("Полностью переписан на Rust + Tauri 2 + TypeScript, ИИ-чат, оверлей, темы, 341 твик", "Fully rewritten in Rust + Tauri 2 + TypeScript with AI chat, overlay, themes and 341 tweaks", "Komplett neu in Rust + Tauri 2 + TypeScript, KI-Chat, Overlay, Themes, 341 Tweaks", "Reescrito en Rust + Tauri 2 + TypeScript, chat IA, overlay, temas, 341 ajustes")] }
];
function renderNews(): string {
  return `<section class="page"><div class="page-head"><div><h1 class="page-title">${esc(L("Лента новостей", "News feed", "Neuigkeiten", "Noticias"))}</h1><div class="page-sub">${esc(L("Что добавлено в новых версиях", "What's new in recent releases", "Was ist neu", "Novedades"))}</div></div></div>
  ${NEWS.map((n) => `<div class="card news-card"><div class="news-head"><span class="news-ver">v${esc(n.v)}</span><span class="news-date">${esc(n.d)}</span></div><ul class="news-list">${n.items.map((x: string) => `<li>${esc(x)}</li>`).join("")}</ul></div>`).join("")}
  </section>`;
}
function bindNews() { /* static */ }

// ---------- COMMUNITY CHAT ----------
type UC = { id: string; uid: string; nick: string; av: string; role: string; text: string; ts: number; replyTo?: string; reacts?: Record<string, string[]> };
let uchatData: Any = { closed: false, ann: "", banned: [], msgs: [] };
let uchatPres: Any = {};
let uchatTyp: Any = {};
let uchatReply: UC | null = null;
let uchatProfileUid = "";
let uchatTimer: any = null;
let uchatStarted = false;
let uchatLastTyp = 0;
let uchatSending = false;
let ucReactPicker = "";
let uchatAdminOpen = true;
let ucLastCount = 0;
let ucForceScroll = false;
let uchatAnnDraft = "";
let uchatConnected = false;
let uchatMqttBound = false;
let ucAnsweringQuestion = false;
const uchatMsgTopics = new Map<string, string>();
const uchatUsers = new Map<string, number>();
const ucSendTimes: number[] = [];
let ucLastSentText = "";
let ucLastSentAt = 0;
const ucFloodSeen: Record<string, number[]> = {};
const ucFloodMuted: Record<string, number> = {};
const UC_FLOOD = { minGapMs: 1500, shortMs: 10000, shortMax: 5, longMs: 60000, longMax: 15, dupMs: 30000 };
function ucFloodCheck(raw: string): string | null {
  const now = Date.now();
  const text = raw.replace(/\s+/g, " ").trim().toLowerCase();
  while (ucSendTimes.length && now - ucSendTimes[0] > UC_FLOOD.longMs) ucSendTimes.shift();
  const last = ucSendTimes.length ? ucSendTimes[ucSendTimes.length - 1] : 0;
  if (last && now - last < UC_FLOOD.minGapMs) return L("Антифлуд: слишком быстро! Подожди " + Math.ceil((UC_FLOOD.minGapMs - (now - last)) / 1000) + " с.", "Anti-flood: too fast! Wait " + Math.ceil((UC_FLOOD.minGapMs - (now - last)) / 1000) + " s.", "Anti-Flood: zu schnell! Warte " + Math.ceil((UC_FLOOD.minGapMs - (now - last)) / 1000) + " s.", "Antiflood: demasiado rápido. Espera " + Math.ceil((UC_FLOOD.minGapMs - (now - last)) / 1000) + " s.");
  const inShort = ucSendTimes.filter((t) => now - t <= UC_FLOOD.shortMs);
  if (inShort.length >= UC_FLOOD.shortMax) { const wait = Math.ceil((UC_FLOOD.shortMs - (now - inShort[0])) / 1000); return L("Антифлуд: не более " + UC_FLOOD.shortMax + " сообщений за 10 с. Подожди " + wait + " с.", "Anti-flood: max " + UC_FLOOD.shortMax + " messages per 10 s. Wait " + wait + " s.", "Anti-Flood: max. " + UC_FLOOD.shortMax + " Nachrichten pro 10 s. Warte " + wait + " s.", "Antiflood: máx. " + UC_FLOOD.shortMax + " mensajes cada 10 s. Espera " + wait + " s."); }
  if (ucSendTimes.length >= UC_FLOOD.longMax) { const wait = Math.ceil((UC_FLOOD.longMs - (now - ucSendTimes[0])) / 1000); return L("Антифлуд: лимит " + UC_FLOOD.longMax + " сообщений в минуту. Подожди " + wait + " с.", "Anti-flood: limit " + UC_FLOOD.longMax + " messages per minute. Wait " + wait + " s.", "Anti-Flood: Limit " + UC_FLOOD.longMax + " Nachrichten pro Minute. Warte " + wait + " s.", "Antiflood: límite de " + UC_FLOOD.longMax + " mensajes por minuto. Espera " + wait + " s."); }
  if (ucLastSentText && text === ucLastSentText && now - ucLastSentAt < UC_FLOOD.dupMs) return L("Антифлуд: не повторяй одно и то же сообщение.", "Anti-flood: please don't repeat the same message.", "Anti-Flood: wiederhole nicht dieselbe Nachricht.", "Antiflood: no repitas el mismo mensaje.");
  if (/(.)\1{11,}/.test(text)) return L("Антифлуд: слишком много одинаковых символов подряд.", "Anti-flood: too many repeated characters.", "Anti-Flood: zu viele wiederholte Zeichen.", "Antiflood: demasiados caracteres repetidos.");
  if (text.length > 500) return L("Слишком длинное сообщение — до 500 символов.", "Message too long — max 500 characters.", "Nachricht zu lang — max. 500 Zeichen.", "Mensaje demasiado largo — máx. 500 caracteres.");
  return null;
}
function ucFloodAccept(raw: string): void { const now = Date.now(); ucSendTimes.push(now); ucLastSentText = raw.replace(/\s+/g, " ").trim().toLowerCase(); ucLastSentAt = now; }
const UC_EMOJI = ["👍", "❤️", "😂", "🔥", "😮", "😢"];
const UC_AVATARS = ["🎮", "🚀", "😎", "🐺", "🦊", "👾", "🔥", "🌙", "⚡", "🎯", "👑", "🧩"];
const UC_BADWORDS = /(террор|наци|фашист|смерт|убий|путин|трамп|байден|зеленск|политик|войн|пидор|гей|секс|хуй|бля|еба|сука|нахуй|шлюх|ублюд|тварь|распад|сво|цензур|навальн|хохл|москал)/i;
function uchatMe(): any { try { const s = localStorage.getItem("larpx.uchat.me"); return s ? JSON.parse(s) : null; } catch { return null; } }
function uchatSaveMe(me: Any): void { try { localStorage.setItem("larpx.uchat.me", JSON.stringify(me)); } catch { /* ignore */ } }
function uchatOwner(): boolean { const m = uchatMe(); return !!(m && (m.owner === true || ownerPc)); }
function ucBanPush(d: Any, uid: string, nick: string): void {
  if (!Array.isArray(d.banned)) d.banned = [];
  const u = String(uid || ""), lc = String(nick || "").toLowerCase();
  if (!d.banned.some((b: any) => (u && b.uid === u) || (lc && String(b.nick || "").toLowerCase() === lc))) d.banned.push({ uid: u, nick: String(nick || ""), ts: Date.now() });
}
function ucBanDrop(d: Any, uid: string, nick: string): void {
  const u = String(uid || ""), lc = String(nick || "").toLowerCase();
  d.banned = (d.banned || []).filter((b: any) => !((u && b.uid === u) || (lc && String(b.nick || "").toLowerCase() === lc)));
}
function ucBannedBy(uid: string, nick: string): any | null {
  const u = String(uid || ""), lc = String(nick || "").toLowerCase();
  return (uchatData.banned || []).find((b: any) => (u && b.uid === u) || (lc && String(b.nick || "").toLowerCase() === lc)) || null;
}
function ucIsBanned(uid: string, nick: string): boolean { return !!ucBannedBy(uid, nick); }
function ucId(): string { return Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4); }
function ucParse(txt: string, fb: Any): Any { try { const j = JSON.parse(txt || ""); return j && typeof j === "object" ? j : fb; } catch { return fb; } }
function uchatNorm(): void {
  const d = uchatData || {};
  uchatData = { closed: !!d.closed, ann: typeof d.ann === "string" ? d.ann : "", banned: Array.isArray(d.banned) ? d.banned : [], msgs: Array.isArray(d.msgs) ? d.msgs : [] };
}
function uchatLoadCache(): void {
  try {
    const s = localStorage.getItem("larpx.uchat.cache");
    if (!s) return;
    const c = JSON.parse(s);
    if (!c || typeof c !== "object") return;
    uchatData = { closed: !!c.closed, ann: typeof c.ann === "string" ? c.ann : "", banned: Array.isArray(c.banned) ? c.banned : [], msgs: Array.isArray(c.msgs) ? c.msgs.slice(-150) : [] };
    const tp = c.topics && typeof c.topics === "object" ? c.topics : {};
    Object.keys(tp).forEach((k: string) => uchatMsgTopics.set(k, String(tp[k])));
  } catch { /* ignore */ }
}
function uchatSaveCache(): void {
  try {
    const topics: Record<string, string> = {};
    uchatMsgTopics.forEach((v, k) => { topics[k] = v; });
    localStorage.setItem("larpx.uchat.cache", JSON.stringify({ closed: !!uchatData.closed, ann: String(uchatData.ann || ""), banned: Array.isArray(uchatData.banned) ? uchatData.banned : [], msgs: (uchatData.msgs || []).slice(-150), topics }));
  } catch { /* ignore */ }
}
function uchatOnEvent(ev: Any): void {
  if (!ev || typeof ev !== "object") return;
  const kind = String(ev.kind || "");
  if (kind === "status") {
    uchatConnected = !!ev.connected;
    if (uchatConnected) {
      uchatUsers.set(deviceId(), Date.now());
      uchatPub(`larpx/stats/u/${deviceId()}`, "1", true);
      uniqueUsers = { ok: true, count: Math.max(uchatUsers.size, Number(teleSummary?.total_unique || 0), uniqueUsers && uniqueUsers.ok ? Number(uniqueUsers.count || 0) : 0) };
      const meS = uchatMe(); if (meS) uchatPing(false);
      if (page === "stats" && !statsLoading) paint(false);
    }
    if (page === "uchat") uchatRenderMsgs();
    return;
  }
  if (kind === "meta") {
    if (!ev.payload) { uchatData.closed = false; uchatData.ann = ""; uchatData.banned = []; }
    else { try { const j = JSON.parse(ev.payload); uchatData.closed = !!j.closed; uchatData.ann = typeof j.ann === "string" ? j.ann : ""; uchatData.banned = Array.isArray(j.banned) ? j.banned : []; } catch { /* ignore */ } }
    uchatSaveCache();
    if (page === "uchat") uchatRenderMsgs();
    return;
  }
  if (kind === "msg") {
    const id = String(ev.id || "");
    if (!id) return;
    if (!ev.payload) { uchatData.msgs = (uchatData.msgs || []).filter((m: UC) => m.id !== id); uchatMsgTopics.delete(id); uchatSaveCache(); if (page === "uchat") uchatRenderMsgs(); return; }
    try {
      const m = JSON.parse(ev.payload);
      if (!m || !m.id) return;
      if (m.role !== "owner" && ucIsBanned(m.uid, m.nick)) return;
      if (!ev.retained && m.uid && m.uid !== (uchatMe()?.uid || "")) {
        const now = Date.now();
        if (ucFloodMuted[m.uid] && ucFloodMuted[m.uid] > now) return;
        const arr = (ucFloodSeen[m.uid] || []).filter((t) => now - t <= 10000);
        arr.push(now); ucFloodSeen[m.uid] = arr;
        if (arr.length > 8) { ucFloodMuted[m.uid] = now + 30000; return; }
      }
      uchatMsgTopics.set(m.id, String(ev.topic || ""));
      const list: UC[] = uchatData.msgs || [];
      const idx = list.findIndex((x: UC) => x.id === m.id);
      if (idx >= 0) list[idx] = m; else list.push(m);
      list.sort((a: UC, b: UC) => Number(a.ts || 0) - Number(b.ts || 0));
      uchatData.msgs = list.slice(-150);
      uchatSaveCache();
      if (page === "uchat") { if (m.uid === (uchatMe()?.uid || "")) ucForceScroll = true; uchatRenderMsgs(); }
    } catch { /* ignore */ }
    return;
  }
  if (kind === "presence") {
    const uid = String(ev.id || "");
    if (ev.payload) { const p = ucParse(ev.payload, {}); if (p && p.nick) { p.ts = Date.now(); uchatPres[uid] = p; } } else delete uchatPres[uid];
    if (page === "uchat") uchatUpdateHeader();
    return;
  }
  if (kind === "typing") {
    const uid = String(ev.id || "");
    if (ev.payload) { const p = ucParse(ev.payload, {}); if (p && p.nick) { p.ts = Date.now(); uchatTyp[uid] = p; } } else delete uchatTyp[uid];
    if (page === "uchat") uchatUpdateTyping();
    return;
  }
  if (kind === "user") {
    const uid = String(ev.id || "");
    if (ev.payload) uchatUsers.set(uid, Date.now()); else uchatUsers.delete(uid);
    uniqueUsers = { ok: true, count: Math.max(uchatUsers.size, Number(teleSummary?.total_unique || 0)) };
    if (page === "stats") paint(false);
    return;
  }
}
function uchatUpdateHeader(): void {
  const top = $("#ucTop"); if (!top) return;
  top.innerHTML = `<span class="uc-online"><i></i>${uchatOnlineCount()} ${esc(L("онлайн", "online", "online", "en línea"))}</span>${uchatData.closed ? ` <span class="uc-closed-chip">${esc(L("закрыт", "closed", "geschlossen", "cerrado"))}</span>` : ""}${uchatConnected ? "" : ` <span class="uc-closed-chip">${esc(L("подключение…", "connecting…", "verbinde…", "conectando…"))}</span>`}`;
}
function uchatUpdateTyping(): void {
  const typ = $("#ucTyp"); if (!typ) return;
  const me = uchatMe(); const names = uchatTypingNames(me);
  typ.innerHTML = names.length ? `<span class="uc-dots"><i></i><i></i><i></i></span> ${esc(names.length === 1 ? `${names[0]} ${L("печатает…", "is typing…", "tippt…", "está escribiendo…")}` : `${names.length} ${L("человек печатают…", "people are typing…", "Personen tippen…", "personas escribiendo…")}`)}` : "";
}
function uchatPub(topic: string, payload: string, retain: boolean): void {
  invite("mqtt_publish", { topic, payload, retain }).catch(() => {});
}
function uchatPing(typing: boolean): void {
  const me = uchatMe(); if (!me || !uchatConnected) return;
  const now = Date.now();
  if (typing) { if (now - uchatLastTyp < 2500) return; uchatLastTyp = now; }
  const base = typing ? "larpx/uchat/typing/" : "larpx/uchat/presence/";
  uchatPub(`${base}${me.uid}`, JSON.stringify({ uid: me.uid, nick: me.nick, av: me.av, owner: !!me.owner, typing }), false);
}
async function startUchatRealtime(): Promise<void> {
  if (uchatMqttBound) return;
  uchatMqttBound = true;
  try { await listen("uchat-event", (e: Any) => {
    const p = e && e.payload ? e.payload : e;
    uchatOnEvent(p);
    // Присутствие: после подключения/реконнекта и периодически.
    if (p && p.kind === "status" && p.connected) { uchatPing(false); }
  }); } catch { /* ignore */ }
  try { await invite("mqtt_start"); } catch { /* ignore */ }
  try { await invite("mqtt_publish", { topic: `larpx/stats/u/${deviceId()}`, payload: "1", retain: true }); } catch { /* ignore */ }
  if (presenceTimer) clearInterval(presenceTimer);
  presenceTimer = setInterval(() => { if (!document.hidden) uchatPing(false); }, 15000);
}
let presenceTimer: any = null;
function uchatOnlineCount(): number {
  const now = Date.now();
  const pres = Object.values(uchatPres || {}).filter((v: any) => v && now - Number(v.ts || 0) < 35000);
  const seen = new Set(pres.map((v: any) => String(v.uid || v.nick || "")));
  if (uchatConnected && !seen.has(String(uchatMe()?.uid || ""))) return pres.length + 1;
  if (uchatConnected && !uchatMe()) return pres.length + 1;
  return pres.length;
}
function uchatTypingNames(me: Any): string[] { const now = Date.now(); return Object.values(uchatTyp).filter((v: any) => v && v.nick && now - Number(v.ts || 0) < 5000 && (!me || v.nick !== me.nick)).map((v: any) => String(v.nick)).slice(0, 3); }
function uchatFirstTs(uid: string): number { let m = 9e15; for (const x of (uchatData.msgs || [])) if (x.uid === uid && x.ts < m) m = x.ts; return m === 9e15 ? Date.now() : m; }
function ucBadge(uid: string, role: string, nick = ""): string {
  if (role === "owner" || isOwnerNick(nick)) return `<span class="uc-verified" title="${esc(L("Этот аккаунт верифицирован", "This account is verified", "Dieses Konto ist verifiziert", "Esta cuenta está verificada"))}">✓</span><span class="uc-dev" title="${esc(L("Разработчик LarpX Next", "LarpX Next developer", "LarpX-Next-Entwickler", "Desarrollador de LarpX Next"))}">&lt;/&gt;</span>`;
  const fresh = Date.now() - uchatFirstTs(uid) < 86400000;
  return fresh ? `<span class="uc-badge new" title="${esc(L("Новый пользователь — меньше суток в чате", "New user — joined less than a day ago", "Neuer Nutzer — weniger als ein Tag im Chat", "Nuevo usuario — menos de un día en el chat"))}">✦ ${esc(L("Новый пользователь", "New user", "Neuer Nutzer", "Nuevo usuario"))}</span>` : `<span class="uc-badge" title="${esc(L("Участник чата", "Chat member", "Chat-Mitglied", "Miembro del chat"))}">${esc(L("Участник", "Member", "Mitglied", "Miembro"))}</span>`;
}
function ucLinkify(text: string): string {
  return esc(text).replace(/(https?:\/\/[^\s<]+)/g, '<span class="uc-link" data-uc-url="$1">$1</span>').replace(/\n/g, "<br>");
}
function ucDayKey(ts: number): string { const d = new Date(ts); return `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`; }
function ucDateLabel(ts: number): string {
  const d = new Date(ts), now = new Date();
  const k = (x: Date) => `${x.getFullYear()}-${x.getMonth()}-${x.getDate()}`;
  if (k(d) === k(now)) return L("Сегодня", "Today", "Heute", "Hoy");
  const y = new Date(now.getTime() - 86400000);
  if (k(d) === k(y)) return L("Вчера", "Yesterday", "Gestern", "Ayer");
  try { return d.toLocaleDateString(); } catch { return ""; }
}
// ---------- Мотивация в общем чате: XP, уровни, серия, задания дня, вопрос дня, достижения ----------
type UcProg = { xp: number; streak: number; lastBonusDay: string; day: string; msg: number; react: number; reply: number; totalMsg: number; totalReact: number; totalReply: number; answered: string; claimed: string[]; ach: string[] };
const UC_PROG_KEY = "larpx.uchat.progress";
const UC_QUESTIONS: [string, string, string, string][] = [
  ["Какой раннер ты используешь — larpcity, CNF Larp или VODKA?", "Which runner do you use — larpcity, CNF Larp or VODKA?", "Welchen Runner nutzt du — larpcity, CNF Larp oder VODKA?", "¿Qué runner usas: larpcity, CNF Larp o VODKA?"],
  ["Какой FPS у тебя в городе и на каких настройках?", "What FPS do you get in the city and on which settings?", "Welche FPS hast du in der Stadt und mit welchen Einstellungen?", "¿Cuántos FPS tienes en la ciudad y con qué ajustes?"],
  ["Дай один совет новичку, который только запустил GTA VI Recomp.", "Give one tip to a newcomer who just launched GTA VI Recomp.", "Gib einem Neuling einen Tipp, der gerade GTA VI Recomp gestartet hat.", "Da un consejo a un novato que acaba de lanzar GTA VI Recomp."],
  ["Любимая игра всех времён — какая и почему?", "Favorite game of all time — which one and why?", "Lieblingsspiel aller Zeiten — welches und warum?", "Juego favorito de todos los tiempos: ¿cuál y por qué?"],
  ["Какой пресет графики ты ставишь: качество или производительность?", "Which graphics preset do you pick: quality or performance?", "Welche Grafik-Voreinstellung wählst du: Qualität oder Leistung?", "¿Qué preajuste gráfico eliges: calidad o rendimiento?"],
  ["Что тебе больше всего нравится в LarpX Next?", "What do you like most about LarpX Next?", "Was gefällt dir an LarpX Next am meisten?", "¿Qué es lo que más te gusta de LarpX Next?"],
  ["Расскажи, какую игру ты бы хотел пройти на следующей неделе.", "Tell us which game you want to finish next week.", "Erzähl, welches Spiel du nächste Woche durchspielen willst.", "Cuéntanos qué juego quieres pasarte la próxima semana."],
  ["Какой у тебя ПК: видеокарта, процессор и сколько оперативки?", "What's your PC: GPU, CPU and how much RAM?", "Was für einen PC hast du: GPU, CPU und wie viel RAM?", "¿Qué PC tienes: GPU, CPU y cuánta RAM?"],
];
const UC_ACH: [string, string, string, string, string][] = [
  ["first", "Первый шаг", "First step", "Erster Schritt", "Primer paso"],
  ["talker", "Душа компании", "Life of the party", "Seele der Party", "Alma de la fiesta"],
  ["reactor", "Реактор", "Reactor", "Reaktor", "Reactor"],
  ["helper", "Помощник", "Helper", "Helfer", "Ayudante"],
  ["streak3", "Серия 3 дня", "3-day streak", "3-Tage-Serie", "Racha de 3 días"],
  ["level3", "Уровень 3", "Level 3", "Level 3", "Nivel 3"],
];
function ucLevel(xp: number): number { return 1 + Math.floor(Math.max(0, xp) / 100); }
function ucProgLoad(): UcProg {
  const today = ucDayKey(Date.now());
  let raw: Record<string, any> | null = null;
  try { raw = JSON.parse(localStorage.getItem(UC_PROG_KEY) || "null"); } catch { raw = null; }
  const p: UcProg = {
    xp: Number(raw && raw.xp) || 0,
    streak: Number(raw && raw.streak) || 0,
    lastBonusDay: String(raw && raw.lastBonusDay || ""),
    day: String(raw && raw.day || ""),
    msg: Number(raw && raw.msg) || 0,
    react: Number(raw && raw.react) || 0,
    reply: Number(raw && raw.reply) || 0,
    totalMsg: Number(raw && raw.totalMsg) || 0,
    totalReact: Number(raw && raw.totalReact) || 0,
    totalReply: Number(raw && raw.totalReply) || 0,
    answered: String(raw && raw.answered || ""),
    claimed: raw && Array.isArray(raw.claimed) ? raw.claimed.map(String) : [],
    ach: raw && Array.isArray(raw.ach) ? raw.ach.map(String) : [],
  };
  if (p.day !== today) { p.day = today; p.msg = 0; p.react = 0; p.reply = 0; p.claimed = []; p.answered = ""; }
  return p;
}
function ucProgSave(p: UcProg): void { try { localStorage.setItem(UC_PROG_KEY, JSON.stringify(p)); } catch { /* ignore */ } }
function ucAchTitle(id: string): string { const a = UC_ACH.find((x) => x[0] === id); return a ? L(a[1], a[2], a[3], a[4]) : id; }
function ucUnlockAch(p: UcProg, id: string, newly: string[]): void { if (!p.ach.includes(id)) { p.ach.push(id); newly.push(id); } }
function ucQuestionToday(): [string, string, string, string] {
  const key = ucDayKey(Date.now());
  let h = 0; for (let i = 0; i < key.length; i++) h = (h * 31 + key.charCodeAt(i)) % 9973;
  return UC_QUESTIONS[h % UC_QUESTIONS.length];
}
function ucLevelChip(): string {
  const p = ucProgLoad();
  const lvl = ucLevel(p.xp);
  return `<span class="uc-lvl" title="${esc(L("Твой уровень за активность в чате", "Your chat activity level", "Dein Chat-Aktivitätslevel", "Tu nivel de actividad en el chat"))}">Lv.${lvl}</span>`;
}
function ucTopChat(p: UcProg): { nick: string; xp: number; me: boolean }[] {
  const me = uchatMe();
  const mp = new Map<string, { nick: string; count: number }>();
  (uchatData.msgs || []).forEach((m: UC) => { const e = mp.get(m.uid) || { nick: m.nick, count: 0 }; e.count += 1; mp.set(m.uid, e); });
  if (me) { const e = mp.get(me.uid) || { nick: me.nick, count: 0 }; mp.set(me.uid, e); }
  const arr: { nick: string; xp: number; me: boolean }[] = [];
  mp.forEach((v, uid) => { const mine = !!(me && uid === me.uid); arr.push({ nick: v.nick, xp: mine ? p.xp : v.count * 5, me: mine }); });
  arr.sort((a, b) => b.xp - a.xp);
  return arr.slice(0, 5);
}
function uchatHubHtml(): string {
  const me = uchatMe();
  if (!me) return "";
  const p = ucProgLoad();
  const today = ucDayKey(Date.now());
  const lvl = ucLevel(p.xp);
  const inLvl = p.xp - (lvl - 1) * 100;
  const pct = Math.max(0, Math.min(100, inLvl));
  const q = ucQuestionToday();
  const qText = L(q[0], q[1], q[2], q[3]);
  const answered = p.answered === today;
  const bonusGot = p.lastBonusDay === today;
  const streakTxt = p.streak > 0 ? `🔥 ${p.streak}${L(" дн. подряд", "-day streak", " Tage in Folge", " días seguidos")}` : L("серия ещё не начата", "no streak yet", "noch keine Serie", "aún sin racha");
  const quests = [
    { key: "msg", icon: "💬", title: L("Напиши сообщение в чат", "Send a message to the chat", "Schreibe eine Nachricht", "Envía un mensaje al chat"), cur: Math.min(p.msg, 1), goal: 1, reward: 30 },
    { key: "reply", icon: "↩", title: L("Ответь кому-нибудь", "Reply to someone", "Antworte jemandem", "Responde a alguien"), cur: Math.min(p.reply, 1), goal: 1, reward: 25 },
    { key: "react", icon: "😊", title: L("Поставь 3 реакции", "Give 3 reactions", "Gib 3 Reaktionen", "Da 3 reacciones"), cur: Math.min(p.react, 3), goal: 3, reward: 20 },
  ];
  const qHtml = quests.map((qs) => {
    const done = p.claimed.includes(qs.key);
    return `<div class="uc-quest ${done ? "done" : ""}"><div class="uc-quest-ico">${done ? "✅" : qs.icon}</div><div class="uc-quest-main"><div class="uc-quest-title">${esc(qs.title)}</div><div class="uc-quest-meta">${qs.cur}/${qs.goal} · +${qs.reward} XP${done ? " · ✓" : ""}</div></div></div>`;
  }).join("");
  const achHtml = UC_ACH.map((a) => {
    const on = p.ach.includes(a[0]);
    return `<span class="uc-ach-chip ${on ? "on" : ""}" title="${esc(on ? L("Получено", "Unlocked", "Freigeschaltet", "Desbloqueado") : L("Ещё не получено", "Locked", "Noch gesperrt", "Bloqueado"))}">${on ? "🏅 " : "🔒 "}${esc(L(a[1], a[2], a[3], a[4]))}</span>`;
  }).join("");
  const top = ucTopChat(p);
  const topHtml = top.length ? `<div class="uc-lb">🏆 <b>${esc(L("Топ чата", "Chat leaderboard", "Chat-Top", "Top del chat"))}:</b> ${top.map((u, i) => `<span class="${u.me ? "me" : ""}">${i + 1}. ${esc(u.nick)} <i>${u.xp} XP</i></span>`).join(" · ")}</div>` : "";
  const nextHint = lvl >= 1 ? L(`До Lv.${lvl + 1}: ${Math.max(0, 100 - inLvl)} XP`, `To Lv.${lvl + 1}: ${Math.max(0, 100 - inLvl)} XP`, `Bis Lv.${lvl + 1}: ${Math.max(0, 100 - inLvl)} XP`, `Hasta Nv.${lvl + 1}: ${Math.max(0, 100 - inLvl)} XP`) : "";
  return `<div class="uc-hub">
    <div class="uc-hub-left">
      <div class="uc-lvl-big">Lv.${lvl}</div>
      <div class="uc-xp-box">
        <div class="uc-xp-line"><b>${esc(L("Твой прогресс", "Your progress", "Dein Fortschritt", "Tu progreso"))}</b><span>${p.xp} XP</span><span class="uc-streak">${esc(streakTxt)}</span></div>
        <div class="uc-xp-bar"><i style="width:${pct}%"></i></div>
        <div class="uc-xp-hint">${esc(nextHint)} · ${bonusGot ? esc(L("Бонус дня получен ✓", "Daily bonus claimed ✓", "Tagesbonus erhalten ✓", "Bono diario recibido ✓")) : esc(L("Первое сообщение сегодня: +50 XP 🔥", "First message today: +50 XP 🔥", "Erste Nachricht heute: +50 XP 🔥", "Primer mensaje hoy: +50 XP 🔥"))}</div>
      </div>
    </div>
    <div class="uc-hub-right">
      <div class="uc-qod">
        <div class="uc-qod-top"><span>💡 ${esc(L("Вопрос дня", "Question of the day", "Frage des Tages", "Pregunta del día"))} · +30 XP</span></div>
        <div class="uc-qod-text">${esc(qText)}</div>
        ${answered ? `<div class="uc-qod-done">✓ ${esc(L("Ты уже ответил сегодня", "You answered today", "Du hast heute geantwortet", "Ya respondiste hoy"))}</div>` : `<button class="btn small primary" id="ucAnswerQ">${ucAnsweringQuestion ? esc(L("Напиши ответ в чат…", "Write your answer…", "Schreib deine Antwort…", "Escribe tu respuesta…")) : esc(L("Ответить (+30 XP)", "Answer (+30 XP)", "Antworten (+30 XP)", "Responder (+30 XP)"))}</button>`}
      </div>
      <div class="uc-quests">${qHtml}</div>
    </div>
    <div class="uc-hub-bottom"><div class="uc-ach">${achHtml}</div>${topHtml}</div>
  </div>`;
}
function uchatRenderHub(): void {
  const box = $("#ucHub");
  if (!box) return;
  box.innerHTML = uchatHubHtml();
  const ans = $("#ucAnswerQ");
  if (ans) ans.addEventListener("click", () => {
    ucAnsweringQuestion = true;
    uchatRenderHub();
    const inp = $("#ucInput") as HTMLTextAreaElement | null;
    if (inp) { inp.focus(); inp.placeholder = L("Ответь на вопрос дня и получи +30 XP…", "Answer the question of the day for +30 XP…", "Beantworte die Frage des Tages für +30 XP…", "Responde la pregunta del día y gana +30 XP…"); }
  });
}
function ucOnUserMessage(hadReply: boolean): void {
  const p = ucProgLoad();
  const oldLvl = ucLevel(p.xp);
  const today = ucDayKey(Date.now());
  const yKey = ucDayKey(Date.now() - 86400000);
  const bonuses: { amount: number; label: string }[] = [];
  if (p.lastBonusDay !== today) {
    p.streak = p.lastBonusDay === yKey ? p.streak + 1 : 1;
    p.lastBonusDay = today;
    p.xp += 50;
    bonuses.push({ amount: 50, label: L("Бонус дня", "Daily bonus", "Tagesbonus", "Bono diario") });
  }
  p.msg += 1; p.totalMsg += 1;
  if (p.msg <= 20) p.xp += 5;
  if (hadReply) { p.reply += 1; p.totalReply += 1; if (p.reply <= 5) p.xp += 10; }
  if (ucAnsweringQuestion) {
    ucAnsweringQuestion = false;
    if (p.answered !== today) { p.answered = today; p.xp += 30; bonuses.push({ amount: 30, label: L("Ответ на вопрос дня", "Question of the day", "Frage des Tages", "Pregunta del día") }); }
  }
  const claim = (key: string, ok: boolean, reward: number, label: string) => {
    if (ok && !p.claimed.includes(key)) { p.claimed.push(key); p.xp += reward; bonuses.push({ amount: reward, label }); }
  };
  claim("msg", p.msg >= 1, 30, L("Задание: сообщение", "Quest: message", "Aufgabe: Nachricht", "Misión: mensaje"));
  claim("reply", p.reply >= 1, 25, L("Задание: ответ", "Quest: reply", "Aufgabe: Antwort", "Misión: respuesta"));
  claim("react", p.react >= 3, 20, L("Задание: реакции", "Quest: reactions", "Aufgabe: Reaktionen", "Misión: reacciones"));
  const newly: string[] = [];
  ucUnlockAch(p, "first", newly);
  if (p.totalMsg >= 10) ucUnlockAch(p, "talker", newly);
  if (p.totalReact >= 5) ucUnlockAch(p, "reactor", newly);
  if (p.totalReply >= 3) ucUnlockAch(p, "helper", newly);
  if (p.streak >= 3) ucUnlockAch(p, "streak3", newly);
  if (ucLevel(p.xp) >= 3) ucUnlockAch(p, "level3", newly);
  ucProgSave(p);
  const totalBonus = bonuses.reduce((s, b) => s + b.amount, 0);
  const lvlNow = ucLevel(p.xp);
  const msg: string[] = [];
  if (totalBonus > 0) msg.push(`+${totalBonus} XP · ${bonuses.map((b) => b.label).join(" · ")}`);
  if (lvlNow > oldLvl) msg.push(`🎉 ${L("Новый уровень", "Level up", "Neues Level", "Nuevo nivel")} ${lvlNow}!`);
  if (newly.length) msg.push(`🏅 ${L("Достижение", "Achievement", "Erfolg", "Logro")}: ${newly.map(ucAchTitle).join(", ")}`);
  if (msg.length) toast(msg.join(" · "), "ok");
  if (page === "uchat") uchatRenderHub();
}
function ucOnReaction(adding: boolean): void {
  if (!adding) return;
  const p = ucProgLoad();
  p.react += 1; p.totalReact += 1;
  if (p.react <= 10) p.xp += 2;
  let note = "";
  if (p.react >= 3 && !p.claimed.includes("react")) { p.claimed.push("react"); p.xp += 20; note = `+20 XP · ${L("Задание: 3 реакции", "Quest: 3 reactions", "Aufgabe: 3 Reaktionen", "Misión: 3 reacciones")}`; }
  const newly: string[] = [];
  if (p.totalReact >= 5) ucUnlockAch(p, "reactor", newly);
  if (ucLevel(p.xp) >= 3) ucUnlockAch(p, "level3", newly);
  ucProgSave(p);
  const parts: string[] = []; if (note) parts.push(note); if (newly.length) parts.push(`🏅 ${L("Достижение", "Achievement", "Erfolg", "Logro")}: ${newly.map(ucAchTitle).join(", ")}`);
  if (parts.length) toast(parts.join(" · "), "ok");
  if (page === "uchat") uchatRenderHub();
}
function ucMsgHtml(m: UC, me: Any, first = true): string {
  const mine = !!(me && m.uid === me.uid);
  const isOwnerMsg = m.role === "owner";
  const ownView = uchatOwner();
  const time = (() => { try { return new Date(m.ts).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" }); } catch { return ""; } })();
  let reply = "";
  if (m.replyTo) {
    const r = (uchatData.msgs || []).find((x: UC) => x.id === m.replyTo);
    if (r) reply = `<div class="uc-reply"><span>${esc(r.nick)}</span>${esc(String(r.text).slice(0, 90))}</div>`;
  }
  const reactEntries = Object.entries((m.reacts || {}) as Record<string, string[]>).filter(([, arr]) => Array.isArray(arr) && arr.length > 0);
  const reacts = reactEntries.map(([e, arr]) => {
    const on = !!(me && arr.includes(me.uid));
    return `<button class="uc-react ${on ? "on" : ""}" data-uc-react="${esc(m.id)}" data-emoji="${esc(e)}">${esc(e)} <b>${arr.length}</b></button>`;
  }).join("");
  const picker = ucReactPicker === m.id ? `<div class="uc-picker">${UC_EMOJI.map((e) => `<button class="uc-pick-e" data-uc-react="${esc(m.id)}" data-emoji="${e}">${e}</button>`).join("")}</div>` : "";
  const banned = ucIsBanned(m.uid, m.nick);
  const admin = ownView ? `<button class="uc-act" data-uc-del="${esc(m.id)}" title="${esc(L("Удалить", "Delete", "Löschen", "Eliminar"))}">🗑</button>${m.role === "owner" ? "" : (banned ? `<button class="uc-act" data-uc-unban="${esc(m.uid)}" data-nick="${esc(m.nick)}" title="${esc(L("Разбанить", "Unban", "Entbannen", "Desbanear"))}">✅</button>` : `<button class="uc-act" data-uc-ban="${esc(m.uid)}" data-nick="${esc(m.nick)}" title="${esc(L("Забанить", "Ban", "Bannen", "Banear"))}">🚫</button>`)}` : "";
  return `<div class="uc-row ${mine ? "mine" : "other"} ${first ? "first" : "cont"} ${isOwnerMsg ? "owner" : ""}">
    ${mine ? "" : (first ? `<div class="uc-av" data-uc-profile="${esc(m.uid)}">${esc(m.av || "👤")}</div>` : `<div class="uc-av-sp"></div>`)}
    <div class="uc-bubble-wrap">
      <div class="uc-main">
        ${first ? `<div class="uc-meta"><span class="uc-nick" data-uc-profile="${esc(m.uid)}">${esc(m.nick)}</span>${ucBadge(m.uid, m.role, m.nick)}${mine ? ucLevelChip() : ""}</div>` : ""}
        ${reply}
        <div class="uc-text">${ucLinkify(m.text)}</div>
        <div class="uc-foot"><span class="uc-time">${time}</span></div>
        ${reacts ? `<div class="uc-reacts">${reacts}</div>` : ""}
      </div>
      <div class="uc-hover">
        <button class="uc-act" data-uc-pick="${esc(m.id)}" title="${esc(L("Реакция", "React", "Reaktion", "Reaccionar"))}">😊</button>
        <button class="uc-act" data-uc-reply="${esc(m.id)}" title="${esc(L("Ответить", "Reply", "Antworten", "Responder"))}">↩</button>
        ${admin}
      </div>
      ${picker}
    </div>
  </div>`;
}function uchatRenderMsgs(): void {
  const box = $("#ucMsgs"); if (!box) return;
  const me = uchatMe();
  const msgs: UC[] = (uchatData.msgs || []).filter((m: UC) => m.role === "owner" || !ucIsBanned(m.uid, m.nick)).slice(-150);
  const atBottom = box.scrollHeight - box.scrollTop - box.clientHeight < 90;
  const prevTop = box.scrollTop;
  let html = "";
  if (!msgs.length) {
    html = `<div class="uc-empty"><div class="uc-empty-ic">💬</div><div>${esc(L("Сообщений пока нет — напиши первым!", "No messages yet — be the first!", "Noch keine Nachrichten — schreib zuerst!", "Aún no hay mensajes — ¡escribe primero!"))}</div></div>`;
  } else {
    let lastUid = "", lastTs = 0, lastDay = "";
    msgs.forEach((m) => {
      const day = ucDayKey(m.ts);
      if (day !== lastDay) {
        html += `<div class="uc-day"><span>${esc(ucDateLabel(m.ts))}</span></div>`;
        lastDay = day; lastUid = ""; lastTs = 0;
      }
      const first = m.uid !== lastUid || m.ts - lastTs > 300000 || !!m.replyTo;
      html += ucMsgHtml(m, me, first);
      lastUid = m.uid; lastTs = m.ts;
    });
  }
  box.innerHTML = html;
  if (ucForceScroll || atBottom || ucLastCount === 0) box.scrollTop = box.scrollHeight; else box.scrollTop = prevTop;
  ucForceScroll = false; ucLastCount = msgs.length;
  const top = $("#ucTop");
  if (top) top.innerHTML = `<span class="uc-online"><i></i>${uchatOnlineCount()} ${esc(L("онлайн", "online", "online", "en línea"))}</span>${uchatData.closed ? ` <span class="uc-closed-chip">${esc(L("закрыт", "closed", "geschlossen", "cerrado"))}</span>` : ""}`;
  const typ = $("#ucTyp");
  if (typ) {
    const names = uchatTypingNames(me);
    typ.innerHTML = names.length ? `<span class="uc-dots"><i></i><i></i><i></i></span> ${esc(names.length === 1 ? `${names[0]} ${L("печатает…", "is typing…", "tippt…", "está escribiendo…")}` : `${names.length} ${L("человек печатают…", "people are typing…", "Personen tippen…", "personas escribiendo…")}`)}` : "";
  }
  const ban = $("#ucBanner");
  if (ban) ban.innerHTML = (uchatData.ann ? `<div class="uc-ann">📢 ${esc(uchatData.ann)}</div>` : "") + (uchatData.closed ? `<div class="uc-closed">${esc(L("Чат временно закрыт администратором. Писать могут только администраторы.", "The chat is temporarily closed by an admin. Only admins can send messages.", "Chat ist vorübergehend geschlossen. Nur Admins können schreiben.", "Chat cerrado temporalmente. Solo los admins pueden escribir."))}</div>` : "");
  const meNow = uchatMe();
  const inp = $("#ucInput") as HTMLTextAreaElement | null;
  const sb = $("#ucSend") as HTMLButtonElement | null;
  const bannedMe = !!(meNow && ucIsBanned(meNow.uid, meNow.nick));
  const canWrite = !!meNow && !bannedMe && (!uchatData.closed || uchatOwner());
  if (inp) {
    inp.disabled = !canWrite;
    inp.placeholder = bannedMe ? L("Вы забанены и не можете писать.", "You are banned and cannot send messages.", "Du bist gebannt und kannst nicht schreiben.", "Estás baneado y no puedes escribir.") : uchatData.closed && !uchatOwner() ? L("Чат закрыт", "Chat is closed", "Chat ist geschlossen", "Chat cerrado") : L("Написать сообщение…", "Write a message…", "Nachricht schreiben…", "Escribir mensaje…");
  }
  if (sb) sb.disabled = !canWrite;
  const rb = $("#ucReplyBar");
  if (rb) rb.innerHTML = uchatReply ? `<div class="uc-repbar">↩ <span>${esc(L("Ответ", "Reply", "Antwort", "Respuesta"))}</span> <b>${esc(uchatReply.nick)}</b>: ${esc(String(uchatReply.text).slice(0, 70))} <button class="uc-x" id="ucReplyCancel">✕</button></div>` : "";
  uchatRenderHub();
  uchatRenderProfile();
  uchatRenderAdmin();
}function uchatRenderProfile(): void {
  const el = $("#ucProfile"); if (!el) return;
  if (!uchatProfileUid) { el.innerHTML = ""; return; }
  const msgs: UC[] = uchatData.msgs || [];
  const m = msgs.find((x) => x.uid === uchatProfileUid);
  if (!m) { el.innerHTML = ""; uchatProfileUid = ""; return; }
  const fresh = Date.now() - uchatFirstTs(m.uid) < 86400000;
  const status = m.role === "owner" ? L("Разработчик", "Developer", "Entwickler", "Desarrollador") : fresh ? L("Новый пользователь", "New user", "Neuer Nutzer", "Nuevo usuario") : L("Участник", "Member", "Mitglied", "Miembro");
  const cnt = msgs.filter((x) => x.uid === m.uid).length;
  const isOwnerView = uchatOwner();
  const banned = ucIsBanned(m.uid, m.nick);
  const delBtn = `<button class="btn small ghost" id="ucProfDel">${esc(L("Удалить сообщения", "Delete messages", "Nachrichten löschen", "Borrar mensajes"))}</button>`;
  const banBtns = isOwnerView ? `<div class="row-btns">${m.role === "owner" ? "" : (banned ? `<button class="btn small ghost" id="ucProfUnban">${esc(L("Разбанить", "Unban", "Entbannen", "Desbanear"))}</button>` : `<button class="btn small ghost" id="ucProfBan">${esc(L("Забанить", "Ban", "Bannen", "Banear"))}</button>`)}${delBtn}</div>` : "";
  el.innerHTML = `<div class="card uc-prof"><div class="uc-prof-av">${esc(m.av || "👤")}</div><div class="uc-prof-nick">${esc(m.nick)} ${ucBadge(m.uid, m.role, m.nick)}</div><div class="uc-prof-sub">${esc(status)} · ${cnt} ${esc(L("сообщений", "messages", "Nachrichten", "mensajes"))}</div><div class="uc-prof-sub">ID ${esc(String(m.uid).slice(0, 8))}</div><div class="row-btns"><button class="btn small primary" id="ucProfReply">${esc(L("Ответить", "Reply", "Antworten", "Responder"))}</button><button class="btn small ghost" id="ucProfClose">✕</button></div>${banBtns}</div>`;
  $("#ucProfReply")?.addEventListener("click", () => { uchatReply = m; uchatProfileUid = ""; uchatRenderMsgs(); });
  $("#ucProfClose")?.addEventListener("click", () => { uchatProfileUid = ""; uchatRenderProfile(); });
  $("#ucProfBan")?.addEventListener("click", async () => { await uchatMutate((d) => ucBanPush(d, m.uid, m.nick)); toast(L("Пользователь забанен: ", "User banned: ", "Nutzer gebannt: ", "Usuario baneado: ") + m.nick, "ok"); });
  $("#ucProfUnban")?.addEventListener("click", async () => { await uchatMutate((d) => ucBanDrop(d, m.uid, m.nick)); toast(L("Пользователь разбанен: ", "User unbanned: ", "Nutzer entbannt: ", "Usuario desbaneado: ") + m.nick, "ok"); });
  $("#ucProfDel")?.addEventListener("click", async () => { const targets = (uchatData.msgs || []).filter((x: UC) => x.uid === m.uid); for (const tt of targets) ucDeleteMsg(tt); uchatProfileUid = ""; uchatRenderMsgs(); });
}
function uchatRenderAdmin(): void {
  const el = $("#ucAdmin"); if (!el) return;
  if (!uchatOwner()) { el.innerHTML = ""; return; }
  const bans: any[] = uchatData.banned || [];
  const banLabel = (b: any) => b.nick || String(b.uid || "").slice(0, 8) || "?";
  el.innerHTML = `<div class="card uc-admin"><button class="uc-admin-toggle" id="ucAdminToggle"><span>🛡 ${esc(L("Админ-панель", "Admin panel", "Admin-Panel", "Panel de admin"))}${bans.length ? ` · ${bans.length}` : ""}</span><span>${uchatAdminOpen ? "▾" : "▸"}</span></button>${uchatAdminOpen ? `<div class="uc-admin-body"><div class="uc-admin-hint">${esc(L("Забанить: наведи курсор на сообщение и нажми 🚫 или открой профиль по клику на ник. Разбанить можно здесь или в профиле.", "To ban someone, hover over their message and click 🚫, or open their profile by clicking the nickname. You can unban here or in the profile.", "Bannen: Maus über die Nachricht und 🚫 anklicken oder das Profil per Klick auf den Nick öffnen. Entbannen hier oder im Profil.", "Para banear: pasa el cursor sobre el mensaje y pulsa 🚫 o abre el perfil haciendo clic en el apodo. Desbanear aquí o en el perfil."))}</div><div class="row-btns"><input class="input" id="ucBanNick" maxlength="20" placeholder="${esc(L("Забанить по нику…", "Ban by nickname…", "Nach Nickname bannen…", "Banear por apodo…"))}"/><button class="btn small ghost" id="ucBanBtn">🚫 ${esc(L("Забанить", "Ban", "Bannen", "Banear"))}</button></div><div class="row-btns"><button class="btn small" id="ucToggleClose">${uchatData.closed ? esc(L("Открыть чат", "Open chat", "Chat öffnen", "Abrir chat")) : esc(L("Закрыть чат", "Close chat", "Chat schließen", "Cerrar chat"))}</button><input class="input" id="ucAnnInput" placeholder="${esc(L("Текст объявления…", "Announcement text…", "Ankündigungstext…", "Texto del anuncio…"))}" value="${esc(uchatAnnDraft || uchatData.ann || "")}"/><button class="btn small primary" id="ucAnnBtn">📢 ${esc(L("Объявить", "Announce", "Ankündigen", "Anunciar"))}</button></div>${bans.length ? `<div class="uc-bans">${bans.map((b: any) => `<span class="uc-ban-chip">${esc(banLabel(b))} <button class="uc-x" data-uc-unban="${esc(b.uid || "")}" data-nick="${esc(b.nick || "")}" title="${esc(L("Разбанить", "Unban", "Entbannen", "Desbanear"))}">✕</button></span>`).join("")}</div>` : ""}</div>` : ""}</div>`;
  $("#ucAdminToggle")?.addEventListener("click", () => { uchatAdminOpen = !uchatAdminOpen; if (uchatAdminOpen) uchatAnnDraft = uchatData.ann || ""; uchatRenderAdmin(); });
  $("#ucAnnInput")?.addEventListener("input", (e: Event) => { uchatAnnDraft = (e.target as HTMLInputElement).value; });
  $("#ucToggleClose")?.addEventListener("click", async () => { await uchatMutate((d) => { d.closed = !d.closed; }); });
  $("#ucAnnBtn")?.addEventListener("click", async () => { const v = (($("#ucAnnInput") as HTMLInputElement | null)?.value || "").trim().slice(0, 200); uchatAnnDraft = v; await uchatMutate((d) => { d.ann = v; }); });
  $("#ucBanBtn")?.addEventListener("click", async () => {
    const inp = $("#ucBanNick") as HTMLInputElement | null;
    const nick = (inp?.value || "").trim();
    if (!nick) { toast(L("Укажи ник для бана", "Enter a nickname to ban", "Nickname zum Bannen eingeben", "Indica un apodo para banear"), "warn"); return; }
    if (isOwnerNick(nick)) { toast(L("Нельзя забанить владельца", "You cannot ban the owner", "Der Besitzer kann nicht gebannt werden", "No se puede banear al propietario"), "warn"); return; }
    await uchatMutate((d) => ucBanPush(d, "", nick));
    if (inp) inp.value = "";
    toast(L("Пользователь забанен: ", "User banned: ", "Nutzer gebannt: ", "Usuario baneado: ") + nick, "ok");
  });
  el.querySelectorAll<HTMLElement>("[data-uc-unban]").forEach((b) => b.addEventListener("click", async () => {
    const uid = b.dataset.ucUnban || "", nick = b.dataset.nick || "";
    await uchatMutate((d) => ucBanDrop(d, uid, nick));
    toast(L("Пользователь разбанен: ", "User unbanned: ", "Nutzer entbannt: ", "Usuario desbaneado: ") + (nick || uid), "ok");
  }));
}
function ucMsgTopic(m: UC): string { return uchatMsgTopics.get(m.id) || `larpx/uchat/msg/${String(m.ts).padStart(13, "0")}-${m.id}`; }
function ucPubMsg(m: UC): void { const tp = ucMsgTopic(m); uchatMsgTopics.set(m.id, tp); uchatPub(tp, JSON.stringify(m), true); uchatSaveCache(); }
function ucDeleteMsg(m: UC): void { uchatPub(ucMsgTopic(m), "", true); uchatData.msgs = (uchatData.msgs || []).filter((x: UC) => x.id !== m.id); uchatMsgTopics.delete(m.id); uchatSaveCache(); }
async function uchatMutate(fn: (d: Any) => void): Promise<void> {
  fn(uchatData);
  const meta = { closed: !!uchatData.closed, ann: String(uchatData.ann || ""), banned: Array.isArray(uchatData.banned) ? uchatData.banned : [] };
  uchatPub("larpx/uchat/meta", JSON.stringify(meta), true);
  uchatSaveCache();
  if (page === "uchat") uchatRenderMsgs();
}function uchatSetupHtml(): string {
  return `<div class="card uc-setup" id="ucSetup">
    <div class="uc-av-preview" id="ucAvPreview">${UC_AVATARS[0]}</div>
    <div class="uc-setup-title">${esc(L("Добро пожаловать в общий чат", "Welcome to the general chat", "Willkommen im allgemeinen Chat", "Bienvenido al chat general"))}</div>
    <div class="uc-setup-sub">${esc(L("Выбери аватар и ник — они останутся с тобой навсегда. Общайся, ставь реакции и отвечай на сообщения.", "Pick an avatar and nickname — they'll stay with you forever. Chat, react and reply to messages.", "Wähle Avatar und Nickname — sie bleiben für immer. Chatte, reagiere und antworte.", "Elige avatar y nick — se quedan contigo para siempre. Chatea, reacciona y responde."))}</div>
    <div class="uc-setup-sub" style="color:#fca5a5">${esc(L("Запрещены оскорбления, политика, реклама и никнеймы с руганью.", "Insults, politics, ads and offensive nicknames are forbidden.", "Beleidigungen, Politik, Werbung und beleidigende Nicknames sind verboten.", "Insultos, política, anuncios y nicks ofensivos están prohibidos."))}</div>
    <div class="uc-av-row" id="ucAvRow">${UC_AVATARS.map((e, i) => `<button class="uc-av-pick ${i === 0 ? "on" : ""}" data-av="${e}">${e}</button>`).join("")}</div>
    <input class="uc-field" id="ucNick" maxlength="20" placeholder="${esc(L("Ник (2–20 символов)", "Nickname (2–20 chars)", "Nickname (2–20 Zeichen)", "Nick (2–20 caracteres)"))}"/>
    <input class="uc-field" id="ucCode" type="password" placeholder="${esc(L("Код владельца (если есть)", "Owner code (if any)", "Besitzercode (falls vorhanden)", "Código de dueño (si existe)"))}"/>
    <div class="row-btns"><button class="btn primary" id="ucSetupSave">${esc(L("Войти в чат", "Join chat", "Chat beitreten", "Entrar al chat"))}</button></div>
    <div class="hint" id="ucSetupErr"></div>
  </div>`;
}function renderUchat(): string {
  const me = uchatMe();
  const chat = `<div class="card uc-card">
    <div class="uc-head">
      <div class="uc-chat-av">💬</div>
      <div class="uc-head-info"><div class="uc-head-title">${esc(L("Общий чат", "General chat", "Allgemeiner Chat", "Chat general"))}</div><div class="uc-head-sub" id="ucTop"></div></div>
      <div class="uc-head-actions"><button class="uc-icon-btn" id="ucRefresh" title="${esc(t("refresh"))}">⟳</button></div>
    </div>
    <div id="ucBanner"></div>
    <div id="ucHub"></div>
    <div class="uc-msgs" id="ucMsgs"></div>
    <div class="uc-typing-row"><div class="uc-typing" id="ucTyp"></div></div>
    <div id="ucReplyBar"></div>
    <div class="uc-composer">
      <textarea class="chat-input" id="ucInput" rows="1" maxlength="500" placeholder="${esc(L("Написать сообщение…", "Write a message…", "Nachricht schreiben…", "Escribir mensaje…"))}"></textarea>
      <button class="btn primary uc-send" id="ucSend" title="${esc(t("chat.send"))}">➤</button>
    </div>
  </div>`;
  return `<section class="page uchat-page"><div class="uc-shell">${me ? chat : uchatSetupHtml()}${me ? `<div id="ucProfile"></div>` : ""}</div>${me ? `<div id="ucAdmin"></div>` : ""}</section>`;
}async function uchatTick(): Promise<void> {
  if (page !== "uchat" || document.hidden) return;
  uchatRenderMsgs();
  uchatPing(false);
}function bindUchat(): void {
  const me = uchatMe();
  if (!me) {
    let pickAv = UC_AVATARS[0];
    document.querySelectorAll<HTMLElement>(".uc-av-pick").forEach((b) => b.addEventListener("click", () => {
      pickAv = b.dataset.av || UC_AVATARS[0];
      document.querySelectorAll<HTMLElement>(".uc-av-pick").forEach((x) => x.classList.toggle("on", x === b));
      playCue("click");
    }));
    $("#ucSetupSave")?.addEventListener("click", async () => {
      const nick = (($("#ucNick") as HTMLInputElement | null)?.value || "").trim();
      const code = (($("#ucCode") as HTMLInputElement | null)?.value || "").trim();
      const errEl = $("#ucSetupErr");
      const fail = (s: string) => { if (errEl) errEl.textContent = s; playCue("warn"); };
      if (nick.length < 2 || nick.length > 20) return fail(L("Ник: от 2 до 20 символов", "Nickname must be 2–20 characters long", "Nickname: 2–20 Zeichen", "Nick: 2–20 caracteres"));
      if (!/^[A-Za-zА-Яа-яЁё0-9_ .-]+$/.test(nick)) return fail(L("Ник: только буквы, цифры, _ . -", "Nickname may contain only letters, digits, spaces and _ . -", "Nickname: nur Buchstaben, Ziffern, _ . -", "Nick: solo letras, números, _ . -"));
      if (UC_BADWORDS.test(nick)) return fail(L("Такой ник запрещён: правила чата.", "This nickname is not allowed — see the chat rules.", "Dieser Nickname ist nicht erlaubt.", "Este nick no está permitido."));
      let owner = ownerPc;
      if (code) { try { const oc = await invite("owner_code"); if (String(oc) === code) owner = true; else return fail(L("Неверный код владельца", "Wrong owner code", "Falscher Besitzercode", "Código de dueño incorrecto")); } catch { /* ignore */ } }
      if (isOwnerNick(nick) && !owner) return fail(L("Этот ник занят.", "This nickname is taken.", "Dieser Nickname ist vergeben.", "Este nick está ocupado."));
      const nm = { uid: "u" + ucId(), nick, av: pickAv, owner };
      uchatSaveMe(nm); playCue("ok"); paint(false);
    });
  }
  const me2 = uchatMe();
  startUchatRealtime().catch(() => {}); if (me2) { uchatPing(false); }
  const send = async () => {
    const inp = $("#ucInput") as HTMLTextAreaElement | null;
    const text = (inp?.value || "").trim();
    if (!text || uchatSending) return;
    const me3 = uchatMe(); if (!me3) return;
    if (text.length > 500) return;
    uchatSending = true;
    try {
      const banned = ucIsBanned(me3.uid, me3.nick);
      if (banned) { toast(L("Вы забанены в чате.", "You are banned from the chat.", "Du bist im Chat gebannt.", "Estás baneado en el chat."), "warn"); return; }
      if (uchatData.closed && !uchatOwner()) { toast(L("Чат закрыт администратором.", "The chat is closed by an admin.", "Chat ist geschlossen.", "Chat cerrado por el admin."), "warn"); return; }
      const flood = ucFloodCheck(text);
      if (flood) { toast(flood, "warn"); playCue("warn"); return; }
      const hadReply = !!uchatReply;
      const msg: UC = { id: "m" + ucId(), uid: me3.uid, nick: me3.nick, av: me3.av, role: uchatOwner() ? "owner" : "user", text, ts: Date.now(), replyTo: uchatReply?.id };
      uchatData.msgs = [...(uchatData.msgs || []), msg].sort((a: UC, b: UC) => a.ts - b.ts).slice(-150);
      ucPubMsg(msg); ucFloodAccept(text);
      ucOnUserMessage(hadReply);
      if (inp) { inp.value = ""; inp.style.height = "auto"; }
      uchatReply = null;
      playCue("ok");
      uchatRenderMsgs();
      const b = $("#ucMsgs"); if (b) b.scrollTop = b.scrollHeight;
    } catch (e) { toast(String(e), "warn"); }
    finally { uchatSending = false; }
  };
  $("#ucSend")?.addEventListener("click", send);
  ($("#ucInput") as HTMLTextAreaElement | null)?.addEventListener("keydown", (e: KeyboardEvent) => { if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); send(); } });
  ($("#ucInput") as HTMLTextAreaElement | null)?.addEventListener("input", (e: Event) => { const el = e.target as HTMLTextAreaElement; el.style.height = "auto"; el.style.height = Math.min(120, el.scrollHeight) + "px"; uchatPing(true); });
  $("#ucRefresh")?.addEventListener("click", () => { uchatTick().catch(() => {}); });
  const msgsBox = $("#ucMsgs");
  if (msgsBox && !msgsBox.dataset.bound) {
    msgsBox.dataset.bound = "1";
    msgsBox.addEventListener("click", async (e: MouseEvent) => {
      const el = e.target as HTMLElement;
      const me4 = uchatMe();
      if (el.closest(".uc-dev")) { toast(L("Разработчик LarpX Next", "LarpX Next developer", "LarpX-Next-Entwickler", "Desarrollador de LarpX Next"), "ok"); return; }
      if (el.closest(".uc-verified")) { toast(L("Этот аккаунт верифицирован", "This account is verified", "Dieses Konto ist verifiziert", "Esta cuenta está verificada"), "ok"); return; }
      const link = el.closest(".uc-link") as HTMLElement | null;
      if (link) { e.preventDefault(); openUrl(link.dataset.ucUrl || ""); return; }
      const prof = el.closest("[data-uc-profile]") as HTMLElement | null;
      if (prof && el.classList.contains("uc-av") || prof && el.classList.contains("uc-nick")) { uchatProfileUid = prof!.dataset.ucProfile || ""; uchatRenderProfile(); return; }
      const pickBtn = el.closest("[data-uc-pick]") as HTMLElement | null;
      if (pickBtn) { const id = pickBtn.dataset.ucPick || ""; ucReactPicker = ucReactPicker === id ? "" : id; uchatRenderMsgs(); return; }
      const rep = el.closest("[data-uc-react]") as HTMLElement | null;
      if (rep && me4) {
        const mm = (uchatData.msgs || []).find((x: UC) => x.id === rep.dataset.ucReact); if (mm) { if (!mm.reacts) mm.reacts = {}; const arr: string[] = mm.reacts[rep.dataset.emoji || ""] || []; const i = arr.indexOf(me4.uid); const adding = i < 0; if (i >= 0) arr.splice(i, 1); else arr.push(me4.uid); if (arr.length) mm.reacts[rep.dataset.emoji || ""] = arr; else delete mm.reacts[rep.dataset.emoji || ""]; ucPubMsg(mm); if (adding) ucOnReaction(true); uchatRenderMsgs(); }
        ucReactPicker = "";
        return;
      }
      const rb = el.closest("[data-uc-reply]") as HTMLElement | null;
      if (rb) { const m = (uchatData.msgs || []).find((x: UC) => x.id === rb.dataset.ucReply); if (m) { uchatReply = m; uchatRenderMsgs(); } return; }
      const del = el.closest("[data-uc-del]") as HTMLElement | null;
      if (del && uchatOwner()) { const mm = (uchatData.msgs || []).find((x: UC) => x.id === del.dataset.ucDel); if (mm) { ucDeleteMsg(mm); uchatRenderMsgs(); } return; }
      const ban = el.closest("[data-uc-ban]") as HTMLElement | null;
      if (ban && uchatOwner()) { const uid = ban.dataset.ucBan || "", nick = ban.dataset.nick || ""; await uchatMutate((d) => ucBanPush(d, uid, nick)); toast(L("Пользователь забанен: ", "User banned: ", "Nutzer gebannt: ", "Usuario baneado: ") + nick, "ok"); return; }
      const unb = el.closest("[data-uc-unban]") as HTMLElement | null;
      if (unb && uchatOwner()) { const uid = unb.dataset.ucUnban || "", nick = unb.dataset.nick || ""; await uchatMutate((d) => ucBanDrop(d, uid, nick)); toast(L("Пользователь разбанен: ", "User unbanned: ", "Nutzer entbannt: ", "Usuario desbaneado: ") + (nick || uid), "ok"); return; }
    });
  }
  const rbBox = $("#ucReplyBar");
  if (rbBox && !rbBox.dataset.bound) { rbBox.dataset.bound = "1"; rbBox.addEventListener("click", (e: MouseEvent) => { if ((e.target as HTMLElement).id === "ucReplyCancel") { uchatReply = null; uchatRenderMsgs(); } }); }
  if (!uchatStarted) { uchatStarted = true; }
  uchatTick().catch(() => {});
  if (uchatTimer) clearInterval(uchatTimer);
  uchatTimer = setInterval(() => { uchatTick().catch(() => {}); }, 4000);
}

// ---------- boot ----------
async function boot() {
  try {
    const savedLang = localStorage.getItem("larpx.lang");
    if (savedLang) setLang(savedLang);
  } catch { /* ignore */ }
  splashSet("splash.loading", 8);
  await sleep(50);
  // show window early so the splash is visible while data is loading
  try { await invoke("ui_ready"); } catch { /* ignore */ }
  const t0 = Date.now();
  splashSet("splash.runners", 24);
  await sleep(60);
  try {
    const data = await invite("bootstrap");
    version = data.version || VERSION_FALLBACK;
    const sv = $("#splashVer");
    if (sv) sv.textContent = "v" + version;
    cfg = { ...cfg, ...(data.cfg || {}) };
    applySkin();
    setLang(cfg.lang || "en");
    runners = data.runners || [];
    runtime = data.runtime || "";
    runtimeKind = data.runtime_kind || "none";
    gameDir = data.game_dir || "";
    if (data.profile) profile = { ...profile, ...data.profile };
    aiProvider = resolveAiProvider(cfg.ai_provider);
  } catch (e) {
    console.error("bootstrap failed", e);
  }
  splashSet("splash.game", 60);
  await sleep(70);
  splashSet("splash.profile", 82);
  overlayVisible = !!cfg.overlay;
  try { ownerPc = !!(await invite("is_owner_pc")); } catch { ownerPc = false; }
  uchatLoadCache();
  await pollSystem();
  buildShell();
  booted = true;
  await navigate("home");
  splashSet("splash.ready", 100);
  const wait = Math.max(0, 1100 - (Date.now() - t0));
  if (wait > 0) await sleep(wait);
  hideSplash();
  if (overlayVisible) { try { await invite("overlay_toggle", { show: true }); } catch { /* ignore */ } }
  $("#btnOverlayTop")?.classList.toggle("on", overlayVisible);
  pollSystem();
  refreshLog();
  checkUpdates(false).then(() => { if (updateInfo.has) showUpdateModal(); });
  setInterval(async () => { await checkUpdates(false); if (updateInfo.has && !($("#modal")?.classList.contains("open"))) showUpdateModal(); }, 10 * 60 * 1000);
  window.addEventListener("focus", async () => { if (updateInfo.kind === "done" && !updateInfo.has) { await checkUpdates(false); if (updateInfo.has) showUpdateModal(); } });
  try { const gs = await invite("game_status"); await handleGameStatus(gs); } catch { /* ignore */ }
  startupNotifications();
  telemetryBoot();
  startUchatRealtime().catch(() => {});
  setInterval(async () => {
    if (document.hidden) return;
    try { const gs = await invite("game_status"); await handleGameStatus(gs); } catch { /* ignore */ }
  }, 1500);
  setInterval(() => { if (!document.hidden) pollSystem(); }, 3000);
  setInterval(() => {
    if (document.hidden) return;
    if (page === "home" || page === "logs") refreshLog();
  }, 3000);
}

boot();

// keep TypeScript happy about unused import in some paths
export type { Lang };
