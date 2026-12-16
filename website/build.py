"""Builds the Batasari website into marketing-site/.

    python website/build.py

Each page in website/pages/ starts with a META comment (title,
description, path, nav) and holds only its own content. This script
wraps every page in the shared head, header and footer, expands
{{icon:name}} and {{APP}}, and writes marketing-site/<page>.html -
the folder the batasari-site project on Vercel serves as-is.

Edit the pages or this layout, run the script, commit both.
"""

import hashlib
import html as htmllib
import io
import json
import os
import re

ROOT = os.path.dirname(os.path.abspath(__file__))
PAGES = os.path.join(ROOT, "pages")
OUT = os.path.join(os.path.dirname(ROOT), "marketing-site")

SITE = "https://batasariapp.com"
APP = "https://app.batasariapp.com"

# Stroke icons, 24x24 (Lucide-style), inlined so there is nothing to load.
ICONS = {
    "arrow": '<path d="M5 12h14M13 6l6 6-6 6"/>',
    "check": '<path d="M20 6 9 17l-5-5"/>',
    "check-circle": '<circle cx="12" cy="12" r="9"/><path d="m8.5 12.5 2.5 2.5 5-5.5"/>',
    "users": '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/>',
    "chat": '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>',
    "wallet": '<path d="M20 7H5a2 2 0 0 1 0-4h13v4"/><path d="M3 5v14a2 2 0 0 0 2 2h15V7"/><circle cx="16" cy="14" r="1.5"/>',
    "scale": '<path d="M12 3v18M5 21h14"/><path d="m5 8 3 7H2z"/><path d="m19 8 3 7h-6z"/><path d="M5 8h14"/>',
    "compass": '<circle cx="12" cy="12" r="9"/><path d="m15.5 8.5-2 5-5 2 2-5z"/>',
    "pin": '<path d="M12 21s-7-6.2-7-11a7 7 0 0 1 14 0c0 4.8-7 11-7 11z"/><circle cx="12" cy="10" r="2.5"/>',
    "shield": '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/>',
    "sparkle": '<path d="M12 3l1.8 4.9L19 9.7l-5.2 1.8L12 16.5l-1.8-5L5 9.7l5.2-1.8z"/><path d="M19 15l.9 2.1L22 18l-2.1.9L19 21l-.9-2.1L16 18l2.1-.9z"/>',
    "plus": '<circle cx="12" cy="12" r="9"/><path d="M12 8v8M8 12h8"/>',
    "camera": '<path d="M4 8h3l2-3h6l2 3h3a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z"/><circle cx="12" cy="13.5" r="3.5"/>',
    "bike": '<circle cx="5.5" cy="17" r="3.5"/><circle cx="18.5" cy="17" r="3.5"/><path d="M15 6h2l3 11M5.5 17 9 9h6l-3 8H5.5"/>',
    "crown": '<path d="m3 8 4.5 4L12 5l4.5 7L21 8l-2 11H5z"/>',
    "phone": '<rect x="6" y="2" width="12" height="20" rx="3"/><path d="M11 18h2"/>',
    "globe": '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
    "mail": '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 7 9 6 9-6"/>',
    "clock": '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    "building": '<path d="M4 21V5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v16"/><path d="M16 9h2a2 2 0 0 1 2 2v10M8 7h4M8 11h4M8 15h4M3 21h18"/>',
    "alert": '<path d="M12 3 2 21h20z"/><path d="M12 10v4M12 17.5v.5"/>',
    "lock": '<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
    "heart": '<path d="M20.8 5.6a5.5 5.5 0 0 0-7.8 0L12 6.7l-1-1.1a5.5 5.5 0 0 0-7.8 7.8L12 22l8.8-8.6a5.5 5.5 0 0 0 0-7.8z"/>',
    "route": '<circle cx="6" cy="19" r="2.5"/><circle cx="18" cy="5" r="2.5"/><path d="M8.5 19H17a3.5 3.5 0 0 0 0-7H7a3.5 3.5 0 0 1 0-7h8.5"/>',
    "train": '<rect x="5" y="3" width="14" height="14" rx="3"/><path d="M5 11h14M9 21l-2 0 2-4M15 21h2l-2-4"/><circle cx="9" cy="14" r=".6"/><circle cx="15" cy="14" r=".6"/>',
    "menu": '<path d="M4 6h16M4 12h16M4 18h16"/>',
    "headset": '<path d="M4 14v-2a8 8 0 0 1 16 0v2"/><rect x="3" y="14" width="4" height="6" rx="1.5"/><rect x="17" y="14" width="4" height="6" rx="1.5"/><path d="M19 20a3 3 0 0 1-3 2h-3"/>',
    "android": '<path d="M7 10h10v8a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1z"/><path d="M7 9a5 5 0 0 1 10 0M9 5 8 3.5M15 5l1-1.5M4.5 11v5M19.5 11v5M10 19v2.5M14 19v2.5"/>',
    "music": '<path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/>',
    "external": '<path d="M15 3h6v6"/><path d="M10 14 21 3"/><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/>',
    "volume": '<path d="M11 5 6 9H2v6h4l5 4z"/><path d="M15.5 8.5a5 5 0 0 1 0 7"/><path d="M19 5a10 10 0 0 1 0 14"/>',
    "volume-off": '<path d="M11 5 6 9H2v6h4l5 4z"/><path d="m22 9-6 6M16 9l6 6"/>',
}


def icon(name, size=None):
    body = ICONS[name]
    extra = f' width="{size}" height="{size}"' if size else ""
    return (
        f'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
        f'stroke-width="2" stroke-linecap="round" stroke-linejoin="round" '
        f'aria-hidden="true"{extra}>{body}</svg>'
    )


NAV = [
    ("features", "Features", "/features.html"),
    # Live SSD tokens and darshan wait from TTD - Lokesh, 10 Nov 2026.
    ("tirumala", "Tirumala", "/tirumala.html"),
    ("how", "How it works", "/#how"),
    ("pricing", "Pricing", "/#pricing"),
    ("faq", "FAQ", "/faq.html"),
    ("about", "About", "/about.html"),
    ("contact", "Contact", "/contact.html"),
]


def nav_links(active):
    out = []
    for key, label, href in NAV:
        current = ' aria-current="page"' if key == active else ""
        out.append(f'<a href="{href}"{current}>{label}</a>')
    return "\n        ".join(out)


HEAD = """<!doctype html>
<html lang="en-IN" class="no-js">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{title}</title>
  <meta name="description" content="{description}">
  <link rel="canonical" href="{canonical}">
  <!-- Awin publisher verification: Awin checks the source of the site
       named on the application for this tag. -->
  <meta name="awin-site-verification" content="Batasari - Awin publisher">

  <meta property="og:type" content="website">
  <meta property="og:site_name" content="Batasari">
  <meta property="og:title" content="{title}">
  <meta property="og:description" content="{description}">
  <meta property="og:url" content="{canonical}">
  <meta property="og:image" content="{site}/assets/og.png">
  <meta property="og:locale" content="en_IN">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="{title}">
  <meta name="twitter:description" content="{description}">
  <meta name="twitter:image" content="{site}/assets/og.png">

  <link rel="icon" type="image/png" href="/favicon.png">
  <link rel="apple-touch-icon" href="/apple-touch-icon.png">
  <meta name="color-scheme" content="light dark">
  <meta name="theme-color" content="#ffffff" media="(prefers-color-scheme: light)">
  <meta name="theme-color" content="#0b0f17" media="(prefers-color-scheme: dark)">
  <link rel="preload" href="/assets/fonts/general-sans-400.woff" as="font" type="font/woff" crossorigin>
  <link rel="preload" href="/assets/fonts/display-700.woff" as="font" type="font/woff" crossorigin>
  <link rel="stylesheet" href="/assets/site.css?v={css_v}">
{jsonld}</head>
<body>
<a class="skip-link" href="#main">Skip to content</a>

<header class="site-header">
  <div class="container header-inner">
    <a class="brand" href="/" aria-label="Batasari home">
      <picture>
        <source srcset="/assets/logo-white.png" media="(prefers-color-scheme: dark)">
        <img src="/assets/logo.png" alt="" width="28" height="33">
      </picture>
      <span>Batasari</span>
    </a>
    <nav class="nav" aria-label="Main">
        {nav}
    </nav>
    <a class="btn btn-primary btn-sm header-cta" href="{app}">Open Batasari {arrow}</a>
    <button class="menu-toggle" type="button" aria-label="Menu" aria-expanded="false" aria-controls="mobile-menu">{menu}</button>
  </div>
  <div class="mobile-menu" id="mobile-menu">
    {mobile_nav}
    <a class="btn btn-primary" href="{app}">Open Batasari {arrow}</a>
  </div>
</header>

<main id="main">
"""

FOOT = """</main>

<footer class="site-footer">
  <div class="container">
    <div class="footer-grid">
      <div>
        <a class="brand" href="/"><picture><source srcset="/assets/logo-white.png" media="(prefers-color-scheme: dark)"><img src="/assets/logo.png" alt="" width="28" height="33"></picture><span>Batasari</span></a>
        <p class="footer-about">Find people to travel with anywhere in India, plan the trip together and split the cost.</p>
        <div class="store-badges">
          <a class="store-badge" href="{app}">{globe}<span><small>Use it now</small>In your browser</span></a>
          <a class="store-badge" href="https://play.google.com/store/apps/details?id=com.batasari.app" rel="noopener">{android}<span><small>Android app</small>Get it on Google Play</span></a>
        </div>
      </div>
      <div>
        <h2>Product</h2>
        <ul>
          <li><a href="/features.html">Features</a></li>
          <li><a href="/tirumala.html">Tirumala live</a></li>
          <li><a href="/#how">How it works</a></li>
          <li><a href="/#pricing">Pricing</a></li>
          <li><a href="/faq.html">FAQ</a></li>
          <li><a href="{app}">Open the app</a></li>
        </ul>
      </div>
      <div>
        <h2>Company</h2>
        <ul>
          <li><a href="/about.html">About</a></li>
          <li><a href="/contact.html">Contact &amp; support</a></li>
          <li><a href="mailto:support@batasariapp.com">support@batasariapp.com</a></li>
        </ul>
      </div>
      <div>
        <h2>Legal</h2>
        <ul>
          <li><a href="/privacy.html">Privacy Policy</a></li>
          <li><a href="/terms.html">Terms of Service</a></li>
          <li><a href="/guidelines.html">Community Guidelines</a></li>
          <li><a href="/refund.html">Refund &amp; Cancellation</a></li>
          <li><a href="/delete-account.html">Delete your account</a></li>
        </ul>
      </div>
    </div>
    <div class="footer-bottom">
      <span>&copy; 2026 Batasari. Made in Hyderabad.</span>
      <span>Payments are processed securely by Razorpay.</span>
    </div>
  </div>
</footer>

<script src="/assets/site.js?v={js_v}" defer></script>
</body>
</html>
"""


# Travelpayouts' site script (Lokesh, 25 Oct 2026): it checks the site
# is ours for the flight-price partnership the app uses. Home page only -
# a third-party script runs with the page's full rights, so it stays off
# the pages with forms (contact, delete account).
TRAVELPAYOUTS = """  <script nowprocket data-noptimize="1" data-cfasync="false" data-wpfc-render="false" seraph-accel-crit="1" data-no-defer="1" data-cmp-ab="2">
    (function () {
        var script = document.createElement("script");
        script.async = 1;
        script.setAttribute("data-cmp-ab","2");
        script.src = 'https://emrldtp.com/NTkwODEw.js?t=590810';
        document.head.appendChild(script);
    })();
  </script>
"""

TRAVELPAYOUTS_PAGES = {"index.html"}

# The home page's big heading has slanted words in the display italic.
# Loaded early, the heading doesn't re-flow and push the pictures down a
# moment after the page opens (16 Dec 2026, the iPhone glitch).
ITALIC_PRELOAD = """  <link rel="preload" href="/assets/fonts/display-700-italic.woff" as="font" type="font/woff" crossorigin>
"""

ITALIC_PAGES = {"index.html"}


def asset_version(rel):
    """A short fingerprint of a file in marketing-site/assets, put in its
    address. Phones keep /assets/ files for 7 days (marketing-site/
    vercel.json), so a changed style or script gets a new address and is
    fetched at once, while an unchanged one stays cached."""
    with open(os.path.join(OUT, "assets", rel), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()[:10]


def render(name, raw):
    m = re.match(r"\s*<!--META\s*(\{.*?\})\s*-->\s*", raw, re.S)
    if not m:
        raise SystemExit(f"{name}: missing META comment")

    meta = json.loads(m.group(1))
    body = raw[m.end():]
    path = meta.get("path", "/" + name)
    jsonld = ""

    if meta.get("faq"):
        # FAQPage structured data, from the page's own questions, so
        # search results can show them - and can never disagree with
        # what the page says.
        qa = []
        for q, a in re.findall(
            r"<summary>(.*?)</summary>\s*<div class=\"answer\">(.*?)</div>",
            body,
            re.S,
        ):
            text = re.sub(r"<[^>]+>", "", a)
            text = re.sub(r"\{\{APP\}\}", APP, text)
            qa.append({
                "@type": "Question",
                "name": htmllib.unescape(re.sub(r"<[^>]+>", "", q)).strip(),
                "acceptedAnswer": {
                    "@type": "Answer",
                    "text": htmllib.unescape(re.sub(r"\s+", " ", text)).strip(),
                },
            })
        meta.setdefault("jsonld", []).append(
            {"@context": "https://schema.org", "@type": "FAQPage", "mainEntity": qa}
        )

    if meta.get("jsonld"):
        blocks = meta["jsonld"] if isinstance(meta["jsonld"], list) else [meta["jsonld"]]
        jsonld = "".join(
            '  <script type="application/ld+json">'
            + json.dumps(b, ensure_ascii=False)
            + "</script>\n"
            for b in blocks
        )

    if name in TRAVELPAYOUTS_PAGES:
        jsonld += TRAVELPAYOUTS
    if name in ITALIC_PAGES:
        jsonld = ITALIC_PRELOAD + jsonld

    mobile = "\n    ".join(
        f'<a href="{href}">{label}</a>' for _, label, href in NAV
    )

    head = HEAD.format(
        title=htmllib.escape(meta["title"], quote=True),
        description=htmllib.escape(meta["description"], quote=True),
        canonical=SITE + path,
        site=SITE,
        app=APP,
        nav=nav_links(meta.get("nav")),
        mobile_nav=mobile,
        arrow=icon("arrow"),
        menu=icon("menu"),
        jsonld=jsonld,
        css_v=asset_version("site.css"),
    )
    foot = FOOT.format(app=APP, globe=icon("globe"), android=icon("android"), js_v=asset_version("site.js"))

    html = head + body.strip() + "\n" + foot
    html = re.sub(r"\{\{icon:([a-z-]+)\}\}", lambda x: icon(x.group(1)), html)
    html = html.replace("{{APP}}", APP)

    return html


def main():
    built = []
    for name in sorted(os.listdir(PAGES)):
        if not name.endswith(".html"):
            continue
        raw = io.open(os.path.join(PAGES, name), encoding="utf-8").read()
        html = render(name, raw)
        io.open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n").write(html)
        built.append(name)
    print("built:", ", ".join(built))


if __name__ == "__main__":
    main()
