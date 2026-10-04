// ============================================================
// SHARED RATE LIMITS
// ============================================================
//
// Vercel runs several copies of this backend and restarts them often.
// A limit kept in one copy's memory is therefore a limit per copy: a
// script spreading its requests got several times the allowance. The
// routes that cost money or invite abuse also count in the database
// (public.rate_limit_hit, supabase/v6_rate_limits.sql), once for every
// copy.
//
// The in-memory limits stay as a first, free check. If the database
// cannot be reached the request is let through rather than refused:
// a Supabase hiccup must not take the support chat down, and the
// in-memory limit still applies.

const CLEAN_EVERY = 500;
let callsSinceClean = 0;

/// True when [bucket] has had more than [limit] hits in the current
/// window of [windowSeconds], counted across every server copy.
async function overSharedLimit(db, bucket, limit, windowSeconds) {
  if (!db) return false;

  try {
    const { data, error } = await db.rpc("rate_limit_hit", {
      p_bucket: bucket,
      p_limit: limit,
      p_window_seconds: windowSeconds,
    });

    if (error) {
      console.error("[rate-limit] check failed:", error.message);
      return false;
    }

    // Now and then, clear windows older than a day so the table stays
    // small. Not awaited: it must never slow a request down.
    callsSinceClean += 1;
    if (callsSinceClean >= CLEAN_EVERY) {
      callsSinceClean = 0;
      const cutoff = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
      db.from("rate_limit_hits")
        .delete()
        .lt("window_start", cutoff)
        .then(({ error: cleanErr }) => {
          if (cleanErr) console.error("[rate-limit] clean-up failed:", cleanErr.message);
        });
    }

    return data === false;
  } catch (error) {
    console.error("[rate-limit] check failed:", error.message);
    return false;
  }
}

/// The caller's address as Vercel reports it. Vercel sets
/// x-forwarded-for itself, so a client cannot choose it.
function clientIp(req) {
  return (
    String(req.headers["x-forwarded-for"] || "").split(",")[0].trim() ||
    req.socket?.remoteAddress ||
    "unknown"
  );
}

module.exports = { overSharedLimit, clientIp };
