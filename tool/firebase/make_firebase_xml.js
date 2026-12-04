// node tool/firebase/make_firebase_xml.js [path to google-services.json]
//
// Push notifications (rider help) need Firebase set up in the Android
// app. Google's usual way is its Gradle plugin, which broke every build
// here (android/app/build.gradle.kts), so this does the one thing it did:
// writes the Firebase project's ids from google-services.json into
// android/app/src/main/res/values/firebase.xml, where Firebase reads
// them when the app starts.
//
// These ids are public - they're in every copy of the app - so the file
// is committed. The Firebase SERVICE ACCOUNT key is different: a
// password, for the backend only (FIREBASE_SERVICE_ACCOUNT on Vercel),
// never in the app or in git.

const fs = require("fs");
const path = require("path");

const PACKAGE = "com.batasari.app";
const root = path.resolve(__dirname, "..", "..");
const source = process.argv[2] || path.join(root, "android", "app", "google-services.json");
const target = path.join(root, "android", "app", "src", "main", "res", "values", "firebase.xml");

function fail(message) {
  console.error(message);
  process.exit(1);
}

if (!fs.existsSync(source)) fail(`No google-services.json at ${source}`);

let json;
try {
  json = JSON.parse(fs.readFileSync(source, "utf8"));
} catch {
  fail("That file isn't JSON - download google-services.json again from the Firebase console.");
}

if (json.type === "service_account" || json.private_key) {
  fail(
    "That's the service account key (a password), not google-services.json. " +
      "It belongs only in the backend's settings - don't put it in the app."
  );
}

const project = json.project_info || {};
const client = (json.client || []).find(
  (c) => c?.client_info?.android_client_info?.package_name === PACKAGE
);

if (!client) {
  fail(`google-services.json has no Android app "${PACKAGE}" - add it in the Firebase console first.`);
}

const values = {
  google_app_id: client.client_info.mobilesdk_app_id,
  gcm_defaultSenderId: project.project_number,
  google_api_key: client.api_key?.[0]?.current_key,
  google_crash_reporting_api_key: client.api_key?.[0]?.current_key,
  project_id: project.project_id,
  google_storage_bucket: project.storage_bucket,
};

for (const [name, value] of Object.entries(values)) {
  if (!value && name !== "google_storage_bucket") fail(`google-services.json has no ${name}.`);
}

const escape = (v) =>
  String(v).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/'/g, "\\'");

const lines = Object.entries(values)
  .filter(([, value]) => value)
  .map(([name, value]) => `    <string name="${name}" translatable="false">${escape(value)}</string>`);

const xml = `<?xml version="1.0" encoding="utf-8"?>
<!-- Firebase, for push notifications (rider help). Made from
     google-services.json by tool/firebase/make_firebase_xml.js - public
     ids, in every copy of the app; not a secret. -->
<resources>
${lines.join("\n")}
</resources>
`;

fs.writeFileSync(target, xml);
console.log(`Wrote ${path.relative(root, target)} for Firebase project ${project.project_id}.`);
