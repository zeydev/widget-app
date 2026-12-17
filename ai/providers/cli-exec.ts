// Shared helpers for one-shot CLI providers (Claude Code, Codex).
//
// Both CLIs run as isolated, tool-less, one-shot text generators:
// - a private temp workspace with an empty AGENTS.md, so no user/global
//   instructions leak into the generation;
// - stdin prompt, streamed stdout parsed line by line;
// - abort kills the whole process tree (Windows npm/.cmd shims survive a
//   plain kill, which would keep running on the user's subscription).

import { spawn, type ChildProcess } from "node:child_process";
import { randomBytes } from "node:crypto";
import { existsSync } from "node:fs";
import { mkdtemp, mkdir, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { StreamRequest } from "../generate.ts";

export function serializeForCli(messages: StreamRequest["messages"]): string {
  const blocks = messages.map((message) => {
    if (typeof message.content === "string") return `--- ${message.role} ---\n${message.content}`;
    const rendered = message.content
      .map((part) =>
        part.type === "text"
          ? part.text
          : `[render omitted, this provider cannot see images: ${part.alt}]`,
      )
      .join("\n");
    return `--- ${message.role} ---\n${rendered}`;
  });
  return [
    "The blocks below are turns in a conversation. Answer the final user block.",
    "",
    ...blocks,
  ].join("\n");
}

export function cliWorkspaceRoot(): string {
  if (process.platform === "win32") {
    const pub = process.env["PUBLIC"] ?? "C:\\Users\\Public";
    return join(pub, "Sill", "cli");
  }
  return join(tmpdir(), "sill-cli");
}

export async function createCliWorkspace(root: string, label: string): Promise<string> {
  await mkdir(root, { recursive: true });
  const dir = await mkdtemp(join(root, `${label}-`));
  await writeFile(join(dir, "AGENTS.md"), "", "utf8");
  return dir;
}

export async function removeWorkspace(dir: string): Promise<void> {
  await rm(dir, { recursive: true, force: true, maxRetries: 2 }).catch(() => undefined);
}

export function spawnCli(
  bin: string,
  args: string[],
  options: { cwd: string; env?: Record<string, string | undefined> },
): ChildProcess {
  if (process.platform === "win32") {
    // npm installs shims (*.cmd / *.ps1) for JS CLIs. Spawning the shim by
    // bare name through cmd.exe mangles quoted paths, so resolve the real
    // executable first (claude.exe / codex.exe sit next to their shims).
    const resolved = resolveWindowsBin(bin);
    return spawn(resolved, args, {
      cwd: options.cwd,
      env: options.env ?? { ...process.env },
      shell: false,
      windowsHide: true,
      stdio: ["pipe", "pipe", "pipe"],
    });
  }
  return spawn(bin, args, {
    cwd: options.cwd,
    env: options.env ?? { ...process.env },
    shell: false,
    windowsHide: true,
    stdio: ["pipe", "pipe", "pipe"],
  });
}

function resolveWindowsBin(bin: string): string {
  if (/[\\/]/.test(bin) || bin.endsWith(".exe")) return bin;
  const dirs = (process.env["PATH"] ?? "").split(";").filter((d) => d.length > 0);
  for (const dir of dirs) {
    const exe = join(dir, `${bin}.exe`);
    if (existsSync(exe)) return exe;
  }
  return bin;
}

export function killTree(child: ChildProcess): void {
  if (process.platform === "win32" && child.pid !== undefined) {
    const killer = spawn("taskkill", ["/PID", String(child.pid), "/T", "/F"], {
      windowsHide: true,
      stdio: "ignore",
    });
    killer.on("error", () => child.kill());
  } else {
    child.kill("SIGTERM");
  }
}

export function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export function workspaceRandom(): string {
  return randomBytes(6).toString("hex");
}
