// ============================================================
// THE SIGNED STAFF AGREEMENT, EMAILED (item 15B)
// ============================================================
//
// When someone signs the staff agreement in the staff portal, they get
// their own copy by email: every rule they ticked, the name they typed
// as their signature, and the date and time - as a PDF to keep (the
// soft copy), and as the email's own text. The record that counts stays
// in the database (staff_agreements); this is the signer's copy of it.
//
// POST /api/staff/agreement-copy { accessToken }
//   The portal calls it straight after signing, and from the Team tab
//   ("Email me my signed copy"). Only for staff who have signed the
//   current version (verifyStaff), only to their own sign-in email -
//   never an address from the request - and at most 3 times an hour.
//
// The words of the rules live here and in the portal (admin/index.html,
// STAFF_RULES). test/staff-agreement.test.js fails if they ever differ,
// so the copy always says exactly what was on the screen.

const { verifyStaff, logStaff, serviceClient, serverError } = require("./alerts.js");
const { overSharedLimit } = require("./rate-limit.js");

const FROM = "Batasari Team <team@mail.batasariapp.com>";
const REPLY_TO = "support@batasariapp.com";
const COPIES_PER_HOUR = 3;

const TITLE = "Batasari staff agreement";

const INTRO =
  "Batasari's travellers trust us with their photos, chats and safety. " +
  "Before seeing anything in the staff portal, every staff member reads " +
  "each rule below, ticks it, and types their full name to sign.";

// The same words as the portal's STAFF_RULES, by the ids the database
// stores (staff_agreement_rules).
const STAFF_RULES = {
  "secret":
    "I keep everything I see here secret - travellers' names, photos, " +
    "messages, phone numbers and anything else - and never share it with " +
    "anyone outside the Batasari team, during or after my work.",
  "no-copies":
    "I never take screenshots, photos or copies of anything in this " +
    "portal, and never save travellers' details on my phone or computer.",
  "need-to-know":
    "I look only at what my work needs. I never look up people I know, or " +
    "anyone out of curiosity. I know every look is recorded.",
  "official-channels":
    "I contact travellers only through Batasari - replies in this portal, " +
    "or support@batasariapp.com - never from my own phone, WhatsApp or " +
    "social media.",
  "women-photos":
    "I treat verification photos, women's above all, with extra care, and " +
    "never show them to anyone.",
  "law":
    "I understand that misusing travellers' data can be reported to the " +
    "police and can lead to legal action, including under the Information " +
    "Technology Act, 2000.",
  "report-misuse":
    "If I see a leak, a mistake or misuse by anyone, I tell the admin at once.",
};

/// "4 November 2026 at 7:42 pm" - the time in India, where the team is.
function indiaTime(iso) {
  return new Date(iso).toLocaleString("en-IN", {
    dateStyle: "long",
    timeStyle: "short",
    timeZone: "Asia/Kolkata",
  });
}

function escHtml(s) {
  return String(s ?? "").replace(/[&<>"']/g, (c) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[c]);
}

// ============================================================
// A SMALL PDF WRITER
// ============================================================
//
// Text only, A4, in the fonts every PDF reader has built in (Helvetica),
// so the backend needs no PDF library. Those fonts can't draw letters
// outside Latin-1: such a letter shows as "?" in the PDF, while the
// email's own text keeps the name exactly as typed.

const PAGE_W = 595.28;
const PAGE_H = 841.89;
const MARGIN = 56;
const FOOT = 34;

// Glyph widths in 1/1000 em for ASCII 32-126 (Adobe's Helvetica metrics),
// used to wrap the lines. Other letters are counted as 556.
const HELV = [
  278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278,
  556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556,
  1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778,
  667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556,
  333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556,
  556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584,
];
const HELV_BOLD = [
  278, 333, 474, 556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278,
  556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 333, 333, 584, 584, 584, 611,
  975, 722, 722, 722, 722, 667, 611, 778, 722, 278, 556, 722, 611, 833, 722, 778,
  667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 333, 278, 333, 584, 556,
  333, 556, 611, 556, 611, 556, 333, 611, 611, 278, 278, 556, 278, 889, 611, 611,
  611, 611, 389, 556, 333, 611, 556, 778, 556, 556, 500, 389, 280, 389, 584,
];

const INK = "0.09 0.125 0.2";
const NAVY = "0.008 0.125 0.302";
const MUTED = "0.42 0.45 0.5";

/// Text the standard fonts can draw: curly quotes and dashes become
/// plain ones, anything outside Latin-1 becomes "?".
function toLatin1(s) {
  return [...String(s ?? "")].map((ch) => {
    const c = ch.codePointAt(0);
    if (c === 0x2018 || c === 0x2019) return "'";
    if (c === 0x201c || c === 0x201d) return '"';
    if (c === 0x2013 || c === 0x2014) return "-";
    if (c === 0x2026) return "...";
    if (c === 0x20b9) return "Rs ";
    if (c === 0x00a0 || c === 0x202f) return " ";
    if ((c >= 32 && c <= 126) || (c >= 161 && c <= 255)) return ch;
    return "?";
  }).join("");
}

function textWidth(s, size, bold) {
  const table = bold ? HELV_BOLD : HELV;
  let units = 0;
  for (const ch of s) {
    const c = ch.charCodeAt(0);
    units += c >= 32 && c <= 126 ? table[c - 32] : 556;
  }
  return (units * size) / 1000;
}

function wrapLine(text, size, bold, maxWidth) {
  const lines = [];
  let line = "";
  for (const word of text.split(/\s+/).filter(Boolean)) {
    const next = line ? line + " " + word : word;
    if (!line || textWidth(next, size, bold) <= maxWidth) {
      line = next;
    } else {
      lines.push(line);
      line = word;
    }
  }
  if (line) lines.push(line);
  return lines;
}

function pdfString(s) {
  return "(" + s.replace(/[\\()]/g, (m) => "\\" + m) + ")";
}

function textOp(font, size, color, x, y, s) {
  return `BT /${font} ${size} Tf ${color} rg 1 0 0 1 ${x.toFixed(2)} ${y.toFixed(2)} Tm ${pdfString(s)} Tj ET`;
}

/// Lays [blocks] out on A4 pages and returns the PDF file as a Buffer.
/// A block is { text, size, bold, color, indent, hang, gap } - [hang]
/// is drawn in the margin of the first line (a rule's number) - or
/// { line: true } for a thin divider.
function makePdf(blocks, { title = "", footer = "" } = {}) {
  const pages = [];
  let ops = [];
  let y = PAGE_H - MARGIN;

  const newPage = () => {
    pages.push(ops);
    ops = [];
    y = PAGE_H - MARGIN;
  };

  for (const b of blocks) {
    y -= b.gap ?? 6;

    if (b.line) {
      if (y < MARGIN + FOOT + 12) newPage();
      ops.push(`0.86 0.88 0.92 rg ${MARGIN} ${y.toFixed(2)} ${(PAGE_W - 2 * MARGIN).toFixed(2)} 0.8 re f`);
      y -= 4;
      continue;
    }

    const size = b.size ?? 10.5;
    const lead = size * 1.45;
    const font = b.bold ? "F2" : "F1";
    const x = MARGIN + (b.indent ?? 0);
    const lines = wrapLine(toLatin1(b.text), size, !!b.bold, PAGE_W - MARGIN - x);

    lines.forEach((line, i) => {
      if (y - lead < MARGIN + FOOT) newPage();
      y -= lead;
      if (i === 0 && b.hang) {
        ops.push(textOp("F2", size, NAVY, MARGIN, y, toLatin1(b.hang)));
      }
      ops.push(textOp(font, size, b.color ?? INK, x, y, line));
    });
  }
  pages.push(ops);

  // Objects 1-4: catalogue, page tree, the two fonts. Then a content
  // stream and a page for each page, then the document info.
  const objs = [
    "<< /Type /Catalog /Pages 2 0 R >>",
    null,
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>",
  ];
  const kids = [];

  pages.forEach((pageOps, i) => {
    const foot = [
      textOp("F1", 8.5, MUTED, MARGIN, FOOT, toLatin1(footer)),
    ];
    const pageNo = `Page ${i + 1} of ${pages.length}`;
    foot.push(textOp("F1", 8.5, MUTED, PAGE_W - MARGIN - textWidth(pageNo, 8.5, false), FOOT, pageNo));

    const stream = [...pageOps, ...foot].join("\n");
    objs.push(`<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`);
    const contents = objs.length;
    objs.push(
      `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${PAGE_W} ${PAGE_H}] ` +
      `/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${contents} 0 R >>`
    );
    kids.push(`${objs.length} 0 R`);
  });

  objs[1] = `<< /Type /Pages /Kids [${kids.join(" ")}] /Count ${kids.length} >>`;

  const stamp = new Date().toISOString().replace(/[-:T]/g, "").slice(0, 14);
  objs.push(`<< /Title ${pdfString(toLatin1(title))} /Producer (Batasari) /CreationDate (D:${stamp}Z) >>`);
  const info = objs.length;

  // Every character is a single byte (Latin-1), so string offsets are
  // byte offsets.
  let out = "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n";
  const offsets = objs.map((o, i) => {
    const at = out.length;
    out += `${i + 1} 0 obj\n${o}\nendobj\n`;
    return at;
  });

  const xref = out.length;
  out += `xref\n0 ${objs.length + 1}\n0000000000 65535 f \n`;
  out += offsets.map((o) => String(o).padStart(10, "0") + " 00000 n \n").join("");
  out += `trailer\n<< /Size ${objs.length + 1} /Root 1 0 R /Info ${info} 0 R >>\n`;
  out += `startxref\n${xref}\n%%EOF\n`;

  return Buffer.from(out, "latin1");
}

// ============================================================
// THE COPY
// ============================================================

/// The signer's copy: subject, plain text, HTML and the PDF.
/// [accepted] is the rule ids in the order they were shown.
function agreementCopy({ fullName, email, signedAt, version, accepted }) {
  const rules = accepted.map((id) => STAFF_RULES[id]);
  const signedOn = indiaTime(signedAt) + " (India time)";
  const first = String(fullName).trim().split(/\s+/)[0] || "there";
  const subject = `Your signed ${TITLE} (version ${version})`;

  const text = [
    `Hi ${first},`,
    "",
    "Here is your copy of the staff agreement you signed in the Batasari staff portal. " +
      "The PDF attached is the same, for you to keep.",
    "",
    `${TITLE.toUpperCase()} - VERSION ${version}`,
    "",
    INTRO,
    "",
    ...rules.map((r, i) => `${i + 1}. ${r}`),
    "",
    `Signed by: ${fullName} (typed as your signature)`,
    `Sign-in email: ${email}`,
    `Signed on: ${signedOn}`,
    "",
    "Batasari keeps the signed record. If anything here looks wrong, reply to this email " +
      `or write to ${REPLY_TO}.`,
    "",
    "Batasari - https://batasariapp.com",
  ].join("\n");

  const html = `<div style="font-family:Arial,Helvetica,sans-serif;color:#172033;max-width:620px;line-height:1.55;font-size:14px">
  <p>Hi ${escHtml(first)},</p>
  <p>Here is your copy of the staff agreement you signed in the Batasari staff portal.
     The PDF attached is the same, for you to keep.</p>
  <div style="border:1px solid #E5E7EB;border-radius:12px;padding:18px 20px;margin:18px 0">
    <div style="font-size:18px;font-weight:bold;color:#02204d">${escHtml(TITLE)}</div>
    <div style="font-size:12px;color:#6B7280;margin-bottom:10px">Version ${escHtml(version)} &middot; signed copy</div>
    <p style="margin:0 0 10px">${escHtml(INTRO)}</p>
    <ol style="padding-left:20px;margin:0 0 14px">
      ${rules.map((r) => `<li style="margin-bottom:6px">${escHtml(r)}</li>`).join("\n      ")}
    </ol>
    <table style="font-size:13px;border-collapse:collapse">
      <tr><td style="color:#6B7280;padding:2px 12px 2px 0">Signed by</td><td><b>${escHtml(fullName)}</b> (typed as your signature)</td></tr>
      <tr><td style="color:#6B7280;padding:2px 12px 2px 0">Sign-in email</td><td>${escHtml(email)}</td></tr>
      <tr><td style="color:#6B7280;padding:2px 12px 2px 0">Signed on</td><td>${escHtml(signedOn)}</td></tr>
    </table>
  </div>
  <p style="font-size:12px;color:#6B7280">Batasari keeps the signed record. If anything here looks wrong,
     reply to this email or write to ${escHtml(REPLY_TO)}.</p>
</div>`;

  const pdf = makePdf([
    { text: "Batasari", size: 11, bold: true, color: NAVY, gap: 0 },
    { text: TITLE, size: 20, bold: true, color: NAVY, gap: 6 },
    { text: `Version ${version} - signed copy`, size: 10, color: MUTED, gap: 2 },
    { line: true, gap: 14 },
    { text: INTRO, gap: 12 },
    ...rules.map((r, i) => ({ text: r, indent: 20, hang: `${i + 1}.`, gap: 10 })),
    { line: true, gap: 18 },
    { text: "Signed by", size: 9, color: MUTED, gap: 10 },
    { text: `${fullName} (typed as their signature)`, size: 12, bold: true, gap: 1 },
    { text: "Sign-in email", size: 9, color: MUTED, gap: 8 },
    { text: email, gap: 1 },
    { text: "Signed on", size: 9, color: MUTED, gap: 8 },
    { text: signedOn, gap: 1 },
    { text: "Agreement version", size: 9, color: MUTED, gap: 8 },
    { text: String(version), gap: 1 },
    {
      text: "This is the signer's copy. Batasari keeps the signed record in its staff portal. " +
        `Questions: ${REPLY_TO}`,
      size: 9, color: MUTED, gap: 22,
    },
  ], { title: `${TITLE} - ${fullName}`, footer: "Batasari · batasariapp.com" });

  const slug = toLatin1(fullName).normalize("NFKD").replace(/[^A-Za-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "").slice(0, 40) || "signed";

  return { subject, text, html, pdf, filename: `Batasari-staff-agreement-v${version}-${slug}.pdf` };
}

/// Sends the copy through Resend. Never throws.
async function sendCopy(to, copy) {
  const key = (process.env.RESEND_API_KEY || "").trim();

  if (!key) {
    return { ok: false, message: "Email isn't set up on the server yet." };
  }

  try {
    const r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${key}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        from: FROM,
        to: [to],
        reply_to: REPLY_TO,
        subject: copy.subject,
        text: copy.text,
        html: copy.html,
        attachments: [{ filename: copy.filename, content: copy.pdf.toString("base64") }],
      }),
    });

    if (!r.ok) {
      console.error("[agreement-copy] email failed:", r.status, await r.text());
      return { ok: false, message: "The email couldn't be sent. Try again in a minute." };
    }

    return { ok: true };
  } catch (e) {
    console.error("[agreement-copy] email failed:", e.message);
    return { ok: false, message: "The email couldn't be sent. Try again in a minute." };
  }
}

// ============================================================
// THE ROUTE
// ============================================================

let clientFor = serviceClient;

function registerStaffAgreement(app) {
  app.post("/api/staff/agreement-copy", async (req, res) => {
    const { accessToken } = req.body ?? {};

    if (!accessToken) {
      return res.status(401).json({ success: false, message: "Sign in first." });
    }

    const db = clientFor();

    if (!db) {
      return res.status(500).json({ success: false, message: "Server is not configured for this." });
    }

    // Who is asking - checked with Supabase, never taken from the body:
    // on the team, two-step sign-in, current agreement signed.
    const staff = await verifyStaff(db, accessToken);

    if (!staff) {
      return res.status(403).json({
        success: false,
        message: "Sign the staff agreement in the portal first.",
      });
    }

    if (!staff.email) {
      return res.status(400).json({ success: false, message: "Your account has no email address." });
    }

    if (await overSharedLimit(db, `agreement-copy:${staff.id}`, COPIES_PER_HOUR, 60 * 60)) {
      return res.status(429).json({
        success: false,
        message: "You've had a few copies in the last hour. Check your inbox and spam folder, or try again later.",
      });
    }

    const { data: row, error } = await db
      .from("staff_agreements")
      .select("version, full_name, accepted, signed_at")
      .eq("user_id", staff.id)
      .order("version", { ascending: false })
      .limit(1)
      .maybeSingle();

    if (error) return serverError(res, "agreement-copy", error);

    if (!row) {
      return res.status(404).json({ success: false, message: "No signed agreement found." });
    }

    // A rule the database has but this file has no words for: an
    // incomplete copy would be worse than none.
    const accepted = Array.isArray(row.accepted) ? row.accepted : [];
    const missing = accepted.filter((id) => !STAFF_RULES[id]);

    if (!accepted.length || missing.length) {
      console.error("[agreement-copy] no words for rules:", missing.join(", ") || "(none accepted)");
      return res.status(500).json({
        success: false,
        message: "The server's copy of the rules is out of date. Tell the admin.",
      });
    }

    const copy = agreementCopy({
      fullName: row.full_name,
      email: staff.email,
      signedAt: row.signed_at,
      version: row.version,
      accepted,
    });

    const sent = await sendCopy(staff.email, copy);

    if (!sent.ok) {
      return res.status(502).json({ success: false, message: sent.message });
    }

    await logStaff(db, staff.id,
      `emailed themselves their signed staff agreement (version ${row.version})`);

    return res.json({ success: true, sentTo: staff.email });
  });
}

module.exports = {
  registerStaffAgreement,
  agreementCopy,
  makePdf,
  toLatin1,
  STAFF_RULES,
  HELV,
  HELV_BOLD,
  // Tests swap in a fake Supabase client.
  _useClient: (factory) => {
    clientFor = factory ?? serviceClient;
  },
};
