import { invoke } from "@tauri-apps/api/core";
import "./overlay.css";

type Any = Record<string, any>;

const theme = (() => { try { return localStorage.getItem("larpx.theme") || "vice"; } catch { return "vice"; } })();
let lang = (() => { try { return localStorage.getItem("larpx.lang") || "en"; } catch { return "en"; } })();
document.documentElement.dataset.theme = theme;
document.documentElement.lang = lang;
function applyPalette() {
  try {
    const p = JSON.parse(localStorage.getItem("larpx.palette") || "{}");
    const r = document.documentElement.style;
    const rgba = (hex: string, a: number) => { const m = /^#?([0-9a-f]{6})$/i.exec(hex || ""); if (!m) return `rgba(255,122,26,${a})`; const n = parseInt(m[1], 16); return `rgba(${(n >> 16) & 255},${(n >> 8) & 255},${n & 255},${a})`; };
    if (theme === "custom" && p && p.accent) {
      r.setProperty("--accent", p.accent); r.setProperty("--accent-soft", rgba(p.accent, 0.25));
      if (p.accent2) { r.setProperty("--accent2", p.accent2); r.setProperty("--accent2-soft", rgba(p.accent2, 0.25)); }
    } else {
      ["--accent", "--accent2", "--accent-soft", "--accent2-soft"].forEach((k) => r.removeProperty(k));
    }
  } catch { /* ignore */ }
}
applyPalette();

const TXT: Record<string, { game: string; online: string }> = {
  ru: { game: "В ИГРЕ", online: "ОНЛАЙН" },
  en: { game: "IN GAME", online: "ONLINE" },
  de: { game: "IM SPIEL", online: "ONLINE" },
  es: { game: "EN JUEGO", online: "EN LÍNEA" },
};
const tx = () => TXT[lang] || TXT.en;

const root = document.getElementById("ov")!;
root.innerHTML = `
<div class="ov-card">
  <div class="ov-head">
    <div class="ov-brand">
      <span class="ov-logo">L</span>
      <span class="ov-name">LARPX</span>
      <span class="ov-tag">NEXT</span>
    </div>
    <div class="ov-right">
      <div class="ov-state" id="ovState" data-on="0"><span class="ov-dot"></span><span id="ovStateTxt">${tx().online}</span></div>
      <div class="ov-timer" id="ovTimer">00:00:00</div>
    </div>
  </div>
  <div class="ov-grid">
    <div class="ov-cell">
      <div class="ov-k">GPU</div>
      <div class="ov-v"><b id="gUtil">—</b><i>%</i></div>
      <div class="ov-bar"><span id="bUtil"></span></div>
    </div>
    <div class="ov-cell">
      <div class="ov-k">TEMP</div>
      <div class="ov-v"><b id="gTemp">—</b><i>°C</i></div>
      <div class="ov-bar"><span id="bTemp" class="temp"></span></div>
    </div>
    <div class="ov-cell">
      <div class="ov-k">VRAM</div>
      <div class="ov-v"><b id="gVram">—</b><i id="gVramTot">GB</i></div>
      <div class="ov-bar"><span id="bVram" class="vram"></span></div>
    </div>
    <div class="ov-cell">
      <div class="ov-k">CPU</div>
      <div class="ov-v"><b id="gCpu">—</b><i>%</i></div>
      <div class="ov-bar"><span id="bCpu" class="cpu"></span></div>
    </div>
    <div class="ov-cell">
      <div class="ov-k">RAM</div>
      <div class="ov-v"><b id="gRam">—</b><i>GB</i></div>
      <div class="ov-bar"><span id="bRam" class="ram"></span></div>
    </div>
  </div>
  <div class="ov-foot">
    <div class="ov-spark">
      <svg viewBox="0 0 400 26" preserveAspectRatio="none" aria-hidden="true">
        <defs>
          <linearGradient id="sg" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stop-color="var(--accent)" stop-opacity=".5" />
            <stop offset="1" stop-color="var(--accent)" stop-opacity="0" />
          </linearGradient>
        </defs>
        <polygon id="sparkFill" points="" fill="url(#sg)" />
        <polyline id="sparkLine" points="" fill="none" stroke="var(--accent)" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round" />
      </svg>
      <span class="ov-spark-lbl">GPU UTIL</span>
    </div>
  </div>
</div>`;

const el = (id: string) => document.getElementById(id);
function bar(id: string, pct: number) {
  const e = el(id);
  if (e) e.style.width = `${Math.max(0, Math.min(100, pct))}%`;
}
function num(v: any, digits = 0): string {
  const n = Number(v);
  if (!Number.isFinite(n) || n < 0) return "—";
  return digits > 0 ? n.toFixed(digits).replace(/\.0+$/, "") : String(Math.round(n));
}

const hist: number[] = [];
function drawSpark() {
  const line = el("sparkLine");
  const fill = el("sparkFill");
  if (!line || !fill) return;
  const W = 400;
  const H = 26;
  const pts = hist.map((v, i) => {
    const x = hist.length > 1 ? (i / (hist.length - 1)) * W : W;
    const y = H - 2 - (Math.max(0, Math.min(100, v)) / 100) * (H - 5);
    return `${x.toFixed(1)},${y.toFixed(1)}`;
  });
  line.setAttribute("points", pts.join(" "));
  fill.setAttribute("points", pts.length > 1 ? `0,${H} ${pts.join(" ")} ${W},${H}` : "");
}

let gameStart: number | null = null;
function fmtTime(ms: number): string {
  const s = Math.max(0, Math.floor(ms / 1000));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = s % 60;
  const p = (n: number) => String(n).padStart(2, "0");
  return `${p(h)}:${p(m)}:${p(sec)}`;
}

async function tickGame() {
  try {
    const gs: Any = await invoke("game_status");
    const on = !!gs?.running;
    if (on && gameStart === null) gameStart = Date.now();
    if (!on) gameStart = null;
    const st = el("ovState");
    if (st) st.dataset.on = on ? "1" : "0";
    const txt = el("ovStateTxt");
    if (txt) txt.textContent = on ? tx().game : tx().online;
  } catch { /* ignore */ }
  const tm = el("ovTimer");
  if (tm) tm.textContent = gameStart ? fmtTime(Date.now() - gameStart) : "00:00:00";
}

async function tickSys() {
  let util = 0;
  try {
    const info: Any = await invoke("system_info");
    const g: Any = info?.gpu || {};
    const gpuOk = !!g.ok;
    const u = Number(g.util);
    const t = Number(g.temp);
    const utilVal = gpuOk && Number.isFinite(u) && u >= 0 ? u : NaN;
    const tempVal = gpuOk && Number.isFinite(t) && t >= 0 ? t : NaN;

    const uEl = el("gUtil"); if (uEl) uEl.textContent = Number.isFinite(utilVal) ? num(utilVal) : "—";
    bar("bUtil", Number.isFinite(utilVal) ? utilVal : 0);

    const tEl = el("gTemp"); if (tEl) tEl.textContent = Number.isFinite(tempVal) ? num(tempVal) : "—";
    const tb = el("bTemp");
    if (tb) {
      tb.style.width = Number.isFinite(tempVal) ? `${Math.max(0, Math.min(100, (tempVal / 100) * 100))}%` : "0%";
      tb.classList.toggle("hot", Number.isFinite(tempVal) && tempVal >= 80);
      tb.classList.toggle("mid", Number.isFinite(tempVal) && tempVal >= 65 && tempVal < 80);
    }

    const vramUsed = Number(g.vram_used_gb) || 0;
    const vramTot = Number(g.vram_gb) || 0;
    const vEl = el("gVram");
    if (vEl) vEl.textContent = gpuOk && vramTot > 0 ? vramUsed.toFixed(1) : "—";
    const vTot = el("gVramTot");
    if (vTot) vTot.textContent = vramTot > 0 ? `/ ${vramTot.toFixed(0)} GB` : "GB";
    bar("bVram", vramTot > 0 ? (vramUsed / vramTot) * 100 : 0);

    const cpu = Number(info?.cpu_pct);
    const cEl = el("gCpu"); if (cEl) cEl.textContent = Number.isFinite(cpu) && cpu >= 0 ? num(cpu) : "—";
    bar("bCpu", Number.isFinite(cpu) && cpu >= 0 ? cpu : 0);

    const ramUsed = Number(info?.ram_used_gb) || 0;
    const ramTot = Number(info?.ram_total_gb) || 0;
    const rEl = el("gRam"); if (rEl) rEl.textContent = ramTot > 0 ? ramUsed.toFixed(1) : "—";
    bar("bRam", ramTot > 0 ? (ramUsed / ramTot) * 100 : 0);

    if (Number.isFinite(utilVal)) {
      util = utilVal;
      hist.push(utilVal);
      if (hist.length > 64) hist.shift();
      drawSpark();
    }
  } catch { /* ignore */ }
  return util;
}

window.addEventListener("storage", (ev: StorageEvent) => {
  if (ev.key === "larpx.theme" && ev.newValue) { document.documentElement.dataset.theme = ev.newValue; applyPalette(); }
  if (ev.key === "larpx.palette") applyPalette();
  if (ev.key === "larpx.lang" && ev.newValue) {
    lang = ev.newValue;
    document.documentElement.lang = lang;
    tickGame();
  }
});

tickGame();
tickSys();
setInterval(tickGame, 1000);
setInterval(tickSys, 1500);
