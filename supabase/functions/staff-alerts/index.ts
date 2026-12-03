// Support Slot — emails queued staff alerts (support requests and reports) to the owner.
//
// Called by a database webhook the moment an alert is queued (see migration 0018) and by
// the daily keep-alive as a retry. It takes no input: it only ever sends alerts that are
// already waiting in the private `staff_alerts` queue, so calling it again does nothing
// new and a stranger calling it can't make it send anything of their choosing.
//
// Secrets to set on the function (Supabase dashboard → Edge Functions → Secrets):
//   RESEND_API_KEY      your Resend API key
//   STAFF_ALERT_EMAIL   where the alerts go (e.g. you@example.com)
//   ALERT_FROM_EMAIL    optional sender, e.g. "Support Slot <alerts@yourdomain.com>"
// Until RESEND_API_KEY and STAFF_ALERT_EMAIL exist it does nothing and leaves the queue alone.

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const RESEND_KEY = Deno.env.get("RESEND_API_KEY") ?? "";
const TO = Deno.env.get("STAFF_ALERT_EMAIL") ?? "";
const FROM = Deno.env.get("ALERT_FROM_EMAIL") ?? "Support Slot <onboarding@resend.dev>";

type Alert = { id: string; kind: string; ref_id: string; summary: string; created_at: string };

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function rpc<T>(name: string, args: Record<string, unknown>): Promise<T> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify(args),
  });
  if (!res.ok) throw new Error(`${name} failed (${res.status})`);
  const text = await res.text();
  return (text ? JSON.parse(text) : null) as T;
}

const escapeHtml = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

Deno.serve(async (req) => {
  if (req.method !== "POST" && req.method !== "GET") return json({ error: "method not allowed" }, 405);
  if (!SUPABASE_URL || !SERVICE_KEY) return json({ configured: false }, 503);
  if (!RESEND_KEY || !TO) return json({ configured: false, note: "set RESEND_API_KEY and STAFF_ALERT_EMAIL" }, 503);

  let alerts: Alert[];
  try {
    alerts = (await rpc<Alert[]>("claim_staff_alerts", { p_limit: 20 })) ?? [];
  } catch {
    return json({ error: "could not read the queue" }, 502);
  }
  if (alerts.length === 0) return json({ sent: 0 });

  const lines = alerts.map((a) => `• ${a.summary}`);
  const text = [
    `${alerts.length} new alert${alerts.length === 1 ? "" : "s"} for Support Slot:`,
    "",
    ...lines,
    "",
    "Open the Support Slot app → Me → Staff to read and answer them.",
  ].join("\n");
  const html = `<p>${alerts.length} new alert${alerts.length === 1 ? "" : "s"} for Support Slot:</p><ul>${alerts
    .map((a) => `<li>${escapeHtml(a.summary)}</li>`)
    .join("")}</ul><p>Open the Support Slot app → Me → Staff to read and answer them.</p>`;

  let error: string | null = null;
  try {
    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${RESEND_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        from: FROM,
        to: [TO],
        subject: `Support Slot: ${alerts.length} new alert${alerts.length === 1 ? "" : "s"}`,
        text,
        html,
      }),
    });
    if (!res.ok) error = `email provider said ${res.status}`;
  } catch {
    error = "could not reach the email provider";
  }

  for (const a of alerts) {
    try { await rpc("mark_staff_alert", { p_id: a.id, p_error: error }); } catch { /* retried next time */ }
  }
  return error ? json({ sent: 0, error }, 502) : json({ sent: alerts.length });
});
