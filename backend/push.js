// Push notifications through Firebase Cloud Messaging (HTTP v1), for
// rider help (rider-help.js) - built 4 Dec 2026.
//
// The Firebase service account (Firebase console -> Project settings ->
// Service accounts -> Generate new private key) goes in the backend's
// FIREBASE_SERVICE_ACCOUNT setting on Vercel: the whole JSON, or the
// same in base64. It is a password: never logged, never sent anywhere
// but Google's sign-in. Without it nothing is sent and nothing breaks -
// riders still see their alerts in the app while riding.
//
// No Google library: a signed sign-in token (RS256, Node's own crypto)
// is swapped for an access token, kept for its hour, and each push is
// one call to FCM.

const crypto = require("crypto");

const SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const TOKEN_URI = "https://oauth2.googleapis.com/token";

// undefined: not read yet. null: not set, or not a service account.
let account;
let access = { value: null, until: 0 };
let fetchFn = (...args) => fetch(...args);

/// The service account from [raw] (JSON, or base64 of it), or null.
function parseAccount(raw) {
  if (!raw || typeof raw !== "string") return null;

  let text = raw.trim();
  if (!text.startsWith("{")) {
    text = Buffer.from(text, "base64").toString("utf8").trim();
  }

  try {
    const a = JSON.parse(text);
    if (!a || !a.client_email || !a.private_key || !a.project_id) return null;

    return {
      email: String(a.client_email),
      // Pasted into a setting, the key's line breaks can arrive as "\n".
      key: String(a.private_key).replace(/\\n/g, "\n"),
      project: String(a.project_id),
      tokenUri: a.token_uri ? String(a.token_uri) : TOKEN_URI,
    };
  } catch {
    return null;
  }
}

function serviceAccount() {
  if (account === undefined) {
    account = parseAccount(process.env.FIREBASE_SERVICE_ACCOUNT);
  }
  return account;
}

function enabled() {
  return serviceAccount() !== null;
}

function b64url(value) {
  return Buffer.from(value).toString("base64url");
}

/// The sign-in token Google swaps for an access token: an hour long.
function signedJwt(a, nowSeconds) {
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: a.email,
    scope: SCOPE,
    aud: a.tokenUri,
    iat: nowSeconds,
    exp: nowSeconds + 3600,
  }));

  const signer = crypto.createSign("RSA-SHA256");
  signer.update(`${header}.${claims}`);

  return `${header}.${claims}.${signer.sign(a.key).toString("base64url")}`;
}

/// An access token for FCM, kept until a minute before it runs out.
async function accessToken() {
  const a = serviceAccount();
  if (!a) return null;

  const now = Math.floor(Date.now() / 1000);
  if (access.value && access.until > now + 60) return access.value;

  try {
    const res = await fetchFn(a.tokenUri, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: signedJwt(a, now),
      }).toString(),
    });

    if (!res.ok) {
      console.error("push: Google sign-in refused", res.status);
      return null;
    }

    const data = await res.json();
    if (!data || typeof data.access_token !== "string") return null;

    access = { value: data.access_token, until: now + (Number(data.expires_in) || 3600) };
    return access.value;
  } catch (error) {
    console.error("push: Google sign-in failed", error && error.name);
    return null;
  }
}

/// FCM's data must be strings.
function stringValues(data) {
  const out = {};
  for (const [k, v] of Object.entries(data || {})) {
    if (v !== undefined && v !== null) out[k] = String(v);
  }
  return out;
}

/// The FCM message for one phone.
///
/// [tag]: a newer push with the same tag replaces the older one on the
/// phone - one request is one notification that changes ("needs petrol"
/// becomes "help is on the way"). [quiet]: no sound, only an update.
/// [private]: the lock screen shows that there is one, not what it says
/// (chat messages).
function messageFor(phoneToken, { title, body, data, tag, quiet = false, private: hidden = false, channel = "rider_help" }) {
  const link = data && typeof data.link === "string" && data.link.startsWith("https://") ? data.link : null;
  return {
    token: phoneToken,
    notification: { title: String(title || ""), body: String(body || "") },
    data: stringValues(data),
    // The website app on a phone (iPhone: added to the Home Screen) -
    // Lokesh, 14 Dec 2026. Its service worker (web/firebase-messaging-
    // sw.js) shows it, and a tap opens [data.link] or the app.
    webpush: {
      headers: { Urgency: quiet ? "normal" : "high", TTL: "1800" },
      notification: {
        title: String(title || ""),
        body: String(body || ""),
        icon: "https://app.batasariapp.com/icons/Icon-192.png",
        ...(tag ? { tag: String(tag) } : {}),
      },
      ...(link ? { fcm_options: { link } } : {}),
    },
    android: {
      priority: quiet ? "NORMAL" : "HIGH",
      ttl: "1800s",
      notification: {
        channel_id: channel,
        ...(tag ? { tag: String(tag) } : {}),
        notification_priority: quiet ? "PRIORITY_LOW" : "PRIORITY_HIGH",
        default_sound: !quiet,
        visibility: hidden ? "PRIVATE" : "PUBLIC",
      },
    },
  };
}

/// Sends one push to one phone: "sent", "gone" (the app was removed or
/// the token is no longer valid - forget it), "failed" (try again
/// later) or "off" (no service account).
async function send(phoneToken, push) {
  const a = serviceAccount();
  if (!a) return "off";

  const bearer = await accessToken();
  if (!bearer) return "failed";

  try {
    const res = await fetchFn(`https://fcm.googleapis.com/v1/projects/${encodeURIComponent(a.project)}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${bearer}`, "Content-Type": "application/json" },
      body: JSON.stringify({ message: messageFor(phoneToken, push) }),
    });

    if (res.ok) return "sent";

    let code = "";
    try {
      const e = await res.json();
      const details = Array.isArray(e?.error?.details) ? e.error.details : [];
      code = details.map((d) => d && d.errorCode).find(Boolean) || e?.error?.status || "";
    } catch {
      // No readable error: judged by the status alone.
    }

    if (res.status === 404 || code === "UNREGISTERED") return "gone";

    // A stale access token: the next push signs in again.
    if (res.status === 401) access = { value: null, until: 0 };

    return "failed";
  } catch {
    return "failed";
  }
}

module.exports = {
  enabled,
  send,
  _parseAccount: parseAccount,
  _signedJwt: signedJwt,
  _messageFor: messageFor,
  _accessToken: accessToken,
  _use: ({ raw, fetch: fakeFetch } = {}) => {
    account = raw === undefined ? undefined : parseAccount(raw);
    access = { value: null, until: 0 };
    if (fakeFetch) fetchFn = fakeFetch;
  },
};
