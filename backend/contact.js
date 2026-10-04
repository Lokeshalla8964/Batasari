// ============================================================
// WEBSITE CONTACT FORM
// ============================================================
//
// POST /api/contact - the form on batasariapp.com/contact.html.
//
// Visitors to the website have no account, so a message can't be a
// support ticket (tickets belong to a user). It lands in
// contact_messages instead, which only the backend writes and staff
// read.
//
// Kept deliberately small against spam: a hidden "website" field that
// people never fill in but form-filling bots do, length limits, and a
// per-address limit of a few messages every ten minutes.

const { createClient } = require("@supabase/supabase-js");
const { alertOwner } = require("./alerts.js");
const { overSharedLimit, clientIp } = require("./rate-limit.js");

const TOPICS = new Set([
  "general",
  "premium",
  "payment",
  "account",
  "safety",
  "partnership",
]);

const WINDOW_MS = 10 * 60 * 1000;
const PER_WINDOW = 5;
const recent = new Map();

function limited(ip) {
  const now = Date.now();
  const hits = (recent.get(ip) || []).filter((t) => now - t < WINDOW_MS);

  hits.push(now);
  recent.set(ip, hits);

  return hits.length > PER_WINDOW;
}

function registerContact(app) {
  const db = createClient(
    process.env.SUPABASE_URL,
    process.env.SUPABASE_SERVICE_ROLE_KEY,
    { auth: { persistSession: false } }
  );

  app.post("/api/contact", async (req, res) => {
    const { name, email, topic, message, website } = req.body ?? {};

    // The honeypot: answered as a success so a bot learns nothing.
    if (website) {
      return res.json({ success: true });
    }

    const ip = clientIp(req);

    // This copy's count first, then the count across every copy.
    if (limited(ip) ||
        (await overSharedLimit(db, `contact:ip:${ip}`, PER_WINDOW, WINDOW_MS / 1000))) {
      return res.status(429).json({
        success: false,
        message: "Too many messages - please try again in a few minutes.",
      });
    }

    const clean = {
      name: String(name || "").trim().slice(0, 80),
      email: String(email || "").trim().slice(0, 200),
      topic: TOPICS.has(topic) ? topic : "general",
      message: String(message || "").trim().slice(0, 2000),
    };

    if (!clean.name) {
      return res.status(400).json({ success: false, message: "Please add your name." });
    }

    if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(clean.email)) {
      return res.status(400).json({
        success: false,
        message: "Please add an email address we can reply to.",
      });
    }

    if (clean.message.length < 10) {
      return res.status(400).json({
        success: false,
        message: "Please tell us a little more (at least 10 characters).",
      });
    }

    const { error } = await db.from("contact_messages").insert(clean);

    if (error) {
      console.error("contact_messages insert failed:", error.message);

      await alertOwner({
        summary: "Website contact form is failing",
        detail: `Messages from batasariapp.com can't be saved.\nError: ${error.message}`,
        area: "website",
        severity: "high",
      });
      return res.status(500).json({
        success: false,
        message:
          "Your message couldn't be sent. Please email support@batasariapp.com.",
      });
    }

    return res.json({ success: true });
  });
}

module.exports = { registerContact };
