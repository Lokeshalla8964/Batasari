// node --test test/
//
// /api/tirumala/live: reading TTD's SSD box and daily bulletin, as they
// were worded on 7-9 Nov 2026, and the route with TTD stubbed out.

const test = require("node:test");
const assert = require("node:assert/strict");

const live = require("../tirumala-live.js");

// The "Slotted Sarva Darshan" box on www.tirumala.org, 9 Nov 2026.
const SSD_BOX = `
<td class="stat-cont-txt" style="line-height: 150%;"><strong>
  <span id="cph_Home_textbeforeslot">Running Slot: </span><br />
  <span id="cph_Home_lblSlotName" style="color: #ff4800;">1</span>
  <span id="cph_Home_txtafterslot" style="color: #ff4800;"> on </span>
  <span id="cph_Home_lblSlotDate" style="color: #ff4800;">10-Nov-2026</span><br />
  <span id="cph_Home_txtafterdate"> Balance tickets for 10-Nov-2026: </span>
  <span id="cph_Home_lblAvailableQuota" style="color: #ff4800;">0</span><br />
  <span id="cph_Home_lblNote">Note: Live tickets status may vary by the time pilgrim reaches physically at the counters. Pligrims are waiting in the Q-line to take the SSD tokens. Tickets will be issued on first-come-first-service basis</span>
</strong></td>`;

// The "Day Schedules" box on the same page, 10 Nov 2026 (a Tuesday), as
// TTD wrote it: the day's own seva first, then the day in order.
const DAY = [
  ["06:00 - 07:00 hrs", "Ashtadala Pada Padmaradhana"],
  ["02:30-03:00 hrs", "Suprabhatam"],
  ["03:30 - 04:00 hrs", "Thomala Seva"],
  ["04:00 - 04:15 hrs", "Koluvu and Panchanga Sravanam (Ekantam)"],
  ["04:15 - 05:00 hrs", "First Archana i.e.,Sahasranama Archana"],
  ["06:00 - 07:00 hrs", "Suddi Ashtadala Pada Padmaradhana Second Bell"],
  ["07:00 - 19:00 hrs", "Darshanam"],
  ["12:00 - 17:00 hrs", "Kalyanostavam,Brahmostavam,Vasanthostavam, Unjal Seva"],
  ["17:30 - 18:30 hrs", "Sahasra Deepalankarana Seva"],
  ["19:00 - 20:00 hrs", "Suddhi,Night Kainkaryams (Ekantam) and Night Bell"],
  ["20:00 - 00:30 hrs", "Darshanam"],
  ["00:30 - 00:45 hrs", "Suddi and preparations for Ekanta Seva"],
  ["00:45 hrs", "Ekanta Seva"],
];
const SCHEDULE_BOX = `
<span id="cph_Home_spnDate" style="color: #470000; font-weight: bold;">10-11-2026 , Tuesday</span>
<div id="cph_Home_divEvents" style="width:100%"><table style='width:195px' align='center'>
${DAY.map(([time, name]) => `<tr>\n<td style='color: #a40508;'>${time}</td>\n</tr>\n<tr>\n<td style='color:#000000;'>${name}</td>\n</tr>`).join("\n")}
</table></div>`;

function post(dateGmt, title, lines) {
  return {
    id: 1,
    date_gmt: dateGmt,
    link: "https://news.tirumala.org/total-pilgrims/",
    title: { rendered: title },
    content: { rendered: lines.map((l) => `<p>${l}</p>`).join("\n") },
  };
}

// TTD News, 17 Oct 2026: the January quota notice, as TTD wrote it.
const JAN_QUOTA = {
  id: 2,
  date_gmt: "2026-10-17T12:50:06",
  link: "https://news.tirumala.org/january-darshan-and-seva-online-quota-release-schedule/",
  title: { rendered: "JANUARY DARSHAN AND SEVA ONLINE QUOTA RELEASE SCHEDULE _ జనవరి నెల దర్శన మరియు వసతి కోటా విడుదల వివరాలు" },
  content: {
    rendered: [
      "Tirumala, 17 October 2026: TTD will release the following Darshan and accommodation quotas online for the month of January 2027:",
      "October 19, 10 AM: Srivari Arjitha Seva (Suprabhatham, Thomala, Archana, Ashtadala Pada Padmaradhana). E-dip registration till Oct. 21, 10 AM.",
      "Oct. 22, 10 AM: Kalyanotsavam, Unjal Seva, Arjitha Brahmotsavam, Sahasradeepalankara Seva.",
      "Oct. 22, 3 PM: Virtual Seva and darshan slots.",
      "Oct. 23, 10 AM: Anga Pradakshina tokens.",
      "11 AM: Srivani Trust darshan tickets.",
      "3 PM:&nbsp; Senior citizens, differently abled, and chronically ill devotees.",
      "Oct 24, 10 AM: Rs. 300 Special Entry Darshan",
      "Oct. 24, 3 PM: Accommodation in Tirumala and Tirupati.",
      "Devotees are advised to book only through the official TTD website: https://ttdevasthanams.ap.gov.in",
    ].map((l) => `<p>${l}</p>`).join("\n"),
  },
};

// TTD News, 9 Nov 2026: the queue is outside the compartments.
const NOV_9 = post("2026-11-09T02:27:52", "Total pilgrims who had darshan on 08.11.2026: 78,228", [
  "Total pilgrims who had darshan on 08.11.2026: 78,228",
  "Tonsures: 25,564",
  "Hundi kanukalu: 4.01 CR",
  "Annaprasadam&#8230;2.36Lac",
  "Ashwini Hospital&#8230;2,914",
  "Present Situation on 09-11-2026:",
  "Waiting compartments&#8230; outside line at Krishna Teja guest house",
  "Approx. Darshan time for Sarvadarshanam (without SSD Tokens)&#8230;15 H.",
]);

// 8 Nov 2026: a count of compartments.
const NOV_8 = post("2026-11-08T03:32:19", "Total pilgrims who had darshan on 07.11.2026: 80,367", [
  "Total pilgrims who had darshan on 07.11.2026: 80,367",
  "Tonsures: 27,401",
  "Hundi kanukalu: 3.34 Cr",
  "Laddu sale&#8230;4.02 Lac",
  "Present Situation on 08-11-2026:",
  "Waiting Compartments..31",
  "Approx. Darshan Time for Sarvadarshanam (without SSD Tokens)&#8230;15 H.",
]);

// 7 Nov 2026: "4.17CR" with no space.
const NOV_7 = post("2026-11-07T01:48:42", "Total pilgrims who had darshan on 06.11.2026: 65,467", [
  "Total pilgrims who had darshan on 06.11.2026: 65,467",
  "Tonsures: 22,462",
  "Hundi kanukalu: 4.17CR",
  "Present Situation on 07-11-2026:",
  "Waiting Compartments..10",
  "Approx. Darshan time for Sarvadarshanam (without SSD Tokens)&#8230;4 H.",
]);

// ------------------------------------------------------------
// THE SSD BOX
// ------------------------------------------------------------

test("the SSD box gives the running slot, its day and the tickets left", () => {
  const ssd = live.parseSsd(`<html><body>${SSD_BOX}</body></html>`);
  assert.equal(ssd.slot, "1");
  assert.equal(ssd.date, "2026-11-10");
  assert.equal(ssd.ticketsLeft, 0);
  assert.match(ssd.note, /^Note: Live tickets status may vary/);
});

test("a ticket count with a comma is read whole", () => {
  const ssd = live.parseSsd(SSD_BOX.replace(">0</span>", ">1,234</span>"));
  assert.equal(ssd.ticketsLeft, 1234);
});

test("a page without the box gives nothing, not zeros", () => {
  assert.equal(live.parseSsd("<html><body>Welcome to TTD</body></html>"), null);
});

// ------------------------------------------------------------
// TODAY'S SCHEDULE
// ------------------------------------------------------------

test("the day's schedule comes in the temple's order, Suprabhatam first", () => {
  const s = live.parseSchedule(`<html>${SCHEDULE_BOX}</html>`);
  assert.equal(s.date, "2026-11-10");
  assert.equal(s.weekday, "Tuesday");
  assert.equal(s.items.length, 13);
  assert.deepEqual(s.items[0], { from: "02:30", to: "03:00", name: "Suprabhatam", closed: false });
  // Past midnight stays at the end of the day.
  assert.deepEqual(s.items.at(-1), { from: "00:45", to: null, name: "Ekanta Seva", closed: true });
  assert.deepEqual(
    s.items.map((i) => i.from),
    ["02:30", "03:30", "04:00", "04:15", "06:00", "06:00", "07:00", "12:00", "17:30", "19:00", "20:00", "00:30", "00:45"],
  );
});

test("what pilgrims don't attend is marked closed, and commas get spaces", () => {
  const s = live.parseSchedule(SCHEDULE_BOX);
  const closed = s.items.filter((i) => i.closed).map((i) => i.name);
  assert.deepEqual(closed, [
    "Koluvu and Panchanga Sravanam (Ekantam)",
    "Suddhi, Night Kainkaryams (Ekantam) and Night Bell",
    "Suddi and preparations for Ekanta Seva",
    "Ekanta Seva",
  ]);
  assert.ok(s.items.some((i) => i.name === "Kalyanostavam, Brahmostavam, Vasanthostavam, Unjal Seva"));
  assert.ok(s.items.some((i) => i.name === "First Archana i.e., Sahasranama Archana"));
});

test("a page without the schedule box gives no schedule", () => {
  assert.equal(live.parseSchedule(SSD_BOX), null);
});

// ------------------------------------------------------------
// THE MONTHLY QUOTA NOTICE
// ------------------------------------------------------------

test("the quota notice gives when ₹300 and Srivani tickets go on sale", () => {
  const q = live.parseQuota(JAN_QUOTA);
  assert.equal(q.forMonth, "2027-01");
  assert.equal(q.sed300, "2026-10-24T10:00:00+05:30");
  // "11 AM: Srivani..." has no date of its own: it keeps Oct 23 from above.
  assert.equal(q.srivani, "2026-10-23T11:00:00+05:30");
  assert.equal(q.postedAt, "2026-10-17T12:50:06.000Z");
  assert.equal(q.link, JAN_QUOTA.link);
});

test("a notice in December for January's sale crosses into the new year", () => {
  const dec = {
    ...JAN_QUOTA,
    date_gmt: "2026-12-16T09:00:00",
    title: { rendered: "MARCH DARSHAN AND SEVA ONLINE QUOTA RELEASE SCHEDULE" },
    content: { rendered: "<p>for the month of March 2027:</p><p>Jan 2, 10 AM: Rs. 300 Special Entry Darshan</p>" },
  };
  const q = live.parseQuota(dec);
  assert.equal(q.forMonth, "2027-03");
  assert.equal(q.sed300, "2027-01-02T10:00:00+05:30");
  assert.equal(q.srivani, null);
});

test("other news is not a quota notice", () => {
  assert.equal(live.parseQuota(NOV_9), null);
});

// ------------------------------------------------------------
// THE DAILY BULLETIN
// ------------------------------------------------------------

test("9 Nov: the queue outside the compartments is a note, not a number", () => {
  const b = live.parseBulletin(NOV_9);
  assert.deepEqual(b.yesterday, {
    date: "2026-11-08",
    pilgrims: 78228,
    tonsures: 25564,
    hundiCrore: 4.01,
  });
  assert.deepEqual(b.queue, {
    date: "2026-11-09",
    compartments: null,
    queueNote: "Outside line at Krishna Teja guest house",
    freeDarshanHours: 15,
    freeDarshanHoursTo: null,
  });
  assert.equal(b.postedAt, "2026-11-09T02:27:52.000Z");
});

test("8 Nov: 'Waiting Compartments..31' is 31 compartments", () => {
  const b = live.parseBulletin(NOV_8);
  assert.equal(b.queue.compartments, 31);
  assert.equal(b.queue.queueNote, null);
  assert.equal(b.queue.freeDarshanHours, 15);
  assert.equal(b.yesterday.hundiCrore, 3.34);
  assert.equal(b.yesterday.pilgrims, 80367);
});

test("7 Nov: '4.17CR' with no space, and a 4 hour wait", () => {
  const b = live.parseBulletin(NOV_7);
  assert.equal(b.yesterday.hundiCrore, 4.17);
  assert.equal(b.queue.compartments, 10);
  assert.equal(b.queue.freeDarshanHours, 4);
});

test("hours given as a range keep both ends", () => {
  const b = live.parseBulletin(
    post("2026-11-10T02:00:00", "Total pilgrims who had darshan on 09.11.2026: 70,000", [
      "Present Situation on 10-11-2026:",
      "Waiting Compartments..20",
      "Approx. Darshan time for Sarvadarshanam (without SSD Tokens)&#8230;12 to 14 Hrs",
    ]),
  );
  assert.equal(b.queue.freeDarshanHours, 12);
  assert.equal(b.queue.freeDarshanHoursTo, 14);
});

test("hundi in lakhs is turned into crores", () => {
  const b = live.parseBulletin(
    post("2026-11-10T02:00:00", "Total pilgrims who had darshan on 09.11.2026: 70,000", [
      "Hundi kanukalu: 95.5 Lakhs",
    ]),
  );
  assert.equal(b.yesterday.hundiCrore, 0.955);
});

test("the newest bulletin is picked, other news is skipped", () => {
  const other = post("2026-11-09T05:00:00", "TTD EO reviews Brahmotsavam arrangements", ["No numbers here."]);
  const b = live.newestBulletin([other, NOV_9, NOV_8]);
  assert.equal(b.yesterday.date, "2026-11-08");
  assert.equal(live.newestBulletin([other]), null);
  assert.equal(live.newestBulletin("not a list"), null);
});

// ------------------------------------------------------------
// THE ROUTE, WITH TTD STUBBED OUT
// ------------------------------------------------------------

function route() {
  const routes = {};
  live.registerTirumalaLive({ get: (path, handler) => (routes[path] = handler) });
  return routes["/api/tirumala/live"];
}

async function call(handler) {
  const out = { headers: {} };
  const res = {
    set(name, value) {
      out.headers[name] = value;
      return this;
    },
    json(body) {
      out.body = body;
      return this;
    },
  };
  await handler({}, res);
  return out;
}

function stubFetch(answer) {
  const asked = [];
  global.fetch = async (url) => {
    asked.push(url);
    return answer(url);
  };
  return asked;
}

const ok = (text) => ({ ok: true, status: 200, text: async () => text });

test("the route gives SSD, queue and yesterday, and reads TTD once", async (t) => {
  const realFetch = global.fetch;
  t.after(() => {
    global.fetch = realFetch;
    live.resetForTests();
  });
  live.resetForTests();

  const asked = stubFetch((url) =>
    url === live.SSD_URL ? ok(`<html>${SSD_BOX}${SCHEDULE_BOX}</html>`)
      : url === live.QUOTA_API ? ok(JSON.stringify([NOV_9, JAN_QUOTA]))
      : ok(JSON.stringify([NOV_9, NOV_8])),
  );

  const handler = route();
  const first = await call(handler);

  assert.equal(first.body.success, true);
  assert.equal(first.body.schedule.weekday, "Tuesday");
  assert.equal(first.body.schedule.items.length, 13);
  assert.ok(first.body.schedule.readAt);
  assert.equal(first.body.ssd.slot, "1");
  assert.equal(first.body.ssd.ticketsLeft, 0);
  assert.ok(first.body.ssd.readAt);
  assert.equal(first.body.queue.freeDarshanHours, 15);
  assert.equal(first.body.queue.postedAt, "2026-11-09T02:27:52.000Z");
  assert.equal(first.body.yesterday.pilgrims, 78228);
  assert.equal(first.body.sources.bulletin, "https://news.tirumala.org/total-pilgrims/");
  assert.match(first.headers["Cache-Control"], /s-maxage=30/);
  assert.equal(first.body.quota.forMonth, "2027-01");
  assert.equal(first.body.quota.sed300, "2026-10-24T10:00:00+05:30");
  assert.equal(asked.length, 3);

  // Asked again at once: served from memory, TTD is not asked again.
  await call(handler);
  assert.equal(asked.length, 3);
});

test("TTD down: an empty answer, never an error", async (t) => {
  const realFetch = global.fetch;
  const realWarn = console.warn;
  t.after(() => {
    global.fetch = realFetch;
    console.warn = realWarn;
    live.resetForTests();
  });
  live.resetForTests();
  console.warn = () => {};

  stubFetch(() => {
    throw new Error("connect ETIMEDOUT");
  });

  const out = await call(route());
  assert.deepEqual(out.body, {
    success: true,
    ssd: null,
    queue: null,
    yesterday: null,
    schedule: null,
    quota: null,
    sources: { ssd: live.SSD_URL, bulletin: "https://news.tirumala.org/" },
  });
});

test("SSD tokens stopped for a festival: the schedule still shows", async (t) => {
  const realFetch = global.fetch;
  const realWarn = console.warn;
  t.after(() => {
    global.fetch = realFetch;
    console.warn = realWarn;
    live.resetForTests();
  });
  live.resetForTests();
  console.warn = () => {};

  stubFetch((url) =>
    url === live.SSD_URL ? ok(`<html>${SCHEDULE_BOX}</html>`) : ok(JSON.stringify([NOV_9])),
  );
  const out = await call(route());
  assert.equal(out.body.ssd, null);
  assert.equal(out.body.schedule.items[0].name, "Suprabhatam");
});

test("TTD down after a good read: the last good reading stays", async (t) => {
  const realFetch = global.fetch;
  const realWarn = console.warn;
  t.after(() => {
    global.fetch = realFetch;
    console.warn = realWarn;
    live.resetForTests();
  });
  live.resetForTests();
  console.warn = () => {};

  stubFetch((url) =>
    url === live.SSD_URL ? ok(`<html>${SSD_BOX}</html>`) : ok(JSON.stringify([NOV_9])),
  );
  const handler = route();
  await call(handler);

  // Two hours on, TTD has gone down.
  stubFetch(() => ({ ok: false, status: 503, text: async () => "" }));
  const realNow = Date.now;
  Date.now = () => realNow() + 2 * 60 * 60 * 1000;
  try {
    const out = await call(handler);
    assert.equal(out.body.ssd.slot, "1");
    assert.equal(out.body.queue.freeDarshanHours, 15);
  } finally {
    Date.now = realNow;
  }
});
