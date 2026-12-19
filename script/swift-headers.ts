import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { basename } from "node:path";

process.chdir(import.meta.dirname + "/..");
const git = (...args: string[]) => execFileSync("git", args, { encoding: "utf8" }).trimEnd();
const fix = process.argv.includes("--fix");
const history = git("rev-parse", "--is-shallow-repository") === "false";
const files = git("ls-files", "-coz", "--exclude-standard", "--", "*.swift")
  .split("\0").filter(path => path && !path.endsWith(".generated.swift") && existsSync(path));
const today = new Date().toLocaleDateString("sv-SE");

for (const path of files) {
  const source = readFileSync(path, "utf8");
  const added = history && git("log", "-1", "--follow", "--diff-filter=A", "--format=%as", "--", path);
  const date = added || source.match(/^\/\/  Created by Nathanial Henniges on (\d{4}-\d{2}-\d{2})\.$/m)?.[1] || today;
  const header = `//
//  ${basename(path)}
//  HowlSpool
//
//  Created by Nathanial Henniges on ${date}.
//  Copyright © ${date.slice(0, 4)} MrDemonWolf, Inc. All rights reserved.
//

`;
  if (source.startsWith(header)) continue;
  if (fix) {
    // Strip only our own file header. Preserve leading Swift documentation and other notices.
    const body = source.replace(/^\/\/\n\/\/  .+\.swift\n\/\/  HowlSpool\n(?:\/\/\n)?\/\/  Created by Nathanial Henniges on .+\n\/\/  Copyright © \d{4} MrDemonWolf, Inc\. All rights reserved\.\n\/\/\n\n?/, "");
    writeFileSync(path, header + body);
  } else {
    console.error(`${path} needs the HowlSpool header dated ${date}. Run bun run check:headers --fix.`);
    process.exitCode = 1;
  }
}
if (!process.exitCode) console.log(`Checked ${files.length} HowlSpool Swift headers.`);
