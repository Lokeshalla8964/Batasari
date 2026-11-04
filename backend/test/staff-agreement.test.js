// node --test test/
//
// The signed staff agreement, emailed (staff-agreement.js): the copy says
// exactly what the portal showed, the PDF is a well-formed file, and only
// a signed staff member gets a copy - at their own sign-in email.

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const {
  registerStaffAgreement, agreementCopy, makePdf, toLatin1, STAFF_RULES, HELV, HELV_BOLD, _useClient,
} = require("../staff-agreement.js");

const RULE_IDS = ["secret", "no-copies", "need-to-know", "official-channels", "women-photos", "law", "report-misuse"];
const SIGNED = { version: 1, full_name: "Neel Kumar", accepted: RULE_IDS, signed_at: "2026-11-04T14:12:00Z" };

test("the rules' words are the same as the staff portal's", () => {
  const html = fs.readFileSync(path.join(__dirname, "..", "..", "admin", "index.html"), "utf8");
  const block = html.match(/const STAFF_RULES = \{([\s\S]*?)\n\};/);
  assert.ok(block, "STAFF_RULES found in admin/index.html");
  const portal = new Function(`return {${block[1]}\n};`)();
  assert.deepEqual(portal, STAFF_RULES);
});

test("the font width tables cover ASCII 32-126", () => {
  assert.equal(HELV.length, 95);
  assert.equal(HELV_BOLD.length, 95);
});

test("the PDF is well formed: header, every object where the xref says, one page per screenful", () => {
  const long = Array.from({ length: 120 }, (_, i) => ({ text: `Line ${i} (with brackets) and a back\\slash` }));
  const pdf = makePdf(long, { title: "Test", footer: "Batasari · batasariapp.com" }).toString("latin1");

  assert.ok(pdf.startsWith("%PDF-1.4\n"));
  assert.ok(pdf.endsWith("%%EOF\n"));

  const startxref = Number(pdf.match(/startxref\n(\d+)\n%%EOF\n$/)[1]);
  assert.equal(pdf.slice(startxref, startxref + 4), "xref");

  const entries = pdf.slice(startxref).split("\n").slice(3).filter((l) => / 00000 n $/.test(l));
  entries.forEach((line, i) => {
    const at = Number(line.slice(0, 10));
    assert.equal(pdf.slice(at, at + `${i + 1} 0 obj`.length), `${i + 1} 0 obj`, `object ${i + 1}`);
  });

  assert.ok((pdf.match(/\/Type \/Page /g) ?? []).length >= 3, "120 lines run onto several pages");
  assert.match(pdf, /\\\(with brackets\\\)/, "brackets escaped");
  assert.match(pdf, /back\\\\slash/, "backslash escaped");
});

test("the copy: every rule, the typed name, India time, and the PDF", () => {
  const copy = agreementCopy({
    fullName: SIGNED.full_name, email: "neel@example.invalid",
    signedAt: SIGNED.signed_at, version: 1, accepted: RULE_IDS,
  });

  for (const id of RULE_IDS) assert.ok(copy.text.includes(STAFF_RULES[id]), id);
  assert.match(copy.text, /Signed by: Neel Kumar/);
  assert.match(copy.text, /Sign-in email: neel@example\.invalid/);
  // 14:12 UTC is 7:42 pm in India.
  assert.match(copy.text, /4 November 2026.*7:42\s?pm \(India time\)/i);
  assert.match(copy.subject, /version 1/);
  assert.equal(copy.filename, "Batasari-staff-agreement-v1-Neel-Kumar.pdf");
  assert.ok(copy.pdf.toString("latin1").startsWith("%PDF-1.4"));
  assert.ok(copy.pdf.toString("latin1").includes("(Neel Kumar \\(typed as their signature\\)) Tj"));
});

test("the copy: a name the PDF fonts can't draw stays exact in the email, and HTML is escaped", () => {
  const copy = agreementCopy({
    fullName: "నీల్ <b>Kumar</b>", email: "neel@example.invalid",
    signedAt: SIGNED.signed_at, version: 1, accepted: RULE_IDS,
  });

  assert.match(copy.text, /Signed by: నీల్ <b>Kumar<\/b>/);
  assert.ok(copy.html.includes("&lt;b&gt;Kumar&lt;/b&gt;"));
  assert.ok(!copy.html.includes("<b>Kumar</b>"));
  assert.equal(toLatin1("నీల్"), "????");
  assert.equal(copy.filename, "Batasari-staff-agreement-v1-b-Kumar-b.pdf");
});

// ---- The route -------------------------------------------------------

function token(aal = "aal2") {
  const payload = Buffer.from(JSON.stringify({ sub: "staff-1", aal })).toString("base64url");
  return `x.${payload}.y`;
}

function fakeDb({ role = "support", signed = true, overLimit = false, row = SIGNED } = {}) {
  const calls = [];
  return {
    calls,
    auth: {
      getUser: async () => ({ data: { user: { id: "staff-1", email: "neel@example.invalid" } }, error: null }),
    },
    from(name) {
      const q = {
        select() { return q; },
        eq() { return q; },
        order() { return q; },
        limit() { return q; },
        async maybeSingle() {
          if (name === "user_roles") return { data: role ? { role } : null };
          if (name === "staff_agreements") return { data: row, error: null };
          return { data: null };
        },
      };
      return q;
    },
    async rpc(name, args) {
      calls.push([name, args]);
      if (name === "staff_signed") return { data: signed, error: null };
      if (name === "rate_limit_hit") return { data: !overLimit, error: null };
      return { data: null, error: null };
    },
  };
}

async function call(body, db, { resendOk = true, key = "re_test" } = {}) {
  const sent = [];
  const realFetch = global.fetch;
  const realKey = process.env.RESEND_API_KEY;
  process.env.RESEND_API_KEY = key;
  global.fetch = async (url, opts) => {
    sent.push({ url, body: JSON.parse(opts.body) });
    return { ok: resendOk, status: resendOk ? 200 : 422, text: async () => "nope" };
  };

  const routes = {};
  _useClient(() => db);
  registerStaffAgreement({ post: (p, h) => (routes[p] = h) });

  let status = 200;
  let json;
  const res = {
    status(code) { status = code; return this; },
    json(b) { json = b; return this; },
  };

  try {
    await routes["/api/staff/agreement-copy"]({ body }, res);
  } finally {
    global.fetch = realFetch;
    if (realKey === undefined) delete process.env.RESEND_API_KEY;
    else process.env.RESEND_API_KEY = realKey;
    _useClient(null);
  }
  return { status, json, sent };
}

test("route: signed staff get their copy, with the PDF, at their own sign-in email", async () => {
  const db = fakeDb();
  const { status, json, sent } = await call({ accessToken: token(), email: "someone-else@example.invalid" }, db);

  assert.equal(status, 200);
  assert.equal(json.sentTo, "neel@example.invalid");
  assert.equal(sent.length, 1);
  assert.equal(sent[0].url, "https://api.resend.com/emails");
  assert.deepEqual(sent[0].body.to, ["neel@example.invalid"], "never an address from the request");
  assert.equal(sent[0].body.from, "Batasari Team <team@mail.batasariapp.com>");
  const pdf = Buffer.from(sent[0].body.attachments[0].content, "base64").toString("latin1");
  assert.ok(pdf.startsWith("%PDF-1.4"));
  assert.ok(db.calls.some(([n, a]) => n === "log_staff" && /signed staff agreement/.test(a.p_action)), "logged");
});

test("route: no sign-in, no copy", async () => {
  const { status, sent } = await call({}, fakeDb());
  assert.equal(status, 401);
  assert.equal(sent.length, 0);
});

test("route: not signed yet, not on the team, or no two-step sign-in - no copy", async () => {
  for (const [db, tok] of [
    [fakeDb({ signed: false }), token()],
    [fakeDb({ role: null }), token()],
    [fakeDb(), token("aal1")],
  ]) {
    const { status, sent } = await call({ accessToken: tok }, db);
    assert.equal(status, 403);
    assert.equal(sent.length, 0);
  }
});

test("route: at most a few copies an hour", async () => {
  const { status, sent } = await call({ accessToken: token() }, fakeDb({ overLimit: true }));
  assert.equal(status, 429);
  assert.equal(sent.length, 0);
});

test("route: a rule with no words here sends nothing rather than an incomplete copy", async () => {
  const db = fakeDb({ row: { ...SIGNED, accepted: [...RULE_IDS, "brand-new-rule"] } });
  const { status, sent } = await call({ accessToken: token() }, db);
  assert.equal(status, 500);
  assert.equal(sent.length, 0);
});

test("route: email down or not set up - a clear failure, nothing logged", async () => {
  const failed = await call({ accessToken: token() }, fakeDb(), { resendOk: false });
  assert.equal(failed.status, 502);

  const db = fakeDb();
  const noKey = await call({ accessToken: token() }, db, { key: "" });
  assert.equal(noKey.status, 502);
  assert.equal(noKey.sent.length, 0);
  assert.equal(db.calls.some(([n]) => n === "log_staff"), false);
});
