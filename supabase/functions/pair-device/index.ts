// POST /functions/v1/pair-device   (doc 10.4)
//  { action: "create", elder_id }   -> JWT do usuário; só responsável. Devolve { code, expires_at }.
//  { action: "redeem", code }       -> chamado pelo RELÓGIO (sem login). Devolve { device_token, elder_id, elder_name }.
//  { action: "unlink", elder_id }   -> JWT do usuário; só responsável.
// RF43: o relógio nunca recebe a senha da conta; só um token de dispositivo (no banco só o hash).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { cors, json } from "../_shared/cors.ts";
import { newDeviceToken, sha256Hex } from "../_shared/hash.ts";

const url = Deno.env.get("SUPABASE_URL")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

// Freio simples contra tentativa em massa de códigos (por instância; reforce com WAF/rate limit da plataforma).
const attempts = new Map<string, { n: number; t: number }>();
function tooMany(ip: string): boolean {
  const now = Date.now();
  const a = attempts.get(ip);
  if (!a || now - a.t > 60_000) { attempts.set(ip, { n: 1, t: now }); return false; }
  a.n++;
  return a.n > 10;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json({ error: "json" }, 400); }

  if (body.action === "redeem") {
    const ip = req.headers.get("x-forwarded-for")?.split(",")[0] ?? "?";
    if (tooMany(ip)) return json({ error: "muitas tentativas" }, 429);
    const code = String(body.code ?? "");
    if (code.replace(/\s/g, "").length !== 12) return json({ error: "código inválido" }, 400);

    const admin = createClient(url, service);
    const token = newDeviceToken();
    const { data, error } = await admin.rpc("redeem_pairing_code", {
      p_code: code, p_token_hash: await sha256Hex(token),
    });
    if (error) return json({ error: "falha" }, 500);
    if (!data) return json({ error: "código inválido ou expirado" }, 404);
    return json({ device_token: token, elder_id: data.elder_id, elder_name: data.elder_name });
  }

  // As demais ações exigem o usuário logado: a RPC valida o papel (só responsável).
  const auth = req.headers.get("Authorization");
  if (!auth) return json({ error: "não autenticado" }, 401);
  const userClient = createClient(url, anon, { global: { headers: { Authorization: auth } } });
  const elder = String(body.elder_id ?? "");

  if (body.action === "create") {
    const { data, error } = await userClient.rpc("create_pairing_code", { p_elder: elder });
    if (error) return json({ error: error.message }, error.code === "42501" ? 403 : 400);
    return json(data);
  }
  if (body.action === "unlink") {
    const { error } = await userClient.rpc("unlink_watch", { p_elder: elder });
    if (error) return json({ error: error.message }, error.code === "42501" ? 403 : 400);
    return json({ ok: true });
  }
  return json({ error: "action" }, 400);
});
