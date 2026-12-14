// node --test test/
//
// The automatic verification check (auto-verify.js) with a fake Supabase
// client and a fake Claude: when it approves, rejects or leaves a request
// for staff, what is saved, which photos go, and that only the database
// can start it.

const test = require("node:test");
const assert = require("node:assert/strict");

process.env.ANTHROPIC_API_KEY = process.env.ANTHROPIC_API_KEY || "test-key-not-real";

const {
  registerAutoVerify, _decide, _ageFrom, _answers, _phoneSigns, _checkRequest, _fromDatabase,
  _forgetSecret, _useClient, _useClaude, _useTell, DAILY_LIMIT, AUTO_GENDERS, PERSON_DECIDES,
} = require("../auto-verify.js");

const USER = "11111111-2222-4333-8444-555555555555";
const REQUEST = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee";
const SECRET = "s".repeat(64);

const PHONE_OK = { blink: true, asked: "left", turn: "left", depth: true };

const ALL_YES = {
  face: "yes", same: "yes", live: "yes", turned: "yes",
  adult: "yes", gender: "yes", clear: "yes", note: "",
};

function request(over = {}) {
  return {
    id: REQUEST, user_id: USER, status: "pending", gender: "woman", checks: PHONE_OK,
    selfie_path: `${USER}/1-front.jpg`, side_path: `${USER}/1-side.jpg`,
    ...over,
  };
}

/// A fake Supabase client: one request, the RPCs of supabase v21, the
/// private bucket, and a record of every call.
function fakeDb({ claim = "ok", req = request(), finish = true, profileUrl = null, openCheck = false,
  secret = SECRET, kept = [], tier = "free", dob = null, who = "Meera K", told = [] } = {}) {
  const calls = [];

  const table = (name) => {
    const q = {
      name,
      select() { return this; },
      eq() { return this; },
      in() { return this; },
      limit() { return this; },
      update(fields) { calls.push(["update", name, fields]); return this; },
      async maybeSingle() {
        if (name === "verification_requests") return { data: req, error: null };
        if (name === "profiles") return { data: { profile_image_url: profileUrl, date_of_birth: dob, full_name: who }, error: null };
        return { data: null, error: null };
      },
      async insert(row) {
        calls.push(["insert", name, row]);
        return { error: null };
      },
      async upsert(rows) {
        calls.push(["upsert", name, rows]);
        return { error: null };
      },
      then(resolve) {
        // An awaited select: the photos still kept, or open photo checks.
        if (name === "verification_requests") resolve({ data: kept, error: null });
        else if (name === "profile_photo_checks") resolve({ data: openCheck ? [{ id: "c1" }] : [], error: null });
        else if (name === "agent_notices") resolve({ data: told.map((key) => ({ key })), error: null });
        else resolve({ data: [], error: null });
      },
    };
    return q;
  };

  return {
    calls,
    from: table,
    rpc: async (name, args) => {
      calls.push(["rpc", name, args]);
      if (name === "claim_auto_check") return { data: claim, error: null };
      if (name === "finish_auto_check") return { data: finish, error: null };
      if (name === "auto_verify_secret") return { data: secret, error: null };
      if (name === "auto_check_due") return { data: [], error: null };
      if (name === "staff_signed") return { data: true, error: null };
      if (name === "user_tier") return { data: tier, error: null };
      return { data: null, error: null };
    },
    auth: { getUser: async () => ({ data: { user: { id: "staff-1", email: "s@example.invalid" } }, error: null }) },
    storage: {
      from(bucket) {
        assert.equal(bucket, "verifications");
        return {
          async download(path) {
            calls.push(["download", path]);
            return { data: { arrayBuffer: async () => new TextEncoder().encode(`jpeg:${path}`).buffer }, error: null };
          },
          async list(prefix) {
            calls.push(["list", prefix]);
            return { data: [{ id: "f1", name: "1-front.jpg" }, { id: "f2", name: "1-side.jpg" }], error: null };
          },
          async remove(paths) {
            calls.push(["remove", paths]);
            return { data: paths, error: null };
          },
        };
      },
    },
  };
}

// Every notice to the admins, instead of a real email and push.
const notices = [];
_useTell(async (db, notice) => {
  notices.push(notice);
  return true;
});
const lastNotice = () => notices[notices.length - 1];

const rpcArgs = (db, name) => db.calls.find((c) => c[0] === "rpc" && c[1] === name)?.[2];
const asked = (verdict) => async () => ({ verdict, failure: null });

// ---------- the rules ----------

test("rules: every check clearly yes, and the phone saw the blink and the turn - approved", () => {
  assert.deepEqual(_decide(request(), ALL_YES), { outcome: "approved", why: [] });
});

test("rules: gender or age unclear, or a gender no - waits for a person, never rejected", () => {
  for (const [k, v] of [["gender", "unsure"], ["gender", "no"], ["adult", "unsure"], ["adult", "no"]]) {
    const d = _decide(request(), { ...ALL_YES, [k]: v });
    assert.equal(d.outcome, "waiting", `${k}: ${v}`);
    assert.deepEqual(d.why, [`${k}: ${v}`]);
  }
});

// Lokesh, 14 Dec 2026: "yes if the age was 18+ approve it".
const DEC14 = new Date("2026-12-14T10:00:00Z");

test("age: whole years on India's date, from the date of birth", () => {
  assert.equal(_ageFrom("2006-12-14", DEC14), 20);
  assert.equal(_ageFrom("2008-12-14", DEC14), 18); // 18 today
  assert.equal(_ageFrom("2008-12-15", DEC14), 17); // 18 tomorrow
  // 14 Dec 20:00 UTC is already 15 Dec in India.
  assert.equal(_ageFrom("2008-12-15", new Date("2026-12-14T20:00:00Z")), 18);
  for (const bad of [null, "", "soon", "15/12/2008"]) assert.equal(_ageFrom(bad, DEC14), null);
});

test("rules: a woman whose only doubt is her age - approved when her date of birth says 18+", () => {
  const d = _decide(request(), { ...ALL_YES, adult: "unsure" }, "2006-03-02", DEC14);
  assert.equal(d.outcome, "approved");
  assert.deepEqual(d.why, ["18 or older: not sure from the photo - date of birth says 20"]);

  // 18 today counts; a day short doesn't.
  assert.equal(_decide(request(), { ...ALL_YES, adult: "unsure" }, "2008-12-14", DEC14).outcome, "approved");
  assert.equal(_decide(request(), { ...ALL_YES, adult: "unsure" }, "2008-12-15", DEC14).outcome, "waiting");
});

test("rules: the date of birth never overrides anything else", () => {
  const adult = "2000-01-01";
  // No date of birth - waits, as before.
  assert.equal(_decide(request(), { ...ALL_YES, adult: "unsure" }, null, DEC14).outcome, "waiting");
  // Claude clearly says under 18 - waits for a person.
  assert.equal(_decide(request(), { ...ALL_YES, adult: "no" }, adult, DEC14).outcome, "waiting");
  // Another doubt as well - waits.
  for (const k of ["gender", "clear", "turned"]) {
    const d = _decide(request(), { ...ALL_YES, adult: "unsure", [k]: "unsure" }, adult, DEC14);
    assert.equal(d.outcome, "waiting", k);
  }
  // The phone missed the head turn - waits.
  const phone = request({ checks: { ...PHONE_OK, turn: "right" } });
  assert.equal(_decide(phone, { ...ALL_YES, adult: "unsure" }, adult, DEC14).outcome, "waiting");
  // Only women: a Premium man's age doubt still waits for a person.
  assert.equal(_decide(request({ gender: "man" }), { ...ALL_YES, adult: "unsure" }, adult, DEC14).outcome, "waiting");
  assert.equal(_decide(request({ gender: null }), { ...ALL_YES, adult: "unsure" }, adult, DEC14).outcome, "waiting");
});

test("rules: a clear no on face, same or live - rejected, with what to fix", () => {
  const d = _decide(request(), { ...ALL_YES, live: "no", note: "Please use your own face, not a screen." });
  assert.equal(d.outcome, "rejected");
  assert.deepEqual(d.why, ["live: no"]);
  assert.equal(d.note, "Please use your own face, not a screen.");

  const quiet = _decide(request(), { ...ALL_YES, same: "no", note: "  " });
  assert.equal(quiet.outcome, "rejected");
  assert.match(quiet.note, /take the face check again/);
});

test("rules: anything unsure waits; a blurry photo isn't a rejection", () => {
  const d = _decide(request(), { ...ALL_YES, clear: "unsure", turned: "no" });
  assert.equal(d.outcome, "waiting");
  assert.deepEqual(d.why, ["turned: no", "clear: unsure"]);
});

test("rules: no gender stated - the gender answer doesn't matter, and no women-only access follows", () => {
  const d = _decide(request({ gender: null }), { ...ALL_YES, gender: "unsure" });
  assert.equal(d.outcome, "approved");
});

test("rules: what the phone didn't see keeps it for a person, even if Claude says yes", () => {
  assert.deepEqual(_phoneSigns(request()).missing, []);
  assert.deepEqual(_phoneSigns(request({ checks: { ...PHONE_OK, blink: false } })).missing, ["no blink seen on the phone"]);
  assert.deepEqual(_phoneSigns(request({ checks: { ...PHONE_OK, turn: "right" } })).missing, ["head turn not seen on the phone"]);
  assert.deepEqual(_phoneSigns(request({ checks: { ...PHONE_OK, depth: false } })).missing,
    ["looked flat on the phone - photo or screen?"]);
  // A phone that couldn't judge depth isn't held against them.
  assert.deepEqual(_phoneSigns(request({ checks: { ...PHONE_OK, depth: null } })).missing, []);

  const d = _decide(request({ checks: { ...PHONE_OK, depth: false } }), ALL_YES);
  assert.equal(d.outcome, "waiting");
});

test("rules: no answer from Claude - waits", () => {
  assert.equal(_decide(request(), null).outcome, "waiting");
});

test("answers: only a plain yes or no counts; anything else is unsure", () => {
  const a = _answers({ face: "Yes", same: " no. ", live: "probably", turned: "", adult: "YES", note: "  Retake it.  " });
  assert.deepEqual(a, {
    face: "yes", same: "no", live: "unsure", turned: "unsure", adult: "yes",
    gender: "unsure", clear: "unsure", note: "Retake it.",
  });
});

// ---------- one request, end to end ----------

test("check: approved - saved with the gender they chose and the whole checklist; profile photo queued", async () => {
  const db = fakeDb({ profileUrl: "https://x.supabase.co/storage/v1/object/public/avatars/me.jpg" });
  let saw;
  const result = await _checkRequest(db, REQUEST, async (front, side, stated) => {
    saw = { front, side, stated };
    return { verdict: ALL_YES, failure: null };
  });

  assert.deepEqual(result, { outcome: "approved", why: [] });

  // Claude got the two photos and the stated gender - nothing else.
  assert.equal(Buffer.from(saw.front, "base64").toString(), `jpeg:${USER}/1-front.jpg`);
  assert.equal(Buffer.from(saw.side, "base64").toString(), `jpeg:${USER}/1-side.jpg`);
  assert.equal(saw.stated, "woman");

  const finish = rpcArgs(db, "finish_auto_check");
  assert.equal(finish.p_outcome, "approved");
  assert.deepEqual(finish.p_checklist, { face: true, same: true, live: true, gender: true, adult: true });
  assert.equal(finish.p_failed_face_check, false);
  assert.equal(finish.p_retry, false);

  assert.deepEqual(db.calls.find((c) => c[0] === "insert"),
    ["insert", "profile_photo_checks", { user_id: USER, photo_url: "https://x.supabase.co/storage/v1/object/public/avatars/me.jpg" }]);
  // Decided: the photos go, and the request no longer points at them.
  assert.deepEqual(db.calls.find((c) => c[0] === "update"), ["update", "verification_requests", { selfie_path: null, side_path: null }]);
  assert.deepEqual(db.calls.find((c) => c[0] === "remove"), ["remove", [`${USER}/1-front.jpg`, `${USER}/1-side.jpg`]]);
});

test("check: a woman Claude can't age, with a date of birth of 18+ - approved, the reason saved", async () => {
  const db = fakeDb({ dob: "2004-05-06" });
  const result = await _checkRequest(db, REQUEST, asked({ ...ALL_YES, adult: "unsure" }));

  assert.equal(result.outcome, "approved");
  const finish = rpcArgs(db, "finish_auto_check");
  assert.equal(finish.p_outcome, "approved");
  assert.match(finish.p_why[0], /^18 or older: not sure from the photo - date of birth says \d+$/);
  assert.equal(finish.p_verdict.adult, "unsure");
  assert.ok(finish.p_checklist);
});

test("check: a woman Claude can't age, with no date of birth or one under 18 - waits", async () => {
  for (const dob of [null, `${new Date().getUTCFullYear() - 16}-01-01`]) {
    const db = fakeDb({ dob });
    const result = await _checkRequest(db, REQUEST, asked({ ...ALL_YES, adult: "unsure" }));
    assert.equal(result.outcome, "waiting", String(dob));
    assert.deepEqual(result.why, ["adult: unsure"]);
    assert.equal(rpcArgs(db, "finish_auto_check").p_checklist, null);
  }
});

test("notice: a request left for a person - the admins are told once, with who and why", async () => {
  const before = notices.length;
  const db = fakeDb();
  await _checkRequest(db, REQUEST, asked({ ...ALL_YES, adult: "unsure" }));

  assert.equal(notices.length, before + 1);
  const n = lastNotice();
  assert.equal(n.subject, "Batasari: a face check needs you");
  assert.equal(n.count, 1);
  assert.match(n.text, /Meera K \(Batasari ID 11111111\), says a woman\./);
  assert.match(n.text, /Why it waits: 18 or older: not sure\./);
  assert.match(n.text, /staff\.batasariapp\.com/);
  // Only the phone, no email (Lokesh, 14 Dec 2026) - and the phone sees
  // only that one is waiting, never who.
  assert.equal(n.phoneOnly, true);
  assert.equal(n.body, "A face check is waiting for you in the staff portal.");
  assert.doesNotMatch(n.body, /Meera/);
  assert.deepEqual(db.calls.find((c) => c[0] === "upsert")[2].map((r) => r.key), [`verify:${REQUEST}`]);
  // Its own notification: a second request doesn't replace it.
  assert.equal(n.tag, `verify-${REQUEST}`);
});

test("notice: too many tries today - it waits in the portal, so the admins are told", async () => {
  const before = notices.length;
  await _checkRequest(fakeDb({ claim: "limit" }), REQUEST, async () => {});
  assert.equal(notices.length, before + 1);
  assert.match(lastNotice().text, /Why it waits: more than 3 automatic checks in a day\./);
  assert.equal(lastNotice().phoneOnly, true);

  // Decided in the meantime, or already checking: nothing.
  await _checkRequest(fakeDb({ claim: "limit", req: request({ status: "approved" }) }), REQUEST, async () => {});
  await _checkRequest(fakeDb({ claim: "busy" }), REQUEST, async () => {});
  assert.equal(notices.length, before + 1);
});

test("notice: a man's request - told, with why it waits for a person", async () => {
  const db = fakeDb({ req: request({ gender: "man" }), who: null });
  await _checkRequest(db, REQUEST, asked(ALL_YES));
  assert.match(lastNotice().text, /No name set \(Batasari ID 11111111\), says a man\./);
  assert.match(lastNotice().text, /only women are approved automatically/);
});

test("notice: told already, approved or rejected - no notice", async () => {
  const before = notices.length;
  await _checkRequest(fakeDb({ told: [`verify:${REQUEST}`] }), REQUEST, asked({ ...ALL_YES, adult: "unsure" }));
  await _checkRequest(fakeDb(), REQUEST, asked(ALL_YES));
  await _checkRequest(fakeDb(), REQUEST, asked({ ...ALL_YES, live: "no" }));
  assert.equal(notices.length, before);
});

test("check: approved with no profile photo, or one already queued - nothing queued", async () => {
  const none = fakeDb();
  await _checkRequest(none, REQUEST, asked(ALL_YES));
  assert.equal(none.calls.some((c) => c[0] === "insert"), false);

  const open = fakeDb({ profileUrl: "https://x.example/me.jpg", openCheck: true });
  await _checkRequest(open, REQUEST, asked(ALL_YES));
  assert.equal(open.calls.some((c) => c[0] === "insert"), false);
});

test("check: looked like a screen - rejected with the reason, photos deleted, counts as a failed face check", async () => {
  const db = fakeDb();
  const result = await _checkRequest(db, REQUEST, asked({ ...ALL_YES, live: "no", note: "Use your own face, not a screen." }));

  assert.equal(result.outcome, "rejected");
  const finish = rpcArgs(db, "finish_auto_check");
  assert.equal(finish.p_outcome, "rejected");
  assert.equal(finish.p_note, "Use your own face, not a screen.");
  assert.equal(finish.p_failed_face_check, true);
  assert.equal(finish.p_checklist, null);

  assert.deepEqual(db.calls.find((c) => c[0] === "remove"), ["remove", [`${USER}/1-front.jpg`, `${USER}/1-side.jpg`]]);
});

test("check: two different people - rejected, but not counted as a photo or a screen", async () => {
  const db = fakeDb();
  await _checkRequest(db, REQUEST, asked({ ...ALL_YES, same: "no" }));

  assert.equal(rpcArgs(db, "finish_auto_check").p_failed_face_check, false);
});

test("check: Claude can't be reached (no credit) - waits for staff, and may be tried again", async () => {
  const db = fakeDb();
  const result = await _checkRequest(db, REQUEST, async () => {
    throw new Error("Your credit balance is too low");
  });

  assert.equal(result.outcome, "waiting");
  const finish = rpcArgs(db, "finish_auto_check");
  assert.equal(finish.p_outcome, "waiting");
  assert.equal(finish.p_retry, true);
  assert.ok(finish.p_why.includes("Your credit balance is too low"));
  assert.equal(db.calls.some((c) => c[0] === "remove"), false);
});

test("check: Claude declines - waits for staff, not tried again", async () => {
  const db = fakeDb();
  const result = await _checkRequest(db, REQUEST, async () => ({ verdict: null, failure: "Claude declined to check these photos" }));

  assert.equal(result.outcome, "waiting");
  assert.equal(rpcArgs(db, "finish_auto_check").p_retry, false);
});

test("check: men's requests, and those that don't state a gender, wait for staff - Claude never sees them", async () => {
  assert.deepEqual(AUTO_GENDERS, ["woman"]);

  for (const gender of ["man", "unspecified", null]) {
    const db = fakeDb({ req: request({ gender }) });
    let called = false;
    const result = await _checkRequest(db, REQUEST, async () => { called = true; });

    assert.equal(result.outcome, "waiting", String(gender));
    assert.equal(called, false, String(gender));
    assert.equal(db.calls.some((c) => c[0] === "download"), false, "no photo leaves the bucket");
    const finish = rpcArgs(db, "finish_auto_check");
    assert.equal(finish.p_outcome, "waiting");
    assert.equal(finish.p_retry, false, "not tried again");
    assert.ok(finish.p_why.includes(PERSON_DECIDES));
  }
  assert.match(PERSON_DECIDES, /^a person decides: automatic approval is only for women$/);
});

test("check: a Premium woman - checked outside the day's total", async () => {
  // Still the full check - Claude looks at both photos - never a tick for paying.
  {
    const db = fakeDb({ req: request({ gender: "woman" }), tier: "premium" });
    let called = false;
    const result = await _checkRequest(db, REQUEST, async (...args) => {
      called = true;
      return asked(ALL_YES)(...args);
    });

    assert.equal(called, true);
    assert.equal(result.outcome, "approved");
    assert.equal(
      db.calls.some((c) => c[0] === "rpc" && c[1] === "rate_limit_hit"),
      false,
      "Premium doesn't use up the day's shared checks",
    );
    // One person's own limit a day still holds.
    assert.deepEqual(rpcArgs(db, "claim_auto_check"), { p_request: REQUEST, p_daily_limit: DAILY_LIMIT });
  }
});

test("check: a Premium woman - a clear no is still a no", async () => {
  const db = fakeDb({ req: request({ gender: "woman" }), tier: "premium" });
  const result = await _checkRequest(db, REQUEST, asked({ ...ALL_YES, same: "no" }));

  assert.equal(result.outcome, "rejected");
});

test("check: a man's request waits for a person - Premium or not (Lokesh, 14 Dec 2026)", async () => {
  for (const tier of ["free", null, "premium"]) {
    const db = fakeDb({ req: request({ gender: "man" }), tier });
    let called = false;
    const result = await _checkRequest(db, REQUEST, async () => { called = true; });

    assert.equal(result.outcome, "waiting", String(tier));
    assert.equal(called, false, String(tier));
  }
});

test("check: the older one-photo app - waits, and Claude isn't asked", async () => {
  const db = fakeDb({ req: request({ side_path: null }) });
  let called = false;
  const result = await _checkRequest(db, REQUEST, async () => { called = true; });

  assert.equal(result.outcome, "waiting");
  assert.equal(called, false);
  assert.equal(db.calls.some((c) => c[0] === "download"), false);
});

test("check: already checking, already decided, or too many today - Claude isn't asked", async () => {
  for (const claim of ["busy", "decided", "limit"]) {
    const db = fakeDb({ claim });
    let called = false;
    const result = await _checkRequest(db, REQUEST, async () => { called = true; });

    assert.equal(called, false, claim);
    assert.equal(db.calls.some((c) => c[1] === "finish_auto_check"), false, claim);
    if (claim === "limit") assert.equal(result.outcome, "waiting");
  }

  const db = fakeDb();
  await _checkRequest(db, REQUEST, asked(ALL_YES));
  assert.deepEqual(rpcArgs(db, "claim_auto_check"), { p_request: REQUEST, p_daily_limit: DAILY_LIMIT });
});

test("check: staff decided while Claude was looking - nothing more happens", async () => {
  const db = fakeDb({ finish: false, profileUrl: "https://x.example/me.jpg" });
  const result = await _checkRequest(db, REQUEST, asked({ ...ALL_YES, live: "no" }));

  assert.equal(result.outcome, "already decided");
  assert.equal(db.calls.some((c) => c[0] === "remove" || c[0] === "insert"), false);
});

// ---------- what Claude is sent ----------

test("Claude: two photos and the stated gender, structured answers, low effort; a refusal waits", async () => {
  let params;
  _useClaude({
    messages: {
      parse: async (p) => {
        params = p;
        return { stop_reason: "end_turn", parsed_output: ALL_YES };
      },
    },
  });

  const db = fakeDb();
  const result = await _checkRequest(db, REQUEST);
  assert.equal(result.outcome, "approved");

  assert.equal(params.output_config.effort, "low");
  assert.equal(params.output_config.format.type, "json_schema");
  const content = params.messages[0].content;
  assert.equal(content.filter((b) => b.type === "image").length, 2);
  assert.ok(content.every((b) => b.type !== "image" || b.source.media_type === "image/jpeg"));
  const words = content.filter((b) => b.type === "text").map((b) => b.text).join(" ");
  assert.match(words, /said they are a woman/);
  assert.equal(words.includes(USER), false, "no user ID");
  assert.match(params.system, /Never try to recognise or name anyone/);

  _useClaude({ messages: { parse: async () => ({ stop_reason: "refusal", parsed_output: null }) } });
  const refused = await _checkRequest(fakeDb(), REQUEST);
  assert.equal(refused.outcome, "waiting");

  _useClaude(null);
});

// ---------- only the database starts a check ----------

function get(headers) {
  return { get: (name) => headers[name.toLowerCase()] };
}

test("secret: only a call with the database's secret starts a check", async () => {
  _forgetSecret();
  const db = fakeDb();

  assert.equal(await _fromDatabase(get({ "x-auto-verify-secret": SECRET }), db), true);
  assert.equal(await _fromDatabase(get({ "x-auto-verify-secret": "t".repeat(64) }), db), false);
  assert.equal(await _fromDatabase(get({ "x-auto-verify-secret": SECRET + "x" }), db), false);

  // Too short to be it: the database isn't even asked.
  _forgetSecret();
  const quiet = fakeDb();
  assert.equal(await _fromDatabase(get({}), quiet), false);
  assert.equal(await _fromDatabase(get({ "x-auto-verify-secret": "short" }), quiet), false);
  assert.equal(quiet.calls.length, 0);

  // No secret in the database (v21 not run): nothing gets in.
  _forgetSecret();
  assert.equal(await _fromDatabase(get({ "x-auto-verify-secret": SECRET }), fakeDb({ secret: null })), false);
  _forgetSecret();
});

function routes() {
  const r = {};
  registerAutoVerify({ post: (path, handler) => (r[path] = handler) });
  return r;
}

async function call(path, req, db) {
  _useClient(() => db);
  let status = 200;
  let json;
  const res = {
    status(code) { status = code; return this; },
    json(b) { json = b; return this; },
  };
  await routes()[path]({ get: () => undefined, ...req }, res);
  return { status, json };
}

test("route: without the secret - 403, nothing checked", async () => {
  _forgetSecret();
  const db = fakeDb();
  const { status } = await call("/api/verification/auto-check", { body: { requestId: REQUEST } }, db);

  assert.equal(status, 403);
  assert.equal(db.calls.some((c) => c[1] === "claim_auto_check"), false);
});

test("route: AUTO_VERIFY=off - the database's call is answered, nothing checked", async () => {
  _forgetSecret();
  process.env.AUTO_VERIFY = "off";
  try {
    const db = fakeDb();
    const { status, json } = await call("/api/verification/auto-check",
      { body: { requestId: REQUEST }, get: get({ "x-auto-verify-secret": SECRET }).get }, db);

    assert.equal(status, 200);
    assert.equal(json.outcome, "off");
    assert.equal(db.calls.some((c) => c[1] === "claim_auto_check"), false);
  } finally {
    delete process.env.AUTO_VERIFY;
    _forgetSecret();
  }
});

test("route: the staff run needs a verifier", async () => {
  const db = fakeDb();
  db.from = () => ({ select() { return this; }, eq() { return this; }, maybeSingle: async () => ({ data: null }) });
  const { status } = await call("/api/staff/auto-verify-run", { body: { accessToken: "x.e30.y" } }, db);

  assert.equal(status, 403);
});
