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
  return (await hit(db, bucket, limit, windowSeconds)) === false;
}

/// The strict way round, for an allowance that must not run out while it
/// can't be counted (RailRadar's free requests a month): true only when
/// the database has counted this hit within [limit]; false when it is
/// over, and false when the database can't be reached. Without a
/// database (a copy run on a laptop) there is nothing to count against.
async function underSharedLimit(db, bucket, limit, windowSeconds) {
  if (!db) return true;
  return (await hit(db, bucket, limit, windowSeconds)) === true;
}

/// Counts one hit: true within the limit, false over it, null when the
/// database could not say.
async function hit(db, bucket, limit, windowSeconds) {
  try {
    const { data, error } = await db.rpc("rate_limit_hit", {
      p_bucket: bucket,
      p_limit: limit,
      p_window_seconds: windowSeconds,
    });

    if (error) {
      console.error("[rate-limit] check failed:", error.message);
      return null;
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

    return data === true ? true : data === false ? false : null;
  } catch (error) {
    console.error("[rate-limit] check failed:", error.message);
    return null;
  }
}

/// How many hits [bucket] has had in the current window of
/// [windowSeconds], across every server copy, without counting one.
/// The window is the one rate_limit_hit uses. 0 when the database
/// cannot be read, as overSharedLimit lets a request through then.
async function sharedHits(db, bucket, windowSeconds) {
  if (!db) return 0;

  const start = new Date(
    Math.floor(Date.now() / 1000 / windowSeconds) * windowSeconds * 1000,
  ).toISOString();

  try {
    const { data, error } = await db
      .from("rate_limit_hits")
      .select("hits")
      .eq("bucket", bucket.slice(0, 200))
      .eq("window_start", start)
      .maybeSingle();

    if (error) {
      console.error("[rate-limit] read failed:", error.message);
      return 0;
    }
    return Number(data?.hits) || 0;
  } catch (error) {
    console.error("[rate-limit] read failed:", error.message);
    return 0;
  }
}

/// A per-address limit kept by this server copy only: the function
/// answers true once an address has gone over [perWindow] calls in the
/// last [windowMs]. For lookups that cost a free outside service's
/// allowance (Near you, fares) rather than money.
function memoryLimiter(windowMs, perWindow) {
  const hits = new Map();

  return (ip) => {
    const now = Date.now();
    const recent = (hits.get(ip) || []).filter((t) => now - t < windowMs);

    recent.push(now);
    // Enough to know it's over; no more, however fast someone asks.
    if (recent.length > perWindow + 1) recent.splice(0, recent.length - perWindow - 1);
    hits.set(ip, recent);

    if (hits.size > 5000) {
      for (const [key, times] of hits) {
        if (!times.some((t) => now - t < windowMs)) hits.delete(key);
      }
    }

    return recent.length > perWindow;
  };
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

module.exports = { overSharedLimit, underSharedLimit, sharedHits, memoryLimiter, clientIp };
