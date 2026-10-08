// Builds providers/transportHubs.json: where each railway station and
// airport named in providers/locationCodes.js is, and what to call it.
// /api/transport uses it to find the nearest station and airport to a
// place that has none of its own, and to say how far away they are.
//
// Sources - download both, then run from backend/:
//   node tools/build-transport-hubs.js stations.json airports.csv
//   stations.json: https://raw.githubusercontent.com/datameet/railways/master/stations.json
//                  (DataMeet Indian Railways data, ODbL)
//   airports.csv:  https://davidmegginson.github.io/ourairports-data/airports.csv
//                  (OurAirports, public domain)
//
// Only the codes locationCodes.js already uses become hubs: those were
// chosen as railheads with real services and airports with scheduled
// flights, so the nearest hub is always one worth searching.

const fs = require("fs");
const path = require("path");
const { LOCATIONS } = require("../providers/locationCodes");

// Stations renamed since the DataMeet list was made, or missing a
// position in it: their old code, or the town's position (Wikidata,
// from the app's assets/data/india_places.tsv).
const STATION_FALLBACK = {
  CSMT: { name: "Mumbai CSMT", from: "CSTM" },
  PRYJ: { name: "Prayagraj Jn", from: "ALD" },
  VGLJ: { name: "Jhansi", from: "JHS" },
  KLBG: { name: "Kalaburagi", from: "GR" },
  YNRK: { name: "Yog Nagari Rishikesh", from: "RKSH" },
  KRMR: { name: "Karimnagar", at: [18.436, 79.134] },
  SINA: { name: "Srinagar", at: [34.091, 74.806] },
  BRML: { name: "Baramulla", at: [34.209, 74.343] },
  NHLG: { name: "Naharlagun", at: [27.103, 93.701] },
};

// What people call an airport, where OurAirports' town isn't it.
const AIRPORT_NAME = {
  AJL: "Aizawl",
  AYJ: "Ayodhya",
  CCJ: "Kozhikode",
  DED: "Dehradun",
  DHM: "Kangra (Dharamshala)",
  GOI: "Goa (Dabolim)",
  HGI: "Itanagar (Hollongi)",
  IXB: "Bagdogra (Siliguri)",
  IXD: "Prayagraj",
  IXG: "Belagavi",
  JSA: "Jaisalmer",
  KQH: "Kishangarh (Ajmer)",
  KUU: "Kullu (Bhuntar)",
  MYQ: "Mysuru",
  RJA: "Rajahmundry",
  SAG: "Shirdi",
  TCR: "Thoothukudi",
  TEZ: "Tezpur",
};

const KEEP_UPPER = new Set(["JN", "CSMT", "MG", "CST"]);

function titleCase(name) {
  return name
    .toLowerCase()
    .split(/\s+/)
    .map((w) => (KEEP_UPPER.has(w.toUpperCase()) && w.length > 2 ? w.toUpperCase() : w.charAt(0).toUpperCase() + w.slice(1)))
    .join(" ")
    .replace(/\bJn\b/i, "Jn");
}

function csvRow(line) {
  const out = [];
  let cur = "";
  let quoted = false;
  for (const ch of line) {
    if (ch === '"') quoted = !quoted;
    else if (ch === "," && !quoted) {
      out.push(cur);
      cur = "";
    } else cur += ch;
  }
  out.push(cur);
  return out;
}

const round = (n) => Math.round(n * 10000) / 10000;

function main() {
  const [stationsPath, airportsPath] = process.argv.slice(2);
  if (!stationsPath || !airportsPath) {
    console.error("usage: node tools/build-transport-hubs.js stations.json airports.csv");
    process.exit(1);
  }

  const features = JSON.parse(fs.readFileSync(stationsPath, "utf8")).features;
  const stationByCode = new Map();
  for (const f of features) {
    if (f.properties && f.properties.code && f.geometry) stationByCode.set(f.properties.code, f);
  }

  const lines = fs.readFileSync(airportsPath, "utf8").split(/\r?\n/);
  const head = csvRow(lines[0]);
  const col = (k) => head.indexOf(k);
  const airportByCode = new Map();
  for (const line of lines.slice(1)) {
    const f = csvRow(line);
    if (f[col("iso_country")] === "IN" && f[col("iata_code")]) airportByCode.set(f[col("iata_code")], f);
  }

  const stations = {};
  const airports = {};
  const missing = [];

  for (const code of new Set(LOCATIONS.map((l) => l.stationCode).filter(Boolean))) {
    const fallback = STATION_FALLBACK[code];
    const found = stationByCode.get(fallback?.from ?? code);
    if (fallback?.at) {
      stations[code] = [fallback.name, ...fallback.at];
    } else if (found) {
      const [lng, lat] = found.geometry.coordinates;
      stations[code] = [fallback?.name ?? titleCase(found.properties.name), round(lat), round(lng)];
    } else {
      missing.push(`station ${code}`);
    }
  }

  for (const code of new Set(LOCATIONS.map((l) => l.airportCode).filter(Boolean))) {
    const f = airportByCode.get(code);
    if (!f) {
      missing.push(`airport ${code}`);
      continue;
    }
    const city = AIRPORT_NAME[code] || f[col("municipality")] || f[col("name")];
    airports[code] = [city, round(Number(f[col("latitude_deg")])), round(Number(f[col("longitude_deg")]))];
  }

  if (missing.length) {
    console.error("No position for:", missing.join(", "));
    process.exit(1);
  }

  const sorted = (o) => Object.fromEntries(Object.entries(o).sort(([a], [b]) => a.localeCompare(b)));
  const out = {
    _source: "Built by tools/build-transport-hubs.js from DataMeet Indian Railways stations (ODbL) and OurAirports (public domain). [name, lat, lng] per code.",
    stations: sorted(stations),
    airports: sorted(airports),
  };

  const target = path.join(__dirname, "..", "providers", "transportHubs.json");
  fs.writeFileSync(target, JSON.stringify(out, null, 0).replace(/\],"/g, '],\n"') + "\n");
  console.log(`Wrote ${Object.keys(stations).length} stations and ${Object.keys(airports).length} airports to ${target}`);
}

main();
