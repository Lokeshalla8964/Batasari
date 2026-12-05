# Batasari code map

A guide to where everything is in this project, with pictures.

**To see the pictures in VS Code:** open this file and press **Ctrl+Shift+V**, or right-click the file's tab and choose **Open Preview**.

---

## Charts: which file talks to which

These are drawn from the real code: every arrow is a file using another file or a service. The chart sources are in [`charts/`](charts/), as Mermaid `.mmd` files. If you change one, tell me and I'll redraw the picture.

### The whole system

![System chart](chart-1-system.png)

### The server, file by file (`backend/`)

![Server chart](chart-2-server.png)

Two server files aren't used by anything: `cancellation-policy.js` and `destinationActivities.js`. They're kept for now and not deleted.

### The app, feature by feature (`lib/`)

Each box is one feature: its screens → the services that do the work → what they talk to. "Supabase" is the database and login; "Server" is `backend/`; "Phone" means it works on the phone itself (calls, SMS, notifications).

![App chart](chart-3-app.png)

---

## 1. The big picture

![How Batasari fits together](batasari-1-big-picture.png)

- **The app** (`lib/`) is one Flutter code base. It becomes two things: the **Android app** on Google Play, and the **web app** at app.batasariapp.com for iPhone and computers.
- **Supabase** is the database, the login and the photo storage. The `supabase/*.sql` files are its rules.
- **The backend server** (`backend/`) handles anything that needs a secret key or an outside service: payments, places, fares, Laddu (the assistant), and emails.
- The **staff console** (`admin/`), **partner portal** (`partner/`) and **website** (`website/` → `marketing-site/`) are plain web pages that talk to the same Supabase and server.

---

## 2. Inside the app: `lib/`

![Inside the app](batasari-2-inside-the-app.png)

### Where to find each feature

| Feature | What you see (screens) | What does the work (services) | Behind it |
|---|---|---|---|
| Sign in | `screens/auth/login_screen.dart`, `otp_screen.dart` | `services/auth_service.dart` | Supabase login: email or phone OTP |
| Home | `screens/home/home_screen.dart` | `services/companion_trip_service.dart`, `trip_store.dart` | trips in the database |
| Find, join, create trips | `screens/explore/explore_screen.dart`, `companion_trip_detail_screen.dart`, `create_companion_trip_screen.dart` | `services/companion_trip_service.dart` | `companion_trips`, `companion_trip_requests` |
| Squads: group chat, expenses | `screens/groups/squad_chat_screen.dart`, `squad_expenses_screen.dart` | `services/squad_service.dart` | `groups.sql`, `squads.sql` |
| Connect and chats | `screens/chat/connect_screen.dart`, `chat_screen.dart` | `services/connect_service.dart` | `connect_people()` (v19) |
| Trip planner and budget | `screens/planner/plan_trip_screen.dart` | `models/guide_budget.dart`, `trip_estimate.dart` | `lib/data/destination_data.dart` |
| Day plans | `screens/plan/day_plan_builder_screen.dart` | `services/day_plan_service.dart`, `day_plan_ticker.dart` | `v13_day_plans.sql` |
| Near you, secret places | `screens/nearby/live_nearby_screen.dart`, `share_secret_place_screen.dart` | `services/nearby_service.dart`, `secret_place_service.dart` | server: `backend/nearby.js` |
| Posts feed | `screens/memes/meme_feed_screen.dart` | `services/post_service.dart` | `v12_comments.sql` |
| Bus, train, flight | `screens/transport/travel_compare_screen.dart` | `services/transport_service.dart` | server: `backend/providers/` |
| Private packages | `screens/packages/package_detail_screen.dart` | `services/package_service.dart`, `payment_service.dart` | server: `backend/packages.js`; `v17_private_packages.sql` |
| Premium | `screens/premium/` | `services/membership_service.dart`, `premium_gate.dart`, `premium_link.dart` | server: `backend/pricing.js`, `server.js`; `premium_grace.sql` |
| Free Premium codes | `screens/profile/have_a_code_dialog.dart`, `invite_friends_screen.dart` | `services/free_premium_service.dart` | `v20_free_premium.sql`; staff: Free Premium tab in `admin/` |
| Get verified (face check) | `screens/profile/get_verified_screen.dart`, `face_check_screen.dart` | `services/face_check/` | server: `backend/verifications.js`; staff approve in `admin/` |
| Safety: SOS, Safe Mode, family link | `screens/safety/safety_screen.dart`, `safe_link_screen.dart`, `screens/profile/safe_mode_screen.dart` | `services/safe_mode_service.dart`, `live_location_service.dart`, `background_location.dart` | live location in the database |
| Notifications, fun notes | `screens/notifications/notifications_screen.dart` | `services/notification_service.dart`, `update_notifier.dart`, `notification_router.dart` | `my_nudge()` (v18) |
| Help and Laddu | `screens/support/support_chat_screen.dart` | `services/support_service.dart` | server: `backend/support-bot.js` (Anthropic) |

### The other folders in `lib/`

| Folder | What's in it |
|---|---|
| `lib/main.dart` | Starts the app and connects to Supabase |
| `lib/routing/` | Which page opens for which link (web addresses too) |
| `lib/widgets/` | Reusable pieces: trip cards, buttons, avatars, banners |
| `lib/models/` | The shape of data: trip, squad, day plan, post, profile |
| `lib/theme/` | Colours, fonts, light and dark look |
| `lib/data/` | Built-in lists: destinations, places, budgets, temple links |

---

## 3. The server: `backend/`

It runs on Vercel, in Mumbai. `server.js` starts it, and each other file adds one area.

| File | What it does |
|---|---|
| `server.js` | The main file: Premium payments and checks, and wires in all the files below |
| `api/index.js` | The door Vercel uses to start the server |
| `packages.js` | Private-package orders, the operator's share, the 2% Premium discount |
| `pricing.js` | Premium prices and coupons |
| `nearby.js` | Places near you (OpenStreetMap), saved for a week so it stays fast |
| `famous-places.js`, `added-places.js`, `destinationActivities.js` | Place lists, and places the free maps don't have yet |
| `google-photos.js` | Place photos from Google Maps, only when it's set up, with a daily limit |
| `official-booking.js`, `affiliate.js` | Booking buttons: official pages (IRCTC, parks) and partner sites |
| `providers/` | Bus, train (`railradar.js`) and flight fares; stations and airports |
| `verifications.js` | Face-check photos: approve or reject. Rejected photos are deleted at once |
| `moderation.js` | Staff tools for reports and removing content |
| `travellers.js` | Find travellers by Batasari ID or by name |
| `cancellation-policy.js` | Checks private-package cancellation policies |
| `support-bot.js`, `support-faqs.js`, `dari-guard.js`, `dari-words.js` | Laddu, the AI support helper (named Dari before 1.2.0), and what it won't answer |
| `support-auto.js` | Closes simple tickets automatically |
| `staff-assist.js` | AI help for staff replies (on hold until support staff are hired) |
| `alerts.js` | Emails to the owner when something goes wrong; staff checks |
| `account-deletion.js` | Deletes an account and everything in it |
| `contact.js` | The website's contact form |
| `rate-limit.js` | Stops too many requests from one person |
| `test/` | The server's automatic checks |

---

## 4. The database: `supabase/`

- Files **without a number** (`groups.sql`, `squads.sql`, `trust.sql`…) are the older base tables.
- Files **with a number** (`v2_…` up to `v20_free_premium.sql`) are each one release's changes. You run each once in the Supabase SQL Editor, in number order, and running one again is safe.
- The newest files (v17 to v20) are on the **server branch** (`private-packages-main`, opened in `build/tmp/main`).

---

## 5. The other folders

| Folder | What it is |
|---|---|
| `admin/` | The staff console: tickets, verifications, partners, Free Premium codes |
| `partner/` | The partner portal for tour operators: packages and bookings |
| `website/` | The source of batasariapp.com. `legal.py` writes the Terms and Privacy pages, for both the website and the app |
| `marketing-site/` | The finished website pages that Vercel shows (made by `website/build.py`, so don't edit them by hand) |
| `android/` | The Android project: app name, icon, permissions, signing |
| `web/` | The web app's shell: the start page and icons |
| `ios/`, `windows/` | Projects Flutter made; not released |
| `test/` | The app's automatic checks (333 tests) |
| `assets/` | Images, fonts, icons |
| `docs/` | Release notes, Play Store text, this code map |
| `tool/` | Small helper scripts |
| `build/` | Made by builds, not code. `build/tmp/` also holds the other branches' folders and our plans and pictures, so **never delete it or run `flutter clean`** |

---

## 6. The branches

| Branch | What it holds |
|---|---|
| `main` | What's live on the server and website now |
| `private-packages` | **The app** with everything new: packages, Premium extras, Free Premium codes (this folder) |
| `private-packages-main` | **The server, database and website** for the same release (in `build/tmp/main`) |
| `rider-help`, `rider-help-main` | Ride help, kept apart for version 1.0.14 |

---

## 7. How a change goes live

![How a change goes live](batasari-3-going-live.png)

Always: **database → server → web app → Android**.
