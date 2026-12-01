// POST /functions/v1/watch-config   (endpoint NOVO, proposto para a doc v0.4)
// Header: Authorization: Bearer <device_token>. Devolve as áreas combinadas que o relógio deve vigiar
// e a agenda do dia (remédios e rotina, com "done" = já feito hoje).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { cors, json } from "../_shared/cors.ts";
import { sha256Hex } from "../_shared/hash.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "sem token" }, 401);
  const { data, error } = await admin.rpc("watch_geofences", { p_token_hash: await sha256Hex(token) });
  if (error) return json({ error: "falha" }, 500);
  if (data === null) return json({ error: "dispositivo não autorizado" }, 401);
  const { data: agenda } = await admin.rpc("watch_agenda", { p_token_hash: await sha256Hex(token) });
  return json({ geofences: data, meds: agenda?.meds ?? [], routine: agenda?.routine ?? [] });
});
