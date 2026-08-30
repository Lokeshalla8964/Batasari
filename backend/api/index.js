// Vercel entry point.
//
// Everything lives in server.js, which exports the Express app without
// calling listen(). Vercel invokes this handler per request and Express
// routes it as normal.
//
// The Razorpay webhook needs the RAW body for HMAC verification.
// server.js mounts express.raw() on /api/webhook before express.json(),
// and vercel.json disables Vercel's own body parsing so that ordering
// still holds here - otherwise the body arrives pre-parsed and every
// signature check fails.
module.exports = require("../server.js");
