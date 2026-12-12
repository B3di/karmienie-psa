// Karmienie psa: funkcja "remind".
// 1) Co 5 minut (wywołanie z harmonogramu, nagłówek x-cron-secret) sprawdza każdy dom:
//    jeśli od pory posiłku minęło "remind" minut i nikt nie nakarmił, wysyła push
//    do wszystkich telefonów domu, poza osobami, które kliknęły "Nie ma mnie w domu".
// 2) Z apki (zalogowany domownik): {test:true, endpoint} wysyła próbne powiadomienie na ten telefon.
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const env = (k: string) => Deno.env.get(k) ?? "";
const sb = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"), {
  auth: { persistSession: false },
});
webpush.setVapidDetails(
  env("VAPID_SUBJECT") || "mailto:karmienie@example.com",
  env("VAPID_PUBLIC_KEY"),
  env("VAPID_PRIVATE_KEY"),
);

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (o: unknown, status = 200) =>
  new Response(JSON.stringify(o), { status, headers: { ...CORS, "Content-Type": "application/json" } });

type Sub = { endpoint: string; house_id: string; member_id: string | null; // deno-lint-ignore no-explicit-any
  sub: any };

async function send(s: Sub, payload: unknown): Promise<boolean> {
  try {
    await webpush.sendNotification(s.sub as never, JSON.stringify(payload), { TTL: 3600, urgency: "high" });
    return true;
  } catch (e) {
    const code = (e as { statusCode?: number }).statusCode;
    if (code === 404 || code === 410) await sb.from("subs").delete().eq("endpoint", s.endpoint);
    console.error("push failed", code, (e as Error).message);
    return false;
  }
}

function localNow(tz: string) {
  let parts: Intl.DateTimeFormatPart[];
  try {
    parts = new Intl.DateTimeFormat("en-CA", {
      timeZone: tz, year: "numeric", month: "2-digit", day: "2-digit",
      hour: "2-digit", minute: "2-digit", hourCycle: "h23", weekday: "short",
    }).formatToParts(new Date());
  } catch {
    return localNow("Europe/Warsaw");
  }
  const g = (t: string) => parts.find((p) => p.type === t)?.value ?? "00";
  return {
    day: `${g("year")}-${g("month")}-${g("day")}`,
    min: Number(g("hour")) * 60 + Number(g("minute")),
    weekend: ["Sat", "Sun"].includes(g("weekday")),
  };
}

async function runReminders() {
  const { data: houses, error } = await sb.from("houses").select("id, settings").not("settings", "is", null);
  if (error) throw error;
  let sent = 0;
  for (const h of houses ?? []) {
    const s = h.settings ?? {};
    const meals: { id: string; name: string; time: string; wtime?: string; grams: number }[] = Array.isArray(s.meals) ? s.meals : [];
    if (!meals.length || s.muteAll) continue; // przypomnienia wyłączone dla wszystkich
    const muted: string[] = Array.isArray(s.muted) ? s.muted.map(String) : [];
    const remind = Number.isFinite(+s.remind) ? +s.remind : 60;
    const now = localNow(s.tz || "Europe/Warsaw");
    const { data: dayRow } = await sb.from("days").select("feedings, away, reminded")
      .eq("house_id", h.id).eq("day", now.day).maybeSingle();
    const feedings = Object.values(dayRow?.feedings ?? {}) as { meal?: string; deleted?: boolean }[];
    const away = (dayRow?.away ?? {}) as Record<string, Record<string, number>>;
    const reminded = { ...(dayRow?.reminded ?? {}) } as Record<string, number>;
    let changed = false;
    for (const m of meals) {
      const time = (now.weekend && /^\d\d:\d\d$/.test(m.wtime ?? "") && m.wtime) || m.time || "00:00";
      const [hh, mm] = String(time).split(":").map(Number);
      const due = hh * 60 + mm + remind;
      if (now.min < due || now.min > due + 180) continue; // tylko w ciągu 3 h od terminu
      if (reminded[m.id]) continue;
      if (feedings.some((f) => f && !f.deleted && f.meal === m.id)) continue;
      const { data: subs } = await sb.from("subs").select("endpoint, house_id, member_id, sub").eq("house_id", h.id);
      const awayIds = away[m.id] ?? {};
      const payload = {
        title: "Nakarm psa!",
        body: `${s.dog || "Pies"}: ${m.name} (pora ${time}). Nikt jeszcze nie nakarmił.`,
        tag: `${now.day}-${m.id}`,
        url: "./?alarm=1",
      };
      for (const sub of (subs ?? []) as Sub[]) {
        if (sub.member_id && awayIds[sub.member_id]) continue;
        if (sub.member_id && muted.includes(sub.member_id)) continue;
        if (await send(sub, payload)) sent++;
      }
      reminded[m.id] = Date.now();
      changed = true;
    }
    if (changed) {
      await sb.from("days").upsert({ house_id: h.id, day: now.day, reminded }, { onConflict: "house_id,day", ignoreDuplicates: false });
    }
  }
  return sent;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  let body: Record<string, unknown> = {};
  try { body = await req.json(); } catch { /* puste */ }

  if (body.test) {
    const endpoint = String(body.endpoint ?? "");
    const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: u } = await sb.auth.getUser(token);
    if (!u?.user || !endpoint) return json({ error: "unauthorized" }, 401);
    const { data } = await sb.from("subs").select("endpoint, house_id, member_id, sub")
      .eq("user_id", u.user.id).eq("endpoint", endpoint).maybeSingle();
    if (!data) return json({ error: "not subscribed" }, 404);
    const ok = await send(data as Sub, {
      title: "Próbne powiadomienie",
      body: "Działa! Tak będzie wyglądać przypomnienie o karmieniu.",
      tag: "test",
      url: "./?alarm=1",
    });
    return json({ ok });
  }

  if (!env("CRON_SECRET") || req.headers.get("x-cron-secret") !== env("CRON_SECRET")) {
    return json({ error: "unauthorized" }, 401);
  }
  try {
    return json({ sent: await runReminders() });
  } catch (e) {
    console.error(e);
    return json({ error: String((e as Error).message ?? e) }, 500);
  }
});
