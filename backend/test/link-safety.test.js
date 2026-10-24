// node --test test/
//
// Security review, 24 Oct 2026: the website check reaches only the
// public internet (M1), and Near you limits the fresh lists one address
// can ask for (M2).

const test = require("node:test");
const assert = require("node:assert/strict");
const http = require("node:http");
const express = require("express");

const nearby = require("../nearby.js");

test("addresses: public ones pass, the server's own network never does", () => {
  for (const ip of ["8.8.8.8", "93.184.216.34", "142.250.205.206", "2606:4700:4700::1111"]) {
    assert.equal(nearby._isPublicAddress(ip), true, ip);
  }

  for (const ip of [
    "127.0.0.1",
    "127.1.2.3",
    "10.0.0.5",
    "172.16.4.4",
    "172.31.255.255",
    "192.168.1.1",
    "169.254.169.254",
    "100.64.0.1",
    "0.0.0.0",
    "198.18.0.1",
    "224.0.0.1",
    "255.255.255.255",
    "::",
    "::1",
    "fe80::1",
    "fc00::1",
    "fd12:3456::1",
    "ff02::1",
    "::ffff:127.0.0.1",
    "::ffff:10.0.0.1",
    "2001::1",
    "2001:db8::1",
    "2002:7f00:1::1",
    "not an address",
  ]) {
    assert.equal(nearby._isPublicAddress(ip), false, ip);
  }
});

test("addresses a check may open: web pages on the usual ports only", () => {
  const ok = (raw) => nearby._checkableUrl(raw) !== null;

  assert.ok(ok("https://www.wonderla.com/"));
  assert.ok(ok("http://www.hyderabadzoo.in"));
  assert.ok(ok("https://example.com:443/tickets"));
  assert.ok(ok("http://8.8.8.8/"));

  for (const raw of [
    "javascript:alert(1)",
    "file:///etc/passwd",
    "ftp://example.com/",
    "http://user:secret@example.com/",
    "https://example.com:8080/",
    "http://127.0.0.1/",
    "http://127.0.0.1:9001/2018-06-01/runtime/invocation/next",
    // 127.0.0.1, written as one number and in hex.
    "http://2130706433/",
    "http://0x7f.1/",
    "http://[::1]/",
    "http://[::ffff:169.254.169.254]/",
    "http://169.254.169.254/latest/meta-data/",
    "http://10.0.0.1/",
    "http://localhost/",
    "http://printer.local/",
    "http://metadata.google.internal/",
    "http://intranet/",
    "not a url",
  ]) {
    assert.equal(ok(raw), false, raw);
  }
});

test("a name that points at this machine is refused where the connection is made", async () => {
  const lookup = (name, options) =>
    new Promise((resolve) => {
      nearby._publicLookup(name, options, (error, address) => resolve({ error, address }));
    });

  assert.equal((await lookup("localhost", {})).error?.code, "ENOTPUBLIC");
  assert.equal((await lookup("localhost", { all: true })).error?.code, "ENOTPUBLIC");
});

test("the real check never reaches a server on this machine", async () => {
  let reached = 0;
  const server = http.createServer((req, res) => {
    reached++;
    res.end("secret");
  });

  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));

  const port = server.address().port;

  try {
    // Written as numbers, and by a name that points here.
    assert.equal(await nearby.linkWorks(`http://127.0.0.1:${port}/`), false);
    await assert.rejects(
      nearby._linkCheck.open(new URL(`http://localhost:${port}/`), AbortSignal.timeout(3000)),
      (error) => error.code === "ENOTPUBLIC"
    );
    assert.equal(reached, 0);
  } finally {
    server.close();
  }
});

test("where a site moves to is checked too, and never inside the server's network", async () => {
  const realOpen = nearby._linkCheck.open;
  const opened = [];
  const answers = {
    "https://moves-inside.example/": { status: 302, location: "http://169.254.169.254/latest/meta-data/" },
    "https://moves-on.example/": { status: 301, location: "/en/" },
    "https://moves-on.example/en/": { status: 200, location: null },
    "https://loops.example/": { status: 302, location: "https://loops.example/" },
  };

  nearby._linkCheck.open = async (url) => {
    opened.push(url.toString());
    return answers[url.toString()] || { status: 404, location: null };
  };

  try {
    assert.equal(await nearby.linkWorks("https://moves-inside.example/"), false);
    assert.deepEqual(opened, ["https://moves-inside.example/"], "the inside address is never opened");

    opened.length = 0;
    assert.equal(await nearby.linkWorks("https://moves-on.example/"), true);
    assert.deepEqual(opened, ["https://moves-on.example/", "https://moves-on.example/en/"]);

    opened.length = 0;
    assert.equal(await nearby.linkWorks("https://loops.example/"), false);
    assert.equal(opened.length, 6, "five moves at most");
  } finally {
    nearby._linkCheck.open = realOpen;
  }
});

test("a map place's website is kept only as a web address", () => {
  const [place] = nearby._shape(
    [{ type: "node", id: 1, lat: 17.4, lon: 78.4, tags: { name: "Chai Point", amenity: "cafe", website: "javascript:alert(1)" } }],
    17.4,
    78.4
  );

  assert.equal(place.website, null);
});

test("the caller's address: Vercel's x-forwarded-for, else the connection's", () => {
  assert.equal(nearby.clientIp({ headers: { "x-forwarded-for": "49.36.1.2, 76.76.21.21" }, socket: {} }), "49.36.1.2");
  assert.equal(nearby.clientIp({ headers: {}, socket: { remoteAddress: "::1" } }), "::1");
});

test("Near you: 60 fresh lists in 10 minutes per address; kept ones still answer", async () => {
  const realFetch = global.fetch;
  const env = { url: process.env.SUPABASE_URL, key: process.env.SUPABASE_SERVICE_ROLE_KEY };
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;

  delete require.cache[require.resolve("../nearby.js")];
  delete require.cache[require.resolve("../famous-places.js")];
  const fresh = require("../nearby.js");

  const app = express();
  fresh.registerNearby(app);
  const server = await new Promise((resolve) => {
    const s = app.listen(0, () => resolve(s));
  });
  const base = `http://127.0.0.1:${server.address().port}`;
  let mapQueries = 0;

  global.fetch = (url, opts) => {
    if (String(url).startsWith(base)) return realFetch(url, opts);

    if (/interpreter/.test(String(url))) {
      mapQueries++;

      return Promise.resolve(
        new Response(
          JSON.stringify({
            elements: [{ type: "node", id: mapQueries, lat: 17.4, lon: 78.4, tags: { name: `Cafe ${mapQueries}`, amenity: "cafe" } }],
          }),
          { status: 200 }
        )
      );
    }

    return Promise.resolve(new Response("{}", { status: 404 }));
  };

  // A different area each time, 11 km apart: each needs a fresh list.
  const food = (i) => realFetch(`${base}/api/nearby?category=food&lat=${(10 + i * 0.1).toFixed(1)}&lng=78.4`);

  try {
    for (let i = 0; i < fresh._freshPerWindow; i++) {
      const res = await food(i);

      assert.equal(res.status, 200, `fresh list ${i + 1}`);
      assert.equal((await res.json()).cached, false);
    }

    const over = await food(fresh._freshPerWindow);

    assert.equal(over.status, 429);
    assert.match((await over.json()).message, /Try again in a few minutes/);

    const queriesBefore = mapQueries;
    const kept = await food(0);

    assert.equal(kept.status, 200, "a kept list never counts");
    assert.equal((await kept.json()).cached, true);
    assert.equal(mapQueries, queriesBefore, "and the map isn't asked");
  } finally {
    global.fetch = realFetch;
    server.close();
    if (env.url) process.env.SUPABASE_URL = env.url;
    if (env.key) process.env.SUPABASE_SERVICE_ROLE_KEY = env.key;
  }
});
