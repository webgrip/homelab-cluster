import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const GUARD = fileURLToPath(new URL("../scripts/guard_secrets.py", import.meta.url));
const WRITING_TOOLS = new Set(["write", "edit", "multiedit", "patch", "apply_patch"]);
const REFUSED = 2;

export const GuardSecrets = async ({ directory }) => ({
  "tool.execute.before": async ({ tool }, { args }) => {
    if (!WRITING_TOOLS.has(tool)) return;
    const event = JSON.stringify({ tool_name: tool, cwd: directory, tool_input: args });
    const guard = spawnSync("python3", [GUARD], { input: event, encoding: "utf8" });
    if (guard.status === REFUSED) throw new Error(guard.stderr.trim());
    if (guard.stderr) console.warn(guard.stderr.trim());
  },
});
