// Cricket rules. No networking or drawing here: lib/rooms.js runs an action,
// then sends publicState() to everyone in the room, and the page animates it.
//
// A ball goes:  pickBowler (first ball of an over) -> bowl (bowler picks the
// delivery) -> live (ball is in the air; batter taps a shot) -> anim (everyone
// watches what happened) -> next ball.
//
// The page plays the delivery on each device and measures the tap against the
// moment the ball reaches the bat, so network lag does not spoil timing.

const { ROSTER, BY_ID } = require('./roster');

let random = Math.random;

const SETTINGS = {
  mode: ['captains', 'solo'], // captains: draft a team and control all of it; solo: one cricketer each
  overs: [1, 2, 3, 5, 10, 20],
  teamSize: [2, 3, 5, 7, 11], // captains mode only; in solo mode it is the number of friends per side
  timer: [10, 15, 20, 30], // seconds to choose a bowler or delivery
};
const DEFAULTS = { mode: 'captains', overs: 2, teamSize: 5, timer: 15 };
const MAX_PEOPLE = 30;
const PITCH_HALF = 10.06; // metres from the middle of the pitch to each set of stumps
const BOUNDARY = 65;

const MS = {
  aiPick: 900,
  aiBowl: 1300,
  leaveGrace: 2500, // a human batter who never taps has left the ball
  break: 12000,
  draftHuman: 30000,
};

// What a bowler can bowl. kmh is a range; flight is how long, in game time,
// the ball takes from the hand to the bat; length decides where it pitches.
const DELIVERIES = {
  pace: {
    quick: { label: 'Fast', kmh: [138, 150], flight: 950, length: 'good' },
    slower: { label: 'Slower ball', kmh: [106, 118], flight: 1300, length: 'good' },
    yorker: { label: 'Yorker', kmh: [134, 146], flight: 1000, length: 'yorker' },
    bouncer: { label: 'Bouncer', kmh: [136, 148], flight: 1000, length: 'short' },
  },
  spin: {
    stock: { label: 'Stock ball', kmh: [84, 90], flight: 1300, length: 'good', turn: 1 },
    flighted: { label: 'Flighted', kmh: [74, 80], flight: 1500, length: 'full', turn: 1.25 },
    quicker: { label: 'Quicker one', kmh: [95, 101], flight: 1100, length: 'good', turn: 0.3 },
    wrong: { label: 'Wrong’un', kmh: [82, 88], flight: 1350, length: 'good', turn: -1.3 },
  },
};
const LINES = ['off', 'stumps', 'leg'];
const SHOTS = ['defend', 'drive', 'loft'];
const RUNUP = { fast: 1500, medium: 1350, off: 1000, leg: 1000 };

// How forgiving the timing is, per delivery, for [defend, drive, loft].
const WINDOW = {
  quick: [1, 1, 0.95], slower: [1.1, 0.95, 0.85], yorker: [0.9, 0.7, 0.65], bouncer: [0.95, 0.7, 1],
  stock: [1.1, 1, 0.95], flighted: [1.1, 1.05, 1.1], quicker: [0.95, 0.9, 0.85], wrong: [0.85, 0.8, 0.8],
};

// Chances of each result once bat meets ball (weights, not percentages).
const TABLE = {
  defend: {
    perfect: { 0: 70, 1: 28, 2: 2 },
    good: { 0: 70, 1: 25, out: 3 },
    edge: { 0: 50, 1: 25, 4: 5, out: 20 },
  },
  drive: {
    perfect: { 1: 14, 2: 14, 3: 6, 4: 62, out: 2 },
    good: { 0: 12, 1: 38, 2: 22, 3: 5, 4: 20, out: 3 },
    edge: { 0: 30, 1: 28, 2: 6, 4: 10, out: 26 },
  },
  loft: {
    perfect: { 2: 6, 4: 22, 6: 62, out: 8 },
    good: { 1: 14, 2: 14, 4: 26, 6: 22, out: 24 },
    edge: { 0: 15, 1: 25, 2: 6, 4: 8, 6: 4, out: 42 },
  },
};

// Where the fielders stand: [name, angle, distance from the batter].
// Angle 0 is straight back past the bowler; positive is the off side.
const FIELDS = {
  pace: [['Slip', 158, 17], ['Gully', 122, 21], ['Point', 92, 27], ['Cover', 55, 29], ['Mid-off', 18, 31],
    ['Mid-on', -18, 31], ['Midwicket', -58, 30], ['Fine leg', -152, 50], ['Third man', 150, 50]],
  spin: [['Slip', 165, 9], ['Point', 95, 24], ['Cover', 55, 27], ['Mid-off', 18, 29], ['Mid-on', -18, 29],
    ['Midwicket', -62, 28], ['Square leg', -98, 24], ['Deep midwicket', -55, 60], ['Long-off', 14, 62]],
};
const KEEPER = { pace: ['Keeper', 180, 5], spin: ['Keeper', 180, 1.6] };

// ---------- small helpers ----------
const kindOf = (type) => (type === 'off' || type === 'leg' ? 'spin' : 'pace');
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const between = (a, b) => a + random() * (b - a);
const angleDiff = (a, b) => Math.abs((((a - b) % 360) + 540) % 360 - 180);

function weighted(table) {
  const entries = Object.entries(table).filter(([, w]) => w > 0);
  let roll = random() * entries.reduce((s, [, w]) => s + w, 0);
  for (const [k, w] of entries) {
    roll -= w;
    if (roll <= 0) return k;
  }
  return entries[entries.length - 1][0];
}

function gauss() {
  return Math.sqrt(-2 * Math.log(1 - random())) * Math.cos(2 * Math.PI * random());
}

function findPlayer(room, id) {
  return room.players.find((p) => p.id === id);
}

// ---------- lobby ----------
function createRoom(code, hostId, hostName) {
  return {
    code,
    hostId,
    players: [{ id: hostId, name: hostName, team: null, pick: null, connected: true }],
    teamNames: { A: 'Team A', B: 'Team B' },
    settings: { ...DEFAULTS },
    phase: 'lobby', // lobby | draft | match | finished
    draft: null,
    match: null,
  };
}

function addPlayer(room, id, name) {
  if (room.phase !== 'lobby') return 'The match has already started. Ask the host to let you in next game.';
  if (room.players.length >= MAX_PEOPLE) return 'The room is full.';
  room.players.push({ id, name, team: null, pick: null, connected: true });
  return null;
}

function setTeam(room, actorId, targetId, team) {
  if (room.phase !== 'lobby') return 'Teams are locked once the game starts.';
  if (actorId !== targetId && actorId !== room.hostId) return 'Only the host can move other players.';
  if (team !== 'A' && team !== 'B' && team !== null) return 'Unknown team.';
  const p = findPlayer(room, targetId);
  if (!p) return 'Player not found.';
  p.team = team;
  return null;
}

function setTeamName(room, actorId, team, name) {
  if (room.phase !== 'lobby') return 'Names are locked once the game starts.';
  if (team !== 'A' && team !== 'B') return 'Unknown team.';
  const me = findPlayer(room, actorId);
  if (actorId !== room.hostId && (!me || me.team !== team)) return 'Only the host or that team can rename it.';
  const n = String(name || '').replace(/\s+/g, ' ').trim().slice(0, 20);
  if (!n) return 'Name cannot be empty.';
  room.teamNames[team] = n;
  return null;
}

function setSetting(room, actorId, key, value) {
  if (actorId !== room.hostId) return 'Only the host can change the settings.';
  if (room.phase !== 'lobby') return 'Settings are locked once the game starts.';
  if (!SETTINGS[key]) return 'Unknown setting.';
  if (!SETTINGS[key].includes(value)) return 'That is not one of the choices.';
  room.settings[key] = value;
  return null;
}

// Solo mode: each friend chooses the cricketer they will be.
function chooseCricketer(room, actorId, rosterId) {
  if (room.phase !== 'lobby') return 'Cricketers are locked once the game starts.';
  const me = findPlayer(room, actorId);
  if (!me) return 'Player not found.';
  if (rosterId === null) { me.pick = null; return null; }
  if (!BY_ID[rosterId]) return 'Unknown cricketer.';
  const taken = room.players.find((p) => p.pick === rosterId && p.id !== actorId);
  if (taken) return `${taken.name} already chose ${BY_ID[rosterId].name}.`;
  me.pick = rosterId;
  return null;
}

function shuffleTeams(room, actorId) {
  if (actorId !== room.hostId) return 'Only the host can shuffle teams.';
  if (room.phase !== 'lobby') return 'Teams are locked once the game starts.';
  const ps = [...room.players];
  for (let i = ps.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [ps[i], ps[j]] = [ps[j], ps[i]];
  }
  ps.forEach((p, i) => { p.team = i % 2 === 0 ? 'A' : 'B'; });
  return null;
}

function removePlayer(room, actorId, targetId) {
  if (actorId !== room.hostId && actorId !== targetId) return 'Only the host can remove players.';
  if (room.phase !== 'lobby' && room.phase !== 'finished') return 'Players cannot leave during a game.';
  room.players = room.players.filter((p) => p.id !== targetId);
  if (room.hostId === targetId && room.players.length) room.hostId = room.players[0].id;
  return null;
}

const humansOn = (room, team) => room.players.filter((p) => p.team === team);

function start(room, actorId) {
  if (actorId !== room.hostId) return 'Only the host can start.';
  if (room.phase !== 'lobby') return 'The game has already started.';
  const a = humansOn(room, 'A').length;
  const b = humansOn(room, 'B').length;
  if (room.settings.mode === 'solo') {
    if (!a || !b) return 'Both teams need at least one player.';
    // Anyone who has not chosen a cricketer gets one.
    const taken = new Set(room.players.map((p) => p.pick).filter(Boolean));
    for (const p of room.players) {
      if (!p.team || p.pick) continue;
      const free = ROSTER.filter((c) => !taken.has(c.id));
      p.pick = free[Math.floor(random() * free.length)].id;
      taken.add(p.pick);
    }
    const teams = { A: [], B: [] };
    const owners = {};
    for (const p of room.players) {
      if (!p.team) continue;
      teams[p.team].push(p.pick);
      owners[p.pick] = p.id;
    }
    beginMatch(room, teams, owners);
    return null;
  }
  if (!a && !b) return 'Join a team first. A team with nobody on it is played by the computer.';
  const size = room.settings.teamSize;
  const first = random() < 0.5 ? 'A' : 'B';
  const second = first === 'A' ? 'B' : 'A';
  const order = [];
  for (let i = 0; i < size; i++) order.push(...(i % 2 === 0 ? [first, second] : [second, first]));
  room.phase = 'draft';
  room.draft = { order, turn: 0, picks: { A: [], B: [] }, deadline: null };
  armDraft(room);
  return null;
}

// ---------- draft (captains mode) ----------
function draftTeam(room) {
  return room.draft.order[room.draft.turn];
}

function teamIsComputer(room, team) {
  return !humansOn(room, team).some((p) => p.connected);
}

function armDraft(room) {
  const team = draftTeam(room);
  room.draft.deadline = Date.now() + (teamIsComputer(room, team) ? MS.aiPick : Math.max(MS.draftHuman, room.settings.timer * 2000));
}

function draftPick(room, actorId, rosterId) {
  if (room.phase !== 'draft') return 'The draft is not on.';
  const me = findPlayer(room, actorId);
  const team = draftTeam(room);
  if (!me || me.team !== team) return `It is ${room.teamNames[team]}’s pick.`;
  return applyDraftPick(room, rosterId);
}

function applyDraftPick(room, rosterId) {
  const d = room.draft;
  if (!BY_ID[rosterId]) return 'Unknown cricketer.';
  if (d.picks.A.includes(rosterId) || d.picks.B.includes(rosterId)) return 'Already picked.';
  d.picks[draftTeam(room)].push(rosterId);
  d.turn += 1;
  if (d.turn >= d.order.length) {
    beginMatch(room, { A: d.picks.A, B: d.picks.B }, {});
    room.draft = { ...d, deadline: null, done: true };
  } else {
    armDraft(room);
  }
  return null;
}

// The computer drafts a balanced side: a keeper, enough bowlers, then the best left.
function aiDraftChoice(room, team) {
  const d = room.draft;
  const mine = d.picks[team].map((id) => BY_ID[id]);
  const taken = new Set([...d.picks.A, ...d.picks.B]);
  const size = room.settings.teamSize;
  const bowlers = mine.filter((p) => p.bowl >= 65).length;
  const needBowlers = Math.ceil(size / 2) - bowlers;
  const left = size - mine.length;
  let best = null;
  let bestScore = -1;
  for (const c of ROSTER) {
    if (taken.has(c.id)) continue;
    let score = Math.max(c.bat, c.bowl) + random() * 6;
    if (c.role === 'ar') score += 4;
    if (c.role === 'wk' && size >= 5 && !mine.some((p) => p.role === 'wk')) score += 12;
    if (needBowlers >= left && c.bowl < 65) score -= 60;
    if (score > bestScore) { bestScore = score; best = c; }
  }
  return best.id;
}

// ---------- match ----------
function beginMatch(room, teams, owners) {
  const toss = random() < 0.5 ? 'A' : 'B';
  room.phase = 'match';
  room.match = {
    teams,
    owners,
    tossWinner: toss,
    innings: [newInnings(teams, toss)],
    stage: null,
    deadline: null,
    delivery: null,
    lastBall: null,
    seq: 0,
    result: null,
  };
  nextBall(room, 1500);
}

function newInnings(teams, batting) {
  const bowling = batting === 'A' ? 'B' : 'A';
  // Best batters open; bowlers bat at the bottom.
  const order = [...teams[batting]].sort((x, y) => BY_ID[y].bat - BY_ID[x].bat);
  return {
    batting,
    bowling,
    order,
    striker: order[0],
    nonStriker: order[1] || null,
    nextIdx: 2,
    runs: 0,
    wkts: 0,
    balls: 0,
    bowler: null,
    bowlerOver: -1,
    lastOverBowler: null,
    bat: Object.fromEntries(order.map((id) => [id, { r: 0, b: 0, f4: 0, s6: 0, out: null }])),
    bowl: {},
    log: [],
  };
}

const current = (m) => m.innings[m.innings.length - 1];
const overNo = (inn) => Math.floor(inn.balls / 6);

function target(m) {
  return m.innings.length === 2 ? m.innings[0].runs + 1 : null;
}

function inningsOver(room) {
  const m = room.match;
  const inn = current(m);
  if (!inn.striker) return true; // all out
  if (inn.balls >= room.settings.overs * 6) return true;
  const t = target(m);
  return t !== null && inn.runs >= t;
}

// Who controls the batting or bowling right now: a person's id, or null for the computer.
function controller(room, role) {
  const m = room.match;
  const inn = current(m);
  if (room.settings.mode === 'solo') {
    const cid = role === 'bat' ? inn.striker : inn.bowler;
    const p = cid && findPlayer(room, m.owners[cid]);
    return p && p.connected ? p.id : null;
  }
  const team = role === 'bat' ? inn.batting : inn.bowling;
  const hs = humansOn(room, team).filter((p) => p.connected);
  if (!hs.length) return null;
  return hs[overNo(inn) % hs.length].id; // friends on a side take an over each
}

function bowlerOptions(room) {
  const m = room.match;
  const inn = current(m);
  const team = m.teams[inn.bowling];
  const allowed = team.filter((id) => id !== inn.lastOverBowler || team.length === 1);
  return allowed.sort((x, y) => BY_ID[y].bowl - BY_ID[x].bowl);
}

// Move on to the next ball, the innings break, or the end.
function nextBall(room, delay = 0) {
  const m = room.match;
  m.delivery = null;
  if (inningsOver(room)) {
    if (m.innings.length === 1) {
      m.stage = 'break';
      m.deadline = Date.now() + MS.break;
    } else {
      finish(room);
    }
    return;
  }
  const inn = current(m);
  if (inn.bowlerOver !== overNo(inn)) {
    inn.bowler = null;
    if (room.settings.mode === 'solo') {
      // Bowlers take overs in turn.
      const opts = bowlerOptions(room);
      const team = m.teams[inn.bowling];
      const after = team.indexOf(inn.lastOverBowler);
      const next = team.slice(after + 1).concat(team.slice(0, after + 1)).find((id) => opts.includes(id));
      setBowler(inn, next);
    } else {
      m.stage = 'pickBowler';
      m.deadline = Date.now() + delay + (controller(room, 'bowl') ? room.settings.timer * 1000 : MS.aiPick);
      return;
    }
  }
  m.stage = 'bowl';
  m.deadline = Date.now() + delay + (controller(room, 'bowl') ? room.settings.timer * 1000 : MS.aiBowl);
}

function setBowler(inn, id) {
  inn.bowler = id;
  inn.bowlerOver = overNo(inn);
  if (!inn.bowl[id]) inn.bowl[id] = { balls: 0, r: 0, w: 0 };
}

function pickBowler(room, actorId, id) {
  const m = room.match;
  if (room.phase !== 'match' || m.stage !== 'pickBowler') return 'Not the time to choose a bowler.';
  if (controller(room, 'bowl') !== actorId) return 'You are not captaining the bowling right now.';
  if (!bowlerOptions(room).includes(id)) return 'Pick someone else: no bowler bowls two overs in a row.';
  setBowler(current(m), id);
  m.stage = 'bowl';
  m.deadline = Date.now() + room.settings.timer * 1000;
  return null;
}

function bowl(room, actorId, variation, line) {
  const m = room.match;
  if (room.phase !== 'match' || m.stage !== 'bowl') return 'Not the time to bowl.';
  if (controller(room, 'bowl') !== actorId) return 'It is not your turn to bowl.';
  return deliver(room, variation, line);
}

function deliver(room, variation, line) {
  const m = room.match;
  const inn = current(m);
  const bowler = BY_ID[inn.bowler];
  const kind = kindOf(bowler.type);
  const spec = DELIVERIES[kind][variation];
  if (!spec) return 'Unknown delivery.';
  if (!LINES.includes(line)) return 'Unknown line.';
  const medium = bowler.type === 'medium';
  const skill = (bowler.bowl - 50) / 50;
  const kmh = Math.round(between(spec.kmh[0], spec.kmh[1]) * (medium ? 0.9 : 1) + skill * 2);
  const runUpMs = RUNUP[bowler.type];
  const flightMs = Math.round(spec.flight * (medium ? 1.08 : 1));
  const turn = spec.turn ? spec.turn * (bowler.type === 'leg' ? 1 : -1) : 0; // + turns toward the off side
  m.delivery = {
    id: m.seq + 1,
    bowler: inn.bowler,
    striker: inn.striker,
    kind,
    variation,
    label: spec.label,
    line,
    length: spec.length,
    turn,
    swing: kind === 'pace' ? Math.round(between(-1, 1) * 10) / 10 : 0,
    kmh,
    runUpMs,
    flightMs,
    sentAt: Date.now(),
  };
  m.stage = 'live';
  const contact = m.delivery.sentAt + runUpMs + flightMs;
  m.deadline = controller(room, 'bat') ? contact + MS.leaveGrace : contact;
  return null;
}

function shot(room, actorId, kind, timing) {
  const m = room.match;
  if (room.phase !== 'match' || m.stage !== 'live') return 'No ball is coming right now.';
  if (controller(room, 'bat') !== actorId) return 'It is not your turn to bat.';
  if (kind !== 'leave' && !SHOTS.includes(kind)) return 'Unknown shot.';
  let t = Number(timing);
  if (!Number.isFinite(t)) t = 0;
  // The page measures timing itself; keep it within what network delay could explain.
  const d = m.delivery;
  const serverSays = Date.now() - d.sentAt - d.runUpMs - d.flightMs;
  t = clamp(t, serverSays - 900, serverSays + 80);
  resolveBall(room, kind, kind === 'leave' ? null : t);
  return null;
}

function aiShot(room) {
  const m = room.match;
  const d = m.delivery;
  const inn = current(m);
  const b = BY_ID[inn.striker];
  const t = target(m);
  const ballsLeft = room.settings.overs * 6 - inn.balls;
  const needRate = t !== null ? (t - inn.runs) / Math.max(1, ballsLeft) : 1.3;
  const loft = clamp(0.15 + (needRate - 1) * 0.25, 0.08, 0.7);
  const defend = d.variation === 'yorker' ? 0.4 : 0.18;
  const r = random();
  const kind = r < loft ? 'loft' : r < loft + defend ? 'defend' : 'drive';
  const spread = clamp(150 - b.bat, 45, 135);
  resolveBall(room, kind, Math.round(gauss() * spread));
}

function aiDelivery(room) {
  const inn = current(room.match);
  const kind = kindOf(BY_ID[inn.bowler].type);
  const vars = Object.keys(DELIVERIES[kind]);
  const variation = vars[Math.floor(random() * vars.length)];
  const line = weighted({ stumps: 50, off: 35, leg: 15 });
  deliver(room, variation, line);
}

function timingQuality(timing, shotKind, d, batSkill) {
  if (timing === null) return 'leave';
  const scale = (0.8 + batSkill / 250) * WINDOW[d.variation][SHOTS.indexOf(shotKind)];
  const a = Math.abs(timing);
  if (a <= 45 * scale) return 'perfect';
  if (a <= 100 * scale) return 'good';
  if (a <= 190 * scale) return 'edge';
  return 'miss';
}

// Decide what happened, then where the ball went for the animation.
function resolveBall(room, shotKind, timing) {
  const m = room.match;
  const inn = current(m);
  const d = m.delivery;
  const bat = BY_ID[inn.striker];
  const bowler = BY_ID[inn.bowler];
  const quality = timingQuality(timing, shotKind, d, bat.bat);
  const f = clamp(1 + (bowler.bowl - bat.bat) / 120, 0.55, 1.7);
  const onStumps = d.line === 'stumps' && d.length !== 'short';

  let runs = 0;
  let out = null; // bowled | lbw | stumped | caught | caughtBehind
  if (quality === 'leave' || quality === 'miss') {
    let p = 0;
    if (onStumps) p = (quality === 'leave' ? 0.55 : 0.5) * f * (d.variation === 'yorker' ? 1.3 : 1);
    else if (d.line === 'off' && quality === 'miss') p = 0.08 * f;
    if (random() < clamp(p, 0, 0.92)) {
      if (!onStumps) out = 'caughtBehind';
      else if (d.kind === 'spin' && shotKind === 'loft' && random() < 0.5) out = 'stumped';
      else out = random() < 0.6 ? 'bowled' : 'lbw';
    }
  } else {
    const w = { ...TABLE[shotKind][quality] };
    const add = (k, n) => { w[k] = (w[k] || 0) + n; };
    if (d.variation === 'bouncer' && shotKind === 'loft' && quality === 'perfect') add(6, 10);
    if (d.variation === 'bouncer' && shotKind === 'drive') add('out', 8);
    if (d.variation === 'yorker' && shotKind === 'loft') add('out', 8);
    if (d.variation === 'slower' && shotKind === 'loft' && timing < 0) add('out', 12);
    if (d.variation === 'flighted' && shotKind === 'loft' && quality === 'perfect') add(6, 8);
    if (d.variation === 'wrong') add('out', 4);
    if (w.out) w.out *= f;
    if (w[4]) w[4] /= f;
    if (w[6]) w[6] /= f;
    const k = weighted(w);
    if (k === 'out') out = quality === 'edge' || shotKind === 'defend' ? 'caughtBehind' : 'caught';
    else runs = Number(k);
  }

  const kind = kindOf(bowler.type);
  const path = shotPath({ kind, shotKind, quality, timing, runs, out, d });

  // Score it.
  const ballNo = inn.balls;
  inn.balls += 1;
  inn.runs += runs;
  const bs = inn.bat[inn.striker];
  bs.b += 1;
  bs.r += runs;
  if (runs === 4) bs.f4 += 1;
  if (runs === 6) bs.s6 += 1;
  const bw = inn.bowl[inn.bowler];
  bw.balls += 1;
  bw.r += runs;

  // Who took the catch (or the stumping): one of the bowling side, or a
  // substitute when a small side has no one in that position.
  const side = fieldingSide(m, inn, kind);
  const by = out === 'stumped' ? side.Keeper : path.fielder ? side[path.fielder] || null : null;
  let outText = null;
  if (out) {
    inn.wkts += 1;
    if (out !== 'runout') bw.w += 1;
    const bn = bowler.short || bowler.name;
    const fn = by ? BY_ID[by].short || BY_ID[by].name : 'sub';
    outText = {
      bowled: `b ${bn}`,
      lbw: `lbw b ${bn}`,
      stumped: `st ${fn} b ${bn}`,
      caughtBehind: `c ${fn} b ${bn}`,
      caught: path.fielder === 'Bowler' ? `c & b ${bn}` : `c ${fn} b ${bn}`,
    }[out];
    bs.out = outText;
  }

  const striker = inn.striker;
  m.seq += 1;
  m.lastBall = {
    seq: m.seq,
    innings: m.innings.length,
    over: overNo({ balls: ballNo }),
    ball: (ballNo % 6) + 1,
    striker,
    nonStriker: inn.nonStriker,
    bowler: inn.bowler,
    delivery: d,
    shot: shotKind,
    timing,
    quality: quality === 'edge' ? (timing < 0 ? 'early' : 'late') : quality,
    runs,
    out,
    outText,
    by: out ? by : null,
    path,
    animMs: animLength(runs, out),
  };
  inn.log.push({ over: m.lastBall.over, runs, out: !!out, seq: m.seq });
  if (inn.log.length > 18) inn.log.shift();

  // Batters cross for odd runs; a new batter comes in after a wicket.
  if (out) {
    if (inn.nextIdx < inn.order.length) {
      inn.striker = inn.order[inn.nextIdx];
      inn.nextIdx += 1;
    } else {
      inn.striker = inn.nonStriker; // last man stands, or all out
      inn.nonStriker = null;
    }
  } else if (runs % 2 === 1 && inn.nonStriker) {
    [inn.striker, inn.nonStriker] = [inn.nonStriker, inn.striker];
  }
  if (inn.balls % 6 === 0) {
    if (inn.nonStriker) [inn.striker, inn.nonStriker] = [inn.nonStriker, inn.striker];
    inn.lastOverBowler = inn.bowler;
  }

  m.delivery = null;
  m.stage = 'anim';
  m.deadline = Date.now() + m.lastBall.animMs;
}

function animLength(runs, out) {
  if (out) return 5200;
  return { 0: 3000, 1: 4200, 2: 4800, 3: 5400, 4: 4600, 6: 5200 }[runs] || 4000;
}

// The bowling side's own players take the field: their wicketkeeper behind
// the stumps (or whoever bowls least), the rest in the field positions in
// order. A small side leaves the other positions to substitutes (null).
function fieldingSide(m, inn, kind) {
  const others = m.teams[inn.bowling].filter((id) => id !== inn.bowler);
  const keeper = others.find((id) => BY_ID[id].role === 'wk')
    || [...others].sort((x, y) => BY_ID[x].bowl - BY_ID[y].bowl)[0] || null;
  const rest = others.filter((id) => id !== keeper);
  const side = { Keeper: keeper, Bowler: inn.bowler };
  FIELDS[kind].forEach(([name], i) => { side[name] = rest[i] || null; });
  return side;
}

function fieldFor(kind) {
  return FIELDS[kind].map(([name, angle, r]) => ({ name, angle, r }));
}

// Distance from the batter, along an angle, to the boundary rope.
function toBoundary(angle) {
  const a = (angle * Math.PI) / 180;
  const dx = Math.sin(a);
  const dz = -Math.cos(a);
  const z0 = PITCH_HALF;
  // |(dx*t, z0 + dz*t)| = BOUNDARY
  const b = 2 * z0 * dz;
  const c = z0 * z0 - BOUNDARY * BOUNDARY;
  return (-b + Math.sqrt(b * b - 4 * c)) / 2;
}

function nearestFielder(field, angle, filter = () => true) {
  let best = null;
  for (const f of field) {
    if (!filter(f)) continue;
    if (!best || angleDiff(f.angle, angle) < angleDiff(best.angle, angle)) best = f;
  }
  return best;
}

// Where the ball goes, for the animation. Angles: 0 straight back past the
// bowler, positive to the off side. Distances in metres from the batter.
function shotPath({ kind, shotKind, quality, timing, runs, out, d }) {
  const field = fieldFor(kind);
  const keeper = KEEPER[kind];
  if (out === 'bowled') return { type: 'stumps' };
  if (out === 'lbw') return { type: 'pad' };
  if (out === 'stumped') return { type: 'stumped', fielder: 'Keeper' };
  if (shotKind === 'leave' || quality === 'miss') {
    if (out === 'caughtBehind') return { type: 'air', angle: keeper[1], dist: keeper[2], height: 1.2, fielder: 'Keeper', caught: true };
    return { type: 'keeper', fielder: 'Keeper' };
  }

  // Early = pulled to the leg side, late = to the off side.
  const k = clamp((timing || 0) / 160, -1.3, 1.3);
  const lineShift = d.line === 'off' ? 14 : d.line === 'leg' ? -14 : 0;
  let angle = k * 90 + lineShift + between(-18, 18);
  if (d.variation === 'bouncer' && shotKind === 'loft') angle = -between(60, 110);
  if (shotKind === 'drive' && quality === 'perfect') angle = k * 55 + lineShift + between(-30, 30);

  if (out === 'caughtBehind') {
    const slip = field.find((f) => f.name === 'Slip');
    const toSlip = slip && random() < 0.4;
    return toSlip
      ? { type: 'air', angle: slip.angle + between(-3, 3), dist: slip.r, height: 1.6, fielder: 'Slip', caught: true }
      : { type: 'air', angle: 180 + between(-6, 6), dist: keeper[2], height: 1.3, fielder: 'Keeper', caught: true };
  }
  if (out === 'caught') {
    if (shotKind === 'drive' && random() < 0.25) {
      return { type: 'air', angle: between(-6, 6), dist: 19, height: 2.2, fielder: 'Bowler', caught: true };
    }
    const deep = shotKind === 'loft';
    const f = nearestFielder(field, angle, (x) => (deep ? x.r > 40 : x.r < 40 && x.r > 12)) || nearestFielder(field, angle);
    return {
      type: 'air', angle: f.angle + between(-6, 6), dist: Math.min(f.r + between(-3, 4), toBoundary(f.angle) - 2),
      height: deep ? between(16, 26) : between(2.5, 5), fielder: f.name, caught: true,
    };
  }
  if (runs === 6) {
    const a6 = clamp(angle, -150, 150);
    return { type: 'air', angle: a6, dist: toBoundary(a6) + between(6, 22), height: between(20, 30), six: true };
  }
  if (runs === 4) {
    // Find a gap so no fielder is standing in the ball's way.
    for (let tries = 0; tries < 8; tries++) {
      const blocker = field.find((f) => angleDiff(f.angle, angle) < 9);
      if (!blocker) break;
      angle += angle > blocker.angle ? 10 : -10;
    }
    const chaser = nearestFielder(field, angle);
    return { type: 'ground', angle, dist: toBoundary(angle) + 3, fielder: chaser.name, four: true };
  }
  if (shotKind === 'defend' || runs === 0) {
    const dist = shotKind === 'defend' ? between(2.5, 7) : between(8, 22);
    const f = shotKind === 'defend' ? 'Bowler' : nearestFielder(field, angle).name;
    return { type: 'ground', angle, dist, fielder: f };
  }
  const ranges = { 1: [12, 28], 2: [34, 50], 3: [52, 60] };
  const [lo, hi] = ranges[runs];
  const dist = Math.min(between(lo, hi), toBoundary(angle) - 4);
  const f = nearestFielder(field, angle, (x) => (runs === 1 ? x.r < 40 : true));
  return { type: 'ground', angle, dist, fielder: f.name };
}

function finish(room) {
  const m = room.match;
  room.phase = 'finished';
  m.stage = 'done';
  m.deadline = null;
  const [first, second] = m.innings;
  const names = room.teamNames;
  if (second.runs > first.runs) {
    const left = m.teams[second.batting].length - second.wkts;
    m.result = { winner: second.batting, text: `${names[second.batting]} won by ${left} wicket${left === 1 ? '' : 's'}` };
  } else if (second.runs === first.runs) {
    m.result = { winner: null, text: 'Match tied' };
  } else {
    const by = first.runs - second.runs;
    m.result = { winner: first.batting, text: `${names[first.batting]} won by ${by} run${by === 1 ? '' : 's'}` };
  }
}

function startSecondInnings(room, actorId) {
  const m = room.match;
  if (actorId !== null && actorId !== room.hostId) return 'Only the host can start the second innings early.';
  if (room.phase !== 'match' || m.stage !== 'break') return 'The first innings is not over.';
  m.innings.push(newInnings(m.teams, m.innings[0].bowling));
  m.lastBall = null;
  nextBall(room, 1200);
  return null;
}

function backToLobby(room, actorId) {
  if (actorId !== room.hostId) return 'Only the host can do that.';
  if (room.phase !== 'finished') return 'The game is still going.';
  room.phase = 'lobby';
  room.match = null;
  room.draft = null;
  return null;
}

// ---------- the clock ----------
function deadline(room) {
  if (room.phase === 'draft') return room.draft.deadline;
  if (room.phase === 'match') return room.match.deadline;
  return null;
}

function onDeadline(room) {
  if (room.phase === 'draft') {
    applyDraftPick(room, aiDraftChoice(room, draftTeam(room)));
    return;
  }
  if (room.phase !== 'match') return;
  const m = room.match;
  switch (m.stage) {
    case 'pickBowler': setBowler(current(m), bowlerOptions(room)[0]); m.stage = 'bowl';
      m.deadline = Date.now() + (controller(room, 'bowl') ? room.settings.timer * 1000 : MS.aiBowl); break;
    case 'bowl': aiDelivery(room); break;
    case 'live': if (controller(room, 'bat')) resolveBall(room, 'leave', null); else aiShot(room); break;
    case 'anim': nextBall(room); break;
    case 'break': startSecondInnings(room, null); break;
    default: break;
  }
}

// ---------- what players see ----------
function publicState(room) {
  const now = Date.now();
  const base = {
    code: room.code,
    hostId: room.hostId,
    phase: room.phase,
    settings: room.settings,
    teamNames: room.teamNames,
    players: room.players.map(({ id, name, team, pick, connected }) => ({ id, name, team, pick, connected })),
    draft: null,
    match: null,
  };
  if (room.draft && room.phase === 'draft') {
    const d = room.draft;
    base.draft = {
      order: d.order, turn: d.turn, team: draftTeam(room), picks: d.picks,
      msLeft: d.deadline ? Math.max(0, d.deadline - now) : null,
      computer: teamIsComputer(room, draftTeam(room)),
    };
  }
  const m = room.match;
  if (m && (room.phase === 'match' || room.phase === 'finished')) {
    const inn = current(m);
    const live = room.phase === 'match' && m.stage !== 'break';
    const bowlerKind = inn.bowler ? kindOf(BY_ID[inn.bowler].type) : 'pace';
    base.match = {
      teams: m.teams,
      owners: m.owners,
      tossWinner: m.tossWinner,
      stage: m.stage,
      msLeft: m.deadline ? Math.max(0, m.deadline - now) : null,
      controllers: live ? { bat: controller(room, 'bat'), bowl: controller(room, 'bowl') } : { bat: null, bowl: null },
      bowlerOptions: m.stage === 'pickBowler' ? bowlerOptions(room) : null,
      deliveries: inn.bowler ? Object.entries(DELIVERIES[bowlerKind]).map(([id, s]) => ({ id, label: s.label })) : null,
      delivery: m.stage === 'live' && m.delivery ? { ...m.delivery, elapsed: now - m.delivery.sentAt } : null,
      lastBall: m.lastBall,
      seq: m.seq,
      result: m.result,
      target: target(m),
      field: fieldFor(bowlerKind),
      keeper: { name: 'Keeper', angle: KEEPER[bowlerKind][1], r: KEEPER[bowlerKind][2] },
      innings: m.innings.map((i) => ({
        batting: i.batting, bowling: i.bowling, order: i.order,
        striker: i.striker, nonStriker: i.nonStriker, bowler: i.bowler,
        runs: i.runs, wkts: i.wkts, balls: i.balls, bat: i.bat, bowl: i.bowl, log: i.log,
      })),
    };
  }
  return base;
}

module.exports = {
  id: 'cricket',
  title: 'Cricket',
  blurb: '3D cricket with friends. Draft India cricketers, pick your deliveries, time your shots.',
  players: '1–30 players',
  data: { roster: ROSTER, settings: SETTINGS, lines: LINES, shots: SHOTS, deliveries: DELIVERIES, boundary: BOUNDARY, pitchHalf: PITCH_HALF },
  createRoom,
  addPlayer,
  publicState,
  deadline,
  onDeadline,
  actions: {
    setTeam: (room, me, d) => setTeam(room, me, d.playerId || me, d.team ?? null),
    teamName: (room, me, d) => setTeamName(room, me, d.team, d.name),
    setting: (room, me, d) => setSetting(room, me, d.key, d.value),
    chooseCricketer: (room, me, d) => chooseCricketer(room, me, d.rosterId ?? null),
    shuffle: (room, me) => shuffleTeams(room, me),
    start: (room, me) => start(room, me),
    draftPick: (room, me, d) => draftPick(room, me, d.rosterId),
    pickBowler: (room, me, d) => pickBowler(room, me, d.bowler),
    bowl: (room, me, d) => bowl(room, me, d.variation, d.line),
    shot: (room, me, d) => shot(room, me, d.shot, d.timing),
    secondInnings: (room, me) => startSecondInnings(room, me),
    lobby: (room, me) => backToLobby(room, me),
    remove: (room, me, d) => removePlayer(room, me, d.playerId),
  },
  // For tests.
  _setRandom(fn) { random = fn || Math.random; },
  _internals: { controller, timingQuality, shotPath, toBoundary, resolveBall, current },
};
