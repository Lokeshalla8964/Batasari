// Generates the route landing pages under marketing-site/bus/.
//
//   node marketing-site/build-routes.mjs
//
// Why these pages exist
// --------------------
// redbus.in does not get its traffic from its homepage. It gets it
// from tens of thousands of pages answering one question each -
// "Hyderabad to Tirupati bus" - and ranking for it. A single-page
// brochure cannot rank for a route it never names.
//
// These pages are plain HTML on purpose. The Flutter build renders
// into a canvas and is invisible to a crawler; this is the half of the
// product that search engines can actually read.
//
// Why generated rather than written
// ---------------------------------
// Three routes today, and the copy is mechanical: distance, journey
// time, operators, what is at the other end. Writing three by hand
// then hand-editing them every time the catalogue changes is how they
// drift out of sync with the app. The content comes from the two files
// that already hold the truth - lib/data/destination_data.dart for the
// destination, and the live /api/transport for the buses.
//
// Rerun it when routes.js changes, and commit the output.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, "..");

const API = "https://backend-nine-eta-47.vercel.app";
const OUT = path.join(here, "bus");

// ------------------------------------------------------------
// SOURCES
// ------------------------------------------------------------

/// Destination content, parsed out of the app's own data file.
///
/// Each block is bounded by the next `Destination(` rather than a
/// fixed character count - an earlier version used a window and pulled
/// Araku's caves into Tirupati's list of places.
function destinations() {
  const src = fs.readFileSync(
    path.join(repo, "lib/data/destination_data.dart"), "utf8");

  const starts = [...src.matchAll(/Destination\(\s*name:\s*"([^"]+)"/g)];
  const out = {};

  starts.forEach((m, i) => {
    const from = m.index;
    const to = i + 1 < starts.length ? starts[i + 1].index : src.length;
    const block = src.slice(from, to);

    const field = (f) => {
      const r = new RegExp(`\\b${f}:\\s*"([^"]*)"`).exec(block);
      return r ? r[1] : null;
    };

    out[m[1]] = {
      description: field("description") ?? "",
      duration: field("duration"),
      distance: field("distance"),
      budget: field("budget"),
      places: [...block.matchAll(/NearbyPlace\(\s*name:\s*"([^"]+)"/g)]
        .map((p) => p[1]),
    };
  });

  return out;
}

/// The routes the site is allowed to offer. Read from routes.js rather
/// than duplicated, so there is one list, not two that disagree.
function routes() {
  const src = fs.readFileSync(path.join(here, "routes.js"), "utf8");
  const json = src.slice(src.indexOf("{"), src.lastIndexOf("}") + 1);
  return JSON.parse(json.replace(/,(\s*[}\]])/g, "$1"));
}

async function buses(from, to) {
  const q = new URLSearchParams({
    fromCity: from,
    destination: to,
    transportType: "bus",
    departureDate: isoDate(30),
  });

  const r = await fetch(`${API}/api/transport?${q}`);

  if (!r.ok) throw new Error(`${from} -> ${to}: HTTP ${r.status}`);

  const list = await r.json();

  return Array.isArray(list) ? list : [];
}

function isoDate(daysAhead) {
  const d = new Date();
  d.setDate(d.getDate() + daysAhead);
  return d.toISOString().slice(0, 10);
}

// ------------------------------------------------------------
// RENDER
// ------------------------------------------------------------

const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
}[c]));

const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");

function page({ from, to, dest, list, others }) {
  const fares = list.map((b) => b.price).filter((n) => typeof n === "number");
  const cheapest = fares.length ? Math.min(...fares) : null;

  const title = `${from} to ${to} bus - timings, fares and operators`;

  // Description is what shows under the link in search results, so it
  // carries the two facts someone is actually searching for.
  const metaDesc = cheapest
    ? `${from} to ${to} by bus: ${list.length} service${list.length === 1 ? "" : "s"}, ` +
      `fares from Rs ${cheapest}, journey around ${list[0].duration}. ` +
      `Compare operators and find travellers going the same way on Batasari.`
    : `${from} to ${to} by bus on Batasari.`;

  const rows = list.map((b) => `
      <div class="result">
        <div class="result-top">
          <span class="operator">${esc(b.operatorName || b.provider)}</span>
          ${b.isGovernment ? '<span class="tag gov">Government</span>' : ""}
          ${b.price === cheapest ? '<span class="tag best">Cheapest</span>' : ""}
          <span class="fare">&#8377;${esc(b.price)}</span>
        </div>
        <div class="kind">${esc(b.vehicleType || "")}</div>
        <div class="times">
          <strong>${esc(b.departure)}</strong>
          <span>&rarr;</span>
          <strong>${esc(b.arrival)}</strong>
          <span class="dur">${esc(b.duration)}</span>
        </div>
        ${(b.boardingPoints || []).length
          ? `<div class="points">Boards at ${
              b.boardingPoints.map((p) => esc(p.name)).join(", ")}</div>`
          : ""}
        ${b.routeNote ? `<div class="note">${esc(b.routeNote)}</div>` : ""}
      </div>`).join("");

  const places = (dest?.places ?? []).length
    ? `<section class="card">
        <h2>What to see in ${esc(to)}</h2>
        <p>${(dest.places).map(esc).join(" &middot; ")}</p>
      </section>`
    : "";

  const link = (o, d) =>
    `<a href="/bus/${slug(o)}-to-${slug(d)}.html">${esc(o)} to ${esc(d)}</a>`;

  return `<!doctype html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>${esc(title)} | Batasari</title>
<meta name="description" content="${esc(metaDesc)}">
<link rel="canonical" href="https://batasariapp.com/bus/${slug(from)}-to-${slug(to)}.html">
<link rel="icon" type="image/png" href="/favicon.png">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<link rel="stylesheet" href="/style.css">
</head>
<body>
<header>
  <a class="logo" href="/">Batasari</a>
  <nav>
    <a href="/#services">Services</a>
    <a href="/#pricing">Pricing</a>
    <a href="/refund.html">Refund Policy</a>
    <a href="/contact.html">Contact Us</a>
  </nav>
</header>

<main>

  <h1 class="page-title">${esc(from)} to ${esc(to)} by bus</h1>
  <p class="updated">
    ${dest?.distance ? `About ${esc(dest.distance)}.` : ""}
    ${list.length
      ? `${list.length} service${list.length === 1 ? "" : "s"} mapped${
          cheapest ? `, from &#8377;${cheapest}` : ""}.`
      : ""}
  </p>

  <div class="notice">
    Fares and timings on this page are demonstration data for a route we
    have mapped, not live availability. Real-time seats and prices arrive
    when our bus supplier integration is approved. Booking happens in the
    Batasari app &ndash; nothing is charged from this page.
  </div>

  ${dest?.description
    ? `<section class="card"><h2>About ${esc(to)}</h2><p>${esc(dest.description)}</p></section>`
    : ""}

  <h2>Buses on this route</h2>
  ${rows || '<div class="empty">No buses mapped on this route yet.</div>'}

  <p style="margin:18px 0 30px">
    <a href="/search.html?from=${encodeURIComponent(from)}&amp;to=${encodeURIComponent(to)}">
      Search this route for a specific date &rarr;</a>
  </p>

  ${places}

  <section class="card">
    <h2>Travelling with someone</h2>
    <p>
      Batasari shows which travellers are heading the same way on your
      dates, so you can share the journey and split the cost instead of
      travelling alone. Post your trip in the app, or join one already
      going.
    </p>
  </section>

  ${others.length
    ? `<section class="card">
        <h2>Other routes</h2>
        <p>${others.map(([o, d]) => link(o, d)).join(" &middot; ")}</p>
      </section>`
    : ""}

</main>

<footer>
  &copy; Batasari
  <div class="footer-links">
    <a href="/privacy.html">Privacy</a>
    <a href="/terms.html">Terms</a>
    <a href="/refund.html">Refund Policy</a>
    <a href="/contact.html">Contact</a>
  </div>
</footer>
</body>
</html>
`;
}

// ------------------------------------------------------------
// MAIN
// ------------------------------------------------------------

const dests = destinations();
const map = routes();

const all = [];
for (const [from, tos] of Object.entries(map)) {
  for (const to of tos) all.push([from, to]);
}

fs.mkdirSync(OUT, { recursive: true });

const written = [];

for (const [from, to] of all) {
  const list = await buses(from, to);

  // A route that returns nothing should not get a page at all - an
  // empty page ranks for the route and then disappoints whoever
  // clicks it, which is worse than not ranking.
  if (!list.length) {
    console.log(`skip  ${from} -> ${to} (no buses)`);
    continue;
  }

  const file = `${slug(from)}-to-${slug(to)}.html`;

  fs.writeFileSync(
    path.join(OUT, file),
    page({
      from, to,
      dest: dests[to],
      list,
      others: all.filter(([o, d]) => !(o === from && d === to)),
    }),
    "utf8");

  written.push(`/bus/${file}`);
  console.log(`write ${file}  (${list.length} buses)`);
}

// A sitemap so the route pages are discoverable without relying on
// the crawler finding every internal link.
const urls = ["/", "/search.html", ...written]
  .map((u) => `  <url><loc>https://batasariapp.com${u}</loc></url>`)
  .join("\n");

fs.writeFileSync(path.join(here, "sitemap.xml"),
`<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${urls}
</urlset>
`, "utf8");

fs.writeFileSync(path.join(here, "robots.txt"),
`User-agent: *
Allow: /

Sitemap: https://batasariapp.com/sitemap.xml
`, "utf8");

console.log(`\n${written.length} route pages, sitemap.xml, robots.txt`);
