# Batasari – Google Play listing

Everything to paste into Play Console. Images are in this folder.

## Main store listing

**App name** (30 max)
Batasari: Travel Companions

**Short description** (80 max)
Find people to travel with across India, plan together and split the cost.

**Full description**
Batasari helps you find people to travel with – for a weekend trip, a pilgrimage, a bike ride or just a day out in your own city – and makes the trip easier once you're together.

FIND PEOPLE GOING YOUR WAY
• Post a trip: where you're starting from, where you're going, your dates and how many can join
• Browse trips others have posted in Connect – filter by this weekend, day plans, or where you're going
• Ask to join. The person who posted it decides who comes
• "Who can join" lets you keep a trip open to all, women only or men only

PLAN A DAY OUT IN YOUR CITY
• Roam the city, go shopping, catch a movie, try a food walk – with people nearby
• Pick where to meet and when, and split what you spend

SQUADS: CHAT, PLAN AND SPLIT COSTS
• Every accepted trip gets a squad with a group chat
• Add expenses and Batasari works out who owes whom in the fewest payments
• Pay back by UPI with the amount filled in – Batasari never holds your money

KNOW WHAT A TRIP WILL COST
• Plan a trip: pick train, bus, car or flight, a stay, food and local travel – see the total per person and for the group
• Train and flight fares are live; everything else is clearly marked as an estimate

EXPLORE PLACES ACROSS INDIA
• Search any place in India and see what's trending right now
• Destination guides with who's going, what's nearby and what it costs
• Nearby: real sights, food, stays, hospitals and police around you, with call and directions

SAFETY FIRST, ALWAYS FREE
• Call 112 in one tap, emergency contacts and Safe mode
• Clear scam warnings before you meet anyone new
• Get the Verified tick with a selfie – no ID documents needed
• Only travellers with the Verified tick can join trips, post trips and chat
• Block or report anyone
• Your phone number is only shared after both of you agree

HELP WHEN YOU NEED IT
• Ask Dari, the in-app assistant, any time – and raise a support ticket for anything it can't solve

Batasari is free to use.

**App category:** Travel & Local
**Tags:** Travel, Social, Trip planner
**Contact email:** support@batasariapp.com
**Website:** https://batasariapp.com
**Privacy policy:** https://batasariapp.com/privacy.html

**Graphics**
- App icon: `icon-512.png`
- Feature graphic: `feature-graphic.png`
- Phone screenshots: `screenshot-1.png` … `screenshot-8.png` (in that order). 1–3 were replaced on 7 Oct 2026 with the current app (Home, Create, Plan a trip); the old ones showed "Places to go" and "Compare trip costs", which no longer exist

## App content (Policy section)

**Privacy policy:** https://batasariapp.com/privacy.html

**App access:** Some features need sign-in. Sign-in is by an emailed code, which reviewers can't receive, so give them the reviewer account:
- Username: reviewer@batasariapp.com
- Password: (the reviewer password – not written here; ask Claude where it's kept)
- Note for reviewers: "On the sign-in screen, tap 'Have a password? Sign in' and enter these details. This account has the Verified tick, so you can join trips and use chat. Accounts without the tick can only browse."
- The account was given the Verified tick on 7 Oct 2026 (needed since Verified to connect).

**Ads:** No, the app does not contain ads.

**Target audience:** 18 and over only. (Strangers meet in person – keep it adults only.)

**Content rating (IARC questionnaire):** Category "Social or communication". Answer honestly:
- Users can interact / exchange messages: Yes
- Users can share their location with other users: No (location is only used to show places near you)
- Digital purchases: Yes (Premium)
- Violence, sexual content, profanity, drugs, gambling: No

**News app:** No. **Government app:** No. **Health app:** No. **Financial features:** No (Split costs only opens the user's UPI app; Batasari never holds money).

**Data deletion:**
- Users can request deletion: Yes – in the app (Profile → Privacy & Security → Delete my account) and on the web
- Web link: https://batasariapp.com/delete-account.html
- Everything is deleted within 7 days; nothing is kept (Razorpay keeps its own payment records, as payment companies must)

## Data safety form

**Does the app collect or share user data?** Yes.
**Is all data encrypted in transit?** Yes.
**Can users ask for their data to be deleted?** Yes.
**Is any data shared with third parties?** No. (Razorpay processes payments and our support assistant is powered by an AI provider – both are service providers working for Batasari, which Play does not count as "sharing".)

Data collected (all "Collected", not "Shared"; processed, not ephemeral unless noted):

| Data type | Required? | Why |
|---|---|---|
| Name | Required | App functionality, account management |
| Email address | Required | Account management (sign-in), communications (support replies) |
| Phone number | Optional | App functionality (shared with a trip partner only after both agree) |
| User IDs | Required | App functionality, account management |
| Other info: date of birth | Required | App functionality (confirms users are 18+; only age is shown) |
| Other info (gender, home city, languages, occupation, bio) | Optional | App functionality (your profile) |
| Precise location | Optional | App functionality (Nearby places) |
| Approximate location | Optional | App functionality (places near you) |
| Photos | Optional | App functionality (profile photo, posts, verification selfie) |
| In-app messages | Optional | App functionality (squad and one-to-one chat) |
| Other user-generated content (trips, posts, support tickets, app feedback) | Optional | App functionality, customer support, analytics (feedback) |
| Purchase history | Optional | App functionality (Premium), account management |
| Other financial info (UPI ID for Split costs) | Optional | App functionality |

Not collected: card or bank details (entered only on Razorpay's own page), contacts, calendar, health, web browsing, advertising ID, income, religion, caste.

## Before going live – decisions for you

1. **Premium and Google Play Billing - decided 7 Oct 2026: (b).** The Android app doesn't sell Premium: no pay button and no link to pay elsewhere (lib/services/premium_link.dart). Premium bought on the website works in the app. To sell inside the app later: enrol in Google's alternative billing for India (Razorpay next to Google Play Billing) or use Google Play Billing.
2. **Closed testing:** new personal developer accounts must run a closed test with at least 12 testers for 14 days before they can publish to everyone.
