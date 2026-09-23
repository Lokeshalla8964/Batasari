// ============================================================
// OUTBOUND BOOKING LINKS
// ============================================================
//
// GET /go/:slug?to=Araku&date=2026-10-02&trip=<id>
//
// Looks the partner up, fills its URL template from whitelisted
// parameters, appends the affiliate tag if the programme has approved
// us, records the click, and redirects.
//
// WHY THE DESTINATION NEVER COMES FROM THE REQUEST
// ------------------------------------------------
// The obvious design is /go?url=<wherever>. It is also an open
// redirect: anyone can send batasari.com/go?url=<phishing page> and
// the link reads as ours, in our domain, in a message a traveller
// trusts. So the client sends a slug, and the destination is whatever
// the affiliate_partners row says it is. Nothing a caller sends can
// change where they land - only which blanks get filled in.
//
// WHY THE REDIRECT IS SERVER-SIDE AT ALL
// --------------------------------------
// Three things that would otherwise each need an app release: the tag
// (arrives when a programme approves), the partner (Awin today,
// Cuelinks if Awin says no), and the URL shape (merchants change these
// without telling anybody). Here they are a row in a table, and the
// app only ever knows "the hotel partner".

const { createClient } = require("@supabase/supabase-js");

// Parameters a caller may fill a template with. Anything else sent is
// ignored rather than rejected - a stale app adding a parameter should
// not turn a working button into an error page.
const ALLOWED = ["from", "to", "date", "date_end", "travellers"];

// Bus booking sites all want the same journey written differently: a
// path slug here, a display name there, and three different date
// formats between them. Rather than a column per partner, the derived
// forms are computed from what the app already sends, so a new
// operator is still just a row.
//
//   {from} / {to}             Hyderabad
//   {from_slug} / {to_slug}   hyderabad
//   {date}                    2026-10-02
//   {date_dmy}                02-10-2026
//   {date_dmon}               02-Oct-2026
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

function slugify(value) {
  return String(value)
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

function derive(query) {
  const out = {};

  for (const key of ALLOWED) {
    if (typeof query[key] === "string" && query[key].trim() !== "") {
      out[key] = query[key].trim().slice(0, 120);
    }
  }

  if (out.from) out.from_slug = slugify(out.from);
  if (out.to) out.to_slug = slugify(out.to);

  // Only an ISO date is accepted. A partner template asking for a
  // different format gets it converted here; anything unparseable is
  // dropped, which lands the traveller on the partner's own search
  // form rather than on a page built from a date nobody meant.
  const iso = out.date;

  if (iso && /^\d{4}-\d{2}-\d{2}$/.test(iso)) {
    const [y, m, d] = iso.split("-");
    const monthIndex = Number(m) - 1;

    out.date_dmy = `${d}-${m}-${y}`;

    if (MONTHS[monthIndex]) {
      out.date_dmon = `${d}-${MONTHS[monthIndex]}-${y}`;
    }
  }

  return out;
}

// Templates are small and cached hard: this runs on every click, and a
// partner row changes when somebody edits it by hand, not per request.
const CACHE_TTL_MS = 60_000;

let cache = { at: 0, bySlug: new Map() };

function makeClient() {
  if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
    return null;
  }

  return createClient(
    process.env.SUPABASE_URL,
    process.env.SUPABASE_SERVICE_ROLE_KEY
  );
}

async function loadPartners(db) {
  const fresh = Date.now() - cache.at < CACHE_TTL_MS;

  if (fresh && cache.bySlug.size > 0) {
    return cache.bySlug;
  }

  const { data, error } = await db
    .from("affiliate_partners")
    .select("slug, name, kind, status, url_template, tag_params, click_ref_param");

  if (error) {
    console.error("[affiliate] could not load partners:", error.message);

    // Serve whatever was cached rather than 500 on a button someone is
    // tapping right now.
    return cache.bySlug;
  }

  const bySlug = new Map();

  for (const row of data || []) {
    bySlug.set(row.slug, row);
  }

  cache = { at: Date.now(), bySlug };

  return bySlug;
}

// Fills {placeholders} from the query string, URL-encoding each value.
//
// An unfilled placeholder is dropped rather than left as literal
// "{date}" in the URL - a partner template that expects a date and a
// caller that has none should land on the merchant's search page, not
// on a 404 with braces in it.
function fillTemplate(template, values) {
  return template.replace(/\{(\w+)\}/g, (_, key) => {
    const value = values[key];

    if (typeof value !== "string" || value === "") {
      return "";
    }

    return encodeURIComponent(value);
  });
}

function withTag(urlString, partner, tripId) {
  let url;

  try {
    url = new URL(urlString);
  } catch {
    return null;
  }

  // Only ever http(s). A template edited into "javascript:" or a
  // "data:" URL would otherwise execute in the traveller's browser.
  if (url.protocol !== "https:" && url.protocol !== "http:") {
    return null;
  }

  const tags = partner.tag_params || {};

  for (const [key, value] of Object.entries(tags)) {
    if (typeof value === "string" || typeof value === "number") {
      url.searchParams.set(key, String(value));
    }
  }

  // The network's own reference parameter, carrying the trip. This is
  // what makes "which trips actually produce bookings" answerable,
  // which is the number worth showing a bus or hotel API partner.
  if (partner.click_ref_param && tripId) {
    url.searchParams.set(partner.click_ref_param, tripId);
  }

  return url.toString();
}

function registerAffiliate(app) {
  const db = makeClient();

  // What the app asks before drawing a button: is there a live partner
  // for hotels? Deliberately returns no URL and no tag - the app never
  // needs either, and the tag is the part worth stealing.
  app.get("/api/affiliate/partners", async (req, res) => {
    if (!db) {
      return res.json({ success: true, partners: [] });
    }

    const bySlug = await loadPartners(db);

    const partners = [...bySlug.values()]
      .filter((p) => p.status === "live")
      .map((p) => ({ slug: p.slug, name: p.name, kind: p.kind }));

    return res.json({ success: true, partners });
  });

  app.get("/go/:slug", async (req, res) => {
    const slug = String(req.params.slug || "").toLowerCase();

    if (!db) {
      return res.status(503).send("Booking links are unavailable right now.");
    }

    const bySlug = await loadPartners(db);
    const partner = bySlug.get(slug);

    if (!partner || partner.status !== "live") {
      // 404 rather than a redirect home: a dead booking link should be
      // visibly dead, not quietly send someone somewhere they did not
      // ask to go.
      return res.status(404).send("That booking link is not available.");
    }

    const values = derive(req.query);
    const filled = fillTemplate(partner.url_template, values);
    const tripId = typeof req.query.trip === "string"
      ? req.query.trip.slice(0, 64)
      : null;

    const target = withTag(filled, partner, tripId);

    if (!target) {
      console.error(`[affiliate] ${slug} produced an unusable URL: ${filled}`);

      return res.status(500).send("That booking link is misconfigured.");
    }

    // Recorded, not awaited. A slow insert must never sit between a
    // traveller tapping a button and the page they wanted opening -
    // and a click that fails to record is a lost number, not a lost
    // booking.
    const params = {};

    for (const key of ALLOWED) {
      if (typeof values[key] === "string") {
        params[key] = values[key];
      }
    }

    db.from("affiliate_clicks")
      .insert({ partner_slug: slug, trip_id: tripId, params })
      .then(({ error }) => {
        if (error) {
          console.error("[affiliate] click not recorded:", error.message);
        }
      });

    // 302, not 301: browsers cache a 301 forever, and the whole point
    // of this endpoint is that the destination changes when a
    // programme approves us or a partner is swapped.
    return res.redirect(302, target);
  });
}

module.exports = { registerAffiliate };
