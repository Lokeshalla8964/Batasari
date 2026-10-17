The Supabase library the portal runs, kept here instead of loaded from a
third-party CDN (security review 17 Oct 2026, M1): a pinned copy can't
change under the portal, and the page allows scripts only from itself.

supabase-js-2.117.2.js = dist/umd/supabase.js from @supabase/supabase-js@2.117.2 on npm
(published 25 Sep 2026; npm integrity
sha512-eSG2VKnHR+Clp1PmidZ1/weJ8PJwoybjva3L2GgKqFG4YDS1Iqmc61psKGZP5xw6OMT2O7ZorPR42PY6q1BOXg==).

To update: `npm pack @supabase/supabase-js@<version>`, copy
package/dist/umd/supabase.js here under the new name, and change the
<script src> in index.html.
