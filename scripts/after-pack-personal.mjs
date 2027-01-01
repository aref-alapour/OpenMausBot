// A personal build never asks the project's releases for an update: without app-update.yml beside app.asar the updater stays
// off (electron/updater.mjs, releaseBuild), so an official installer never replaces this build and its changes. This file and
// the electron-builder.yml line that names it live on a personal branch only, never in an upstream pull request.
import { rm, writeFile } from "node:fs/promises";
import path from "node:path";
import afterPack from "./after-pack.mjs";

export default async function afterPackPersonal(context) {
  await afterPack(context);
  const resources = path.join(context.appOutDir, "resources");
  await rm(path.join(resources, "app-update.yml"), { force: true });
  // Which commit the build came from, for whoever asks whether an update took: two builds of one version differ in nothing else.
  if (process.env.OMB_PERSONAL_COMMIT) {
    await writeFile(path.join(resources, "personal-build.json"), `${JSON.stringify({ commit: process.env.OMB_PERSONAL_COMMIT, built: new Date().toISOString() })}\n`);
  }
}
