// ============================================================
// EMAILS TO TRAVELLERS (Lokesh, 11 Dec 2026)
// ============================================================
//
// Two emails, both from the database's cron jobs
// (supabase/user_emails_schedule.sql), both through Resend:
//
//  - Welcome, to every new sign-up (hourly): get verified, get 1 month
//    of Premium free (supabase/verified_free_month.sql). Only people
//    who joined from WELCOME_FROM: "already sent persons no need, only
//    new one".
//  - Premium "only Rs 9 for 1 month", every 2 weeks, to everyone
//    without Premium (daily at 11 AM in India; the database picks who
//    is due).
//  - (12 Dec 2026) "Your Premium ends on ...", once, a week before it
//    ends: some features pause, nothing is deleted, they carry on from
//    where they left when they have Premium again; and how to renew.
//    Lokesh asked for the reminder a week before.
//
// Every email has an unsubscribe link, and List-Unsubscribe headers so
// Gmail shows its own button. Whoever uses it gets neither again.
//
// Resend's free plan sends 100 emails a day and the sign-in codes go
// through it too, so these send at most DAILY_CAP a day between them.
//
// POST /api/emails/welcome, /api/emails/premium, /api/emails/renew
//   header x-auto-verify-secret (the database's secret, auto-verify.js)
// GET  /api/emails/unsubscribe?u=&t=   a page with one button
// POST /api/emails/unsubscribe?u=&t=   the button, and Gmail's one-click

const crypto = require("crypto");
const { serviceClient, serverError } = require("./alerts.js");
const pricing = require("./pricing.js");

const FROM = "Batasari <team@mail.batasariapp.com>";
const REPLY_TO = "support@batasariapp.com";
const BACKEND = "https://backend-nine-eta-47.vercel.app";
const APP = "https://app.batasariapp.com";
const PAY = `${APP}/?pay=premium`;
const PLAY = "https://play.google.com/store/apps/details?id=com.batasari.app";
const RULES = "https://batasariapp.com/free-premium.html";
const ACCENT = "#d9412b";

/// The welcome goes only to people who join from this day on.
const WELCOME_FROM = "2026-12-12T00:00:00+05:30";

/// At most this many of these emails a day, both kinds together.
const DAILY_CAP = 40;

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function esc(s) {
  return String(s ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

// ------------------------------------------------------------
// Unsubscribe links: the account id and a signature, so nobody can
// unsubscribe someone else by guessing.
// ------------------------------------------------------------

function unsubscribeToken(secret, userId) {
  return crypto
    .createHmac("sha256", secret)
    .update(`unsubscribe:${String(userId).toLowerCase()}`)
    .digest("base64url")
    .slice(0, 32);
}

function tokenOk(secret, userId, token) {
  const want = Buffer.from(unsubscribeToken(secret, userId));
  const given = Buffer.from(String(token || ""));
  return given.length === want.length && crypto.timingSafeEqual(given, want);
}

function unsubscribeUrl(secret, userId) {
  return `${BACKEND}/api/emails/unsubscribe?u=${encodeURIComponent(userId)}&t=${unsubscribeToken(secret, userId)}`;
}

// ------------------------------------------------------------
// The emails
// ------------------------------------------------------------

function hello(firstName) {
  return firstName ? `Hi ${firstName},` : "Hi there,";
}

function button(href, label) {
  return `<a href="${esc(href)}" style="display:inline-block;background:${ACCENT};color:#ffffff;` +
    `text-decoration:none;font-weight:bold;padding:12px 22px;border-radius:999px">${esc(label)}</a>`;
}

/// One look for both: a white card, the app's red for the button, and
/// the small print with the unsubscribe link.
function layout({ preheader, body, footer, unsubscribe }) {
  return `<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;background:#f4f4f5">
<div style="display:none;max-height:0;overflow:hidden">${esc(preheader)}</div>
<div style="max-width:560px;margin:0 auto;padding:24px 16px;font-family:Arial,Helvetica,sans-serif;color:#172033;font-size:15px;line-height:1.6">
  <div style="font-size:20px;font-weight:bold;color:${ACCENT};margin-bottom:14px">Batasari</div>
  <div style="background:#ffffff;border:1px solid #e5e7eb;border-radius:14px;padding:22px 22px 8px">
${body}
  </div>
  <p style="font-size:12px;color:#6b7280;margin-top:16px">${footer}<br>
    We never ask for money, an OTP or your password.<br>
    Don't want these emails? <a href="${esc(unsubscribe)}" style="color:#6b7280">Unsubscribe</a>.</p>
</div>
</body></html>`;
}

function welcomeEmail({ firstName, unsubscribe }) {
  const subject = "Welcome to Batasari: get verified, get 1 month of Premium free";

  const text = [
    hello(firstName),
    "",
    "Welcome to Batasari! Here's a gift to start: get verified, and we'll add 1 month of Premium to your account, free.",
    "",
    "How to get it:",
    "1. Open Batasari and go to Profile.",
    "2. Tap \"Not verified yet\".",
    "3. Do the quick face check: fit your face in the circle, blink and turn your head. Then tap Upload.",
    "",
    "When your face check is approved, the Verified tick appears and 30 days of Premium are added automatically. " +
      "There's no code to type. It's often done within minutes; otherwise our team checks it, usually within a day.",
    "",
    "Why get verified? Travellers trust a profile with the Verified tick, and Connect starts showing you to people going your way.",
    "",
    "No ID documents are needed, and your two photos are deleted as soon as the check is done. It's once per person.",
    "",
    `Open Batasari: ${APP}`,
    `Android app: ${PLAY}`,
    "",
    "The Batasari team",
    "",
    `Full rules: ${RULES}`,
    "We never ask for money, an OTP or your password.",
    `Don't want these emails? Unsubscribe: ${unsubscribe}`,
  ].join("\n");

  const body = `
    <p style="margin-top:0">${esc(hello(firstName))}</p>
    <p>Welcome to Batasari! Here's a gift to start: get verified, and we'll add
      <b>1 month of Premium</b> to your account, free.</p>
    <p style="margin-bottom:6px"><b>How to get it</b></p>
    <ol style="margin-top:0;padding-left:20px">
      <li>Open Batasari and go to <b>Profile</b>.</li>
      <li>Tap <b>"Not verified yet"</b>.</li>
      <li>Do the quick face check: fit your face in the circle, blink and turn your head. Then tap Upload.</li>
    </ol>
    <p>When your face check is approved, the Verified tick appears and 30 days of Premium are added
      automatically. There's no code to type. It's often done within minutes; otherwise our team checks it,
      usually within a day.</p>
    <p><b>Why get verified?</b> Travellers trust a profile with the Verified tick, and Connect starts
      showing you to people going your way.</p>
    <p style="margin:22px 0">${button(APP, "Open Batasari")}
      &nbsp; <a href="${esc(PLAY)}" style="color:${ACCENT}">Android app</a></p>
    <p style="font-size:13px;color:#4b5563">No ID documents are needed, and your two photos are deleted as
      soon as the check is done. It's once per person.</p>
    <p>The Batasari team</p>`;

  const html = layout({
    preheader: "Get verified and we'll add 1 month of Premium to your account, free.",
    body,
    footer: `You're getting this because you signed up for Batasari. <a href="${esc(RULES)}" style="color:#6b7280">Full rules</a>.`,
    unsubscribe,
  });

  return { subject, text, html };
}

/// The benefits, as the app's Premium popup lists them
/// (lib/screens/premium/premium_upsell_dialog.dart).
const BENEFITS = [
  "Unlimited join requests (free accounts: 5 at a time)",
  "Squads of up to 100 people (free: 15)",
  "Support within 4 hours - Laddu raises tickets for you",
  "Find travellers by language and age in Connect",
  "Boost your trip to the top for a day, once a week",
  "A Premium badge in your squads",
];

function premiumEmail({ firstName, price, isIntro, verified, unsubscribe }) {
  const rupees = `₹${price}`;
  const subject = isIntro
    ? `Batasari Premium: only ${rupees} for 1 month`
    : `Batasari Premium: ${rupees} for 1 month`;
  const offer = isIntro
    ? `Batasari Premium is only ${rupees} for 1 month - our early-member price.`
    : `Batasari Premium is ${rupees} for 1 month.`;
  const verifyLine = "Not verified yet? Get verified and we'll add 1 month of Premium free: open Profile and tap \"Not verified yet\".";

  const text = [
    hello(firstName),
    "",
    offer,
    "",
    "With Premium you get:",
    ...BENEFITS.map((b) => `- ${b}`),
    "",
    "It doesn't renew by itself: you pay once, and it simply ends when the month is up.",
    "",
    `Get Premium for ${rupees}: ${PAY}`,
    "Pay by UPI, card or netbanking on app.batasariapp.com. Sign in with the same account you use in the app, and Premium works in the app too.",
    ...(verified ? [] : ["", verifyLine]),
    "",
    "The Batasari team",
    "",
    "We never ask for money, an OTP or your password.",
    `Don't want these emails? Unsubscribe: ${unsubscribe}`,
  ].join("\n");

  const body = `
    <p style="margin-top:0">${esc(hello(firstName))}</p>
    <p style="font-size:17px">${isIntro
      ? `Batasari Premium is <b>only ${esc(rupees)} for 1 month</b> - our early-member price.`
      : `Batasari Premium is <b>${esc(rupees)} for 1 month</b>.`}</p>
    <p style="margin-bottom:6px"><b>With Premium you get</b></p>
    <ul style="margin-top:0;padding-left:20px">
      ${BENEFITS.map((b) => `<li>${esc(b)}</li>`).join("\n      ")}
    </ul>
    <p>It doesn't renew by itself: you pay once, and it simply ends when the month is up.</p>
    <p style="margin:22px 0">${button(PAY, `Get Premium for ${rupees}`)}</p>
    <p style="font-size:13px;color:#4b5563">Pay by UPI, card or netbanking on app.batasariapp.com. Sign in
      with the same account you use in the app, and Premium works in the app too.</p>
    ${verified ? "" : `<p style="background:#fef3f2;border-radius:10px;padding:10px 12px">${esc(verifyLine)}</p>`}
    <p>The Batasari team</p>`;

  const html = layout({
    preheader: isIntro ? `Only ${rupees} for 1 month, our early-member price.` : `${rupees} for 1 month.`,
    body,
    footer: "You're getting this because you have a Batasari account.",
    unsubscribe,
  });

  return { subject, text, html };
}

/// "11 January", in India's time zone: the day Premium ends there.
function endDay(when) {
  return new Date(when).toLocaleDateString("en-GB", {
    day: "numeric",
    month: "long",
    timeZone: "Asia/Kolkata",
  });
}

/// What pauses and what stays - the same words as the app's card
/// (lib/widgets/premium_renew_banner.dart). Nothing is deleted when
/// Premium ends: the database only stops new Premium actions.
const PAUSES =
  "After that, some Premium features pause, like more than 5 join requests at a time, " +
  "squads bigger than 15, trip boosts and Connect's filters.";
const STAYS =
  "Nothing is deleted - your squads, trips, chats and requests all stay, and when you have " +
  "Premium again you carry on from where you left.";

function renewEmail({ firstName, expiresAt, price, isIntro, unsubscribe }) {
  const day = endDay(expiresAt);
  const rupees = `₹${price}`;
  const subject = `Your Batasari Premium ends on ${day}`;
  const offer = isIntro
    ? `Renew for only ${rupees} for 1 month - our early-member price. Renewing now adds to the time you have left, so you lose no days.`
    : `Renew for ${rupees} for 1 month. Renewing now adds to the time you have left, so you lose no days.`;

  const text = [
    hello(firstName),
    "",
    `Your Batasari Premium ends on ${day}.`,
    "",
    PAUSES,
    "",
    STAYS,
    "",
    offer,
    "",
    `Renew Premium: ${PAY}`,
    "Pay by UPI, card or netbanking on app.batasariapp.com. Sign in with the same account you use in the app, and Premium works in the app too.",
    "",
    "The Batasari team",
    "",
    "We never ask for money, an OTP or your password.",
    `Don't want these emails? Unsubscribe: ${unsubscribe}`,
  ].join("\n");

  const body = `
    <p style="margin-top:0">${esc(hello(firstName))}</p>
    <p style="font-size:17px">Your Batasari Premium ends on <b>${esc(day)}</b>.</p>
    <p>${esc(PAUSES)}</p>
    <p><b>${esc(STAYS)}</b></p>
    <p>${esc(offer)}</p>
    <p style="margin:22px 0">${button(PAY, `Renew Premium for ${rupees}`)}</p>
    <p style="font-size:13px;color:#4b5563">Pay by UPI, card or netbanking on app.batasariapp.com. Sign in
      with the same account you use in the app, and Premium works in the app too.</p>
    <p>The Batasari team</p>`;

  const html = layout({
    preheader: `Your Premium ends on ${day}. Nothing is deleted - renew to carry on.`,
    body,
    footer: "You're getting this because you have Batasari Premium.",
    unsubscribe,
  });

  return { subject, text, html };
}

// ------------------------------------------------------------
// Sending
// ------------------------------------------------------------

/// Resend's batch call: one request for up to 100 emails, each to one
/// person, so nobody sees anyone else's address.
async function sendBatch(emails) {
  const key = (process.env.RESEND_API_KEY || "").trim();
  if (!key || !emails.length) return false;

  const r = await fetch("https://api.resend.com/emails/batch", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify(emails),
  });

  if (!r.ok) {
    console.error("[user-emails] batch failed:", r.status, await r.text());
  }

  return r.ok;
}

function message(to, email, unsubscribe, kind) {
  return {
    from: FROM,
    to: [to],
    reply_to: REPLY_TO,
    subject: email.subject,
    text: email.text,
    html: email.html,
    headers: {
      "List-Unsubscribe": `<${unsubscribe}>`,
      "List-Unsubscribe-Post": "List-Unsubscribe=One-Click",
    },
    tags: [{ name: "kind", value: kind }],
  };
}

// The database client, the secret and the sender; tests put fakes in.
let clientFor = serviceClient;
let secretFor = (db) => require("./auto-verify.js").databaseSecret(db);
let sender = sendBatch;

/// How many of these went out since midnight UTC, when Resend's daily
/// count starts again.
async function sentToday(db, now = new Date()) {
  const midnight = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  const { count, error } = await db
    .from("user_emails")
    .select("id", { count: "exact", head: true })
    .gte("sent_at", midnight.toISOString());
  if (error) throw error;
  return count || 0;
}

/// Claims the rows first, so a second run can't send the same email
/// again; gives them back if Resend refused the batch.
async function claimAndSend(db, secret, kind, people, build) {
  if (!people.length) return 0;

  const { data: rows, error } = await db
    .from("user_emails")
    .insert(people.map((p) => ({ user_id: p.user_id, kind })))
    .select("id, user_id");
  if (error) throw error;

  const emails = people.map((p) => {
    const unsubscribe = unsubscribeUrl(secret, p.user_id);
    return message(p.email, build(p, unsubscribe), unsubscribe, kind);
  });

  if (await sender(emails)) return emails.length;

  await db.from("user_emails").delete().in("id", rows.map((r) => r.id));
  return 0;
}

async function currentPrice(db) {
  const { count, error } = await db.from("subscriptions").select("user_id", { count: "exact", head: true });
  // Can't read it: say nothing rather than a price that might be wrong.
  if (error) return null;
  const offer = pricing.membershipPricing(count || 0);
  return { price: offer.monthlyPrice, isIntro: offer.isIntro };
}

// ------------------------------------------------------------
// Routes
// ------------------------------------------------------------

function page(title, inner) {
  return `<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)} - Batasari</title></head>
<body style="margin:0;background:#f4f4f5;font-family:Arial,Helvetica,sans-serif;color:#172033">
<div style="max-width:460px;margin:60px auto;background:#fff;border:1px solid #e5e7eb;border-radius:14px;padding:26px;text-align:center">
<div style="font-size:20px;font-weight:bold;color:${ACCENT};margin-bottom:12px">Batasari</div>
${inner}
</div></body></html>`;
}

function registerUserEmails(app) {
  const { fromDatabase } = require("./auto-verify.js");

  async function job(req, res, kind) {
    const db = clientFor();
    if (!db) return res.status(500).json({ success: false, message: "Server not configured." });

    if (!(await fromDatabase(req, db))) {
      return res.status(403).json({ success: false, message: "Not allowed." });
    }

    try {
      const room = DAILY_CAP - (await sentToday(db));
      if (room <= 0) return res.json({ success: true, sent: 0, reason: "daily cap" });

      const secret = await secretFor(db);
      if (!secret) return res.status(500).json({ success: false, message: "No secret." });

      if (kind === "welcome") {
        const { data, error } = await db.rpc("email_welcome_due", {
          p_since: WELCOME_FROM,
          p_limit: Math.min(room, 20),
        });
        if (error) throw error;

        const sent = await claimAndSend(db, secret, "welcome", data || [], (p, unsubscribe) =>
          welcomeEmail({ firstName: p.first_name, unsubscribe }));
        return res.json({ success: true, sent });
      }

      const price = await currentPrice(db);
      if (!price) return res.json({ success: true, sent: 0, reason: "price unknown" });

      if (kind === "renew") {
        const { data, error } = await db.rpc("email_renew_due", { p_limit: room });
        if (error) throw error;

        const sent = await claimAndSend(db, secret, "renew", data || [], (p, unsubscribe) =>
          renewEmail({ firstName: p.first_name, expiresAt: p.expires_at, ...price, unsubscribe }));
        return res.json({ success: true, sent });
      }

      const { data, error } = await db.rpc("email_premium_due", { p_limit: room });
      if (error) throw error;

      const sent = await claimAndSend(db, secret, "premium", data || [], (p, unsubscribe) =>
        premiumEmail({ firstName: p.first_name, ...price, verified: p.is_verified, unsubscribe }));
      return res.json({ success: true, sent });
    } catch (error) {
      return serverError(res, `user-emails ${kind}`, error);
    }
  }

  app.post("/api/emails/welcome", (req, res) => job(req, res, "welcome"));
  app.post("/api/emails/premium", (req, res) => job(req, res, "premium"));
  app.post("/api/emails/renew", (req, res) => job(req, res, "renew"));

  // GET only shows a button: mail scanners open links, and that mustn't
  // unsubscribe anyone.
  app.get("/api/emails/unsubscribe", (req, res) => {
    const u = String(req.query?.u || "");
    const t = String(req.query?.t || "");
    if (!UUID.test(u) || !t) {
      return res.status(400).type("html").send(page("Link not valid", "<p>This unsubscribe link isn't valid.</p>"));
    }
    const action = `/api/emails/unsubscribe?u=${encodeURIComponent(u)}&t=${encodeURIComponent(t)}`;
    return res.type("html").send(page("Unsubscribe", `
<p>Stop emails from Batasari about offers, getting verified and Premium reminders?</p>
<form method="post" action="${esc(action)}">
<button type="submit" style="background:${ACCENT};color:#fff;border:0;border-radius:999px;padding:12px 22px;font-size:15px;font-weight:bold;cursor:pointer">Unsubscribe</button>
</form>
<p style="font-size:13px;color:#6b7280">You'll still get sign-in codes and messages about your account.</p>`));
  });

  app.post("/api/emails/unsubscribe", async (req, res) => {
    const u = String(req.query?.u || "");
    const t = String(req.query?.t || "");
    const db = clientFor();
    if (!db) return res.status(500).type("html").send(page("Try again", "<p>Something went wrong. Please try again later.</p>"));

    try {
      const secret = await secretFor(db);
      if (!UUID.test(u) || !secret || !tokenOk(secret, u, t)) {
        return res.status(400).type("html").send(page("Link not valid", "<p>This unsubscribe link isn't valid.</p>"));
      }

      const { error } = await db.from("email_opt_outs").upsert({ user_id: u.toLowerCase() }, { onConflict: "user_id" });
      if (error) throw error;

      return res.type("html").send(page("Unsubscribed", `
<p><b>Done - you won't get these emails again.</b></p>
<p style="font-size:13px;color:#6b7280">You'll still get sign-in codes and messages about your account.</p>`));
    } catch (error) {
      console.error("[user-emails] unsubscribe failed:", error.message);
      return res.status(500).type("html").send(page("Try again", "<p>Something went wrong. Please try again later.</p>"));
    }
  });
}

module.exports = {
  registerUserEmails,
  WELCOME_FROM,
  DAILY_CAP,
  _welcomeEmail: welcomeEmail,
  _premiumEmail: premiumEmail,
  _renewEmail: renewEmail,
  _unsubscribeToken: unsubscribeToken,
  _unsubscribeUrl: unsubscribeUrl,
  _tokenOk: tokenOk,
  _useClient: (f) => { clientFor = f; },
  _useSecret: (f) => { secretFor = f; },
  _useSender: (f) => { sender = f; },
};
