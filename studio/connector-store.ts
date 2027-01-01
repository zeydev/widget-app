// File-backed connection and source store for the personal bridge.
//
// The bridge is a single-user debug tool on the owner's PC, so there is one
// user ("bridge") and one JSON file. ponytail: tokens sit in a user-only file
// like any CLI's credentials (gh, opencode); production stores them encrypted
// in Supabase. Writes are serialized through one promise chain.

import { mkdir, readFile, rename, writeFile } from "node:fs/promises";
import { homedir } from "node:os";
import { dirname, join } from "node:path";
import type { ConnectionRecord, ConnectionStore, PendingAuth } from "../ai/connectors/service.ts";
import type { SourceRecord } from "../ai/connectors/sources.ts";

type FileShape = {
  connections: Record<string, ConnectionRecord[]>;
  pending: PendingAuth[];
  sources: SourceRecord[];
};

export function defaultStorePath(): string {
  return process.env["SILL_BRIDGE_DATA"] ?? join(homedir(), ".sill-bridge", "connectors.json");
}

export class FileConnectorStore implements ConnectionStore {
  private readonly path: string;
  private chain: Promise<unknown> = Promise.resolve();

  constructor(path = defaultStorePath()) {
    this.path = path;
  }

  private async read(): Promise<FileShape> {
    try {
      const parsed = JSON.parse(await readFile(this.path, "utf8")) as Partial<FileShape>;
      return { connections: parsed.connections ?? {}, pending: parsed.pending ?? [], sources: parsed.sources ?? [] };
    } catch {
      return { connections: {}, pending: [], sources: [] };
    }
  }

  private update<T>(change: (data: FileShape) => T): Promise<T> {
    const next = this.chain.then(async () => {
      const data = await this.read();
      const result = change(data);
      await mkdir(dirname(this.path), { recursive: true });
      const temp = `${this.path}.tmp`;
      await writeFile(temp, JSON.stringify(data, null, 2), { encoding: "utf8", mode: 0o600 });
      await rename(temp, this.path);
      return result;
    });
    this.chain = next.catch(() => undefined);
    return next;
  }

  async list(userId: string): Promise<ConnectionRecord[]> {
    await this.chain;
    return (await this.read()).connections[userId] ?? [];
  }

  async get(userId: string, id: string): Promise<ConnectionRecord | undefined> {
    return (await this.list(userId)).find((record) => record.id === id);
  }

  put(userId: string, record: ConnectionRecord): Promise<void> {
    return this.update((data) => {
      const list = (data.connections[userId] ?? []).filter((r) => r.id !== record.id);
      data.connections[userId] = [...list, record];
    });
  }

  remove(userId: string, id: string): Promise<void> {
    return this.update((data) => {
      data.connections[userId] = (data.connections[userId] ?? []).filter((r) => r.id !== id);
      data.sources = data.sources.filter((s) => !(s.userId === userId && s.calls.some((c) => c.connectionId === id)));
    });
  }

  putPending(pending: PendingAuth): Promise<void> {
    return this.update((data) => {
      // Drop sign-ins older than an hour so the file does not grow.
      data.pending = [...data.pending.filter((p) => Date.now() - p.createdAt < 3_600_000), pending];
    });
  }

  takePending(state: string, userId: string): Promise<PendingAuth | undefined> {
    return this.update((data) => {
      const found = data.pending.find((p) => p.state === state && p.userId === userId);
      data.pending = data.pending.filter((p) => p !== found);
      return found;
    });
  }

  async sources(): Promise<SourceRecord[]> {
    await this.chain;
    return (await this.read()).sources;
  }

  async source(token: string): Promise<SourceRecord | undefined> {
    return (await this.sources()).find((s) => s.token === token);
  }

  putSource(source: SourceRecord): Promise<void> {
    return this.update((data) => {
      data.sources = [...data.sources.filter((s) => s.token !== source.token), source];
    });
  }
}
