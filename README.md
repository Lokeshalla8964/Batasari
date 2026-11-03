# Batasari

Find people to travel with anywhere in India, plan the trip together and split the cost.

- **Website:** [batasariapp.com](https://batasariapp.com)
- **Web app (iPhone and computers):** [app.batasariapp.com](https://app.batasariapp.com)
- **Android:** [Batasari on Google Play](https://play.google.com/store/apps/details?id=com.batasari.app)

## Architecture

![How Batasari fits together](docs/code-map/chart-1-system.png)

- **The app** (`lib/`) is one Flutter code base: the Android app and the web app.
- **Supabase** is the database, the login and the photo storage. Its rules are in `supabase/*.sql`.
- **The server** (`backend/`) is Node.js on Vercel. It handles payments, places, bus/train/flight fares, the Dari support helper and emails.
- **The staff console** (`admin/`), **partner portal** (`partner/`) and **website** (`website/` → `marketing-site/`) talk to the same Supabase and server.

**The full code map,** with charts of the server file by file and the app feature by feature, where each feature lives, and how a change goes live: [docs/code-map/CODE_MAP.md](docs/code-map/CODE_MAP.md)

## Project folders

| Folder | What it is |
|---|---|
| `lib/` | The app: screens, services, widgets, models, theme |
| `backend/` | The server (Express on Vercel) |
| `supabase/` | Database tables, rules and functions, as SQL files run in order |
| `admin/` | Staff console |
| `partner/` | Partner portal for tour operators |
| `website/`, `marketing-site/` | batasariapp.com: sources and the built pages |
| `android/`, `web/` | The Android project and the web app's shell |
| `test/` | Automatic checks |
| `docs/` | Release notes and the code map |
