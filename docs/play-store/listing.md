# Batasari – Google Play listing

Everything to paste into Play Console. Images are in this folder.

## Main store listing

**App name** (30 max)
Batasari: A Way to Travel

(Batasari means a way to travel. Chosen by Lokesh on 7 Oct 2026; the closed test was sent for review the same day.)

**Short description** (80 max)
Find people to travel with across India, plan together and split the cost.

**Full description**
Batasari helps you find people to travel with – for a weekend trip, a pilgrimage, a bike ride or just a day out in your own city – and makes the trip easier once you're together.

FIND PEOPLE GOING YOUR WAY
• Post a trip: where you're starting from, where you're going, your dates and how many can join
• See trips leaving this weekend on Home and ask to join. The person who posted it decides who comes
• Connect: see travellers going the same way and who's online now, and connect with one person at a time – they accept or decline
• "Who can join" lets you keep a trip open to all, women only or men only

PLAN A DAY OUT IN YOUR CITY
• Roam the city, go shopping, catch a movie, try a food walk – with people nearby
• Pick where to meet and when, and split what you spend

SQUADS: CHAT, PLAN AND SPLIT COSTS
• Every accepted trip gets a squad with a group chat
• Add expenses and Batasari works out who owes whom in the fewest payments
• Pay back by UPI with the amount filled in – Batasari never holds your money

KNOW WHAT A TRIP WILL COST
• Plan a trip: pick train, bus, car or flight, add your own stay and food budget – see the total per person and for the group
• Train and flight fares are live, from the nearest station or airport; bus, car and local travel are clearly marked as estimates

EXPLORE PLACES ACROSS INDIA
• Search any place in India and see what's trending right now
• Destination guides with who's going, what's nearby and what it costs
• Nearby: real sights, food, stays, hospitals and police around you, with call and directions

SAFETY FIRST, ALWAYS FREE
• Call 112 in one tap, emergency contacts and Safe mode
• Clear scam warnings before you meet anyone new
• Get the Verified tick with a quick face check – no ID documents needed
• Only travellers with the Verified tick can join trips, post trips and chat
• Block or report anyone
• Your phone number is only shared after both of you agree

HELP WHEN YOU NEED IT
• Ask Dari, the in-app assistant, any time – and raise a support ticket for anything it can't solve

Batasari is free to use.

**App category:** Travel & Local
**Tags (Play's list, up to 5):** Travel & local, Meet new people, Social, Travel guide. Never Dating.
**Contact email:** support@batasariapp.com
**Website:** https://batasariapp.com
**Privacy policy:** https://batasariapp.com/privacy.html

**Graphics**
- App icon: `icon-512.png`
- Feature graphic: `feature-graphic.png` (its phone shows the current Home screen since 7 Oct 2026; the old one showed "Places to go")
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
- Users can share their location with other users: Yes ("Share my location" in a squad chat; from 1.0.6 also live location for the whole trip, and a private family link)
- Digital purchases: No (the Android app doesn't sell Premium)
- Violence, sexual content, profanity, drugs, gambling: No

**News app:** No. **Government app:** No. **Health app:** No. **Financial features:** No (Split costs only opens the user's UPI app; Batasari never holds money).

**Foreground service permissions (1.0.10):**
1.0.6 to 1.0.9 used location only while Batasari was open, with no foreground-service permissions, so Play asked for nothing. 1.0.10 carries on with the app closed (Lokesh, 20 Oct 2026: "I need background location"), which Android allows only with a notification on screen (a "location" foreground service), so Play asks for a declaration before any release, testing tracks included: App content → Foreground service permissions. Lokesh records the video with "Batasari Video", a second copy of the app that installs next to the Play one (flutter build apk --android-project-arg=videoCopy=true), so the closed-testing app isn't touched.
- Type: **Location**. Use case: the one about sharing location with others (if none fits, choose Other).
- Describe the feature: "Two features the traveller starts. 1) Live location for a trip: when a traveller chooses to share their live location in a trip's chat - with their squad, or with family through a private link - the app keeps sending where they are until the trip ends or they tap Stop sharing. 2) A day plan's stops: on the day of a plan the traveller made or joined (for example temple, lunch, zoo), the app checks on the phone when they reach each stop and ticks it, until the day's stops are done or they tap Stop for today. Only "reached" is sent, never the position. A notification shows the whole time in both."
- If the task is deferred or interrupted: "Live location: their squad or family would see an old position while the traveller is on the road, which defeats the safety purpose. Day plan: the phone is in a pocket while the traveller is out, so stops would not tick and the group would not know who has reached."
- Video link: an unlisted YouTube video (not Private - Google's reviewers must open it), about 45 seconds, recorded on the phone with "Batasari Video", signed in to the reviewer account, in the Demo squad - no real people's chats or phone numbers:
  1. Open the Demo squad's chat, tap the location button (beside the photo button), turn on "Live location for the squad".
  2. Pull down the notifications: "Sharing your live location" is there.
  3. Press Home, open another app for a few seconds, then come back: the live location bubble shows a fresh "updated" time.
  4. Tap Stop sharing, pull down the notifications: it's gone.
  5. On Home, the Today card of a day plan for today: "Following your day" is in the notifications. Press Home; it stays.
  6. Back in Batasari, tap Stop for today on the Today card: the notification goes away.
- No background location permission is asked for, so the separate "Location permissions" form isn't needed.

**Foreground service permissions (1.2.0): rider help.** Two more uses of the same location foreground service, so the declaration is updated before 1.2.0 goes to any track: App content → Foreground service permissions → Location → edit. The type and use case stay the same.
- Describe the feature (replaces the text above): "Four features the user starts. 1) Live location for a trip: when a traveller chooses to share their live location in a trip's chat - with their squad, or with family through a private link - the app keeps sending where they are until the trip ends or they tap Stop sharing. 2) A day plan's stops: on the day of a plan the traveller made or joined, the app checks on the phone when they reach each stop and ticks it, until the day's stops are done or they tap Stop for today. Only "reached" is sent, never the position. 3) Ride mode, for bikers who choose to help other riders: after the rider taps Start ride, the app sends where they are every few minutes, so that when a Verified rider within 10 km is stuck (out of petrol, a breakdown, an accident) they can be alerted. Nobody sees the position; only the latest is kept, and it is deleted when they tap Stop ride, or after 12 hours. 4) Asking for help: while a stuck rider's request is open, the app keeps their spot up to date for the one rider who is coming, until they tap I'm sorted. A notification shows the whole time in all four."
- If the task is deferred or interrupted (replaces the text above): "Live location: their squad or family would see an old position while the traveller is on the road, which defeats the safety purpose. Day plan: the phone is in a pocket while the traveller is out, so stops would not tick. Ride mode: the phone is in the rider's pocket while they ride, so a rider stuck nearby could not be matched with them - the alert would go to people who are no longer near, or to no one. Asking for help: the rider coming would ride to an old spot."
- Video: a second unlisted YouTube video, about 45 seconds, recorded with "Batasari Video" on the reviewer account:
  1. Open Bikers. Tap Start ride; on the "Help riders near you?" sheet tap Yes, start my ride.
  2. Pull down the notifications: "On a ride" is there. Press Home, open another app for a few seconds, come back.
  3. Tap Stop ride, pull down the notifications: it's gone.
  4. Tap Find help, then Petrol, then Ask riders near me. Pull down the notifications: "Asking riders near you for help" is there.
  5. Back in Batasari, tap I don't need help now: the notification goes away.

**Data deletion:**
- Users can request deletion: Yes – in the app (Profile → Privacy & Security → Delete my account) and on the web
- Web link: https://batasariapp.com/delete-account.html
- Everything is deleted within 7 days; nothing is kept (Razorpay keeps its own payment records, as payment companies must)

## Data safety form

**Does the app collect or share user data?** Yes.
**Is all data encrypted in transit?** Yes.
**Can users ask for their data to be deleted?** Yes - https://batasariapp.com/delete-account.html
**Can users delete some data without deleting the account? (optional)** No - that page only covers the whole account.
**Is any data shared with third parties?** No. (Razorpay processes payments and our support assistant is powered by an AI provider – both are service providers working for Batasari, which Play does not count as "sharing".)

Data collected (all "Collected", not "Shared"; not processed ephemerally). Names are Play's:

| Data type | Required? | Purposes |
|---|---|---|
| Name | Required | App functionality, Account management |
| Email address | Required | App functionality, Account management, Developer communications |
| User IDs | Required | App functionality, Account management |
| Phone number | Optional | App functionality (shared with a trip partner only after both agree) |
| Other info (date of birth - required; gender, home city, languages, occupation, bio) | Required | App functionality; Fraud prevention, security, and compliance (18+ check) |
| Precise location | Optional | App functionality (Nearby places, location shared in a squad chat; from 1.0.6 live location for a trip and the family link – only the latest position is kept, deleted when sharing stops; from 1.2.0 rider help – while on a ride, only the latest position, used to find riders within 10 km and deleted when the ride stops; a request's spot, seen only by the rider who comes and deleted a day after it ends) |
| Approximate location | Optional | App functionality |
| Photos | Optional | App functionality; Fraud prevention, security, and compliance (verification selfie) |
| Other in-app messages | Optional | App functionality; Fraud prevention, security, and compliance (reported chats; from 1.2.0 the rider help chat, kept 30 days) |
| Device or other IDs | Optional | App functionality (from 1.2.0: the phone's Firebase push token, so rider help alerts arrive - deleted on sign-out) |
| Other user-generated content (trips, posts, secret places, where you're going next, support tickets, app feedback) | Optional | App functionality, Analytics (app feedback) |
| Other actions (likes, join requests) | Optional | App functionality |
| App interactions (when the app was last open, for Online now in Connect - since 1.0.3) | Required | App functionality |
| Purchase history | Optional | App functionality (Premium), Account management |
| Other financial info (UPI ID, Split costs expenses) | Optional | App functionality |

Not collected: card or bank details (entered only on Razorpay's own page), videos, audio, files, calendar, contacts (emergency contacts stay on the phone and texts go through the phone's own SMS app), health, web browsing, app interactions, crash logs, advertising IDs, income, religion, caste. (Device or other IDs: collected from 1.2.0 - see the table.)

## Before going live – decisions for you

1. **Premium and Google Play Billing - decided 7 Oct 2026: (b).** The Android app doesn't sell Premium: no pay button and no link to pay elsewhere (lib/services/premium_link.dart). Premium bought on the website works in the app. To sell inside the app later: enrol in Google's alternative billing for India (Razorpay next to Google Play Billing) or use Google Play Billing.
2. **Closed testing:** new personal developer accounts must run a closed test with at least 12 testers for 14 days before they can publish to everyone.
