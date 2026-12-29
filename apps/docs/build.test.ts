import { expect, test } from "bun:test";
import { execFileSync } from "node:child_process";
import { existsSync, mkdtempDisposableSync, readFileSync, readdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { topics } from "./build";

const out = resolve(import.meta.dir, "dist");
const read = (file: string) => readFileSync(resolve(out, file), "utf8");
const unzip = (...args: string[]) => execFileSync("unzip", args, { cwd: out, encoding: "utf8", maxBuffer: 16 * 1024 * 1024 });
test("project notes stay out of public and offline guides", () => {
  const zip = unzip("-Z1", "HowlSpool-Guide.zip");
  expect(read("site/docs/index.html")).not.toContain("Project notes");
  for (const slug of ["printer", "research", "architecture", "plan", "distribution"]) {
    expect(zip).not.toContain(slug + ".html");
    expect(existsSync(resolve(out, "site/docs", slug + ".html"))).toBe(false);
    expect(topics.some(topic => topic.href.split("#")[0] === slug + ".html")).toBe(false);
  }
});

const pages = ["index", "getting-started", "templates", "newspaper", "twitch", "changelog", "download"];

test("the landing page shows the correct dot count for each print layout", () => {
  const home = read("site/index.html");
  const layouts = [...home.matchAll(/name="sample" value="(\w+)"/g)];
  expect(layouts).toHaveLength(3);
  for (const [, layout] of layouts) {
    const image = home.match(new RegExp(`<img class="${layout}" src="([^"]+)"`))![1];
    const png = readFileSync(resolve(out, "site", image));
    const dots = `${png.readUInt32BE(16)} × ${png.readUInt32BE(20)} dots`;
    expect(home).toContain(`<span class="${layout}">${dots}</span>`);
  }
});

test("search covers every guide and resolves each section in both editions", () => {
  const script = read("site/docs/site.js");
  expect(script).toContain(JSON.stringify(topics));
  expect(script).toBe(unzip("-p", "HowlSpool-Guide.zip", "site.js"));
  const links = new Set(topics.map(topic => topic.href));
  expect(links.size).toBe(topics.length);
  for (const slug of pages) {
    const file = slug + ".html";
    expect(links.has(file)).toBe(true);
    for (const [, id] of read(file).matchAll(/<h[23] id="([^"]+)"/g)) {
      expect(links.has(file + "#" + id), id).toBe(true);
    }
  }
  for (const { href } of topics) {
    const [file, id] = href.split("#");
    for (const base of ["", "site/docs/"]) {
      if (id) expect(read(base + file)).toContain(`id="${id}"`);
    }
  }
});

test("public pages stay under the project path and offer only guide downloads", () => {
  const base = "https://mrdemonwolf.github.io/howlspool/";
  for (const file of ["index.html", ...pages.map(slug => `docs/${slug}.html`)]) {
    const html = read("site/" + file);
    expect(html.match(/<h1\b/g)).toHaveLength(1);
    expect(html).not.toMatch(/noindex|href="data:|\.dmg|HowlSpool-CI|<!--/);
    for (const [, link] of html.matchAll(/(?:href|src)="([^"]+)"/g)) {
      if (link.startsWith("https://")) continue;
      const url = new URL(link, base + file);
      expect(url.href.startsWith(base), link).toBe(true);
      const target = "site/" + url.pathname.slice("/howlspool/".length) + (url.pathname.endsWith("/") ? "index.html" : "");
      expect(existsSync(resolve(out, target)), file + " → " + link).toBe(true);
      if (url.hash) expect(read(target)).toContain(`id="${url.hash.slice(1)}"`);
    }
  }
  const files = readdirSync(resolve(out, "site"), { recursive: true });
  expect(files.filter(f => /\.(zip|dmg|app|p12|p8|xcconfig)$/i.test(f)).sort())
    .toEqual(["docs/HowlSpool-Artwork.zip", "docs/HowlSpool-Guide.zip"]);
  for (const file of ["HowlSpool-Artwork.zip", "HowlSpool-Guide.zip"]) {
    expect(read("site/docs/download.html")).toContain(`href="${file}" download`);
    expect(readFileSync(resolve(out, "site/docs", file)).equals(readFileSync(resolve(out, file)))).toBe(true);
  }
});

test("all guide links, images and section anchors resolve locally", () => {
  for (const slug of pages) {
    const file = slug + ".html";
    const html = read(file);
    expect(html.match(/<h1\b/g)).toHaveLength(1);
    expect(html).not.toMatch(/<!--|\.dmg|>undefined</);
    for (const [, link] of html.matchAll(/(?:href|src)="(?!data:)([^"]+)"/g)) {
      if (link.startsWith("https://")) continue;
      const [path, id] = link.split("#");
      const target = path || file;
      expect(resolve(out, target).startsWith(out + "/")).toBe(true);
      expect(existsSync(resolve(out, target)), file + " → " + link).toBe(true);
      if (id) expect(read(target)).toContain(`id="${id}"`);
    }
  }
  expect(read("twitch.html")).toContain('aria-hidden="true">EventSub type</span>');
});

test("the four choices match the print-width samples", () => {
  expect(read("index.html").match(/name="face"/g)).toHaveLength(4);
  for (const [name, height] of [["hello-world", 64], ["font-sampler", 448]] as const) {
    const png = readFileSync(resolve(out, `assets/${name}.png`));
    expect([png.readUInt32BE(16), png.readUInt32BE(20)]).toEqual([384, height]);
  }
});

const canDraw = process.platform === "darwin" && Bun.spawnSync(["xcode-select", "--print-path"]).success;
test.skipIf(!canDraw)("Swift draws an installed face and rejects silent substitution", async () => {
  using temp = mkdtempDisposableSync(resolve(tmpdir(), "howlspool-test-"));
  const draw = (name: string) => Bun.$`swift font-proof.swift ${name}`
    .cwd(out).env({ ...process.env, TMPDIR: temp.path }).quiet().nothrow();
  const [sample, missing] = await Promise.all([draw("Helvetica-Bold"), draw("HowlSpool-NoSuchFont")]);
  expect(sample.exitCode, sample.stderr.toString()).toBe(0);
  const [metrics, path] = sample.text().trim().split("\n");
  expect(metrics).toMatch(/^Helvetica-Bold · \d+ dots wide · [1-9]\d* black dots$/);
  const png = readFileSync(path);
  expect([png.readUInt32BE(16), png.readUInt32BE(20)]).toEqual([384, 64]);
  expect(missing.exitCode).toBe(1);
  expect(missing.stderr.toString()).toContain("No exact font match");
}, 30000);

test("the template gallery includes full-width proofs within the content limit", () => {
  const gallery = read("templates.html");
  expect(gallery).not.toContain("Research card");
  expect(unzip("-Z1", "HowlSpool-Guide.zip")).not.toContain("template-research.png");
  for (const kind of ["news", "invoice"]) {
    const path = `assets/template-${kind}.png`;
    expect(gallery).toContain(`src="${path}"`);
    const image = readFileSync(resolve(out, path));
    expect(image.readUInt32BE(16)).toBe(384);
    expect(image.readUInt32BE(20)).toBeGreaterThan(0);
    expect(image.readUInt32BE(20)).toBeLessThanOrEqual(448);
  }
});

test("offline edition contains all local resources and never links to itself for download", () => {
  const zip = "HowlSpool-Guide.zip";
  unzip("-tq", zip);
  const items = unzip("-Z1", zip).trim().split("\n");
  expect(items).not.toContain(zip);
  for (const slug of pages) {
    const html = unzip("-p", zip, slug + ".html");
    for (const [, path] of html.matchAll(/(?:href|src)="(?!data:)([^"#]+)(?:#[^"]*)?"/g)) {
      if (!path.startsWith("https://")) expect(items).toContain(path);
    }
  }
  for (const [, path] of read("styles.css").matchAll(/url\(([^)]+)\)/g)) expect(items).toContain(path);
  expect(items).toContain("fonts/Montserrat-OFL.txt");
  expect(items).toContain("fonts/Roboto-OFL.txt");
});

test("disk downloads match the original files in both editions", () => {
  const local = read("download.html");
  const offline = unzip("-p", "HowlSpool-Guide.zip", "download.html");
  for (const html of [local, offline]) {
    const downloads = [...html.matchAll(/href="data:[^;]+;base64,([^"]+)" download="([^"]+)"/g)];
    expect(downloads.map(m => m[2])).toEqual([
      "hello-world.png", "font-sampler.png", ...(html === local ? ["HowlSpool-Guide.zip"] : []), "HowlSpool-Artwork.zip",
    ]);
    for (const [, data, name] of downloads) {
      const file = resolve(out, name.endsWith(".png") ? "assets" : ".", name);
      expect(Buffer.from(data, "base64").equals(readFileSync(file)), name).toBe(true);
    }
  }
});

test("the artwork download includes every editable Icon Composer layer", () => {
  const zip = "HowlSpool-Artwork.zip";
  unzip("-tq", zip);
  const items = unzip("-Z1", zip).trim().split("\n");
  const icon = JSON.parse(unzip("-p", zip, "HowlSpool.icon/icon.json"));
  expect(icon.groups).toHaveLength(3);
  for (const group of icon.groups) {
    for (const layer of group.layers) expect(items).toContain("HowlSpool.icon/Assets/" + layer["image-name"]);
  }
  for (const file of ["logo.svg", "logo-mono.svg", "HowlSpool.icns", "HowlSpool-Default.png", "HowlSpool-Dark.png"]) {
    expect(items).toContain(file);
  }
});

test("downloads distinguish the MIT code license from the brand notice", () => {
  const license = readFileSync(resolve(import.meta.dir, "../../LICENSE"), "utf8");
  expect(license).toContain("MIT License\n\nCopyright (c) 2026 MrDemonWolf, Inc.");
  expect(unzip("-p", "HowlSpool-Guide.zip", "LICENSE.txt")).toBe(license);
  const notice = unzip("-p", "HowlSpool-Artwork.zip", "NOTICE.txt");
  expect(notice).toContain("separate from the software's MIT license");
  expect(unzip("-p", "HowlSpool-Guide.zip", "assets/NOTICE.txt")).toBe(notice);
});

test("upcoming release notes match the Mac version and ship offline", () => {
  const project = readFileSync(resolve(import.meta.dir, "../native/HowlSpool.xcodeproj/project.pbxproj"), "utf8");
  const notes = read("site/docs/changelog.html");
  const article = (html: string) => html.match(/<article>[\s\S]*?<\/article>/)![0];
  expect(article(unzip("-p", "HowlSpool-Guide.zip", "changelog.html"))).toBe(article(notes));
  const upcoming = notes.match(/\[([0-9.]+)\] - Unreleased/);
  if (upcoming) {
    expect(read("site/index.html")).toContain("Coming in " + upcoming[1]);
    const versions = [...project.matchAll(/MARKETING_VERSION = ([^;]+);/g)].map(m => m[1]);
    expect(new Set(versions)).toEqual(new Set([upcoming[1]]));
  } else {
    expect(read("site/index.html")).toContain("Release notes");
  }
});
