# Batasari

Batasari is a travel app for India that helps people find others going the same way, plan the trip together, split costs and travel safely. Batasari comes from the Telugu word for "wayfarer".

Live web app: https://app.batasariapp.com
Website: https://batasariapp.com

## Features

- **Find travel buddies:** post a trip or request to join one. Trips can be open to all, women only or men only.
- **Squads:** a private group for each trip, with chat, photos and live location.
- **Split costs:** works out who owes whom in the fewest payments, and opens UPI with the amount filled in.
- **Plan a trip:** per-person and group budgets for travel, stay, food and tickets, with live train fares and a day-by-day plan.
- **Compare travel:** live train and flight fares, and bus operators side by side.
- **Explore and Nearby:** guides for Telangana and Andhra Pradesh, and nearby places from OpenStreetMap.
- **Tour packages:** verified partner operators, paid through Razorpay.
- **Safety:** 18+ only, selfie verification, report and block, emergency contacts and one-tap 112.
- **Dari:** an in-app AI assistant for common questions.

## Tech stack

| Part | Technology |
|---|---|
| App (Android and web) | Flutter |
| Backend | Node.js and Express on Vercel |
| Database, auth, storage | Supabase (Postgres with row-level security) |
| Payments | Razorpay and Razorpay Route |
| Sign-in codes | Resend (email) and Twilio (SMS) |
| Maps and places | OpenStreetMap |

## Security

- Prices are worked out on the server, and every payment is checked against Razorpay's signature.
- Row-level security in Supabase decides what each user can see and change.
- Staff actions need an authenticator code.

## Author

Built by Lokesh Alla.
