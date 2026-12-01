// POST /functions/v1/watch-event   (endpoint NOVO, proposto para a doc v0.4)
// Header: Authorization: Bearer <device_token>  (o do relógio, não é JWT de usuário)
// Body: { id (uuid gerado no relógio), type, occurred_at (ISO), lat?, lng?, details? }
// Reenvio com o mesmo id é seguro (RNF05). Push só na primeira gravação e só para eventos de cuidado.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { cors, json } from "../_shared/cors.ts";
import { sha256Hex } from "../_shared/hash.ts";
import { sendGenericPush } from "../_shared/push.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);

  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "sem token" }, 401);

  let b: Record<string, any>;
  try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
  const when = new Date(String(b.occurred_at));
  if (!UUID.test(String(b.id)) || isNaN(when.getTime())) return json({ error: "dados inválidos" }, 400);

  const { data, error } = await admin.rpc("accept_watch_event", {
    p_token_hash: await sha256Hex(token),
    p_id: b.id,
    p_type: b.type,
    p_occurred_at: when.toISOString(),
    p_lat: b.lat ?? null,
    p_lng: b.lng ?? null,
    p_details: b.details ?? null,
  });
  if (error) return json({ error: error.message }, error.code === "22023" || error.code === "23514" ? 400 : 500);
  if (!data) return json({ error: "dispositivo não autorizado" }, 401); // relógio desvinculado/revogado

  // O evento já está gravado (status "recebido"). Push é best-effort e só na 1ª vez.
  // "tomeiRemedio"/"rotinaFeita" são registros da agenda (kind "log"): não geram push.
  if (data.inserted && data.kind !== "log") {
    try {
      const { data: members } = await admin.from("family_members").select("user_id").eq("family_id", data.family_id);
      const ids = (members ?? []).map((m: any) => m.user_id);
      const { data: toks } = await admin.from("push_tokens").select("token").in("user_id", ids);
      const dead = await sendGenericPush((toks ?? []).map((t: any) => t.token));
      if (dead.length) await admin.from("push_tokens").delete().in("token", dead);
    } catch (_) { /* o evento não depende do push */ }
  }
  return json({ ok: true, inserted: data.inserted });
});
