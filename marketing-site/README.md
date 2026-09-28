# batasariapp.com

The Batasari website - what the app is, its features, pricing, FAQ,
contact form and the legal pages. The app itself lives at
app.batasariapp.com (the `batasari-app` Vercel project, built from
the Flutter code).

## Editing

Pages are generated. Don't edit the `.html` files in this folder:

1. Edit `website/pages/<page>.html` (content) or `website/build.py`
   (shared head, header, footer, icons).
2. Run `python website/build.py` from the repo root.
3. Commit both. Pushing to `main` deploys this folder - the
   `batasari-site` Vercel project serves it as-is.

`assets/site.css` and `assets/site.js` are edited directly.

## Screenshots

`assets/screens/*.webp` are real screenshots of the app, taken in
Chrome at phone size (390 x 844). Retake them when the screens change.

## Things a payment provider checks

Razorpay reviewed this domain. Keep `/privacy.html`, `/terms.html`,
`/refund.html` and `/contact.html` at these exact paths, and keep the
Premium prices on the home page and in the terms in step with
`backend/pricing.js`.

The contact form posts to `POST /api/contact` on the backend
(`backend/contact.js`), which stores messages in `contact_messages`.
