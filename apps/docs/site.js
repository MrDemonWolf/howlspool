// The build prepends the guide index. Resolve its links relative to this script on Pages and file://.
const guideBase = document.currentScript.src;
const root = document.documentElement;
const dialog = document.querySelector("dialog");
const query = dialog.querySelector("input");
const results = dialog.querySelector(".results");
const search = document.querySelector(".search");

for (const choice of document.querySelectorAll("input[name=theme]")) {
  choice.checked = choice.value === (root.dataset.theme || "system");
  choice.addEventListener("change", () => {
    root.dataset.theme = choice.value;
    try { localStorage.setItem("howlspool-theme", choice.value); } catch { /* Private or local files */ }
  });
}

for (const toggle of document.querySelectorAll(".toggle")) {
  const container = toggle.closest("nav");
  const close = () => toggle.setAttribute("aria-expanded", "false");
  toggle.addEventListener("click", () => {
    toggle.setAttribute("aria-expanded", String(toggle.getAttribute("aria-expanded") !== "true"));
  });
  // A pointer click in WebKit can leave focus outside the open menu.
  document.addEventListener("keydown", event => {
    if (event.key === "Escape" && !dialog.open && toggle.getAttribute("aria-expanded") === "true") {
      close();
      toggle.focus();
    }
  });
  document.addEventListener("click", event => {
    if (!container.contains(event.target) || event.target.closest("a, .search")) close();
  });
}

function filterDocs() {
  const words = query.value.toLowerCase().split(/\s+/).filter(Boolean).sort((a, b) => b.length - a.length);
  const hits = topics.filter(topic => {
    if (!words.length) return !topic.href.includes("#");
    const text = (topic.title + " " + topic.text).toLowerCase();
    return words.every(word => text.includes(word));
  });
  const titleHit = topic => words.every(word => topic.title.toLowerCase().includes(word));
  hits.sort((a, b) => Number(titleHit(b)) - Number(titleHit(a)));
  dialog.querySelector("[role=status]").textContent = !words.length ? "All guides"
    : hits.length ? hits.length + (hits.length === 1 ? " result" : " results") : "No matches. Try a printer model or layout name.";
  results.replaceChildren(...hits.map(topic => {
    const link = document.createElement("a");
    link.href = new URL(topic.href, guideBase);
    link.textContent = topic.title;
    // Show why a section matched when the search term isn't in its heading.
    const word = words.find(term => !topic.title.toLowerCase().includes(term));
    if (word) {
      const line = topic.text.split("\n").find(text => text.toLowerCase().includes(word));
      const match = line.toLowerCase().indexOf(word);
      const start = line.lastIndexOf(" ", match - 30) + 1;
      const end = line.indexOf(" ", match + word.length + 60);
      const excerpt = document.createElement("small");
      excerpt.textContent = (start ? "…" : "") + line.slice(start, end < 0 ? undefined : end) + (end < 0 ? "" : "…");
      link.append(excerpt);
    }
    return link;
  }));
  results.scrollTop = 0;
}

function openSearch() {
  query.value = "";
  filterDocs();
  dialog.showModal();
  query.focus();
}
search.addEventListener("click", openSearch);
query.addEventListener("input", filterDocs);
dialog.addEventListener("click", event => {
  if (event.target.closest("button, a") || event.target === dialog) dialog.close();
});
dialog.addEventListener("keydown", event => {
  const item = event.target;
  if (event.key === "Enter" && item === query) results.firstElementChild?.click();
  if (event.key !== "ArrowDown" && event.key !== "ArrowUp") return;
  event.preventDefault();
  if (item === query) {
    (event.key === "ArrowDown" ? results.firstElementChild : results.lastElementChild)?.focus();
  } else if (results.contains(item)) {
    ((event.key === "ArrowDown" ? item.nextElementSibling : item.previousElementSibling) || query).focus();
  }
});
document.addEventListener("keydown", event => {
  if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") {
    event.preventDefault();
    if (dialog.open) dialog.close();
    else openSearch();
  }
});
root.classList.add("js");
