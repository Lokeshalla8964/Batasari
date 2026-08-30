// ============================================================
// BUS SEAT MAPS
// ============================================================
//
// Real seat availability changes minute to minute and only the
// operator knows it. Batasari has no booking-partner integration, so
// the "sold" flags here are generated, not real.
//
// What IS real: the layout. Indian sleeper coaches are 2+1 - a pair of
// berths on one side of the aisle and a single on the other - across
// two decks, with lower berths priced above upper. Seaters are 2+2.
// Getting that right matters, because a passenger who picks "lower
// single" expects a lower single.
//
// Generated deterministically from the bus id, so the same bus shows
// the same map every time instead of reshuffling on each request.

function hashOf(text) {
  let h = 0;

  for (let i = 0; i < text.length; i++) {
    h = (h * 31 + text.charCodeAt(i)) >>> 0;
  }

  return h;
}

// Small deterministic PRNG, seeded from the bus id.
function seeded(seed) {
  let state = seed || 1;

  return () => {
    state = (state * 1103515245 + 12345) & 0x7fffffff;
    return state / 0x7fffffff;
  };
}

/// Builds a seat map for one bus.
///
/// `vehicleType` decides the shape: anything with "sleeper" gets berths
/// across two decks, everything else gets a single-deck 2+2 seater.
function buildSeatLayout(busId, basePrice, vehicleType) {
  const rand = seeded(hashOf(busId));

  const isSleeper = /sleeper/i.test(vehicleType || "");

  const seats = [];

  // Roughly two thirds sold, which is what a bus a few days out looks
  // like. Deterministic per seat so it does not change between views.
  const soldChance = 0.62;

  function push(deck, row, column, kind, price, label) {
    const roll = rand();

    seats.push({
      id: `${busId}_${label}`,
      label,
      deck,
      kind,
      row,
      column,
      price: Math.round(price),
      status: roll < soldChance ? "sold" : "available",
      // Roughly one in six available seats is reserved for women,
      // which is the convention operators use.
      ladiesOnly: roll >= soldChance && rand() < 0.18,
    });
  }

  if (isSleeper) {
    // 2+1 sleeper: single berth in column 0, pair in columns 2 and 3.
    // Lower deck carries a premium; upper is cheaper.
    const rows = 6;

    for (let r = 0; r < rows; r++) {
      push("lower", r, 0, "sleeper", basePrice * 1.15, `L${r * 3 + 1}`);
      push("lower", r, 2, "sleeper", basePrice, `L${r * 3 + 2}`);
      push("lower", r, 3, "sleeper", basePrice, `L${r * 3 + 3}`);

      push("upper", r, 0, "sleeper", basePrice * 0.9, `U${r * 3 + 1}`);
      push("upper", r, 2, "sleeper", basePrice * 0.85, `U${r * 3 + 2}`);
      push("upper", r, 3, "sleeper", basePrice * 0.85, `U${r * 3 + 3}`);
    }
  } else {
    // 2+2 seater, single deck. Column 2 is the aisle.
    const rows = 10;

    for (let r = 0; r < rows; r++) {
      push("lower", r, 0, "seater", basePrice, `A${r + 1}`);
      push("lower", r, 1, "seater", basePrice, `B${r + 1}`);
      push("lower", r, 3, "seater", basePrice, `C${r + 1}`);
      push("lower", r, 4, "seater", basePrice, `D${r + 1}`);
    }
  }

  return seats;
}

module.exports = { buildSeatLayout };
