// ============================================================
// FREQUENTLY ASKED QUESTIONS
// ============================================================
//
// The single source for both the suggestion chips in the app's chat and
// the facts the assistant answers from.
//
// Why one file rather than a list in each
// ---------------------------------------
// A chip is a promise that the question behind it has an answer. If the
// chips are written in the Flutter screen and the assistant's knowledge
// is written in support-bot.js, the two drift - and that failure shows
// up in the worst possible way: the traveller taps a question the app
// itself suggested, the assistant does not know it, and raises a
// support ticket. Better no chip than one that does that.
//
// So the chips are generated from this list, and the assistant's prompt
// is built from this list. A question can only be offered if the answer
// is sitting right here.
//
// Every answer is checked against the code, not written from memory.
// Where a number appears, this is where it came from:
//
//   service fee 12% / 10%   backend/pricing.js SERVICE_FEE_*_PERCENT
//   compare 2 / 5 buses     transport_selection_screen.dart
//   connections 5 / no cap  premium_gate.dart freeConnectionLimit
//   private messages        chat_screen.dart PremiumGate.require
//   group size cap 15       create_group_screen.dart
//   Rs 29 intro / Rs 49     GET /api/membership/plans
//   routes covered          probed against GET /api/transport
//   phone number rule       get_accepted_companion_contact()
//
// If one of those changes, this file is wrong until it is changed too.
// That is the cost of stating numbers to customers, and it is cheaper
// than the alternative, which is an assistant that quotes a fee nobody
// charges any more.

const FAQS = [
  {
    id: "find-companions",
    question: "How do I find travellers going the same way?",
    answer:
      "Open Connect from the bottom bar to see the trips other " +
      "travellers have posted, or open a category in Explore and look " +
      "at its Find Companions tab. When one suits you, send a request " +
      "to join and the person who posted it decides.",
  },
  {
    id: "post-trip",
    question: "How do I post my own trip for others to join?",
    answer:
      "In Explore, open the category your trip fits and use Post a trip " +
      "on the Find Companions tab. You set the city, destination, dates " +
      "and how many spots are open, and other travellers can then ask " +
      "to join you.",
  },
  {
    id: "premium",
    question: "What does Batasari Premium include?",
    answer:
      "Premium gets your support questions answered first - within " +
      "4 hours instead of 24 - lets you message any traveller one to " +
      "one, removes the limit of 5 open join requests, lets your " +
      "squads grow past 15 people to 100, and shows a Premium badge " +
      "in your squads. Safety features, squad chat and splitting " +
      "costs are free for everyone.",
  },
  {
    id: "premium-price",
    question: "How much does Premium cost?",
    answer:
      "Rs 9 a month right now, as a founding-member price for the " +
      "first 500 members - they keep it while they renew. After that " +
      "it is Rs 49 a month. You can pay for 1 month or 3 months, and " +
      "3 months is 10% cheaper. Nothing in the app requires Premium " +
      "to travel or to stay safe.",
  },
  {
    id: "phone-privacy",
    question: "Can other travellers see my phone number?",
    answer:
      "No. A number is only shared once both people have agreed - that " +
      "is, after a request to join a trip has been accepted. Anyone just " +
      "browsing trips cannot see it, and nor can someone whose request " +
      "you have not accepted.",
  },
  {
    id: "fares-live",
    question: "Are the bus fares shown real?",
    answer:
      "Not on every route yet. Some fares are demonstration data while " +
      "we finish connecting a bus supplier, and the app marks those " +
      "where they appear. We would rather tell you that than have you " +
      "turn up for a bus at a price we cannot honour.",
  },
  {
    id: "routes",
    question: "Which routes have buses right now?",
    answer:
      "Buses are mapped from Hyderabad to Ananthagiri Hills, Tirupati " +
      "and Araku Valley so far, and more are added as supplier " +
      "integrations are approved. You can still plan a trip and find " +
      "travel companions for any destination in Explore.",
  },
  {
    id: "safety",
    question: "What safety features are there?",
    answer:
      "Safety on the home screen has emergency contacts, a direct call " +
      "to 112, and Safe mode. You can block or report any traveller " +
      "from their profile. All of it is free - none of it is behind " +
      "Premium.",
  },
  {
    id: "my-trips",
    question: "Where do I see the trips I have planned?",
    answer:
      "My trips on the home screen keeps everything you have planned or " +
      "booked, with the itinerary, transport and stay for each one.",
  },
];

/// The chips the app shows.
///
/// Questions only. The answers stay on the server so there is one copy
/// of them, and so the assistant is the thing that says them - a chip
/// that rendered its own canned answer would be a second voice that
/// cannot be corrected without shipping a new app build.
function faqQuestions() {
  return FAQS.map((f) => ({ id: f.id, question: f.question }));
}

/// Folded into the assistant's system prompt, so it answers these
/// consistently rather than deciding afresh each time whether it knows
/// them well enough.
function faqPromptSection() {
  return FAQS.map((f) => `Q: ${f.question}\nA: ${f.answer}`).join("\n\n");
}

/// The stored answer when a message is one of the suggested questions,
/// word for word - which is what tapping a suggestion chip sends.
///
/// Matched exactly (case and spacing aside), never fuzzily: an answer
/// to a question the traveller did not quite ask is worse than handing
/// it to the assistant or a person.
function faqAnswerFor(message) {
  const wanted = String(message || "")
    .trim()
    .toLowerCase()
    .replace(/\s+/g, " ");

  if (!wanted) return null;

  const hit = FAQS.find(
    (f) => f.question.trim().toLowerCase().replace(/\s+/g, " ") === wanted
  );

  return hit ? hit.answer : null;
}

module.exports = { FAQS, faqQuestions, faqPromptSection, faqAnswerFor };
