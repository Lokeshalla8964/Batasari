// ============================================================
// AI TRIP PLANNER
// ============================================================
//
// The "AI Trip Plan" toggle in the app used to change only button
// text - no AI call happened anywhere, and trip_results_screen.dart
// filled the itinerary with the same few hardcoded strings regardless
// of destination. This route actually generates one, but only from
// real places (destinationActivities.js, mirroring
// lib/data/destination_data.dart) - the model is never allowed to
// invent a location.
//
// Same key/model/error-handling pattern as support-bot.js, and the
// same soft-fail: a missing ANTHROPIC_API_KEY (or any Anthropic
// error) must never break trip creation, since planning already works
// without AI - it just falls back to the app's own generic itinerary
// in that case (see trip_results_screen.dart's fallback path).

const Anthropic = require("@anthropic-ai/sdk");
const { z } = require("zod");
const { zodOutputFormat } = require("@anthropic-ai/sdk/helpers/zod");

const { activitiesFor } = require("./destinationActivities.js");

const MODEL = "claude-opus-5";
const MAX_TOKENS = 4096;

const client = new Anthropic();

const ItineraryDaySchema = z.object({
  day: z.number().describe("1-indexed day of the trip."),
  entries: z
    .array(
      z.object({
        time: z.string().describe('e.g. "7:00 AM" - a plausible time of day.'),
        placeName: z
          .string()
          .describe("Must exactly match one of the provided real place names."),
        note: z
          .string()
          .describe("One short sentence: why now, what to expect, a tip."),
      })
    )
    .describe("2-4 entries for this day, in time order."),
});

const ItinerarySchema = z.object({
  days: z.array(ItineraryDaySchema),
  budgetNote: z
    .string()
    .describe(
      "One sentence on how the paid stops fit the given activity budget."
    ),
});

function buildSystemPrompt({ destination, tripDays, budget, interests, places }) {
  const placesList = places
    .map(
      (p) =>
        `- ${p.name} (${p.type}${p.isPaid ? `, paid, ~₹${p.price}` : ", free"}): ${p.description}`
    )
    .join("\n");

  return `You are planning a ${tripDays}-day trip itinerary for a traveller
visiting ${destination} through the Batasari app.

REAL PLACES AVAILABLE - use ONLY these, by their exact name. Never invent
a place, and never rename or paraphrase a name:
${placesList}

Traveller's interests: ${interests.length ? interests.join(", ") : "no particular preference stated"}.
Remaining activity budget for the whole trip: ₹${budget}. Do not schedule
paid stops whose total price would exceed this - free stops are always
fine to add.

Spread the available places sensibly across ${tripDays} day(s) - do not
repeat a place, do not force more entries into a day than makes sense for
travel time between them, and it is fine for a day to have fewer entries
if that is more realistic. Order each day by a plausible time of day.`;
}

function registerTripPlanner(app) {
  app.post("/api/trip-plan", async (req, res) => {
    const { destination, departureDate, returnDate, interests, activityBudget } =
      req.body ?? {};

    if (!destination || !departureDate || !returnDate) {
      return res.status(400).json({
        success: false,
        message: "destination, departureDate and returnDate are required.",
      });
    }

    const places = activitiesFor(destination);

    // Not one of the destinations we have real activity data for -
    // decline rather than let the model invent places for somewhere
    // like Vijayawada, which has transport routes but no activity data.
    if (!places || places.length === 0) {
      return res.json({
        success: true,
        available: false,
        message: `No AI itinerary available for ${destination} yet.`,
      });
    }

    const start = new Date(departureDate);
    const end = new Date(returnDate);
    const tripDays = Math.max(
      1,
      Math.round((end - start) / (1000 * 60 * 60 * 24)) + 1
    );

    const budget = Number(activityBudget);
    const safeBudget = Number.isFinite(budget) && budget > 0 ? budget : 0;

    const cleanInterests = Array.isArray(interests)
      ? interests.filter((i) => typeof i === "string").slice(0, 12)
      : [];

    try {
      const response = await client.messages.parse({
        model: MODEL,
        max_tokens: MAX_TOKENS,
        system: buildSystemPrompt({
          destination,
          tripDays,
          budget: safeBudget,
          interests: cleanInterests,
          places,
        }),
        messages: [
          {
            role: "user",
            content: `Plan the ${tripDays}-day itinerary now.`,
          },
        ],
        output_config: {
          effort: "low",
          format: zodOutputFormat(ItinerarySchema),
        },
      });

      const parsed = response.parsed_output;

      if (!parsed) {
        return res.json({ success: true, available: false });
      }

      // Guard against the model inventing a place name despite
      // instructions - drop any entry that doesn't match the real
      // list exactly, rather than show a fabricated stop to the user.
      const realNames = new Set(places.map((p) => p.name));

      const cleanedDays = parsed.days.map((d) => ({
        day: d.day,
        entries: d.entries.filter((e) => realNames.has(e.placeName)),
      }));

      return res.json({
        success: true,
        available: true,
        days: cleanedDays,
        budgetNote: parsed.budgetNote,
      });
    } catch (error) {
      if (error instanceof Anthropic.AuthenticationError) {
        console.error("ANTHROPIC_API_KEY missing or invalid");
      } else if (error instanceof Anthropic.RateLimitError) {
        console.error("Anthropic rate limit hit");
      } else if (error instanceof Anthropic.APIError) {
        console.error(`Anthropic API error ${error.status}: ${error.message}`);
      } else {
        console.error("Trip planner error:", error);
      }

      // Trip creation must never fail because AI planning did - the
      // app's own fallback itinerary takes over when available:false.
      return res.json({ success: true, available: false });
    }
  });
}

module.exports = { registerTripPlanner };
