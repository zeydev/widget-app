// Copy the widget language examples into the app bundle.
//
// The debug screen loads these files through ExampleLibrary, so the SwiftUI
// renderer sees exactly the designs the web renderer and the checker use. Run it
// after changing lang/examples:
//
//   node scripts/sync-app-examples.mjs
import { copyFile, mkdir, readdir, rm } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const source = join(root, "lang", "examples");
const target = join(root, "App", "Examples");

await rm(target, { recursive: true, force: true });
await mkdir(target, { recursive: true });

const files = (await readdir(source)).filter(
  (name) => name.endsWith(".json") && name !== "index.json"
);
for (const name of files) {
  await copyFile(join(source, name), join(target, name));
}

console.log(`Copied ${files.length} example designs to App/Examples.`);
