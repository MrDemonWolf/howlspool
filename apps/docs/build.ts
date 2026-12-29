import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

const here = import.meta.dir;
const root = resolve(here, "../..");
const out = resolve(here, "dist");
const site = resolve(out, "site");
const guides = resolve(site, "docs");
const printGuides = [
  ["getting-started", "Printer setup", "Load the roll, check Bluetooth, and print a test strip."],
  ["templates", "Template gallery", "Pick a starting layout for a note, receipt, photo, or invoice."],
  ["newspaper", "Newspaper layouts", "Compare Classic, Front Page, and Bulletin on the same story."],
  ["twitch", "Twitch events", "Design a sample ticket and review the approval settings."],
];
const projectNotes = [
  ["printer", "Bluetooth field notes", "See what the printer reports and how a print travels over Bluetooth."],
  ["research", "Research", "Compare the hardware, platforms, and existing tools."],
  ["architecture", "App design", "Follow a template from the SwiftUI editor to the paper."],
  ["plan", "Implementation plan", "Review milestones, tests and release requirements."],
  ["distribution", "Mac distribution", "Compare the Mac App Store, direct downloads and Homebrew."],
];
const pages = [...printGuides, ...projectNotes, ["changelog", "Changelog", "Upcoming changes and release notes for HowlSpool on Mac."]];
const changelog = readFileSync(resolve(root, "CHANGELOG.md"), "utf8");
const upcoming = changelog.match(/^## \[(\d+\.\d+\.\d+)\] - Unreleased$/m)?.[1];

const samples = ["hello-world.png", "font-sampler.png", "template-news.png", "template-invoice.png",
  "news-front-page.png", "news-bulletin.png", "ui-news.png", "ui-review.png", "ui-twitch.png"];
const fonts = ["montserrat-latin.woff2", "Montserrat-OFL.txt", "roboto-latin.woff2", "Roboto-OFL.txt"];
const files = ["styles.css", "icon.png", ...fonts.map(f => `fonts/${f}`)];
const artwork = ["NOTICE.txt", "logo.svg", "logo-mono.svg", "HowlSpool-Default.png", "HowlSpool-Dark.png",
  "HowlSpool.icns", "HowlSpool.icon/icon.json", ...["Printer", "Receipt", "Paw"].map(name => `HowlSpool.icon/Assets/${name}.svg`)];

function archive(dir: string, items: string[]) {
  // Only bundle named files, even if an old build or a local config is present.
  return execFileSync("zip", ["-Xq", "-", ...items], { cwd: dir, maxBuffer: 16 * 1024 * 1024 });
}

mkdirSync(resolve(out, "assets"), { recursive: true });
mkdirSync(resolve(out, "fonts"), { recursive: true });
for (const file of files) copyFileSync(resolve(here, file), resolve(out, file));
copyFileSync(resolve(root, "docs/font-proof.swift"), resolve(out, "font-proof.swift"));
copyFileSync(resolve(root, "LICENSE"), resolve(out, "LICENSE.txt"));
files.push("font-proof.swift", "LICENSE.txt");
for (const file of [...samples, "logo.svg", "NOTICE.txt"]) {
  const path = `assets/${file}`;
  copyFileSync(resolve(root, path), resolve(out, path));
  files.push(path);
}
writeFileSync(resolve(out, "HowlSpool-Artwork.zip"), archive(resolve(root, "assets"), artwork));
mkdirSync(resolve(guides, "assets"), { recursive: true });
mkdirSync(resolve(guides, "fonts"), { recursive: true });
copyFileSync(resolve(here, "website.css"), resolve(site, "website.css"));

const arrow = '<span aria-hidden="true">→</span>';
const partial = (name: string) => readFileSync(resolve(here, name + ".html"), "utf8");
const chevron = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>';
const searchIcon = '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="10.5" cy="10.5" r="7.5"/><path d="m16 16 5 5"/></svg>';
const github = "https://github.com/MrDemonWolf/howlspool";

function render(slug: string, title: string, body: string, destination = out) {
  const landing = destination === site;
  const hosted = destination !== out;
  const docs = landing ? "docs/" : "";
  const home = landing ? "./" : hosted ? "../" : "index.html";
  const description = landing
    ? "Design notes, photos, and miniature newspapers on your Mac. Preview the actual print dots and send one copy to a Core Innovations CTP500TL over Bluetooth."
    : pages.find(([id]) => id === slug)?.[2] ?? (slug === "download"
      ? "Download print samples, offline guides, and HowlSpool artwork."
      : "HowlSpool setup, templates, and print samples for the CTP500TL.");
  const current = (key: string) => !landing && slug === key ? ' aria-current="page"' : "";
  const html = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  ${hosted ? `<meta name="description" content="${Bun.escapeHTML(description)}">` : '<meta name="robots" content="noindex">'}
  <title>${landing ? title : title + " · HowlSpool"}</title>
  <link rel="stylesheet" href="${docs}styles.css">
  ${landing ? `<meta property="og:title" content="${title}">
  <meta property="og:description" content="${description}">
  <meta property="og:image" content="https://mrdemonwolf.github.io/howlspool/docs/assets/ui-news.png">
  <link rel="stylesheet" href="website.css">` : ""}
  <link rel="icon" href="${docs}assets/logo.svg">
  <script>try { document.documentElement.dataset.theme = localStorage.getItem("howlspool-theme") || "system"; } catch {}</script>
  <script defer src="${docs}site.js"></script>
</head>
<body>
<a class="skip" href="#main">Skip to content</a>
<header><nav class="wrap bar" aria-label="Main">
  <a class="brand" href="${home}"${landing ? ' aria-current="page"' : ""}><img src="${docs}assets/logo.svg" alt="" width="30" height="30">HowlSpool</a>
  <button class="toggle" aria-controls="nav-links" aria-expanded="false" aria-label="Menu">${chevron}</button>
  <div id="nav-links">
    ${hosted ? `<a href="${landing ? "" : "../"}#features">Features</a><a href="${landing ? "" : "../"}#faq">FAQ</a>`
             : `<a href="getting-started.html"${current("getting-started")}>Setup</a><a href="templates.html"${current("templates")}>Templates</a>`}
    <a href="${docs}changelog.html"${current("changelog")}>Changelog</a>
    <a href="${docs}index.html"${current("index")}>Docs</a>
  </div>
  <button class="search" aria-haspopup="dialog" aria-keyshortcuts="Meta+K Control+K">
    ${searchIcon}<span>Search docs</span><kbd aria-hidden="true">⌘ K</kbd>
  </button>
  <fieldset class="theme switcher">
    <legend class="sr-only">Appearance</legend>
    <label title="Light"><input type="radio" name="theme" value="light" aria-label="Light"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5"/></svg></label>
    <label title="Dark"><input type="radio" name="theme" value="dark" aria-label="Dark"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20.5 14A9 9 0 0 1 10 3.5 9 9 0 1 0 20.5 14Z"/></svg></label>
    <label title="Use system appearance"><input type="radio" name="theme" value="system" aria-label="System" checked><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="2" y="4" width="20" height="13" rx="2"/><path d="M12 17v4m-4 0h8"/></svg></label>
  </fieldset>
  <a class="button nav-button" href="${docs}download.html"${current("download")}>${hosted ? "Print samples" : "Downloads"}</a>
</nav></header>
<dialog aria-label="Search docs">
  <div class="find">${searchIcon}<input type="search" name="q" autocomplete="off" placeholder="Search HowlSpool docs…" aria-label="Search HowlSpool docs" autofocus>
    <button aria-label="Close search"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 6 12 12m0-12L6 18"/></svg></button>
  </div>
  <p role="status"></p>
  <div class="results"></div>
</dialog>
<main id="main" tabindex="-1">${body}</main>
<footer><div class="wrap">
  <span>© 2026 HowlSpool by <a href="https://www.mrdemonwolf.com/">MrDemonWolf, Inc.</a></span>
  <a href="${github}">GitHub</a><a href="${docs}index.html">Docs</a><a href="${docs}LICENSE.txt">MIT license</a><a href="${docs}assets/NOTICE.txt">Brand artwork</a><a href="#main">Back to top ↑</a>
</div></footer>
</body></html>`;
  writeFileSync(resolve(destination, slug + ".html"), html);
}

function reader(slug: string, content: string, sections = "") {
  const link = ([id, title]: string[]) => id === slug
    ? `<a aria-current="page" href="${id}.html">${title}</a>${sections && `<div class="sections">${sections}</div>`}`
    : `<a href="${id}.html">${title}</a>`;
  return `<div class="reader">
    <nav class="sidebar" aria-label="Guides">
      <button class="toggle" aria-expanded="false" aria-controls="guide-list">Browse guides ${chevron}</button>
      <div id="guide-list">
        ${link(["index", "HowlSpool docs"])}
        ${printGuides.map(link).join("")}
        ${link(["changelog", "Changelog"])}
        ${link(["download", "Print samples"])}
        <strong>Project notes</strong>
        ${projectNotes.map(link).join("")}
      </div>
    </nav>
    <article>${content}</article>
  </div>`;
}

render("index", "HowlSpool · Pocket thermal printing for Mac", partial("website").replace("<!-- version -->", upcoming ? `Coming in ${upcoming}` : "Release notes"), site);
const guideLinks = pages.filter(([slug]) => ["templates", "newspaper", "twitch", "printer"].includes(slug))
  .map(([slug, title, description]) => `<a href="${slug}.html"><strong>${title}</strong>${description}</a>`)
  .join("");
const home = reader("index", partial("home").replace("<!-- guides -->", guideLinks));
render("index", "Printer guide", home);
render("index", "Printer guide", home, guides);

// Keep native column headers for readers, and repeat their labels when rows stack on phones.
function responsiveTable(table: string) {
  const headings = [...table.matchAll(/<th\b[^>]*>(.*?)<\/th>/g)].map(match => match[1]);
  let column = 0;
  return table.replace("<table>", '<table role="table">')
    .replaceAll("<tr>", '<tr role="row">')
    .replace(/<th\b[^>]*>/g, '<th scope="col" role="columnheader">')
    .replace(/<td\b[^>]*>/g, () =>
      `<td role="cell"><span class="column" aria-hidden="true">${headings[column++ % headings.length]}</span>`);
}

// Keep search usable from the unzipped guide without fetch or a local server.
export const topics = [
  { href: "index.html", title: "HowlSpool docs", text: "Printer setup and featured guides for the CTP500TL." },
  { href: "index.html#typefaces", title: "Preview a typeface", text: "Compare four fonts at print width. Preview Helvetica, Montserrat, Georgia, and Menlo." },
  { href: "download.html", title: "Downloads", text: "Get the Hello World PNG, print samples, artwork, and offline guide ZIP." },
];
for (const [i, [slug, title, description]] of pages.entries()) {
  const text = slug === "changelog" ? changelog : readFileSync(resolve(root, "docs", slug + ".md"), "utf8");
  const content = Bun.markdown.html(text, {
    headings: { ids: true }, noHtmlBlocks: true, noHtmlSpans: true,
  }).replace(/href="([a-z-]+)\.md([#"])/g, 'href="$1.html$2')
    .replaceAll('"../assets/', '"assets/')
    .replaceAll("<pre>", '<pre tabindex="0">');
  const sections = [...content.matchAll(/<h2 id="([^"]+)">(.+?)<\/h2>/g)]
    .map(([, id, label]) => `<a href="#${id}">${label}</a>`).join("");
  for (const part of content.split(/(?=<h[23] id=")/)) {
    const heading = part.match(/^<h[23] id="([^"]+)">(.+?)<\/h[23]>/);
    const plain = part.replace(/<pre[\s\S]*?<\/pre>/g, "").replace(/<\/td><td>/g, " · ").replace(/<[^>]+>/g, "")
      .replaceAll("&amp;", "&").replaceAll("&quot;", '"').replaceAll("&#39;", "'")
      .replace(/\n+/g, "\n").trim();
    topics.push({
      href: slug + ".html" + (heading ? "#" + heading[1] : ""),
      title: heading ? title + " › " + heading[2] : title,
      text: heading ? plain : description + " " + plain,
    });
  }
  const [next, nextTitle] = pages[i + 1] ?? ["download", "Downloads"];
  const body = content.replace(/<table>[\s\S]*?<\/table>/g, responsiveTable);
  const article = reader(slug, `<div class="trail"><a href="index.html">Docs</a> / ${title}</div>${body}
    <a class="next" href="${next}.html">Next · ${nextTitle} ${arrow}</a>`, sections);
  render(slug, title, article);
  render(slug, title, article, guides);
}
const script = readFileSync(resolve(here, "site.js"), "utf8");
writeFileSync(resolve(out, "site.js"), `const topics = ${JSON.stringify(topics)};\n${script}`);
files.push("site.js");

function renderDownloads(offline: boolean) {
  const guide = offline ? "You’re reading the offline edition." :
    '<a class="button" href="HowlSpool-Guide.zip" download>Download guide <span aria-hidden="true">↓</span></a>';
  const downloads = partial("downloads").replace("<!-- offline -->", guide);
  if (!offline) render("download", "Downloads", downloads, guides);
  // Local files have separate browser origins. Embed the downloads only for file:// saves.
  const html = downloads.replace(/href="((?:assets\/)?([\w.-]+\.(png|zip)))" download/g, (_, path, name, ext) => {
      const data = readFileSync(resolve(out, path)).toString("base64");
      return `href="data:${ext === "png" ? "image/png" : "application/zip"};base64,${data}" download="${name}"`;
    });
  render("download", "Downloads", html);
}

renderDownloads(true);
writeFileSync(resolve(out, "HowlSpool-Guide.zip"), archive(out, [
  "index.html", "download.html", ...pages.map(([id]) => id + ".html"), ...files,
]));
renderDownloads(false);
for (const file of [...files, "HowlSpool-Guide.zip", "HowlSpool-Artwork.zip"]) {
  copyFileSync(resolve(out, file), resolve(guides, file));
}
console.log("Open apps/docs/dist/index.html");
