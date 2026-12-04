// node --test test/
//
// Rider help pushes (push.js, rider-help.js): Firebase sign-in, what
// each push looks like, and that only the database can make the backend
// send - each one once, to that person's phones.

const test = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("crypto");

const push = require("../push.js");
const { registerRiderHelp, _useClient } = require("../rider-help.js");
const { _forgetSecret } = require("../auto-verify.js");

const SECRET = "s".repeat(64);

const { privateKey, publicKey } = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 });
const ACCOUNT = {
  type: "service_account",
  project_id: "batasari-test",
  client_email: "push@batasari-test.iam.gserviceaccount.com",
  private_key: privateKey.export({ type: "pkcs8", format: "pem" }),
  token_uri: "https://oauth2.googleapis.com/token",
};

/// A fake Google: sign-in and FCM, recording each call.
function fakeGoogle({ fcm = () => ({ status: 200, body: { name: "projects/x/messages/1" } }) } = {}) {
  const calls = { signIn: 0, sends: [] };
  const fetch = async (url, options) => {
    if (url === ACCOUNT.token_uri) {
      calls.signIn++;
      const form = new URLSearchParams(options.body);
      calls.assertion = form.get("assertion");
      return { ok: true, status: 200, json: async () => ({ access_token: "ya29.test", expires_in: 3599 }) };
    }

    const message = JSON.parse(options.body).message;
    calls.sends.push({ url, auth: options.headers.Authorization, message });
    const out = fcm(message);
    return { ok: out.status === 200, status: out.status, json: async () => out.body };
  };
  return { calls, fetch };
}

// ---------- the service account ----------

test("push: the service account is read as JSON or base64, and nothing else", () => {
  const json = JSON.stringify(ACCOUNT);
  assert.equal(push._parseAccount(json).project, "batasari-test");
  assert.equal(push._parseAccount(Buffer.from(json).toString("base64")).email, ACCOUNT.client_email);
  assert.equal(push._parseAccount(""), null);
  assert.equal(push._parseAccount("not a key"), null);
  assert.equal(push._parseAccount(JSON.stringify({ project_id: "x" })), null, "no key: off");

  const pasted = JSON.stringify({ ...ACCOUNT, private_key: ACCOUNT.private_key.replace(/\n/g, "\\n") });
  assert.match(push._parseAccount(pasted).key, /^-----BEGIN PRIVATE KEY-----\n/, "line breaks pasted as \\n still work");
});

test("push: the sign-in token is signed with the service account's key", () => {
  const a = push._parseAccount(JSON.stringify(ACCOUNT));
  const jwt = push._signedJwt(a, 1_765_000_000);
  const [header, claims, signature] = jwt.split(".");

  assert.deepEqual(JSON.parse(Buffer.from(header, "base64url")), { alg: "RS256", typ: "JWT" });
  const c = JSON.parse(Buffer.from(claims, "base64url"));
  assert.equal(c.iss, ACCOUNT.client_email);
  assert.equal(c.scope, "https://www.googleapis.com/auth/firebase.messaging");
  assert.equal(c.aud, ACCOUNT.token_uri);
  assert.equal(c.exp - c.iat, 3600);

  const verifier = crypto.createVerify("RSA-SHA256");
  verifier.update(`${header}.${claims}`);
  assert.ok(verifier.verify(publicKey, Buffer.from(signature, "base64url")));
});

test("push: one sign-in for many pushes", async () => {
  const google = fakeGoogle();
  push._use({ raw: JSON.stringify(ACCOUNT), fetch: google.fetch });

  assert.equal(await push.send("phone-1", { title: "T", body: "B" }), "sent");
  assert.equal(await push.send("phone-2", { title: "T", body: "B" }), "sent");
  assert.equal(google.calls.signIn, 1);
  assert.equal(google.calls.sends.length, 2);
  assert.equal(google.calls.sends[0].url, "https://fcm.googleapis.com/v1/projects/batasari-test/messages:send");
  assert.equal(google.calls.sends[0].auth, "Bearer ya29.test");
});

test("push: without the service account nothing is sent", async () => {
  const google = fakeGoogle();
  push._use({ raw: "", fetch: google.fetch });

  assert.equal(push.enabled(), false);
  assert.equal(await push.send("phone-1", { title: "T", body: "B" }), "off");
  assert.equal(google.calls.signIn + google.calls.sends.length, 0);
});

// ---------- what a push looks like ----------

test("push: an alert rings; an update is quiet; one request is one notification", () => {
  const loud = push._messageFor("phone", {
    title: "A rider near you needs petrol",
    body: "About 3 km south-west of you. The first rider to say yes goes.",
    tag: "req-1",
    data: { type: "rider_help", request: "req-1", news: 42 },
  });
  assert.equal(loud.token, "phone");
  assert.equal(loud.android.priority, "HIGH");
  assert.equal(loud.android.notification.channel_id, "rider_help");
  assert.equal(loud.android.notification.tag, "req-1");
  assert.equal(loud.android.notification.notification_priority, "PRIORITY_HIGH");
  assert.equal(loud.android.notification.default_sound, true);
  assert.equal(loud.android.notification.visibility, "PUBLIC");
  assert.deepEqual(loud.data, { type: "rider_help", request: "req-1", news: "42" }, "data is strings");

  const quiet = push._messageFor("phone", { title: "Help is on the way", body: "x", tag: "req-1", quiet: true });
  assert.equal(quiet.android.priority, "NORMAL");
  assert.equal(quiet.android.notification.notification_priority, "PRIORITY_LOW");
  assert.equal(quiet.android.notification.default_sound, false);

  const chat = push._messageFor("phone", { title: "Asha", body: "I'm by the bus stop", private: true });
  assert.equal(chat.android.notification.visibility, "PRIVATE", "a chat message isn't read out on the lock screen");
});

test("push: a phone that's gone says so; anything else is tried again", async () => {
  let reply = { status: 404, body: { error: { status: "NOT_FOUND", details: [{ errorCode: "UNREGISTERED" }] } } };
  const google = fakeGoogle({ fcm: () => reply });
  push._use({ raw: JSON.stringify(ACCOUNT), fetch: google.fetch });

  assert.equal(await push.send("old-phone", { title: "T", body: "B" }), "gone");

  reply = { status: 503, body: { error: { status: "UNAVAILABLE" } } };
  assert.equal(await push.send("phone", { title: "T", body: "B" }), "failed");

  reply = { status: 401, body: { error: { status: "UNAUTHENTICATED" } } };
  assert.equal(await push.send("phone", { title: "T", body: "B" }), "failed");
  reply = { status: 200, body: {} };
  assert.equal(await push.send("phone", { title: "T", body: "B" }), "sent");
  assert.equal(google.calls.signIn, 2, "a refused access token: signed in again");
});

// ---------- the route ----------

/// A fake database: the secret, and the news waiting to go.
function fakeDb(waiting) {
  const calls = [];
  let claimed = false;
  return {
    calls,
    rpc: async (fn, args) => {
      calls.push({ fn, args });
      if (fn === "auto_verify_secret") return { data: SECRET, error: null };
      if (fn === "rider_help_claim_news") {
        const out = claimed ? [] : waiting;
        claimed = true;
        return { data: out, error: null };
      }
      return { data: null, error: null };
    },
  };
}

async function call(db, secret = SECRET) {
  _forgetSecret();
  _useClient(() => db);
  const routes = {};
  registerRiderHelp({ post: (path, handler) => (routes[path] = handler) });

  let status = 200;
  let body = null;
  const res = {
    status(c) { status = c; return this; },
    json(b) { body = b; return this; },
  };
  await routes["/api/rider-help/send"]({ body: {}, get: () => secret }, res);
  return { status, body };
}

const NEWS = [
  { id: 1, user_id: "u1", request_id: "r1", role: "helper", kind: "new", title: "A rider near you needs petrol",
    body: "About 3 km south-west of you. The first rider to say yes goes.", quiet: false, tokens: ["ravi-phone", "ravi-old-phone"] },
  { id: 2, user_id: "u2", request_id: "r1", role: "helper", kind: "taken", title: "Help is on the way",
    body: "Another rider is going to help them.", quiet: true, tokens: ["meera-phone"] },
  { id: 3, user_id: "u3", request_id: "r1", role: "asker", kind: "coming", title: "Ravi is coming to help",
    body: "About 3 km away.", quiet: false, tokens: [] },
];

test("route: only the database can make it send", async () => {
  const google = fakeGoogle();
  push._use({ raw: JSON.stringify(ACCOUNT), fetch: google.fetch });
  const db = fakeDb(NEWS);

  const { status } = await call(db, "wrong-secret-wrong-secret-wrong-secret-xx");
  assert.equal(status, 403);
  assert.ok(!db.calls.some((c) => c.fn === "rider_help_claim_news"), "nothing is taken");
  assert.equal(google.calls.sends.length, 0);
});

test("route: each person's news to each of their phones, marked once it went", async () => {
  const google = fakeGoogle({
    fcm: (m) => (m.token === "ravi-old-phone"
      ? { status: 404, body: { error: { details: [{ errorCode: "UNREGISTERED" }] } } }
      : { status: 200, body: {} }),
  });
  push._use({ raw: JSON.stringify(ACCOUNT), fetch: google.fetch });
  const db = fakeDb(NEWS);

  const { status, body } = await call(db);
  assert.equal(status, 200);
  assert.deepEqual(
    { waiting: body.waiting, delivered: body.delivered, retry: body.retry, gone: body.gone },
    { waiting: 3, delivered: 3, retry: 0, gone: 1 }
  );

  const sent = google.calls.sends.map((s) => s.message.token).sort();
  assert.deepEqual(sent, ["meera-phone", "ravi-old-phone", "ravi-phone"]);
  const ravi = google.calls.sends.find((s) => s.message.token === "ravi-phone").message;
  assert.equal(ravi.notification.title, "A rider near you needs petrol");
  assert.deepEqual(ravi.data, { type: "rider_help", request: "r1", role: "helper", kind: "new", news: "1" });
  assert.equal(google.calls.sends.find((s) => s.message.token === "meera-phone").message.android.priority, "NORMAL");

  assert.deepEqual(db.calls.find((c) => c.fn === "rider_help_news_sent").args.p_ids.sort(), [1, 2, 3],
    "no phone (Asha) counts as done: she sees it in the app");
  assert.deepEqual(db.calls.find((c) => c.fn === "forget_push_tokens").args.p_tokens, ["ravi-old-phone"]);
});

test("route: a push Firebase couldn't take now is left for the next minute", async () => {
  const google = fakeGoogle({ fcm: (m) => (m.token === "meera-phone" ? { status: 503, body: {} } : { status: 200, body: {} }) });
  push._use({ raw: JSON.stringify(ACCOUNT), fetch: google.fetch });
  const db = fakeDb(NEWS);

  const { body } = await call(db);
  assert.equal(body.retry, 1);
  assert.deepEqual(db.calls.find((c) => c.fn === "rider_help_news_sent").args.p_ids.sort(), [1, 3]);
});

test("route: without Firebase set up, news is marked so it isn't asked for again", async () => {
  const google = fakeGoogle();
  push._use({ raw: "", fetch: google.fetch });
  const db = fakeDb(NEWS);

  const { status, body } = await call(db);
  assert.equal(status, 200);
  assert.equal(body.push, false);
  assert.equal(google.calls.sends.length, 0);
  assert.deepEqual(db.calls.find((c) => c.fn === "rider_help_news_sent").args.p_ids.sort(), [1, 2, 3]);
});

test("route: nothing waiting, nothing done", async () => {
  push._use({ raw: JSON.stringify(ACCOUNT), fetch: fakeGoogle().fetch });
  const db = fakeDb([]);

  const { body } = await call(db);
  assert.equal(body.waiting, 0);
  assert.ok(!db.calls.some((c) => c.fn === "rider_help_news_sent"));
  _forgetSecret();
  push._use({});
});
