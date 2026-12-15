const numberFormat = new Intl.NumberFormat("ru-RU");
const timeFormat = new Intl.DateTimeFormat("ru-RU", {
  dateStyle: "medium",
  timeStyle: "short",
});

function setText(id, value) {
  document.getElementById(id).textContent = numberFormat.format(value);
}

function renderReleases(releases) {
  const list = document.getElementById("release-list");
  list.replaceChildren();

  if (releases.length === 0) {
    const empty = document.createElement("p");
    empty.className = "empty-state";
    empty.textContent = "Пока нет опубликованных релизов.";
    list.append(empty);
    return;
  }

  const maxDownloads = Math.max(...releases.map((release) => release.downloads), 1);
  for (const release of releases) {
    const row = document.createElement("div");
    row.className = "release-row";

    const tag = document.createElement("span");
    tag.className = "release-tag";
    tag.textContent = release.tag;

    const track = document.createElement("div");
    track.className = "bar-track";
    track.setAttribute("aria-label", `${numberFormat.format(release.downloads)} скачиваний`);
    const fill = document.createElement("div");
    fill.className = "bar-fill";
    fill.style.width = `${(release.downloads / maxDownloads) * 100}%`;
    track.append(fill);

    const downloads = document.createElement("span");
    downloads.className = "release-downloads";
    downloads.textContent = numberFormat.format(release.downloads);

    row.append(tag, track, downloads);
    list.append(row);
  }
}

async function loadStats() {
  try {
    const response = await fetch(`./stats.json?check=${Date.now()}`, { cache: "no-store" });
    if (!response.ok) {
      throw new Error(`HTTP ${response.status}`);
    }

    const stats = await response.json();
    setText("downloads", stats.totalDownloads);
    setText("stars", stats.stars);
    setText("forks", stats.forks);
    setText("release-count", stats.releaseCount);
    renderReleases(stats.releases);

    const updatedAt = new Date(stats.generatedAt);
    document.getElementById("updated-at").textContent =
      `Данные собраны: ${timeFormat.format(updatedAt)} · Последний релиз: ${stats.latestRelease || "нет"}`;
  } catch (error) {
    document.getElementById("updated-at").textContent =
      "Не удалось загрузить статистику. Попробуйте обновить страницу позже.";
    console.error("Could not load LarpX statistics:", error);
  }
}

loadStats();
window.setInterval(loadStats, 60_000);
