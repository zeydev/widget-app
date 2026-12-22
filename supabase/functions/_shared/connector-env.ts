// Builds the connector service from the function environment. Returns null
// when connectors are not configured, so callers answer 503 instead of
// guessing.

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { ConnectorService, preregisteredClients } from "../../../ai/connectors/service.ts";
import { connectorUrls, importSealKey, SupabaseConnectionStore } from "./connectors.ts";

export type ConnectorEnv = {
  service: ConnectorService;
  store: SupabaseConnectionStore;
  urls: ReturnType<typeof connectorUrls>;
  db: SupabaseClient;
};

export async function connectorEnv(env: (name: string) => string | undefined): Promise<ConnectorEnv | null> {
  const url = env("SUPABASE_URL");
  const serviceRoleKey = env("SUPABASE_SERVICE_ROLE_KEY");
  const sealKey = env("CONNECTOR_TOKEN_KEY");
  if (!url || !serviceRoleKey || !sealKey) return null;
  const db = createClient(url, serviceRoleKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const store = new SupabaseConnectionStore(db, await importSealKey(sealKey));
  const urls = connectorUrls(url);
  const service = new ConnectorService({
    store,
    httpsRedirect: urls.httpsRedirect,
    clientMetadataUrl: urls.clientMetadataUrl,
    preregistered: preregisteredClients(env("SILL_CONNECTOR_CLIENTS")),
  });
  return { service, store, urls, db };
}
