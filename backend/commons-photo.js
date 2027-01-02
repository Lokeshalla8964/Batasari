// Place photos from Wikimedia Commons, as links the app can draw itself.
//
// Wikidata names a photo by its Commons file, and the places lists used
// to hand it on as .../wiki/Special:FilePath/<file>?width=640. That link
// is two redirects (commons.wikimedia.org, 302 then 301) before the
// picture, and neither redirect sends Access-Control-Allow-Origin. The
// web app's photo widget (Image.network with the fallback strategy)
// then cannot read the picture, so Flutter shows each one as a separate
// HTML <img> layer on top of its canvas. A place page has about twenty
// (the place and its famous places), and on an iPhone that many layers
// is more than Chrome's page can hold: Lokesh, 2 Jan 2027, "it opens the
// place but again it coming back to chrome and it was like the can't
// open the site".
//
// upload.wikimedia.org serves the same picture straight away, with
// Access-Control-Allow-Origin: *, so the app draws it inside its canvas
// like any other photo. Its address is fixed by the file name: the
// first one and two hex digits of the name's MD5 make the folders.
// Wikimedia only makes thumbnails at its standard widths (640 is not
// one: 400 Bad Request); 500 is, it is what the app already asks for
// elsewhere, and it keeps twenty photos light on a phone.

const crypto = require("node:crypto");

const PHOTO_WIDTH = 500;

const FILE_PATH =
  /^https?:\/\/commons\.wikimedia\.org\/wiki\/Special:FilePath\/([^?#]+)(?:\?width=\d+)?$/;

// What Commons makes a thumbnail of, and what the thumbnail is.
const THUMB_SUFFIX = { jpg: "", jpeg: "", png: "", gif: "", webp: "", svg: ".png" };

/// The upload.wikimedia.org thumbnail for a Special:FilePath [url], or
/// [url] unchanged when it is anything else (already direct, another
/// site, a file type Commons thumbnails differently, or null).
function directCommonsPhoto(url, width = PHOTO_WIDTH) {
  if (typeof url !== "string") return url;

  const match = FILE_PATH.exec(url);
  if (!match) return url;

  let name;
  try {
    name = decodeURIComponent(match[1]).replace(/ /g, "_");
  } catch {
    return url;
  }

  if (!name || name.includes("/")) return url;

  const ext = name.slice(name.lastIndexOf(".") + 1).toLowerCase();
  if (!(ext in THUMB_SUFFIX)) return url;

  const hash = crypto.createHash("md5").update(name).digest("hex");
  const file = encodeURIComponent(name);

  return (
    `https://upload.wikimedia.org/wikipedia/commons/thumb/${hash[0]}/${hash.slice(0, 2)}/` +
    `${file}/${width}px-${file}${THUMB_SUFFIX[ext]}`
  );
}

/// [value] with every Special:FilePath photo link in it made direct.
/// Walks plain objects and arrays; anything else is returned as it is.
/// Lists stored before this change still hold the old links, so the
/// answers are fixed on the way out, not only where links are made.
function withDirectPhotos(value, depth = 0) {
  if (depth > 12) return value;

  if (typeof value === "string") return directCommonsPhoto(value);

  if (Array.isArray(value)) {
    let changed = false;
    const out = value.map((item) => {
      const next = withDirectPhotos(item, depth + 1);
      if (next !== item) changed = true;
      return next;
    });
    return changed ? out : value;
  }

  if (value && typeof value === "object" && Object.getPrototypeOf(value) === Object.prototype) {
    let out = null;
    for (const [key, item] of Object.entries(value)) {
      const next = withDirectPhotos(item, depth + 1);
      if (next !== item) {
        out = out || { ...value };
        out[key] = next;
      }
    }
    return out || value;
  }

  return value;
}

/// Express middleware: JSON answers go out with direct photo links.
function directPhotosMiddleware(req, res, next) {
  const json = res.json.bind(res);
  res.json = (body) => json(withDirectPhotos(body));
  next();
}

module.exports = { directCommonsPhoto, withDirectPhotos, directPhotosMiddleware, PHOTO_WIDTH };
