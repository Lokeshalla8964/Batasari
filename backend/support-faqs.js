// ============================================================
// FREQUENTLY ASKED QUESTIONS
// ============================================================
//
// What Laddu, the support assistant, knows - and, while the model is
// unfunded, everything it can answer. One file feeds three things:
//
//   - the suggestion chips in the app's chat (entries with chip: true)
//   - the answer to any message, matched by keyword (faqMatch)
//   - the facts folded into the model's prompt, for the day it is on
//
// Matching by keyword is what makes this work without the model. The
// old version answered only a chip's exact wording, so "how much is
// premium" - the same question, typed - went to a model with no
// credit and came back "unavailable". Now each answer lists the words
// people actually use for it, and a typed question is scored against
// every entry.
//
// A keyword is either a phrase ("join request") or a list of words that
// must all appear, in any order (["cancel", "ticket"]). Lists and
// multi-word phrases outweigh single words, so "cancel my bus ticket"
// lands on cancellations rather than on buses.
//
// Every answer describes the app as it is. Where a number appears,
// this is where it came from:
//
//   Rs 9 intro / Rs 29        backend/pricing.js MEMBERSHIP_*
//   1 or 3 months             backend/pricing.js MEMBERSHIP_PLANS
//   5 open join requests      enforce_free_request_limit (database)
//   squads 15 / 100           create_group_screen.dart, squad limits
//   support 24h / 4h          set_ticket_sla (database)
//   phone number rule         get_accepted_companion_contact()
//   guides: up to 3 days,     backend/guides.js MAX_DAYS, THREE_DAY_OFF*,
//     Rs 50 / 100 off 3 days,   MAX_TIP, START_HOUR, freeCancelUntil
//     tip up to Rs 5,000, 24h
//
// If one of those changes, this file is wrong until it is changed too.

const FAQS = [
  {
    id: "find-companions",
    chip: true,
    question: "How do I find people going the same way?",
    answer:
      "In Connect, type where you're going: you'll see the travellers " +
      "heading there, with a green dot on anyone online now. Tap Connect " +
      "on someone - once they accept, they're in your connections. Trips " +
      "people have posted are on Home under This weekend (Friday to " +
      "Sunday) and Upcoming trips (See all shows " +
      "every one), on each destination's page and in Explore's \"Leaving " +
      "soon\" row: open one and tap Request to Join, and once the " +
      "organiser accepts you're in a squad together with a group chat " +
      "and a cost split.",
    keywords: [
      "find people", "travel buddy", "travel buddies", "companion",
      "companions", "travel partner", "find travellers", "find travelers",
      "same way", "going the same", "people going", "who is going",
      "whos going", "travel with someone", "travel together", "solo",
      "alone", "connect", "strangers", "meet people", "new people",
    ],
  },
  {
    id: "connections",
    question: "How do connections work?",
    answer:
      "Tap Connect on a traveller - in Connect or on their profile - and " +
      "they can accept or decline. Once they accept, you're connected: " +
      "Connect -> My connections shows everyone you're connected with " +
      "and how many, and Requests shows who's asked you and who you're " +
      "waiting on. Once you're connected, you can message each other " +
      "one to one - free; nobody gets a private message from someone they " +
      "didn't accept. Add \"Where are you going next?\" in Connect so " +
      "travellers going the same way can find you - only the place and " +
      "dates, never where you are. Only travellers with the Verified tick " +
      "can connect, and you can remove a connection at any time. Women, " +
      "and people who chose Prefer not to say, can keep to their own group " +
      "in Connect: then only that group sees them there, can ask to " +
      "connect with them or sees when they're online.",
    keywords: [
      "connection", "connections", "connect request", "connection request",
      "my connections", "accept", "decline", "how many connected",
      "online", "online now", "going next", "heading", "remove connection",
      "message someone", "private message", "direct message", "dm",
      "one to one", "message the organiser", "message the organizer",
      ["message", "traveller"], ["message", "traveler"], ["message", "free"],
    ],
  },
  {
    // Connect's Nearby (20 Dec 2026): free, Verified, only when turned
    // on - see supabase/connect_nearby.sql. Home -> Nearby (places) is
    // the "nearby" answer below.
    id: "connect-nearby",
    question: "How do I see travellers near me?",
    answer:
      "In Connect, tap Nearby, then Turn on Nearby (on Android it comes " +
      "with the next app update). You'll see Verified travellers within " +
      "10 km who turned it on too, nearest first, with about how far away " +
      "they are, such as 3 km - never their exact spot or a map, and " +
      "they see the same about you. It's free. Your rough location is " +
      "deleted 24 hours after you last open Nearby, or at once when you " +
      "tap Turn off.",
    keywords: [
      "travellers near me", "travelers near me", "people near me",
      "travellers nearby", "travelers nearby", "people nearby",
      "nearby travellers", "nearby travelers", "who is near", "whos near",
      "turn on nearby", "turn off nearby",
      ["traveller", "near"], ["traveler", "near"], ["people", "near"],
      ["traveller", "nearby"], ["traveler", "nearby"], ["people", "nearby"],
      ["connect", "nearby"], ["connect", "near"],
    ],
  },
  {
    id: "day-plans",
    chip: true,
    question: "Can I find people for a day out in my city?",
    answer:
      "Yes. Create -> Plan a day out: pick what you're doing - roam the " +
      "city, shopping, a movie, a food walk and more - where to meet and " +
      "when. People nearby can ask to join; once you accept them you're " +
      "in a squad to chat and split what you spend. On Home, This " +
      "weekend -> See all shows what others have planned: tap Day plans " +
      "there, or This weekend for trips leaving soon. Meet in a busy " +
      "public place.",
    keywords: [
      "day out", "day plan", "day plans", "hangout", "hang out", "movie",
      "movies", "shopping", "roam", "roaming", "food walk", "cafe",
      "go out", "outing", "this weekend", "weekend plan", "weekend plans",
      "strangers", ["city", "people"], ["city", "join"], ["city", "today"],
    ],
  },
  {
    id: "join-trip",
    question: "How do I join someone's trip?",
    answer:
      "Open the trip - from Home's This weekend, Explore or a " +
      "destination's page - " +
      "and tap Request to Join. The person who posted it decides. When " +
      "they accept, you're added to the trip's squad to chat, plan and " +
      "split costs. Women are first asked to add an emergency contact " +
      "and turn on Safe Mode - it takes a minute. You can see your " +
      "requests in My trips on the home " +
      "screen. Free accounts can have 5 open requests at a time; " +
      "Premium has no limit.",
    keywords: [
      "join a trip", "join trip", "join someone", "join their trip",
      "request to join", "join request", "my request", "requests",
      "accepted", "accept my request", "pending", "declined",
      ["join", "trip"],
    ],
  },
  {
    id: "post-trip",
    chip: true,
    question: "How do I post my own trip?",
    answer:
      "Tap Create at the bottom, then Post a trip - or open a " +
      "destination and tap \"Post a trip to...\". Add where you're " +
      "starting from, the dates and how many spots are open. People " +
      "heading the same way can then ask to join, and you choose who " +
      "comes. Women are first asked to add an emergency contact and turn " +
      "on Safe Mode - it takes a minute.",
    keywords: [
      "post a trip", "post trip", "post my trip", "create a trip",
      "create trip", "add a trip", "add trip", "my own trip", "host",
      "organise", "organize", "organiser", "organizer",
      ["post", "trip"], ["create", "trip"],
    ],
  },
  {
    id: "my-trips",
    question: "Where can I see my trips?",
    answer:
      "Home -> My trips shows the trips you've posted and the ones " +
      "you've asked to join, with whether each request is pending or " +
      "accepted. A trip leaves Home and the trip lists the day after " +
      "its date; yours stay in My trips, under Past. Your squads are in " +
      "the Chat tab.",
    keywords: [
      "my trips", "my trip", "trips i posted", "my bookings",
      "my booking", "where are my", "see my trip", "upcoming trip",
      "past trips", "trip history", "trip disappeared", "trip gone",
      "trip missing", "old trip", "expired trip",
      ["trip", "disappeared"], ["trip", "gone"], ["trip", "missing"],
    ],
  },
  {
    id: "squads",
    chip: true,
    question: "What is a squad?",
    answer:
      "A squad is a private group for one trip: a group chat, the plan " +
      "and a shared expense list. Start one from Create -> Start a " +
      "squad, or from the Chat tab. Friends join with the squad's code " +
      "(Chat -> Join with code). When you accept someone onto a trip " +
      "you posted, they join its squad automatically. A squad holds up " +
      "to 15 people, or 100 with Premium.",
    keywords: [
      "squad", "squads", "group", "groups", "group chat", "invite",
      "invite code", "join code", "join with code", "add friends",
      "add my friends", "friends",
    ],
  },
  {
    id: "split-costs",
    chip: true,
    question: "How do I split costs with my squad?",
    answer:
      "Open the squad, then Split costs -> Add expense: what it was, " +
      "how much, and who paid. Batasari works out who owes whom in the " +
      "fewest payments, and Pay by UPI opens your UPI app with the " +
      "amount filled in. Add your UPI ID once so friends can pay you " +
      "back. Batasari never holds the money.",
    keywords: [
      "split", "splitting", "expense", "expenses", "settle", "settle up",
      "who owes", "owe", "owes", "upi", "pay back", "share cost",
      "share the cost", "bill", "bills", "gpay", "phonepe", "paytm",
      "split money", ["split", "money"], ["split", "friends"],
    ],
  },
  {
    id: "pay-organiser",
    question: "How do I pay the trip organiser?",
    answer:
      "Once your request is accepted, open the trip. If the organiser is " +
      "verified and has added a UPI ID, Pay by UPI sends your share " +
      "straight from your own UPI app. Batasari never holds the money, " +
      "so only pay someone you trust and only what you agreed - money " +
      "lost to a scam can't be recovered. For costs during the trip, " +
      "use the squad's Split costs.",
    keywords: [
      "pay organiser", "pay organizer", "pay the organiser",
      "pay the organizer", "pay host", ["pay", "organiser"],
      ["pay", "organizer"], ["pay", "host"], ["pay", "share"],
      ["pay", "trip"], ["send", "money", "organiser"],
    ],
  },
  {
    id: "premium",
    chip: true,
    question: "What does Batasari Premium include?",
    answer:
      "Premium gets your support questions answered first - within " +
      "4 hours instead of 24 - removes the limit of 5 open join " +
      "requests, lets your " +
      "squads grow past 15 people to 100, checks your face for the " +
      "Verified tick automatically - usually within a minute, the same " +
      "full check - has me raise a support " +
      "ticket for you automatically when I can't solve something, " +
      "and shows a Premium badge in your squads. Get it from " +
      "Profile -> Batasari Premium. " +
      "Safety features, messages with your connections, squad chat and " +
      "splitting costs stay free for everyone.",
    keywords: [
      "premium", "membership", "member", "subscription", "subscribe",
      "upgrade", "benefits", "perks", "features", "pro",
      ["premium", "include"], ["premium", "get"], ["premium", "why"],
    ],
  },
  {
    id: "premium-price",
    question: "How much does Premium cost?",
    answer:
      "Right now, for early members: 1 month is Rs 9 and 3 months is " +
      "Rs 24 (Rs 27 with 10% off). After the founding price ends: 1 " +
      "month is Rs 29 and 3 months is Rs 78 (Rs 87 with 10% off). " +
      "Nothing in the app requires Premium to travel or to stay safe.",
    keywords: [
      "premium price", "premium cost", "price of premium",
      "cost of premium", "9 rupees", "rs 9", "29", "24", "78",
      ["premium", "cost"], ["premium", "price"], ["premium", "how much"],
      ["premium", "rupees"], ["premium", "rs"], ["premium", "pay"],
      ["membership", "cost"], ["membership", "price"],
      ["3", "months"], ["three", "months"], ["1", "month"],
    ],
  },
  {
    // supabase/verified_free_month.sql (live 11 Dec 2026) and the
    // website's free-premium.html. A friend's code is 14 days, not 5.
    id: "free-premium",
    question: "Can I get Premium free?",
    answer:
      "Yes. Get verified: when your face check is approved, you get 1 " +
      "month of Premium free, once. New to Batasari? Follow @batasariapp " +
      "on Instagram and send us PREMIUM with your Batasari ID for a code " +
      "for a month more. A friend's Batasari ID, typed in Profile -> " +
      "Have a code?, gives a new account 14 days, and the friend who " +
      "shared it gets 15 days when you get verified. Free days are added " +
      "to any Premium you already have. All the rules: " +
      "batasariapp.com/free-premium.html",
    keywords: [
      "free premium", "premium free", "premium for free", "for free",
      "free month", "free trial", "trial", "referral", "refer",
      "referral code", "invite code", "friend code", "friend's code",
      "promo code", "coupon", "have a code", "invite friends",
      ["free", "premium"], ["free", "month"], ["invite", "friend"],
      ["premium", "code"], ["verified", "free"], ["verify", "free"],
    ],
  },
  {
    id: "premium-renew",
    question: "Does Premium renew automatically?",
    answer:
      "No. You pay once for 1 or 3 months and it simply ends when that " +
      "time is up - nothing is charged again unless you choose to " +
      "renew. You get 2 extra days after it ends to renew without " +
      "losing anything; after that the account goes back to free. " +
      "Your squads, chats and trips stay; only the Premium extras " +
      "stop. Renewing early adds to the time you have left.",
    keywords: [
      "renew", "renewal", "auto renew", "autopay", "auto pay",
      "auto debit", "cancel premium", "stop premium", "unsubscribe",
      "expire", "expires", "expiry", "charged again",
      ["cancel", "premium"], ["cancel", "membership"],
      ["cancel", "subscription"],
    ],
  },
  {
    id: "refund",
    question: "Can I get a refund?",
    ticket: "Payment Issue",
    answer:
      "For Premium: if you haven't used any Premium benefit, ask within " +
      "24 hours of paying for a full refund - after that, or once a " +
      "benefit is used, that period isn't refundable. Raise a ticket in " +
      "Help & Support with your payment reference; approved refunds " +
      "reach your bank or UPI in 5-7 working days. If a payment failed " +
      "but money was taken, the bank usually returns it within a week. " +
      "Tickets booked on other sites are refunded by those sites.",
    keywords: [
      "refund", "refunds", "money back", "return money", "return my money",
      "get a refund", "get refund",
      ["refund", "premium"], ["refund", "membership"],
      ["want", "money", "back"],
    ],
  },
  {
    id: "payment-failed",
    question: "My payment failed but money was deducted",
    ticket: "Payment Issue",
    answer:
      "Sorry about that. If money left your account but the payment " +
      "shows as failed, the bank normally returns it on its own within " +
      "about a week. If you paid for Premium and it hasn't turned on, " +
      "our team will check it - include the date and the amount.",
    keywords: [
      "payment failed", "payment fail", "payment not", "money deducted",
      "deducted", "amount deducted", "debited", "charged twice",
      "double charged", "payment issue", "payment problem",
      "transaction failed",
      "not activated", ["paid", "not"], ["payment", "pending"],
    ],
  },
  {
    id: "bookings",
    chip: true,
    question: "Can I book buses, trains or flights here?",
    answer:
      "Batasari compares - it doesn't sell tickets. Train and flight " +
      "fares are live, and tapping one opens the site that sells it. " +
      "For buses, Batasari shows the sites that run that route - " +
      "TGSRTC, APSRTC, redBus, NueGo, FlixBus and more - side by side " +
      "so you can pick. The booking, payment and ticket are with that " +
      "site.",
    keywords: [
      "book", "booking", "ticket", "tickets", "bus", "buses", "train",
      "trains", "flight", "flights", "irctc", "redbus", "abhibus",
      "tgsrtc", "apsrtc", "rtc", "nuego", "flixbus", "reserve", "seat",
      "seats", "transport",
    ],
  },
  {
    id: "cancel-booking",
    question: "How do I cancel a ticket or get my ticket refunded?",
    answer:
      "Tickets are booked on the site you chose - IRCTC, redBus, " +
      "TGSRTC and so on - so cancelling and refunds happen there: use " +
      "that site or app, or the confirmation email they sent you. " +
      "Batasari can't cancel them because it never held the booking.",
    keywords: [
      "cancellation", "cancel my booking", "cancel booking",
      "cancel ticket", "ticket refund",
      ["cancel", "ticket"], ["cancel", "booking"], ["cancel", "bus"],
      ["cancel", "train"], ["cancel", "flight"], ["refund", "ticket"],
      ["refund", "booking"], ["refund", "bus"], ["refund", "train"],
    ],
  },
  {
    id: "local-guides",
    question: "Can I book a local guide?",
    answer:
      "Local guides show in Explore -> Local guides once our team has " +
      "checked and approved them, with their documents. If you don't see " +
      "that section, no guide is live yet. To book, open a guide and pick " +
      "half a day (morning or " +
      "afternoon) or 1, 2 or 3 days in a row, then the first day and how " +
      "many are in your group, and pay in the app. The price is for your " +
      "whole group. A 3-day booking costs up to ₹50 less (up to ₹100 for " +
      "Premium members), and Premium members pay 2% less on every guide. " +
      "You can add a tip, up to ₹5,000 - all of it goes to the guide. The " +
      "guide's full name and phone number appear once you've paid, and " +
      "your bookings are in Profile -> Guide Bookings.",
    keywords: [
      "local guide", "local guides", "book a guide", "hire a guide",
      "guide booking", "guide bookings", "tour guide", "trek guide",
      "trekking guide", "guided trek", "guided treks",
      ["book", "guide"], ["hire", "guide"], ["guide", "price"],
      ["guide", "cost"], ["guide", "days"], ["guide", "tip"],
    ],
  },
  {
    id: "guide-cancel",
    question: "How do I cancel a guide booking?",
    ticket: "Payment Issue",
    answer:
      "Profile -> Guide Bookings, open the booking and tap Cancel booking. " +
      "Up to 24 hours before the start (8 AM for a morning or a full day, " +
      "2 PM for an afternoon) you get everything back, tip included, to " +
      "the way you paid. After that it can't be refunded - call the guide " +
      "if your plans change. If the guide cancels, you get everything " +
      "back. If the guide doesn't come, raise a ticket in Help & Support " +
      "straight away.",
    keywords: [
      "cancel guide", "guide refund", "guide cancelled", "guide didnt come",
      "guide booking", "guide bookings",
      "guide did not come", "guide not come", "guide no show",
      ["cancel", "guide"], ["refund", "guide"], ["guide", "cancelled"],
      ["guide", "didnt", "come"], ["guide", "not", "come"],
    ],
  },
  {
    id: "fares-live",
    question: "Are the prices shown real?",
    answer:
      "Train and flight fares come live and are marked LIVE. Bus and " +
      "driving figures in Plan a trip are typical estimates, marked " +
      "ESTIMATE - good for planning, not a quote. Stay and food are " +
      "your own budget. Batasari never shows made-up bus fares; it " +
      "links you to the sites that sell them.",
    keywords: [
      "real price", "real prices", "live price", "live fare", "fares",
      "fare", "accurate", "estimate", "estimates", "correct price",
      "prices real", "dummy", ["price", "real"], ["price", "fake"],
      ["price", "wrong"], ["prices", "wrong"],
    ],
  },
  {
    id: "compare-costs",
    chip: true,
    question: "How do I work out what a trip will cost?",
    answer:
      "Home or Create -> Plan a trip, or tap a place on Home. Pick " +
      "where from, where to, the dates and who's going - solo, a " +
      "couple, friends or anyone - then tap Budget, Comfort or Premium, " +
      "or choose travel, stay, food and the places you'll visit " +
      "yourself. It shows what each person pays and the total for the " +
      "group: your own ticket and food, and your share of what's " +
      "shared, like a room or a car. Posted, the trip works out each " +
      "person's share again as people join. Post it, start a squad " +
      "from it, share it as a picture or save it for later.",
    keywords: [
      "budget", "trip cost", "cost of trip", "cost of a trip",
      "how much will", "estimate cost", "compare", "compare costs",
      "planner", "plan my trip", "plan a trip", "itinerary", "cheapest",
      "cheap", "expensive", "calculate", ["trip", "cost"],
      ["trip", "how much"], "trip plan", "save plan", "saved plan",
      "share plan", ["plan", "save"], ["plan", "saved"],
      ["plan", "share"], ["plan", "send"],
    ],
  },
  {
    id: "nearby",
    question: "How does Nearby work?",
    answer:
      "Home -> Nearby shows real places around you - sights, food, " +
      "stays, and hospitals and police under Emergency - from " +
      "OpenStreetMap, with call and directions buttons. Allow location " +
      "when asked. Every destination's page has the same list for that " +
      "place.",
    keywords: [
      "near me", "nearby", "near by", "around me", "restaurants",
      "restaurant", "food", "places near", "location", "gps", "map",
      "directions", "hospital", "hospitals", "petrol", "atm",
    ],
  },
  {
    id: "stays",
    question: "Can I book hotels?",
    answer:
      "Not inside Batasari yet. Plan a trip gives typical stay " +
      "prices per person, and Nearby -> Stays lists real hotels and " +
      "guest houses around a place, with their phone numbers where " +
      "known. Book with them directly or on your usual hotel site.",
    keywords: [
      "hotel", "hotels", "stay", "stays", "room", "rooms",
      "accommodation", "lodge", "resort", "hostel", "homestay",
      "book hotel", "oyo", ["book", "hotel"], ["book", "room"],
      ["book", "stay"],
    ],
  },
  {
    id: "phone-privacy",
    question: "Can other travellers see my phone number?",
    answer:
      "No. A number is only shared once both people have agreed - that " +
      "is, after a request to join a trip has been accepted. Anyone " +
      "just browsing trips cannot see it, and nor can someone whose " +
      "request you have not accepted.",
    keywords: [
      "phone number", "my number", "mobile number", "contact number",
      "privacy", "private", "see my number", "personal details",
      "who can see", "data", ["see", "number"], ["share", "number"],
    ],
  },
  {
    id: "chat-privacy",
    question: "Can Batasari read my chats?",
    answer:
      "Chats are private to the people in them and monitored for safety. " +
      "Our team can read a chat only when someone in it reports another " +
      "member from the chat, to look into that report - and every such " +
      "review is recorded. To report someone, open the squad's member " +
      "list and tap ⋮ -> Report.",
    keywords: [
      "read my chat", "read my chats", "read my messages",
      "read our chat", "chat private", "chats private", "private chat",
      "monitored", "monitor", "monitoring", "chat privacy",
      "see my messages", "see my chat", "see our chat",
      ["read", "chat"], ["see", "chat"], ["read", "messages"],
      ["see", "messages"], ["chat", "monitored"],
    ],
  },
  {
    id: "secret-places",
    question: "How do I share a secret place?",
    answer:
      "Open Nearby on Home, go to Secret places and tap Share a secret " +
      "place while you are there: add a photo you took, its name, a few " +
      "words, and tick any risks (deep water, steep edges...). Travellers " +
      "nearby see it straight away. Share only public places - never " +
      "someone's home or private land - and no phone numbers or links. " +
      "If a place looks fake or unsafe, open it and tap Report.",
    keywords: [
      "secret place", "secret places", "hidden place", "hidden places",
      "hidden gem", "hidden gems", "share a place", "add a place",
      "share place", "unknown place", "local place", "local spot",
      ["share", "secret"], ["add", "secret"], ["secret", "place"],
      ["hidden", "place"], ["share", "place"],
    ],
  },
  {
    id: "share-location",
    question: "How do I share my location with my squad?",
    answer:
      "In your trip's chat, tap the location button. Live location for " +
      "the squad lets them see where you are as you move, until the trip " +
      "ends - switch it off, or tap Stop sharing, any time. Send my " +
      "location once sends a single pin instead. With Safe Mode on there's " +
      "also Family link, a private link for your emergency contacts. " +
      "Batasari never shares your location anywhere else; Nearby uses it " +
      "only to find places around you.",
    keywords: [
      "share location", "share my location", "send location",
      "live location", "send my location", "stop sharing",
      ["share", "location"], ["send", "location"], ["stop", "location"],
    ],
  },
  {
    id: "family-link",
    question: "How do I share my location with my family?",
    ticket: "Safety",
    answer:
      "Turn on Safe Mode (Home -> Safety -> Safe mode), then in your " +
      "trip's chat tap the location button and switch on Family link. " +
      "Your messages app opens with a private link for your emergency " +
      "contacts: they see your first name, the trip and where you are - " +
      "no app or sign-in needed - until the trip ends or you switch it " +
      "off. It's separate from your squad, who never see it.",
    keywords: [
      "family link", "my family", "share with family", "parents",
      "with family", "with my family", "with parents", "with my parents",
      "tracking link", "track me", ["family", "location"],
      ["parents", "location"], ["family", "link"], ["family", "where"],
      ["share", "family"], ["share", "parents"],
    ],
  },
  {
    id: "safe-mode",
    question: "What is Safe Mode?",
    ticket: "Safety",
    answer:
      "Safe Mode is in Home -> Safety -> Safe mode. With it on, the " +
      "location button in your trip's chat has Family link - a private " +
      "live link for your emergency contacts, only if you send it. The " +
      "same screen has SOS: call 112, or message your emergency contacts " +
      "where you are. Add contacts in Home -> Safety -> Emergency " +
      "contacts; they stay on your phone. Women keep Safe Mode on and an " +
      "emergency contact to post or join a trip, and can switch it off " +
      "during the trip.",
    keywords: [
      "safe mode", "safemode", "emergency contact", "emergency contacts",
      ["safe", "mode"], ["add", "emergency"],
    ],
  },
  {
    id: "women-before-trip",
    question: "Why do I need an emergency contact and Safe Mode to post a trip?",
    ticket: "Safety",
    answer:
      "For their safety, women travelling with Batasari keep an " +
      "emergency contact and Safe Mode on before posting or joining a " +
      "trip, or starting a squad. Batasari asks the first time it's " +
      "needed and it takes a minute. Your contacts stay on your phone, and " +
      "you can switch Safe Mode off during your trip.",
    keywords: [
      "before your trip", ["emergency", "contact", "post"],
      ["emergency", "contact", "join"], ["emergency", "contact", "trip"],
      ["need", "emergency", "contact"], ["why", "emergency", "contact"],
      ["safe", "mode", "post"], ["safe", "mode", "join"],
      ["safe", "mode", "trip"], ["need", "safe", "mode"],
      ["why", "safe", "mode"],
    ],
  },
  {
    id: "conduct-note",
    question: "Why did I see a note about travelling with women?",
    answer:
      "When a trip's chat has women travellers, men see a short note once " +
      "in that chat: keep it friendly and respectful - no rude or personal " +
      "comments, no unwanted messages or photos, no asking for numbers, " +
      "and if someone says no, respect it. Tapping I understand is noted. " +
      "Disrespect can get an account suspended.",
    keywords: [
      "travelling with women", "traveling with women", ["note", "women"],
      ["respect", "women"], ["message", "about", "women"],
    ],
  },
  {
    id: "safety",
    chip: true,
    question: "What safety features are there?",
    ticket: "Safety",
    answer:
      "If you're in danger right now, call 112. Home -> Safety has your " +
      "emergency contacts and Safe mode, with SOS: call 112, or message " +
      "your emergency contacts where you are. In a trip's chat you can " +
      "share your live location with your squad and, with Safe Mode on, " +
      "a private Family link with your emergency contacts. Nearby " +
      "-> Emergency lists the closest hospitals and police. You can " +
      "report or block anyone from the ⋮ menu - reports go to our team " +
      "as urgent and are looked at within 30 minutes. All of it is free.",
    keywords: [
      "safety", "safe", "emergency", "sos", "112", "police", "danger",
      "unsafe", "harass", "harassment", "harassing", "women", "girls",
      "threat", "threatening", "stalking", "help me",
    ],
  },
  {
    id: "report-block",
    question: "How do I report or block someone?",
    ticket: "Safety",
    answer:
      "Tap the ⋮ menu on their trip, join request, post, or in a squad's " +
      "member list, then Report or Block. Blocking hides them from you " +
      "and stops them contacting you; a report goes to our team as " +
      "urgent. Unblock anyone from Profile -> Privacy & Security -> " +
      "Blocked people. If you feel unsafe, call 112.",
    keywords: [
      "report", "block", "unblock", "blocked", "spam", "fake profile",
      "fake account", ["report", "post"], ["report", "person"],
      ["report", "user"], ["block", "someone"], ["block", "person"],
    ],
  },
  {
    id: "scams",
    chip: true,
    question: "How do I stay safe from scams?",
    ticket: "Safety",
    answer:
      "Never pay a stranger in advance to \"book\" a trip, a seat or a " +
      "hotel for you, and never share an OTP, your UPI PIN or bank " +
      "details - Batasari will never ask for them. Pay your own share " +
      "only after you've met, and only through Split costs in your " +
      "squad. Meet first in a public place, and tell someone at home " +
      "your plan. If anyone asks for money or pushes you to move to " +
      "another app, report them from the ⋮ menu on their trip, request, " +
      "post or in the squad's member list - our team treats it as " +
      "urgent.",
    keywords: [
      "scam", "scams", "scammer", "fraud", "fake", "cheat", "cheated",
      "cheating", "suspicious", "trust", "advance", "advance payment",
      "otp", "upi pin", "asking money", "asked money", "asking for money",
      "send money", ["ask", "money"], ["asking", "money"],
      ["asked", "money"], ["pay", "advance"],
    ],
  },
  {
    id: "posts",
    question: "How do I post, edit or delete a travel post?",
    answer:
      "Home -> Post opens Travel Humour. Tap + to share a photo or a " +
      "meme. On your own post, the menu (the three dots) has Edit " +
      "caption and Delete post.",
    keywords: [
      "post a photo", "photo", "photos", "pic", "pics", "meme", "memes",
      "humour", "humor", "travel post", "my post", "edit post",
      "delete post", "caption", "feed", "reel", "reels",
      ["delete", "post"], ["edit", "post"],
    ],
  },
  {
    id: "instagram",
    question: "Can I share my trip on Instagram?",
    answer:
      "Yes. In a squad, open Trip recap to make a card of your trip " +
      "and share it straight to your Instagram story. Plan a trip " +
      "shares your plan as a picture too. Trips and posts also have a " +
      "share button for WhatsApp and anything else on your phone.",
    keywords: [
      "instagram", "insta", "story", "stories", "share", "whatsapp",
      "recap", "facebook", "snapchat",
    ],
  },
  {
    id: "bikers",
    question: "What is Bikers?",
    answer:
      "Bikers is for riders. Home -> Bikers shows the rides people " +
      "have posted (Create -> Post a ride finds riders for yours), " +
      "riding clubs, and Garages: repair and puncture shops and petrol " +
      "pumps near you, with call and directions. Joining a ride works " +
      "like any trip: request, get accepted, ride together. At the top " +
      "are Start ride and Find help, for when a ride goes wrong.",
    keywords: [
      "bike", "bikes", "biker", "bikers", "ride", "rides", "riding",
      "rider", "riders", "motorcycle", "bullet", "royal enfield",
      "road trip", "garages", "garage",
    ],
  },
  {
    id: "find_help",
    question: "How does Find help work for bikers?",
    answer:
      "Stuck on a ride? Bikers -> Find help: pick Petrol, Repair or " +
      "Trouble to see the petrol pumps, repair shops, or police and " +
      "hospitals near you, with call and directions - Trouble puts " +
      "Call 112 and your emergency contacts first. You can also ask " +
      "riders near you: Verified riders within 10 km who chose to help " +
      "others get an alert, and the first to say yes comes. Only they " +
      "see your spot, first name and photo, and you chat in the app - " +
      "no phone numbers are shared. To be one of those riders, tap " +
      "Start ride on the Bikers tab: nobody sees where you are, and it " +
      "stops when you tap Stop ride, or after 12 hours. Asking needs " +
      "the Verified tick. If you're hurt or unsafe, call 112 first.",
    keywords: [
      "stuck", "petrol", "fuel", "puncture", "breakdown", "broke down",
      "repair", "mechanic", "find help", "start ride", "ride mode",
      "help other riders", "accident", "out of petrol", "tyre",
    ],
  },
  {
    id: "account",
    question: "How do I sign in or change my profile?",
    answer:
      "Sign in with your email or mobile number - you're sent a " +
      "6-digit code, no password needed. Profile -> Edit Profile " +
      "changes your name, photo and details.",
    keywords: [
      "sign in", "signin", "login", "log in", "sign up", "signup",
      "register", "account",
      "profile", "edit profile", "change name", "profile photo",
      ["change", "name"], ["edit", "name"], ["change", "photo"],
      "update profile",
      "profile picture", "password", "logout", "log out", "sign out",
    ],
  },
  {
    id: "login-code",
    question: "I'm not getting the sign-in code",
    ticket: "Account Issue",
    answer:
      "Codes can take a minute. For email, check Spam and Promotions and " +
      "that the address is spelt right. For phone, check the 10-digit " +
      "number and your signal - if texts still don't come, sign in with " +
      "your email instead. Always use the newest code. Still stuck? " +
      "Write to support@batasariapp.com or batasariapp.com/contact.html.",
    keywords: [
      "otp not", "code not", "no otp", "no code", "verification code",
      "sign in code", "login code", ["otp", "not"], ["otp", "received"],
      ["otp", "late"], ["otp", "didnt"], ["code", "not"],
      ["code", "didnt"], ["not", "getting", "code"], ["cant", "login"],
      ["cant", "sign"], ["unable", "login"], ["login", "not"],
      ["phone", "login"],
    ],
  },
  {
    id: "age",
    question: "Why do you ask for my date of birth?",
    answer:
      "Batasari is only for people 18 and older - you meet and travel " +
      "with people you don't know yet, and India's data law needs a " +
      "parent's consent for anyone younger. Your date of birth is only " +
      "used to check that: other travellers see your age, never the " +
      "date.",
    keywords: [
      "date of birth", "dob", "birthday", "birth", "age", "how old",
      "under 18", "minor", "too young", "age limit", "year old",
      "years old", ["my", "age"], ["below", "18"], ["am", "13"],
      ["am", "14"], ["am", "15"], ["am", "16"], ["am", "17"],
      ["am", "18"], "18 plus", "adults only", ["18", "only"],
    ],
  },
  {
    id: "get-verified",
    question: "How do I get the Verified tick?",
    answer:
      "Profile -> tap \"Not verified yet\" -> Get verified -> Start face " +
      "check. Fit your face in the circle (it turns green when it's " +
      "right), blink, then turn your head the way it asks - the two " +
      "photos take themselves - then tap Upload. They're checked - often " +
      "automatically within a minute, otherwise by a person on our team, " +
      "usually within a day - and the tick appears on its own. No ID " +
      "documents are needed, and your photos are deleted once they're " +
      "checked. When your face check is approved, you get 1 month of " +
      "Premium free - once for each person.",
    keywords: [
      "verified", "verify", "verification", "blue tick", "tick", "badge",
      "face check", "blink", "selfie",
      "get verified", "trusted", ["verified", "how"],
    ],
  },
  {
    id: "travel-again",
    question: "What does \"would travel with them again\" mean?",
    answer:
      "After a trip, people who went together can say whether they'd " +
      "travel with each other again. Only the yeses are shown - as a count " +
      "on someone's About me - so it's a sign of a good travel companion, " +
      "never a public complaint. Open a finished trip to answer for the " +
      "people you went with.",
    keywords: [
      "travel again", "would travel", "after trip", "after the trip",
      ["rate", "traveller"], ["rate", "people"], ["rate", "companion"],
      ["review", "traveller"],
    ],
  },
  {
    id: "suspended",
    question: "Why is my account suspended?",
    answer:
      "Our team suspends an account when it breaks the rules - for " +
      "example asking travellers for money in advance, harassment or a " +
      "fake profile. A suspension ends on its own at its end date. If " +
      "you think it's a mistake, write to support@batasariapp.com from " +
      "the email or phone on your account and we'll look at it again.",
    keywords: [
      "suspended", "suspension", "banned", "ban", "account blocked",
      "blocked my account", ["account", "suspended"], ["account", "banned"],
      ["account", "blocked"],
    ],
  },
  {
    id: "delete-account",
    question: "How do I delete my account?",
    ticket: "Account Issue",
    answer:
      "Open Profile → Privacy & Security → Delete my account, or use " +
      "batasariapp.com/delete-account.html. Your profile, photos, trips, " +
      "posts, squads and messages are deleted within 7 days, and we " +
      "confirm when it's done. This can't be undone.",
    keywords: [
      "delete account", "delete my account", "remove account",
      "remove my account", "close account", "close my account",
      "deactivate", "delete my data", "erase",
      ["delete", "account"], ["remove", "account"],
    ],
  },
  {
    id: "free",
    question: "Is Batasari free?",
    answer:
      "Yes. Finding and posting trips, squads, chat, splitting costs, " +
      "Nearby, Plan a trip and every safety feature are free. " +
      "Premium (Rs 9 a month for early members) only adds extras like " +
      "unlimited join requests and faster support.",
    keywords: [
      "free", "free to use", "cost money", "is it free", "paid app",
      "charges", "hidden charges",
    ],
  },
  {
    id: "destinations",
    question: "Which places does Batasari cover?",
    answer:
      "Anywhere in India - you can post a trip to any place. Explore " +
      "starts with guides for places " +
      "across Telangana and Andhra Pradesh - Ananthagiri Hills, Araku, " +
      "Tirupati, Srisailam, Warangal, Gandikota, Bhadrachalam and more " +
      "- each with who's going, what's nearby and what it costs.",
    keywords: [
      "destinations", "destination", "places", "where to go", "cities",
      "city", "telangana", "andhra", "weekend", "getaway", "tourist",
      "visit", "explore", "suggest a place", "recommend",
    ],
  },
  {
    id: "tirumala-live",
    question: "Does Batasari show Tirumala darshan updates?",
    answer:
      "Yes. Explore -> Tirupati -> Tirumala live shows, straight from " +
      "TTD's website: SSD token slots, the free darshan wait, yesterday's " +
      "totals, today's darshan and seva timings, and TTD news - TTD's " +
      "newest notices about tickets, tokens, quotas, sevas and closures, " +
      "moving across like a TV news ticker. Tap it to see them all, each " +
      "linked to TTD's own page. A notice leaves once the day it is about " +
      "is over. Darshan and seva tickets are booked on " +
      "TTD's official website; Batasari doesn't sell them.",
    keywords: [
      "tirumala", "ttd", "darshan", "ssd", "seva", "sevas", "srivari",
      "venkateswara", "balaji", "ttd news", "sarva darshan",
      "tirumala news", "darshan tickets", "ssd tokens",
      ["tirumala", "news"], ["tirumala", "update"], ["tirumala", "updates"],
      ["darshan", "wait"], ["darshan", "time"], ["tirupati", "darshan"],
    ],
  },
  {
    id: "website",
    question: "Can I use Batasari on the web?",
    answer:
      "Yes - app.batasariapp.com works in any browser, including on " +
      "iPhone. You can look around without signing in; sign in to " +
      "post, join or chat.",
    keywords: [
      "website", "web", "browser", "laptop", "computer", "desktop",
      "iphone", "ios", "apple",
    ],
  },
  {
    id: "feedback",
    question: "How do I send feedback about the app?",
    answer:
      "Profile -> Send feedback. Give the app a star rating and tell us " +
      "what to improve or add - the team reads every message. For " +
      "something broken, or a question that needs a reply, raise a " +
      "ticket in Help & Support instead.",
    keywords: [
      "feedback", "suggestion", "suggestions", "suggest", "idea",
      "ideas", "feature request", "rate the app", "rate app",
      "review the app", ["give", "feedback"], ["send", "feedback"],
      ["new", "feature"], ["improve", "app"],
    ],
  },
  {
    id: "bug",
    question: "Something isn't working in the app",
    ticket: "Other",
    answer:
      "Sorry about that. Try closing and reopening the app, and check " +
      "your internet connection. If it still happens, our team needs " +
      "to know - say what you tapped and what went wrong.",
    keywords: [
      "bug", "not working", "doesnt work", "does not work", "crash",
      "crashes", "crashed", "error", "stuck", "broken", "glitch",
      "not loading", "not opening", "wont open", "freeze", "slow",
      "blank", "problem", "issue", "crashing", "hangs", "hanging",
      "keeps closing", "not responding", "lag", "lagging",
    ],
  },
  {
    id: "contact-team",
    question: "How do I reach the support team?",
    ticket: "Other",
    answer:
      "Raise a support ticket from Profile -> Help & Support -> Raise " +
      "a Support Ticket. Replies appear in My Support Tickets - within " +
      "24 hours, or 4 hours with Premium, and Premium members don't " +
      "need the form: I raise the ticket for them.",
    keywords: [
      "human", "real person", "agent", "talk to", "speak to",
      "customer care", "customer service", "support team", "contact",
      "call", "helpline", "email", "complaint", "complain", "executive",
      "support", "team", "someone",
    ],
  },
];

// ------------------------------------------------------------
// MATCHING
// ------------------------------------------------------------

const GREETING = /^(hi+|hey+|hello+|helo|hii+|namaste|namaskaram|good (morning|afternoon|evening)|yo|sup)\b[\s!.]*$/;
const THANKS = /^(thanks?|thank you|thx|ty|ok+|okay|cool|great|nice|got it|super|done)\b[\s!.]*$/;

function normalise(text) {
  return String(text || "")
    .toLowerCase()
    .replace(/[’']/g, "")
    .replace(/[^a-z0-9₹\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

// Telugu and Hindi words people mix into English questions, mapped to
// the English the keywords use: "trip ki entha avutundi" is a cost
// question.
const MIXED_WORDS = {
  entha: "cost", enta: "cost", entho: "cost", kitna: "cost",
  kitne: "cost", kitni: "cost", kharcha: "cost", kharchu: "cost",
  karchu: "cost", dabbulu: "money", paisalu: "money", paise: "money",
  paisa: "money", vapas: "back",
};

// Every word the keywords use, for fixing one-letter typos below.
let vocabulary = null;

function keywordWords() {
  if (!vocabulary) {
    vocabulary = new Set(
      FAQS.flatMap((f) => f.keywords || [])
        .flatMap((k) => (Array.isArray(k) ? k : [k]))
        .flatMap((phrase) => phrase.split(" "))
        .filter((w) => w.length >= 5),
    );
  }
  return vocabulary;
}

/// One edit apart: a letter added, dropped, changed, or two swapped.
function oneEditApart(a, b) {
  if (a === b || Math.abs(a.length - b.length) > 1) return false;

  if (a.length === b.length) {
    const diff = [];
    for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) diff.push(i);
    if (diff.length === 1) return true;
    return (
      diff.length === 2 &&
      diff[1] === diff[0] + 1 &&
      a[diff[0]] === b[diff[1]] &&
      a[diff[1]] === b[diff[0]]
    );
  }

  const [short, long] = a.length < b.length ? [a, b] : [b, a];
  for (let i = 0; i < long.length; i++) {
    if (long.slice(0, i) + long.slice(i + 1) === short) return true;
  }
  return false;
}

/// "premuim cost" -> "premium cost", "kitna" -> "cost". Only words of
/// five letters or more are fixed, so short words aren't bent into
/// keywords they never meant.
function understand(text) {
  const words = keywordWords();

  return text
    .split(" ")
    .map((w) => {
      if (MIXED_WORDS[w]) return MIXED_WORDS[w];
      if (w.length < 5 || words.has(w)) return w;
      for (const v of words) if (oneEditApart(w, v)) return v;
      return w;
    })
    .join(" ");
}

function hasPhrase(text, phrase) {
  // Whole words, with an optional plural "s" on the last one.
  const escaped = phrase.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`(^| )${escaped}s?( |$)`).test(text);
}

function scoreOf(faq, text) {
  let score = 0;

  for (const k of faq.keywords || []) {
    if (Array.isArray(k)) {
      if (k.every((w) => hasPhrase(text, w))) score += 3;
    } else if (hasPhrase(text, k)) {
      score += k.includes(" ") ? 3 : 2;
    }
  }

  return score;
}

function chipQuestions() {
  return FAQS.filter((f) => f.chip).map((f) => f.question);
}

/// Up to [n] questions to offer next, best related first, then the
/// popular ones - never the one just answered.
function suggestionsAfter(ranked, answeredId, n = 3) {
  const out = [];

  for (const r of ranked) {
    if (out.length >= n) break;
    if (r.faq.id !== answeredId && r.score > 0) out.push(r.faq.question);
  }

  for (const q of chipQuestions()) {
    if (out.length >= n) break;
    const f = FAQS.find((x) => x.question === q);
    if (f.id !== answeredId && !out.includes(q)) out.push(q);
  }

  return out;
}

/// The reply for a message, or null when nothing fits well enough and
/// it should go to the model or the team.
///
/// Returns { reply, faqId, ticket, suggestions }. `ticket` is the
/// ticket category when the answer's own advice is "send this to the
/// team" - the app shows a button for it.
function faqMatch(message) {
  const typed = normalise(message);
  const text = understand(typed);

  if (!text) return null;

  if (GREETING.test(text)) {
    return {
      reply:
        "Hi! I'm Laddu, your Batasari buddy. Ask me anything about " +
        "Batasari - finding people " +
        "to travel with, squads, splitting costs, Premium, payments or " +
        "safety.",
      faqId: "greeting",
      ticket: null,
      suggestions: chipQuestions().slice(0, 4),
    };
  }

  if (THANKS.test(text)) {
    return {
      reply: "Happy to help. Anything else?",
      faqId: "thanks",
      ticket: null,
      suggestions: chipQuestions().slice(0, 3),
    };
  }

  // A chip's exact wording always gets its own answer.
  const exact = FAQS.find((f) => normalise(f.question) === typed);

  const ranked = FAQS.map((faq) => ({ faq, score: scoreOf(faq, text) }))
    .sort((a, b) => b.score - a.score);

  const best = exact ? { faq: exact, score: 99 } : ranked[0];

  if (!best || best.score < 2) return null;

  return {
    reply: best.faq.answer,
    faqId: best.faq.id,
    ticket: best.faq.ticket || null,
    suggestions: suggestionsAfter(ranked, best.faq.id),
  };
}

/// Kept for callers of the old exact-match helper.
function faqAnswerFor(message) {
  const hit = faqMatch(message);
  return hit ? hit.reply : null;
}

/// The chips the app shows when a chat opens.
function faqQuestions() {
  return FAQS.filter((f) => f.chip).map((f) => ({
    id: f.id,
    question: f.question,
  }));
}

/// Folded into the model's system prompt, so it answers these the
/// same way.
function faqPromptSection() {
  return FAQS.map((f) => `Q: ${f.question}\nA: ${f.answer}`).join("\n\n");
}

module.exports = {
  FAQS,
  faqQuestions,
  faqPromptSection,
  faqAnswerFor,
  faqMatch,
  chipQuestions,
};
