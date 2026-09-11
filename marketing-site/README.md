# batasariapp.com

The marketing site. This folder is now the real source - deploying it
is a git push, not a file upload.

## How it got here

The site was originally deployed straight to Vercel through the Files
API, and its source existed nowhere on disk or in this repo. That is a
fragile arrangement, and on 2026-09-11 it broke:

The `batasari-site` Vercel project is git-linked to this repository.
For months nothing pushed to `main` touched it, so the Files-API
deployment kept serving. Then a push to `main` triggered the project's
first git build - which found no marketing site in the repo, deployed
nothing, and replaced the live homepage with a Vercel 404. The site was
down for roughly six hours before anyone looked at the root domain.

Everything here except `index.html` was recovered from the last
surviving Files-API deployment, `batasari-site-il4ad7wxz`, which was
still serving intact.

## The homepage copy

`index.html` is a rewrite that predates the outage and had never been
deployed. The live page it replaces advertised train, flight and hotel
booking, "live fares," and 4 destinations. None of that was true: the
app is bus-only, fares are demo data pending a supplier API, and there
are 13 destinations. It also contradicted the redBus partnership email
of 5 Sep 2026, which states plainly "bus-only, no flights, no hotels."

What changed from the old page:

- Title and hero: bus travel and companions, not four transport modes
- Services: bus booking, compare buses, find travellers going your way,
  Premium, trip planning - train/flight/hotel sections removed
- Fares described as operator-set, not "live"
- All 13 current destinations listed
- Booking described as completing "through Batasari or its booking
  partner" - true today via the AbhiBus affiliate link

It reuses the recovered stylesheet without changes; every class it uses
was already defined there.

## Deploying

A push to `main` deploys it, provided the Vercel project's **Root
Directory** is set to `marketing-site`. If that setting is ever cleared,
the build produces nothing and the site 404s again - which is exactly
the failure above.

Do not deploy this folder through the Files API. A file upload wins
until the next git push, and then silently loses.
