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
      "Premium lowers the booking service fee from 12% to 10%, lets you " +
      "compare five buses side by side instead of two, removes the " +
      "five-connection limit, unlocks private messages, allows larger " +
      "groups, and gets non-urgent notifications to you faster. Safety " +
      "features are free for everyone either way.",
  },
  {
    id: "premium-price",
    question: "How much does Premium cost?",
    answer:
      "It is Rs 29 a month at the moment as an introductory price, on a " +
      "limited number of seats. The standard price after that is Rs 49 " +
      "a month. You can also pay for three or six months at once. " +
      "Nothing in the app requires Premium to travel or to stay safe.",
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

module.exports = { FAQS, faqQuestions, faqPromptSection };
