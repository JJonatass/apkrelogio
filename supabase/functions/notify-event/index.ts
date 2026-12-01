// POST /functions/v1/notify-event   (doc 10.4)  Header: Authorization: Bearer <JWT do usuário>
// Body: { event_id }. Chamada pelo app logo depois de gravar um evento (SOS, perdido, estou bem...).
// Confere pela RLS que o usuário enxerga o evento e manda push GENÉRICO aos outros membros da família (RF25).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { cors, json } from "../_shared/cors.ts";
import { sendGenericPush } from "../_shared/push.ts";

const url = Deno.env.get("SUPABASE_URL")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const auth = req.headers.get("Authorization");
  if (!auth) return json({ error: "não autenticado" }, 401);

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json({ error: "json" }, 400); }
  const eventId = String(body.event_id ?? "");
  if (!UUID.test(eventId)) return json({ error: "event_id inválido" }, 400);

  const user = createClient(url, anon, { global: { headers: { Authorization: auth } } });
  const { data: me } = await user.auth.getUser();
  if (!me?.user) return json({ error: "não autenticado" }, 401);

  // A RLS decide: só devolve o evento se o usuário for membro da família.
  const { data: ev } = await user.from("care_events").select("id, elder_id, received_at").eq("id", eventId).maybeSingle();
  if (!ev) return json({ error: "evento não encontrado" }, 404);
  // Só avisa eventos recentes: impede usar a função para reenviar push de eventos antigos.
  if (Date.now() - new Date(ev.received_at).getTime() > 10 * 60_000) return json({ ok: true, skipped: "antigo" });

  const { data: elder } = await admin.from("elders").select("family_id").eq("id", ev.elder_id).single();
  const { data: members } = await admin.from("family_members").select("user_id").eq("family_id", elder!.family_id);
  const ids = (members ?? []).map((m: any) => m.user_id).filter((id: string) => id !== me.user!.id);
  const { data: toks } = await admin.from("push_tokens").select("token").in("user_id", ids);
  const dead = await sendGenericPush((toks ?? []).map((t: any) => t.token));
  if (dead.length) await admin.from("push_tokens").delete().in("token", dead);
  return json({ ok: true, notified: (toks ?? []).length - dead.length });
});
