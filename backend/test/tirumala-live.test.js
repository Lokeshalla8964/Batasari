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

// ---- TTD news (Lokesh, 14 Dec 2026): TTD's own headlines, as posted on
// news.tirumala.org between 27 Nov and 13 Dec 2026.
const ttdPost = (id, date, title) => ({
  id,
  date_gmt: date,
  link: `https://news.tirumala.org/post-${id}/`,
  title: { rendered: title },
});
const NEWS = [
  ttdPost(1, "2026-12-13T15:08:00", "SRI PADMAVATHI AMMAVARU BLESSES DEVOTEES ON ASWA VAHANAM _ అశ్వవాహనంపై వీరలక్ష్మి అలంకారంలో శ్రీ పద్మావతి అమ్మవారి దివ్యదర్శనం"),
  ttdPost(2, "2026-12-13T11:56:00", "SV MUSEUM TO REMAIN CLOSED ON DECEMBER 15 _ డిసెంబర్ 15న ఎస్వీ మ్యూజియం సందర్శన తాత్కాలికంగా నిలిపివేత"),
  ttdPost(3, "2026-12-13T03:35:00", "Total pilgrims who had darshan on 12.12.2026: 82,868"),
  ttdPost(4, "2026-12-12T10:13:00", "MARCH 2027 DARSHAN AND ACCOMMODATION QUOTA DETAILS _ మార్చి నెల దర్శన మరియు వసతి కోటా విడుదల వివరాలు"),
  ttdPost(5, "2026-12-11T16:41:00", "HCL CHAIRPERSON DONATES RS.5 CRORE TO TTD _ టీటీడీకి రూ.5 కోట్లు విరాళం"),
  ttdPost(6, "2026-12-11T12:22:00", "KARTHIKA MASA PUJAS PERFORMED TO AKKAGARLU TEMPLE ON FIRST GHAT ROAD _ కనుమ రహదారిలో వైభవంగా అక్కగార్లకు కార్తీకమాస పూజలు"),
  ttdPost(7, "2026-12-11T09:30:00", "ELABORATE SECURITY ARRANGEMENTS FOR VAIKUNTHA DWARA DARSHAN &#8211; TTD ADDITIONAL EO _ వైకుంఠ ద్వార దర్శనాలకు పగడ్భందీగా భద్రతా ఏర్పాట్లు"),
  ttdPost(8, "2026-12-11T05:17:00", "డిసెంబరు 16 నుండి జనవరి 14వ తేదీ వరకు ధనుర్మాసం _ DHANURMASAM TO COMMENCE FROM DECEMBER 16"),
  ttdPost(9, "2026-12-07T10:00:00", "KOIL ALWAR TIRUMANJANAM TO BE PERFORMED AT SRIVARI TEMPLE ON DECEMBER 15"),
  ttdPost(10, "2026-12-01T10:00:00", "KOIL ALWAR TIRUMANJANAM HELD AT TIRUCHANUR: KARTHIKA BRAHMOTSAVAMS FROM DECEMBER 6"),
  ttdPost(11, "2026-11-29T10:00:00", "KOIL ALWAR TIRUMANJANAM AT SRI PADMAVATHI AMMAVARI TEMPLE ON DECEMBER 1"),
  ttdPost(12, "2026-11-28T10:00:00", "ENSURE SALE OF QUALITY TURMERIC AND VERMILION AT FOOTPATH ROUTES"),
  ttdPost(13, "2026-11-27T10:00:00", "VAIKUNTHA DWARA DARSHAN TICKETS AND TOKENS RELEASE SCHEDULE"),
  // The same notice posted twice.
  ttdPost(14, "2026-11-27T09:00:00", "VAIKUNTHA DWARA DARSHAN TICKETS AND TOKENS RELEASE SCHEDULE"),
  // A Telugu-only post: one about tickets, one about a procession.
  ttdPost(15, "2026-11-26T10:00:00", "శ్రీవాణి టికెట్ల కోటా విడుదల"),
  ttdPost(16, "2026-11-26T09:00:00", "సుగంధ పరిమళాల నడుమ సిరులతల్లికి వైభవంగా స్నపన తిరుమంజనం"),
  // Older than 30 days on 14 Dec.
  ttdPost(17, "2026-10-20T10:00:00", "NO RECOMMENDATION LETTERS WILL BE ACCEPTED DURING MODEL CODE OF CONDUCT"),
];
const DEC_14 = Date.parse("2026-12-14T06:00:00Z");

test("TTD news keeps the notices that change a pilgrim's plans, newest first", () => {
  const news = live.pickNews(NEWS, DEC_14);

  assert.deepEqual(
    news.map((n) => n.title),
    [
      "SV Museum to Remain Closed on December 15",
      "March 2027 Darshan and Accommodation Quota Details",
      "Dhanurmasam to Commence from December 16",
      "Koil Alwar Tirumanjanam to Be Performed at Srivari Temple on December 15",
      "Vaikuntha Dwara Darshan Tickets and Tokens Release Schedule",
      "శ్రీవాణి టికెట్ల కోటా విడుదల",
    ],
  );
  assert.equal(news[0].titleTe, "డిసెంబర్ 15న ఎస్వీ మ్యూజియం సందర్శన తాత్కాలికంగా నిలిపివేత");
  assert.equal(news[0].postedAt, "2026-12-13T11:56:00.000Z");
  assert.equal(news[0].link, "https://news.tirumala.org/post-2/");
  assert.equal(news[5].titleTe, null);
});

test("TTD news: other notices a pilgrim needs are kept too", () => {
  const kept = (title) => live.pickNews([ttdPost(1, "2026-12-13T10:00:00", title)], DEC_14).length === 1;

  for (const title of [
    "ARJITHA SEVAS CANCELLED ON DECEMBER 30",
    "SRINIVASA DIVYA ANUGRAHA HOMAM TO BE TEMPORARILY SUSPENDED FROM DECEMBER 20 TO 29",
    "VIP BREAK DARSHAN CANCELLED ON JANUARY 1",
    "SSD TOKENS ISSUANCE SUSPENDED TILL JANUARY 2",
    "ANGAPRADAKSHINAM TOKENS FOR FEBRUARY ON DECEMBER 22",
    "SECOND GHAT ROAD CLOSED FOR REPAIRS ON DECEMBER 18",
    "HEAVY RUSH IN TIRUMALA",
    "NO RECOMMENDATION LETTERS WILL BE ACCEPTED DURING MODEL CODE OF CONDUCT",
    "IMPORTANT RELIGIOUS EVENTS IN TIRUMALA DURING DECEMBER",
  ]) {
    assert.ok(kept(title), title);
  }
  for (const title of [
    "TTD RELEASES FOUR BOOKS ON SPIRITUALITY AND KNOWLEDGE",
    "UNION MINISTER OFFERS PRAYERS TO GODDESS PADMAVATHI",
    "TTD ONLINE E-AUCTION OF SILK SAREES FROM NOVEMBER 23 TO 25",
    "SRIVARI LADDU AND VADA DISTRIBUTION TO RETIRED TTD EMPLOYEES FROM NOVEMBER 7 TO 20",
    "KOIL ALWAR TIRUMANJANAM PERFORMED AT SRI KODANDARAMA SWAMY TEMPLE",
  ]) {
    assert.ok(!kept(title), title);
  }
});

test("TTD's capitals become an easy headline; ordinary case is left alone", () => {
  assert.equal(live.headlineCase("SV MUSEUM TO REMAIN CLOSED ON DECEMBER 15"), "SV Museum to Remain Closed on December 15");
  assert.equal(live.headlineCase("TTD EO'S MESSAGE TO NRI DEVOTEES"), "TTD EO's Message to NRI Devotees");
  assert.equal(live.headlineCase("Rs.10 LAKH DONATION TO SV GO SAMRAKSHANA SHALA"), "Rs.10 Lakh Donation to SV Go Samrakshana Shala");
  assert.equal(live.headlineCase("Total pilgrims who had darshan on 12.12.2026"), "Total pilgrims who had darshan on 12.12.2026");
});

test("TTD news: nothing usable gives an empty list, never an error", () => {
  assert.deepEqual(live.pickNews(null, DEC_14), []);
  assert.deepEqual(live.pickNews([{}, { title: {} }, ttdPost(1, "not a date", "VIP BREAK DARSHAN CANCELLED")], DEC_14), []);
  // A link that isn't TTD's is not passed on.
  const odd = { ...ttdPost(2, "2026-12-13T10:00:00", "VIP BREAK DARSHAN CANCELLED"), link: "https://elsewhere.example/x" };
  assert.equal(live.pickNews([odd], DEC_14)[0].link, "https://news.tirumala.org/");
});

// ---- Old notices leave each day (Lokesh, 20 Dec 2026: "everyday date to
// date news and remove old ones daily"): TTD's notices as they stood on 20
// Dec 2026, and short parts of their own texts.
const REAL = [
  ttdPost(341591, "2026-12-16T13:07:58", "DHANURMASAM BEGINS ON DECEMBER 16 _ నేటి నుండి జనవరి 14వ తేదీ వరకు ధనుర్మాసం"),
  ttdPost(341522, "2026-12-15T16:14:04", "DHANURMASAM CELEBRATIONS IN TTD LOCAL TEMPLES FROM DECEMBER 16 _ టీటీడీ స్థానిక ఆలయాల్లో డిసెంబరు 16 నుంచి ధనుర్మాస వేడుకలు"),
  ttdPost(341239, "2026-12-13T11:56:24", "SV MUSEUM TO REMAIN CLOSED ON DECEMBER 15 _ డిసెంబర్ 15న ఎస్వీ మ్యూజియం సందర్శన తాత్కాలికంగా నిలిపివేత"),
  ttdPost(341050, "2026-12-12T10:13:40", "MARCH 2027 DARSHAN AND ACCOMMODATION QUOTA DETAILS _ మార్చి నెల దర్శన మరియు వసతి కోటా విడుదల వివరాలు"),
  ttdPost(340793, "2026-12-11T05:17:32", "డిసెంబరు 16 నుండి జనవరి 14వ తేదీ వరకు ధనుర్మాసం _ DHANURMASAM TO COMMENCE FROM DECEMBER 16"),
  ttdPost(340026, "2026-12-07T10:00:12", "KOIL ALWAR TIRUMANJANAM TO BE PERFORMED AT SRIVARI TEMPLE ON DECEMBER 15 _ డిసెంబర్ 15న శ్రీవారి ఆలయంలో కోయిల్ ఆళ్వార్ తిరుమంజనం"),
  ttdPost(339477, "2026-12-03T11:13:40", "SRINIVASA DIVYA ANUGRAHA HOMAM TO BE TEMPORARILY SUSPENDED FROM DECEMBER 20 TO 29 _ వైకుంఠ ద్వార దర్శనాల నేపథ్యంలో శ్రీ శ్రీనివాస దివ్య అనుగ్రహ హోమం తాత్కాలిక నిలుపుదల"),
  ttdPost(339334, "2026-11-30T10:56:29", "IMPORTANT RELIGIOUS EVENTS IN TIRUMALA DURING DECEMBER _ డిసెంబర్ నెలలో తిరుమలలో విశేష పర్వ దినాలు"),
  ttdPost(339151, "2026-11-27T07:12:14", "VAIKUNTHA DWARA DARSHAN TICKETS AND TOKENS RELEASE SCHEDULE _ వైకుంఠ ద్వార దర్శనాల టికెట్లు, టోకెన్ల విడుదల వివరాలు"),
];
const REAL_TEXTS = new Map([
  [341522, "<p>Tirupati, December 15, 2026: TTD will conduct special Dhanurmasam rituals in its local temples from December 16 to January 14, 2027. From December 17, Tiruppavai recitation will replace Suprabhatam in selected temples.</p>"],
  [341050, "<p>Tirumala, 12 December 2026: TTD will release the online quota of various darshan tickets and accommodation for the month of March next as detailed below.</p><p>The online quota for Arjitha Sevas will be released on December 19 at 10 AM. Devotees can register online for the electronic dip process until 10 AM on December 21.</p><p>The quota for Special Entry Darshan (SED) tickets will be released online on December 24 at 10 AM and the Accommodation Quota for Tirumala and Tirupati at 3 PM.</p>"],
  [339334, "<p>Tirumala, 30 November 2026: The details of the important religious events to be observed in Tirumala during December are as follows: December 9: Commencement of Adhyayanotsavams at Srivari Temple. December 16: Commencement of Dhanurmasam. December 20: Vaikuntha Ekadasi. December 29: Pedda Sattumora at Srivari Temple.</p>"],
  [339151, "<p>Tirumala, 27 November 2026: The release schedule for various darshan tickets and tokens for 10-day Vaikuntha Dwara Darshan, to be conducted at the Sri Venkateswara Swamy Temple in Tirumala from December 20 to 29, is as follows: &#8226; November 28: Srivani Darshan tickets will be released at 10 AM. &#8226; December 1 to 5: Devotees can register for the E-DIP for Slotted Sarva Darshan tokens.</p>"],
]);
// A moment, India time.
const india = (local) => Date.parse(`${local}+05:30`);

test("20 Dec: a notice whose day has gone is not shown; the rest keep their last day", () => {
  const news = live.pickNews(REAL, Date.parse("2026-12-20T16:50:17Z"), { bodies: REAL_TEXTS });

  assert.deepEqual(
    news.map((n) => [n.title, n.endsOn]),
    [
      // The Telugu headline gives the end: "నేటి నుండి జనవరి 14వ తేదీ వరకు".
      ["Dhanurmasam Begins on December 16", "2027-01-14"],
      // "From December 16" has no end; the notice's text has: 14 Jan 2027.
      ["Dhanurmasam Celebrations in TTD Local Temples from December 16", "2027-01-14"],
      // No day in the headline; the last release in the notice is 24 Dec.
      ["March 2027 Darshan and Accommodation Quota Details", "2026-12-24"],
      ["Dhanurmasam to Commence from December 16", "2027-01-14"],
      ["Srinivasa Divya Anugraha Homam to Be Temporarily Suspended from December 20 to 29", "2026-12-29"],
      ["Important Religious Events in Tirumala During December", "2026-12-29"],
      ["Vaikuntha Dwara Darshan Tickets and Tokens Release Schedule", "2026-12-29"],
    ],
    "SV Museum closed on 15 Dec and Koil Alwar Tirumanjanam on 15 Dec are over",
  );
});

test("each India midnight takes away the notices whose last day was the day before", () => {
  const news = live.pickNews(REAL, india("2026-12-20T22:20:00"), { bodies: REAL_TEXTS });
  const on = (local) => live.currentNews(news, india(local)).length;

  assert.equal(on("2026-12-24T23:59:59"), 7);
  assert.equal(on("2026-12-25T00:00:00"), 6, "the March quota's last release was 24 Dec");
  assert.equal(on("2026-12-29T23:59:59"), 6, "the homam stays suspended through the 29th");
  assert.equal(on("2026-12-30T00:00:00"), 3, "the three Dhanurmasam notices, until 14 Jan");
  assert.equal(on("2027-01-15T00:00:00"), 0);
});

test("a notice is never dropped early when TTD's own text can't be read", () => {
  const news = live.pickNews(REAL, Date.parse("2026-12-20T16:50:17Z"));

  assert.equal(news.length, 7);
  for (const id of [341050, 339334, 339151]) {
    assert.equal(news.find((n) => n.id === id).endsOn, null, `${id}: no day in its headline, so the age rule`);
  }
});

test("the last day, as TTD words it", () => {
  const last = (title, posted = "2026-12-01", options) => live.lastDayOf([title], posted, options);

  assert.equal(last("SV MUSEUM TO REMAIN CLOSED ON DECEMBER 15"), "2026-12-15");
  assert.equal(last("HOMAM SUSPENDED FROM DECEMBER 20 TO 29"), "2026-12-29");
  assert.equal(last("TOKENS FROM 20 TO 29 DECEMBER"), "2026-12-29");
  assert.equal(last("ARJITHA SEVAS CANCELLED ON 20TH AND 21ST DECEMBER"), "2026-12-21");
  assert.equal(last("BREAK DARSHAN CANCELLED ON DECEMBER 15, 16 AND 17"), "2026-12-17");
  assert.equal(last("VAIKUNTHA DWARA DARSHAN FROM DECEMBER 30 TO JANUARY 8"), "2027-01-08", "into the new year");
  assert.equal(last("SEVAS ON DECEMBER 30 TO 2"), "2027-01-02");
  assert.equal(last("SED TICKETS ON DECEMBER 24 AT 10 AM"), "2026-12-24", "10 AM is a time, not a day");
  assert.equal(last("SEVAS CANCELLED ON DECEMBER 30", "2027-01-02"), "2026-12-30", "the December just gone");
  assert.equal(last("SSD TOKENS ISSUANCE SUSPENDED TILL JANUARY 2", "2026-12-13"), "2027-01-02");
  assert.equal(last("డిసెంబర్ 15న ఎస్వీ మ్యూజియం సందర్శన తాత్కాలికంగా నిలిపివేత", "2026-12-13"), "2026-12-15");
  assert.equal(last("డిసెంబరు 20 నుండి 29 వరకు హోమం టికెట్ల జారీ ఉండదు", "2026-12-03"), "2026-12-29");

  // No end: these stay as long as a notice with no day at all.
  assert.equal(last("SSD TOKENS FROM DECEMBER 30"), null);
  assert.equal(last("TIRUPPAVAI FROM DECEMBER 17 ONWARDS"), null);
  assert.equal(last("NO RECOMMENDATION LETTERS FROM DECEMBER 1 UNTIL FURTHER ORDERS"), null);
  assert.equal(last("MARCH 2027 DARSHAN AND ACCOMMODATION QUOTA DETAILS"), null, "a month, not a day");
  assert.equal(last("IMPORTANT RELIGIOUS EVENTS IN TIRUMALA DURING DECEMBER"), null);
  assert.equal(last(""), null);

  // In a notice's own text, its dateline and what is already past don't count.
  assert.equal(last("Tirumala, 12 December 2026: the quota will be released today.", "2026-12-12", { laterOnly: true }), null);
  assert.equal(last("Tirumala, 12 December 2026: released on December 24.", "2026-12-12", { laterOnly: true }), "2026-12-24");
});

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
  // The notices are read on 14 Dec, an hour after TTD posted them.
  let newsTime = DEC_14;
  live.setNewsClockForTests(() => newsTime);
  const gmt = (ms) => new Date(ms).toISOString().slice(0, 19);

  const asked = stubFetch((url) =>
    url === live.SSD_URL ? ok(`<html>${SSD_BOX}${SCHEDULE_BOX}</html>`)
      : url === live.QUOTA_API ? ok(JSON.stringify([NOV_9, JAN_QUOTA]))
      : url === live.NEWS_API ? ok(JSON.stringify(NEWS.map((p) => ({ ...p, date_gmt: gmt(DEC_14 - 3600e3) }))))
      // The page before: one older notice, five days old.
      : url === live.NEWS_OLDER
        ? ok(JSON.stringify([{ ...ttdPost(99, "2026-12-01T06:00:00", "Vaikuntha Dwara Darshan Tokens From December 30"), date_gmt: gmt(DEC_14 - 5 * 864e5) }]))
      // The whole text of the quota notice, whose headline names no day.
      : url.startsWith(live.NEWS_BODIES)
        ? ok(JSON.stringify([{ id: 4, content: { rendered: "<p>Tirumala, 12 December 2026: Special Entry Darshan tickets will be released online on December 24 at 10 AM.</p>" } }]))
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
  assert.equal(first.body.news[0].title, "SV Museum to Remain Closed on December 15");
  assert.equal(first.body.news.length, 8, "every notice, now an hour old, and the older page's one; the procession and donation left out");
  assert.equal(first.body.news.at(-1).title, "Vaikuntha Dwara Darshan Tokens From December 30");
  assert.equal(first.body.news.find((n) => n.id === 4).endsOn, "2026-12-24", "from the notice's own text");
  assert.equal(first.body.news[0].endsOn, "2026-12-15");
  assert.ok(first.body.newsReadAt);
  assert.equal(first.body.sources.news, "https://news.tirumala.org/");
  // The texts of only the notices whose headline names no last day.
  const texts = asked.filter((u) => u.startsWith(live.NEWS_BODIES));
  assert.equal(texts.length, 1);
  assert.deepEqual(texts[0].slice(live.NEWS_BODIES.length).split(",").map(Number).sort((a, b) => a - b), [4, 13, 15, 17, 99]);
  assert.equal(asked.length, 6);

  // Asked again at once: served from memory, TTD is not asked again.
  await call(handler);
  assert.equal(asked.length, 6);

  // India's midnight into 16 Dec: what was on the 15th is gone, without
  // TTD being asked again.
  newsTime = india("2026-12-16T00:00:00");
  const next = await call(handler);
  assert.equal(next.body.news.length, 6);
  assert.ok(!next.body.news.some((n) => /December 15/.test(n.title)));
  newsTime = india("2026-12-25T00:00:00");
  assert.ok(!(await call(handler)).body.news.some((n) => n.id === 4), "the quota's last release was 24 Dec");
  assert.equal(asked.length, 6);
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
    news: [],
    newsReadAt: null,
    sources: { ssd: live.SSD_URL, bulletin: "https://news.tirumala.org/", news: "https://news.tirumala.org/" },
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
