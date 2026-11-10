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

    // The bulletin's own post on TTD News - only ever a TTD News link.
    var link = data.sources && data.sources.bulletin;
    if (typeof link === "string" && link.indexOf("https://news.tirumala.org/") === 0) {
      $("ttd-news-link").href = link;
    }

    return any;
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
