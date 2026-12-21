// Public OAuth pieces for connectors. No JWT: an authorization server and
// the system browser call these.
//
//   GET /connector-callback/client.json   Sill's Client ID Metadata Document
//   GET /connector-callback?code&state    HTTPS redirect for servers that refuse
//                                          custom schemes; forwards to the app
//
// The callback forwards only code, state, and error fields. The app sends
// code and state to /connectors/complete with the user's JWT, and the server
// checks that the state belongs to that user.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { json } from "../_shared/http.ts";
import { APP_REDIRECT } from "../../../ai/connectors/service.ts";
import { connectorUrls } from "../_shared/connectors.ts";

Deno.serve((request) => {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  if (!supabaseUrl) return json(503, { error: "not_configured" });
  const url = new URL(request.url);
  const urls = connectorUrls(supabaseUrl);

  if (url.pathname.endsWith("/client.json")) {
    return json(200, {
      client_id: urls.clientMetadataUrl,
      client_name: "Sill",
      client_uri: "https://github.com/zeydev/widget-app",
      redirect_uris: [urls.httpsRedirect, APP_REDIRECT],
      grant_types: ["authorization_code", "refresh_token"],
      response_types: ["code"],
      token_endpoint_auth_method: "none",
    });
  }

  const forward = new URL(APP_REDIRECT);
  for (const key of ["code", "state", "error", "error_description"]) {
    const value = url.searchParams.get(key);
    if (value !== null) forward.searchParams.set(key, value.slice(0, 2048));
  }
  return new Response(null, { status: 302, headers: { Location: forward.toString(), "Cache-Control": "no-store" } });
});
