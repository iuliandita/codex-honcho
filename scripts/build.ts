// Bundles the commands with their dependencies into dist/. An installed package
// ignores our overrides, so a plain dependency would bring back an old zod.
import { existsSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const root = join(import.meta.dir, "..");
const dist = join(root, "dist");
rmSync(dist, { recursive: true, force: true });

const result = await Bun.build({
  entrypoints: [join(root, "src/server.ts"), join(root, "src/sync-codex-sessions.ts")],
  outdir: dist,
  root: join(root, "src"),
  target: "bun",
});
if (!result.success) {
  throw new AggregateError(result.logs, "bundle failed");
}

// The bundler names each source file in a comment.
const packages = new Set<string>();
for (const output of result.outputs) {
  const text = await output.text();
  for (const match of text.matchAll(/^\/\/ (node_modules\/(?:.*\/node_modules\/)?(?:@[^/\s]+\/)?[^/\s]+)\//gm)) {
    packages.add(match[1]!);
  }
}
if (packages.size === 0) {
  throw new Error("no bundled packages found; the license list would be empty");
}

const notices = [...packages].sort().map((path) => {
  const dir = join(root, path);
  const { name, version, license } = JSON.parse(readFileSync(join(dir, "package.json"), "utf8"));
  const file = readdirSync(dir).find((entry) => /^licen[cs]e/i.test(entry));
  // Some packages name their license but do not ship its text.
  const text = file ? join(dir, file) : join(root, "scripts/licenses", `${license}.txt`);
  if (!existsSync(text)) {
    throw new Error(`${name}@${version} (${license}) has no license file; add ${text}`);
  }
  const notice = readdirSync(dir).find((entry) => /^notice/i.test(entry));
  const parts = [text, ...(notice ? [join(dir, notice)] : [])];
  return `${name}@${version} (${license})\n\n${parts.map((part) => readFileSync(part, "utf8").trim()).join("\n\n")}\n`;
});
writeFileSync(join(dist, "THIRD_PARTY_LICENSES.txt"), notices.join(`\n${"-".repeat(72)}\n\n`));
console.log(`bundled ${notices.length} packages`);
