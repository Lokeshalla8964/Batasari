// Tirumala live, on batasariapp.com/tirumala.html - Lokesh, 10 Nov 2026.
//
// The same reading the app shows (backend/tirumala-live.js: TTD's SSD
// token box and its morning bulletin), asked for every 45 seconds while
// the page is open and on screen. Times and days are India time. A
// reading too old to call live is left out, never shown as now, and
// every text from TTD goes in as text, never as HTML.
(function () {
  "use strict";

  var API = "https://backend-nine-eta-47.vercel.app/api/tirumala/live";
  var EVERY = 45 * 1000;
  var HOUR = 60 * 60 * 1000;
  var SSD_FRESH = 3 * HOUR;
  var BULLETIN_FRESH = 36 * HOUR;
  var YESTERDAY_FRESH = 72 * HOUR;
  var TZ = "Asia/Kolkata";
  var DOWN =
    "TTD's website isn't answering right now. This page tries again every minute - or check tirumala.org.";

  var timer = null;

  function $(id) {
    return document.getElementById(id);
  }

  function setText(id, text) {
    var el = $(id);
    if (el) el.textContent = text;
  }

  function show(id, on) {
    var el = $(id);
    if (el) el.hidden = !on;
  }

  // "2026-11-10": the day it is in India at a moment.
  function indiaDay(ms) {
    return new Intl.DateTimeFormat("en-CA", {
      timeZone: TZ,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    }).format(new Date(ms));
  }

  function addDays(day, n) {
    var d = new Date(day + "T12:00:00Z");
    d.setUTCDate(d.getUTCDate() + n);
    return d.toISOString().slice(0, 10);
  }

  // "2026-11-10" -> "Tue 10 Nov".
  function dayLabel(day) {
    var parts = new Intl.DateTimeFormat("en-GB", {
      timeZone: "UTC",
      weekday: "short",
      day: "numeric",
      month: "short",
    }).formatToParts(new Date(day + "T12:00:00Z"));
    function part(type) {
      for (var i = 0; i < parts.length; i++) if (parts[i].type === type) return parts[i].value;
      return "";
    }
    return part("weekday") + " " + part("day") + " " + part("month");
  }

  // "10:20 pm" today, "Sun 9 Nov, 10:20 pm" on another day.
  function when(iso, now) {
    var ms = Date.parse(iso);
    var clock = new Intl.DateTimeFormat("en-IN", {
      timeZone: TZ,
      hour: "numeric",
      minute: "2-digit",
      hour12: true,
    })
      .format(new Date(ms))
      .replace(/\s*([ap])\.?m\.?$/i, function (_, ap) {
        return " " + ap.toLowerCase() + "m";
      });
    var day = indiaDay(ms);
    return day === indiaDay(now) ? clock : dayLabel(day) + ", " + clock;
  }

  // 78228 -> "78,228"; 123456 -> "1,23,456".
  function count(n) {
    return Number(n).toLocaleString("en-IN");
  }

  // 4.01 -> "₹4.01 Cr"; under a crore, in lakhs.
  function rupees(crore) {
    return crore >= 1 ? "₹" + crore.toFixed(2) + " Cr" : "₹" + Math.round(crore * 1000) / 10 + " L";
  }

  function isNumber(v) {
    return typeof v === "number" && isFinite(v);
  }

  // Draws what is fresh; says whether anything was.
  function render(data, now) {
    var today = indiaDay(now);
    var any = false;

    var ssd = data.ssd;
    var ssdOk = !!(ssd && ssd.readAt && now - Date.parse(ssd.readAt) < SSD_FRESH);
    show("ttd-ssd", ssdOk);
    if (ssdOk) {
      any = true;
      setText("ttd-ssd-time", "Updated " + when(ssd.readAt, now));
      setText("ttd-ssd-slot", ssd.slot ? "Slot " + ssd.slot + " running" : "SSD tokens");

      var day = "";
      if (ssd.date === today) day = "today";
      else if (ssd.date === addDays(today, 1)) day = "tomorrow, " + dayLabel(ssd.date);
      else if (ssd.date) day = dayLabel(ssd.date);
      setText("ttd-ssd-day", day ? "Tokens for " + day : "");
      show("ttd-ssd-day", !!day);

      var left = $("ttd-ssd-left");
      left.hidden = !isNumber(ssd.ticketsLeft);
      if (isNumber(ssd.ticketsLeft)) {
        var out = ssd.ticketsLeft === 0;
        left.textContent = out ? "No tickets left for that day" : count(ssd.ticketsLeft) + " tickets left";
        left.className = "ttd-left " + (out ? "is-out" : "is-open");
      }

      // The numbers are missing - tokens stopped for a festival, say:
      // TTD's own line says why.
      var noteOn = !ssd.slot && !ssd.date && !!ssd.note;
      show("ttd-ssd-note", noteOn);
      if (noteOn) setText("ttd-ssd-note", ssd.note);
    }

    var q = data.queue;
    var queueOk = !!(q && q.postedAt && now - Date.parse(q.postedAt) < BULLETIN_FRESH);
    show("ttd-queue", queueOk);
    if (queueOk) {
      any = true;
      setText("ttd-queue-label", "Free darshan · " + (!q.date || q.date === today ? "today" : dayLabel(q.date)));
      setText("ttd-queue-time", "TTD, " + when(q.postedAt, now));

      var hours = q.freeDarshanHours;
      var to = q.freeDarshanHoursTo;
      show("ttd-queue-hours", isNumber(hours));
      show("ttd-queue-sub", isNumber(hours));
      if (isNumber(hours)) {
        setText(
          "ttd-queue-hours",
          isNumber(to) ? "About " + hours + "–" + to + " hours" : "About " + hours + (hours === 1 ? " hour" : " hours"),
        );
      }

      var where = q.queueNote || (isNumber(q.compartments) ? q.compartments + " compartments full" : "");
      show("ttd-queue-where", !!where);
      setText("ttd-queue-where-text", where);
    }

    var y = data.yesterday;
    var yesterdayOk = !!(y && y.date && now - Date.parse(y.date + "T00:00:00+05:30") < YESTERDAY_FRESH);
    show("ttd-yesterday", yesterdayOk);
    if (yesterdayOk) {
      any = true;
      setText("ttd-yesterday-label", y.date === addDays(today, -1) ? "Yesterday" : dayLabel(y.date));

      var stats = $("ttd-stats");
      stats.textContent = "";
      [
        [y.pilgrims, count, "pilgrims"],
        [y.tonsures, count, "tonsures"],
        [y.hundiCrore, rupees, "hundi"],
      ].forEach(function (s) {
        if (!isNumber(s[0])) return;
        var box = document.createElement("div");
        var value = document.createElement("b");
        var label = document.createElement("span");
        value.textContent = s[1](s[0]);
        label.textContent = s[2];
        box.appendChild(value);
        box.appendChild(label);
        stats.appendChild(box);
      });
    }

    // Today's darshan and seva timings, from TTD's day schedule.
    var sch = data.schedule;
    var scheduleOk = !!(sch && sch.items && sch.items.length && sch.readAt && now - Date.parse(sch.readAt) < BULLETIN_FRESH);
    show("ttd-timings", scheduleOk);
    if (scheduleOk) renderSchedule(sch, now, today);

    // Free, ₹300 and ₹500, in one place.
    show("ttd-tickets", renderTickets(data, now));

    // The bulletin's own post on TTD News - only ever a TTD News link.
    var link = data.sources && data.sources.bulletin;
    if (typeof link === "string" && link.indexOf("https://news.tirumala.org/") === 0) {
      $("ttd-news-link").href = link;
    }

    return any;
  }

  // ---- Today's timings (Lokesh, 10 Nov 2026) ----

  // Minutes into the temple's day: 02:30 Suprabhatam first, past
  // midnight last - as the backend sorts them.
  function dayMinutes(hhmm) {
    var p = String(hhmm).split(":");
    var m = Number(p[0]) * 60 + Number(p[1]);
    return m < 120 ? m + 1440 : m;
  }

  // "19:00" -> "7:00 pm", "00:45" -> "12:45 am".
  function clock12(hhmm) {
    var p = String(hhmm).split(":");
    var h = Number(p[0]);
    return (h % 12 || 12) + ":" + p[1] + " " + (h < 12 ? "am" : "pm");
  }

  function nowDayMinutes(now) {
    var hhmm = new Intl.DateTimeFormat("en-GB", { timeZone: TZ, hour: "2-digit", minute: "2-digit", hourCycle: "h23" }).format(new Date(now));
    return dayMinutes(hhmm);
  }

  function renderSchedule(sch, now, today) {
    var nowDM = nowDayMinutes(now);
    // Before 2 am it is still the previous day's schedule at the temple.
    var live = sch.date === today || (nowDM >= 1440 && sch.date === addDays(today, -1));

    setText("ttd-day", sch.date ? (live ? "" : "TTD's list for ") + dayLabel(sch.date) : sch.weekday || "");

    var list = $("ttd-slots");
    list.textContent = "";
    var nextFound = false;

    sch.items.forEach(function (it) {
      var start = dayMinutes(it.from);
      var end = it.to ? dayMinutes(it.to) : start + 15;
      var state = "";
      if (live) {
        if (nowDM >= start && nowDM < end) state = "is-now";
        else if (nowDM >= end) state = "is-done";
        else if (!nextFound) {
          state = "is-next";
          nextFound = true;
        }
      }

      var li = document.createElement("li");
      li.className = "ttd-slot" + (state ? " " + state : "") + (it.closed ? " is-closed" : "") +
        (/^darshan/i.test(it.name) ? " is-darshan" : "");

      var time = document.createElement("span");
      time.className = "ttd-slot-time";
      time.textContent = clock12(it.from) + (it.to ? " – " + clock12(it.to) : "");

      var name = document.createElement("span");
      name.className = "ttd-slot-name";
      name.textContent = it.name;

      var tags = [];
      if (state === "is-now") tags.push(["Now", "tag-now"]);
      if (state === "is-next") tags.push(["Next", "tag-next"]);
      if (it.closed) tags.push(["Closed to pilgrims", "tag-closed"]);
      tags.forEach(function (t) {
        var s = document.createElement("span");
        s.className = "ttd-slot-tag " + t[1];
        s.textContent = t[0];
        name.appendChild(s);
      });

      li.appendChild(time);
      li.appendChild(name);
      list.appendChild(li);
    });
  }

  // ---- Temple music: plays by itself, very low (Lokesh, 10 Nov 2026) ----
  // Our own track. Browsers allow sound only after the visitor's first tap
  // or key, so it starts at once where allowed and otherwise on that first
  // tap. The small speaker mutes it, and the choice is remembered.
  var MUTE_KEY = "batasari.templeMusic.muted";
  var VOLUME = 0.25;
  var audio = $("ttd-audio");
  var sound = $("ttd-sound");

  function mutedByChoice() {
    try {
      return localStorage.getItem(MUTE_KEY) === "1";
    } catch (e) {
      return false;
    }
  }

  function rememberMuted(on) {
    try {
      localStorage.setItem(MUTE_KEY, on ? "1" : "0");
    } catch (e) {}
  }

  function startMusic() {
    if (!audio || mutedByChoice() || document.hidden) return;
    audio.volume = VOLUME;
    var playing = audio.play();
    if (playing && playing.catch) playing.catch(function () {});
  }

  function showSound() {
    var on = !audio.paused;
    sound.classList.toggle("is-off", !on);
    sound.setAttribute("aria-pressed", String(!on));
    sound.setAttribute("aria-label", on ? "Mute temple music" : "Play temple music");
  }

  if (audio && sound) {
    var firstTap = function () {
      document.removeEventListener("pointerdown", firstTap, true);
      document.removeEventListener("keydown", firstTap, true);
      startMusic();
    };
    document.addEventListener("pointerdown", firstTap, true);
    document.addEventListener("keydown", firstTap, true);

    sound.addEventListener("click", function () {
      if (audio.paused) {
        rememberMuted(false);
        startMusic();
      } else {
        rememberMuted(true);
        audio.pause();
      }
    });

    audio.addEventListener("play", showSound);
    audio.addEventListener("pause", showSound);

    // Quiet while the tab is in the background; back when it returns.
    document.addEventListener("visibilitychange", function () {
      if (document.hidden) audio.pause();
      else if (audio.currentTime > 0) startMusic();
    });

    startMusic();
    showSound();
  }

  // ---- Darshan tickets: Free, ₹300, ₹500 (Lokesh's sketch, 10 Nov 2026) ----
  var MONTH_NAMES = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  var MONTH_FULL = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
    "October", "November", "December"];

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  // "2027-01" -> [2027, 1]; whether that month has ended in India;
  // "Jan 2027"; "January".
  function ym(s) {
    var p = String(s).split("-");
    return [Number(p[0]), Number(p[1])];
  }
  function monthOver(s, now) {
    var v = ym(s);
    return now >= Date.UTC(v[0], v[1], 1) - 5.5 * HOUR;
  }
  function monthShort(s) {
    var v = ym(s);
    return MONTH_NAMES[v[1] - 1] + " " + v[0];
  }
  function monthFull(s) {
    return MONTH_FULL[ym(s)[1] - 1];
  }

  // One card: the price, the name, the light, three columns, a line.
  function ticketCard(o) {
    var card = el("div", "dt dt-" + o.state);
    var top = el("div", "dt-top");
    top.appendChild(el("div", "dt-price " + o.priceClass, o.price));
    var name = el("div", "dt-name");
    name.appendChild(el("h3", null, o.name));
    name.appendChild(el("p", null, o.sub));
    top.appendChild(name);
    var status = el("span", "dt-status");
    status.appendChild(el("i"));
    status.appendChild(document.createTextNode(o.label));
    top.appendChild(status);
    card.appendChild(top);

    var cols = el("div", "dt-cols");
    o.cols.forEach(function (c) {
      var col = el("div", c[2] || "");
      var label = el("span");
      if (c[2] === "c-live" || c[2] === "c-hours") label.appendChild(el("i"));
      label.appendChild(document.createTextNode(c[0]));
      col.appendChild(label);
      col.appendChild(el("b", c[3] || "", c[1]));
      cols.appendChild(col);
    });
    card.appendChild(cols);
    card.appendChild(el("p", "dt-foot", o.foot));
    return card;
  }

  function freeCard(data, now) {
    var ssd = data.ssd;
    var q = data.queue;
    var ssdOk = !!(ssd && ssd.readAt && now - Date.parse(ssd.readAt) < SSD_FRESH);
    // The schedule is on the same TTD page: read lately means the page was.
    var sch = data.schedule;
    var pageRead = !!(sch && sch.readAt && now - Date.parse(sch.readAt) < SSD_FRESH);
    var queueOk = !!(q && q.postedAt && now - Date.parse(q.postedAt) < BULLETIN_FRESH && isNumber(q.freeDarshanHours));
    var hours = !queueOk ? "–" : isNumber(q.freeDarshanHoursTo)
      ? q.freeDarshanHours + "–" + q.freeDarshanHoursTo : "~" + q.freeDarshanHours;
    var left = ssdOk ? ssd.ticketsLeft : null;
    var day = ssdOk && ssd.date ? dayLabel(ssd.date) : "";
    var queueLine = queueOk ? " Without a token, the queue is about " + hours.replace("~", "") + " hours." : "";

    var state, label, foot;
    if (ssdOk && isNumber(left) && left > 0) {
      state = "green";
      label = "Available";
      foot = "Tokens for " + day + " are being given now - free at TTD's counters in Tirupati, first come first served.";
    } else if (ssdOk && isNumber(left)) {
      state = "red";
      label = "Finished";
      foot = "Tokens for " + day + " are over." + queueLine + " Free at TTD's counters in Tirupati.";
    } else if (ssdOk) {
      state = "grey";
      label = "Not open yet";
      foot = ssd.note || "TTD isn't showing SSD tokens right now." + queueLine;
    } else if (pageRead) {
      // TTD's page was read just now and has no SSD box (at night, or a
      // festival): say just that - no light, no guess. TTD's terms: its
      // information is shown as it is (Lokesh, 10 Nov 2026).
      state = "none";
      label = "Not shown now";
      foot = "TTD isn't showing SSD tokens on tirumala.org right now." + queueLine;
    } else {
      state = "none";
      label = "See TTD's site";
      foot = "SSD token details aren't showing here right now - see tirumala.org." + queueLine;
    }

    return ticketCard({
      state: state, label: label, price: "Free", priceClass: "p-free",
      name: "Sarva Darshan", sub: "Free SSD token",
      cols: [
        ["Live", ssdOk && ssd.slot ? "Slot " + ssd.slot : "–", "c-live"],
        ["Tokens left", isNumber(left) ? count(left) : "–", "", left === 0 ? "r" : ""],
        ["Hours", hours, "c-hours"],
      ],
      foot: foot,
    });
  }

  function saleCard(quota, kind, now) {
    var isSrivani = kind === "srivani";
    var o = {
      price: isSrivani ? "₹500" : "₹300",
      priceClass: isSrivani ? "p-500" : "p-300",
      name: isSrivani ? "VIP Break Darshan" : "Special Entry Darshan",
      sub: isSrivani ? "Srivani Trust · ₹10,000 donation" : "Booked online",
    };
    var at = quota && quota[kind] ? Date.parse(quota[kind]) : NaN;

    // TTD's notice says when a sale opens - never how many tickets are
    // left (that's only after login on TTD's site). So the card says what
    // the notice says and nothing more: no "on sale now", no light we
    // can't know. TTD's terms: its information is shown as it is (Lokesh,
    // 10 Nov 2026).
    if (!isFinite(at) || monthOver(quota.forMonth, now)) {
      o.state = "none";
      o.label = "See TTD's site";
      o.cols = [["Next sale", "–"], ["For", "–"], ["Book", "Online"]];
      o.foot = "TTD announces each month's sale date on TTD News. It shows here once TTD posts it.";
    } else if (now < at) {
      o.state = "grey";
      o.label = "Not open yet";
      o.cols = [["Next sale", dayLabel(indiaDay(at)).replace(/^\w+ /, "")], ["For", monthShort(quota.forMonth)], ["Book", "Online"]];
      o.foot = "Goes on sale " + when(new Date(at).toISOString(), 0) + " on TTD's site.";
    } else {
      o.state = "none";
      o.label = "Sale opened";
      o.cols = [["Opened", dayLabel(indiaDay(at)).replace(/^\w+ /, "")], ["For", monthShort(quota.forMonth)], ["Left", "See TTD"]];
      o.foot = monthFull(quota.forMonth) + "'s tickets went on sale " + when(new Date(at).toISOString(), 0) +
        ", as per TTD's notice. See how many are left on TTD's site.";
    }
    return ticketCard(o);
  }

  // Draws the three cards; false when there's nothing to show yet.
  function renderTickets(data, now) {
    var box = $("dt-cards");
    if (!box) return false;
    if (!data.ssd && !data.queue && !data.quota) return false;

    box.textContent = "";
    box.appendChild(freeCard(data, now));
    box.appendChild(saleCard(data.quota, "sed300", now));
    box.appendChild(saleCard(data.quota, "srivani", now));

    var link = data.quota && data.quota.link;
    if (typeof link === "string" && link.indexOf("https://news.tirumala.org/") === 0) {
      $("dt-quota-link").href = link;
    }
    return true;
  }

  function anythingShown() {
    return !$("ttd-ssd").hidden || !$("ttd-queue").hidden || !$("ttd-yesterday").hidden;
  }

  function status(text) {
    setText("ttd-status", text);
    show("ttd-status", !!text);
  }

  // A refresh that failed: the dot goes grey and the last reading
  // stays. With nothing on screen yet, say so.
  function failed() {
    $("ttd-dot").classList.add("is-stale");
    if (!anythingShown()) status(DOWN);
  }

  function load() {
    fetch(API, { cache: "no-store" })
      .then(function (r) {
        if (!r.ok) throw new Error("HTTP " + r.status);
        return r.json();
      })
      .then(function (data) {
        if (data && data.success && render(data, Date.now())) {
          $("ttd-dot").classList.remove("is-stale");
          status("");
        } else {
          failed();
        }
      })
      .catch(failed);
  }

  function stop() {
    if (timer) clearInterval(timer);
    timer = null;
  }

  function start() {
    stop();
    load();
    timer = setInterval(load, EVERY);
  }

  // No asking while the tab is in the background; a fresh look the
  // moment it comes back.
  document.addEventListener("visibilitychange", function () {
    if (document.hidden) stop();
    else start();
  });

  start();
})();
