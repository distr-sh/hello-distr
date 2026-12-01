import { writeFile } from "node:fs/promises";
import { env, stdout } from "node:process";

const out = JSON.stringify({ version: env["VERSION"] || "snapshot" }, null, 2);

stdout.write(`writing to buildconfig/version.json:\n${out}\n`);
await writeFile("buildconfig/version.json", out);
