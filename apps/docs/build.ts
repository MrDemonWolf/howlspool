import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

const here = import.meta.dir;
const root = resolve(here, "../..");
const out = resolve(here, "dist");
const site = resolve(out, "site");
const guides = resolve(site, "docs");
const pages = [
  ["getting-started", "Printer setup", "Load the roll, connect CorePrint and try four fonts."],
  ["printer", "Bluetooth test", "See the exact messages that produced one clear print."],
  ["research", "Research", "Compare the hardware, platforms and existing tools."],
  ["architecture", "App design", "Follow a template from the SwiftUI editor to the paper."],
  ["templates", "Template gallery", "Compare a news brief and mini invoice, then explore the other starters."],
  ["newspaper", "Newspaper layouts", "Compare Classic, Front Page and Bulletin."],
  ["twitch", "Twitch events", "Map viewer actions to tickets with approval and limits."],
  ["plan", "Implementation plan", "Review milestones, tests and release requirements."],
  ["distribution", "Mac distribution", "Compare the Mac App Store, direct downloads and Homebrew."],
];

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
copyFileSync(resolve(here, "website.html"), resolve(site, "index.html"));
copyFileSync(resolve(here, "website.css"), resolve(site, "website.css"));

const arrow = '<span aria-hidden="true">→</span>';
const partial = (name: string) => readFileSync(resolve(here, name + ".html"), "utf8");

function render(slug: string, title: string, body: string, destination = out) {
  const hosted = destination === guides;
  const description = pages.find(([id]) => id === slug)?.[2] ?? "HowlSpool setup, templates and print samples for the CTP500TL.";
  const current = (key: string) => slug === key ? ' aria-current="page"' : "";
  const html = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  ${hosted ? `<meta name="description" content="${Bun.escapeHTML(description)}">` : '<meta name="robots" content="noindex">'}
  <title>${title} · HowlSpool</title>
  <link rel="icon" href="assets/logo.svg">
  <link rel="stylesheet" href="styles.css">
</head>
<body>
<a class="skip" href="#main">Skip to content</a>
<header><nav class="wrap" aria-label="Main">
  <a class="brand" href="${hosted ? "../" : "index.html"}"${hosted ? "" : current("index")}><img src="assets/logo.svg" alt="" width="36" height="36">HowlSpool</a>
  <a class="guide-link" href="index.html#guides"${hosted ? current("index") : ""}>Guides</a>
  <a href="getting-started.html"${current("getting-started")}>Setup</a>
  <a href="research.html"${current("research")}>Research</a>
  <a class="nav-download" href="download.html"${current("download")}>Downloads <span aria-hidden="true">↓</span></a>
</nav></header>
<main id="main" tabindex="-1">${body}</main>
<footer class="wrap"><span>HowlSpool by <a href="https://www.mrdemonwolf.com/">MrDemonWolf, Inc.</a></span><a href="LICENSE.txt">MIT license</a><a href="assets/NOTICE.txt">Brand artwork</a><a href="#main">Back to top ↑</a></footer>
</body></html>`;
  writeFileSync(resolve(destination, slug + ".html"), html);
}

const guideLinks = pages.map(([slug, title, description], i) =>
  `<a href="${slug}.html"><span class="number">0${i + 1}</span><span><strong>${title}</strong>${description}</span>${arrow}</a>`
).join("");
const home = partial("home").replace("<!-- guides -->", guideLinks);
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

for (const [i, [slug, title]] of pages.entries()) {
  const text = readFileSync(resolve(root, "docs", slug + ".md"), "utf8");
  const content = Bun.markdown.html(text, {
    headings: { ids: true }, noHtmlBlocks: true, noHtmlSpans: true,
  }).replace(/href="([a-z-]+)\.md([#"])/g, 'href="$1.html$2')
    .replaceAll('"../assets/', '"assets/')
    .replaceAll("<pre>", '<pre tabindex="0">')
    .replace(/<table>[\s\S]*?<\/table>/g, responsiveTable);
  const sections = [...content.matchAll(/<h2 id="([^"]+)">(.+?)<\/h2>/g)]
    .map(([, id, label]) => `<a href="#${id}">${label}</a>`).join("");
  const sidebar = pages.map(([id, label]) => id === slug
    ? `<a aria-current="page" href="${id}.html">${label}</a><div class="sections">${sections}</div>`
    : `<a href="${id}.html">${label}</a>`).join("");
  const [next, nextTitle] = pages[i + 1] ?? ["download", "Downloads"];
  const article = `<div class="wrap reader">
    <nav class="sidebar" aria-label="Guides"><a class="eyebrow" href="index.html#guides">All guides</a>${sidebar}</nav>
    <article><div class="eyebrow">Guide 0${i+1} / 0${pages.length}</div>${content}
    <a class="next" href="${next}.html">Next · ${nextTitle} ${arrow}</a></article></div>`;
  render(slug, title, article);
  render(slug, title, article, guides);
}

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
