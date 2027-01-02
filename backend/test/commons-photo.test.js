// node --test test/
//
// Place photos as direct upload.wikimedia.org links (commons-photo.js).

const test = require("node:test");
const assert = require("node:assert/strict");

const { directCommonsPhoto, withDirectPhotos } = require("../commons-photo.js");

const FP = "https://commons.wikimedia.org/wiki/Special:FilePath/";

test("a Special:FilePath link becomes the direct 500 px thumbnail", () => {
  // Checked by hand on 2 Jan 2027: this address answers 200 with
  // Access-Control-Allow-Origin: *, and 640px- answers 400.
  assert.equal(
    directCommonsPhoto(`${FP}Charminar-Pride%20of%20Hyderabad.jpg?width=640`),
    "https://upload.wikimedia.org/wikipedia/commons/thumb/d/d1/Charminar-Pride_of_Hyderabad.jpg/500px-Charminar-Pride_of_Hyderabad.jpg"
  );
});

test("names with commas and brackets stay encoded; .svg thumbnails are .png", () => {
  const url = directCommonsPhoto(`${FP}Salar%20Jung%20Museum%2C%20Hyderabad%20(1).JPG?width=640`);
  assert.match(url, /\/500px-Salar_Jung_Museum%2C_Hyderabad_\(1\)\.JPG$/);
  assert.match(directCommonsPhoto(`${FP}Map.svg`), /\/500px-Map\.svg\.png$/);
});

test("anything else is left alone", () => {
  for (const url of [
    null,
    undefined,
    "",
    "https://upload.wikimedia.org/wikipedia/commons/thumb/d/d1/A.jpg/330px-A.jpg",
    "https://commons.wikimedia.org/wiki/File:A.jpg",
    `${FP}Book.pdf?width=640`,
    `${FP}Clip.webm`,
    "https://example.com/wiki/Special:FilePath/A.jpg",
  ]) {
    assert.equal(directCommonsPhoto(url), url);
  }
});

test("answers are fixed all the way down, and untouched ones stay the same object", () => {
  const body = {
    success: true,
    places: [
      { name: "Charminar", image: `${FP}A.jpg?width=640`, imagePage: "https://commons.wikimedia.org/wiki/File:A.jpg" },
      { name: "No photo", image: null },
    ],
  };
  const out = withDirectPhotos(body);
  assert.match(out.places[0].image, /^https:\/\/upload\.wikimedia\.org\/wikipedia\/commons\/thumb\//);
  assert.equal(out.places[0].imagePage, body.places[0].imagePage);
  assert.equal(out.places[1], body.places[1]);
  assert.equal(body.places[0].image, `${FP}A.jpg?width=640`, "the stored list is not changed");

  const plain = { success: true, places: [{ name: "x", image: null }] };
  assert.equal(withDirectPhotos(plain), plain);
});
