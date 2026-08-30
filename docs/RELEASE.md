# Releasing Batasari

Everything needed to get a build onto Google Play, in order.

---

## 1. Create the signing keystore — once, ever

Play requires a release-signed bundle. Debug-signed uploads are rejected.

```bash
keytool -genkey -v -keystore batasari-release.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias batasari
```

It asks for a password and some name/organisation details. The details are not
shown publicly; the password matters.

> **If you lose this file or forget the password, Batasari can never be updated
> again.** Not by you, not by Google. You would have to publish a new listing
> under a new package id and abandon every install. Back it up somewhere that is
> not this laptop — a password manager, an encrypted drive, anywhere private.
>
> Do **not** put it in Google Drive next to the project, and do **not** commit
> it. `.gitignore` already blocks `*.jks` and `key.properties`.

Then create `android/key.properties`:

```properties
storePassword=<the password you chose>
keyPassword=<usually the same>
keyAlias=batasari
storeFile=../../batasari-release.jks
```

`storeFile` is relative to `android/app/`. Adjust if you put the keystore
elsewhere.

`android/app/build.gradle.kts` picks this file up automatically. Without it, the
build silently falls back to the debug key — fine for sideloading, rejected by
Play.

---

## 2. Build the bundle

Play wants an `.aab`, not the `.apk` used for sideloading:

```bash
flutter build appbundle --release
```

Output: `build/app/outputs/bundle/release/app-release.aab`

Confirm it is properly signed before uploading:

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

The owner should be what you entered in step 1 — **not** "Android Debug".

---

## 3. Play Console

**Account type: Personal.** Organisation skips the 12-tester rule but needs a
D-U-N-S number, which takes about a month to obtain.

- ₹2,000, one time
- Identity verification takes up to 48 hours
- **Choose "free"** when asked — a paid app can never be made free later, and
  Batasari earns from in-app subscriptions, not downloads
- Developer display name: `Batasari`
- Public contact email: use `support@batasari.app`, not a personal address —
  it is shown publicly

### The 14-day rule

A personal account must run a **closed test with 12+ testers for 14 continuous
days** before it may apply for production access.

- **Internal testing does not count.** It is the fast track (100 testers, live in
  minutes) and is the right place to check a build works — but only *closed*
  testing satisfies the requirement.
- Google counts testers who actually opted in, not invitations sent. Invite
  18–20 to reliably keep 12.
- Dropping below 12 can restart the clock.
- New builds can be uploaded throughout without resetting anything.

**Before inviting anyone**, two things must work or the test is wasted:

1. **A verified domain in Resend** — the free `onboarding@resend.dev` sender only
   delivers to your own address, so no tester could receive a sign-in code.
2. **The backend deployed** — it runs on localhost, so trip creation fails for
   anyone not tethered to this laptop.

---

## 4. Store listing

- **Privacy policy URL** — `admin/privacy.html`, deployed publicly. Mandatory.
- **Data safety form** — declare: email address (account), approximate location
  (app functionality, optional), support messages. Say plainly that data is not
  sold and not shared with advertisers.
- **Content rating** questionnaire
- Screenshots (at least 2), a 512×512 icon, a 1024×500 feature graphic
- Short description (80 chars) and full description (4000)

---

## Before the first public release

- [ ] Remove `android/app/src/main/res/xml/network_security_config.xml` and the
      `android:networkSecurityConfig` attribute in the manifest — it permits
      unencrypted traffic and only exists because the dev backend is HTTP
- [ ] Point `lib/services/api_config.dart` at the deployed HTTPS backend
- [ ] Fresh Razorpay keys (the current ones return 401)
- [ ] **Test the Razorpay webhook with a deliberately wrong signature** and
      confirm it is rejected. A silently failing check would accept forged
      payment confirmations
- [ ] Verify a domain in Resend
- [ ] Check the release build on a phone — code shrinking is enabled, and
      reflection-based libraries break in ways that never appear in debug
