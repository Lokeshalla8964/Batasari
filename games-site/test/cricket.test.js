const test = require('node:test');
const assert = require('node:assert/strict');
const G = require('../games/cricket/rules');
const { BY_ID } = require('../games/cricket/roster');

const { controller, timingQuality, toBoundary, current } = G._internals;
const act = (room, me, name, data = {}) => G.actions[name](room, me, data);

// A repeatable random sequence, so test results do not depend on luck.
function seeded(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

function roomWith(names) {
  const room = G.createRoom('TEST1', names[0], names[0]);
  for (const n of names.slice(1)) assert.equal(G.addPlayer(room, n, n), null);
  return room;
}

// Let the clock run until the game ends (the computer plays every turn).
function runOut(room, limit = 5000) {
  let steps = 0;
  while (room.phase !== 'finished' && steps++ < limit) G.onDeadline(room);
  return steps;
}

test.afterEach(() => G._setRandom(null));

test('one friend against the computer: draft, two innings, a result', () => {
  G._setRandom(seeded(1));
  const room = roomWith(['ravi']);
  act(room, 'ravi', 'setTeam', { team: 'A' });
  assert.equal(act(room, 'ravi', 'setting', { key: 'overs', value: 2 }), null);
  assert.equal(act(room, 'ravi', 'setting', { key: 'teamSize', value: 5 }), null);
  assert.equal(act(room, 'ravi', 'start'), null);
  assert.equal(room.phase, 'draft');
  assert.equal(room.draft.order.length, 10);

  runOut(room);
  assert.equal(room.phase, 'finished');
  const m = room.match;
  assert.equal(m.teams.A.length, 5);
  assert.equal(m.teams.B.length, 5);
  assert.equal(new Set([...m.teams.A, ...m.teams.B]).size, 10, 'no cricketer is drafted twice');
  assert.equal(m.innings.length, 2);
  for (const inn of m.innings) {
    assert.ok(inn.balls <= 12);
    const batted = Object.values(inn.bat).reduce((s, b) => s + b.r, 0);
    assert.equal(batted, inn.runs, 'batters’ runs add up to the total');
    const conceded = Object.values(inn.bowl).reduce((s, b) => s + b.r, 0);
    assert.equal(conceded, inn.runs, 'bowlers’ runs add up to the total');
  }
  assert.ok(m.result.text.length > 5);
});

test('the computer drafts a balanced side', () => {
  G._setRandom(seeded(7));
  const room = roomWith(['host']);
  act(room, 'host', 'setTeam', { team: 'A' });
  act(room, 'host', 'setting', { key: 'teamSize', value: 7 });
  act(room, 'host', 'start');
  while (room.phase === 'draft') G.onDeadline(room);
  const side = room.match.teams.B.map((id) => BY_ID[id]);
  assert.ok(side.filter((p) => p.bowl >= 65).length >= 4, 'at least half can bowl');
  assert.ok(side.some((p) => p.role === 'wk'), 'has a wicketkeeper');
});

test('draft turns: only the team whose turn it is can pick', () => {
  G._setRandom(seeded(3));
  const room = roomWith(['a', 'b']);
  act(room, 'a', 'setTeam', { team: 'A' });
  act(room, 'b', 'setTeam', { team: 'B' });
  act(room, 'a', 'setting', { key: 'teamSize', value: 2 });
  act(room, 'a', 'start');
  const turn = room.draft.order[0];
  const mine = turn === 'A' ? 'a' : 'b';
  const other = turn === 'A' ? 'b' : 'a';
  assert.match(act(room, other, 'draftPick', { rosterId: 'p01' }), /pick/);
  assert.equal(act(room, mine, 'draftPick', { rosterId: 'p01' }), null);
  const next = room.draft.order[1] === 'A' ? 'a' : 'b';
  assert.match(act(room, next, 'draftPick', { rosterId: 'p01' }), /Already/);
});

test('captains choose the bowler, deliveries and shots; nobody else can', () => {
  G._setRandom(seeded(11));
  const room = roomWith(['a', 'b', 'c']);
  act(room, 'a', 'setTeam', { team: 'A' });
  act(room, 'b', 'setTeam', { team: 'B' });
  act(room, 'a', 'setting', { key: 'teamSize', value: 3 });
  act(room, 'a', 'start');
  while (room.phase === 'draft') G.onDeadline(room);
  const m = room.match;
  assert.equal(m.stage, 'pickBowler');
  const inn = current(m);
  const bowlCap = inn.bowling === 'A' ? 'a' : 'b';
  const batCap = inn.batting === 'A' ? 'a' : 'b';
  assert.equal(controller(room, 'bowl'), bowlCap);
  assert.equal(controller(room, 'bat'), batCap);

  const opts = G.publicState(room).match.bowlerOptions;
  assert.match(act(room, 'c', 'pickBowler', { bowler: opts[0] }), /not captaining/);
  assert.equal(act(room, bowlCap, 'pickBowler', { bowler: opts[0] }), null);
  assert.equal(m.stage, 'bowl');
  const kind = ['off', 'leg'].includes(BY_ID[opts[0]].type) ? 'spin' : 'pace';
  const variation = kind === 'spin' ? 'flighted' : 'yorker';
  assert.match(act(room, batCap, 'bowl', { variation, line: 'stumps' }), /not your turn/);
  assert.match(act(room, bowlCap, 'bowl', { variation: 'nope', line: 'stumps' }), /Unknown/);
  assert.equal(act(room, bowlCap, 'bowl', { variation, line: 'stumps' }), null);
  assert.equal(m.stage, 'live');
  // Everyone sees the delivery to animate it.
  assert.equal(G.publicState(room).match.delivery.variation, variation);

  assert.match(act(room, bowlCap, 'shot', { shot: 'drive', timing: 0 }), /not your turn/);
  assert.equal(act(room, batCap, 'shot', { shot: 'drive', timing: 0 }), null);
  assert.equal(m.stage, 'anim');
  assert.equal(m.lastBall.shot, 'drive');
  assert.ok(m.lastBall.path.type);
});

test('the same bowler cannot bowl two overs in a row', () => {
  G._setRandom(seeded(5));
  const room = roomWith(['a']);
  act(room, 'a', 'setTeam', { team: 'B' });
  act(room, 'a', 'setting', { key: 'teamSize', value: 3 });
  act(room, 'a', 'start');
  while (room.phase === 'draft') G.onDeadline(room);
  const m = room.match;
  const byOver = {};
  while (room.phase === 'match' && m.innings.length === 1 && m.stage !== 'break') {
    const inn = current(m);
    if (inn.bowler && m.stage === 'bowl') byOver[Math.floor(inn.balls / 6)] = inn.bowler;
    G.onDeadline(room);
  }
  const overs = Object.keys(byOver).map(Number).sort((x, y) => x - y);
  assert.ok(overs.length >= 2, 'played at least two overs');
  for (let i = 1; i < overs.length; i++) assert.notEqual(byOver[overs[i]], byOver[overs[i - 1]]);
});

test('solo mode: each friend is one cricketer and controls only them', () => {
  G._setRandom(seeded(9));
  const room = roomWith(['a', 'b', 'c', 'd']);
  act(room, 'a', 'setting', { key: 'mode', value: 'solo' });
  for (const [p, t] of [['a', 'A'], ['b', 'A'], ['c', 'B'], ['d', 'B']]) act(room, p, 'setTeam', { team: t });
  assert.equal(act(room, 'a', 'chooseCricketer', { rosterId: 'p01' }), null);
  assert.match(act(room, 'b', 'chooseCricketer', { rosterId: 'p01' }), /already chose/);
  assert.equal(act(room, 'c', 'chooseCricketer', { rosterId: 'p29' }), null);
  assert.equal(act(room, 'a', 'start'), null);
  const m = room.match;
  assert.equal(m.teams.A.length, 2);
  assert.equal(m.teams.B.length, 2);
  assert.equal(m.owners.p01, 'a');
  assert.equal(m.stage, 'bowl', 'bowlers are picked automatically in solo mode');
  const inn = current(m);
  assert.equal(controller(room, 'bat'), m.owners[inn.striker]);
  assert.equal(controller(room, 'bowl'), m.owners[inn.bowler]);
  runOut(room);
  assert.equal(room.phase, 'finished');
});

test('solo mode needs a friend on each side', () => {
  const room = roomWith(['a', 'b']);
  act(room, 'a', 'setting', { key: 'mode', value: 'solo' });
  act(room, 'a', 'setTeam', { team: 'A' });
  act(room, 'b', 'setTeam', { team: 'A' });
  assert.match(act(room, 'a', 'start'), /Both teams/);
});

test('a player who goes offline is covered by the computer', () => {
  G._setRandom(seeded(4));
  const room = roomWith(['a', 'b']);
  act(room, 'a', 'setTeam', { team: 'A' });
  act(room, 'b', 'setTeam', { team: 'B' });
  act(room, 'a', 'setting', { key: 'teamSize', value: 2 });
  act(room, 'a', 'start');
  while (room.phase === 'draft') G.onDeadline(room);
  const inn = current(room.match);
  const bowlCap = inn.bowling === 'A' ? 'a' : 'b';
  room.players.find((p) => p.id === bowlCap).connected = false;
  assert.equal(controller(room, 'bowl'), null);
});

test('timing: perfect, good, edges and misses', () => {
  const d = { variation: 'quick' };
  assert.equal(timingQuality(0, 'drive', d, 80), 'perfect');
  assert.equal(timingQuality(-80, 'drive', d, 80), 'good');
  assert.equal(timingQuality(160, 'drive', d, 80), 'edge');
  assert.equal(timingQuality(400, 'drive', d, 80), 'miss');
  assert.equal(timingQuality(null, 'leave', d, 80), 'leave');
  // A yorker is harder to drive than a normal fast ball.
  assert.equal(timingQuality(40, 'drive', { variation: 'yorker' }, 80), 'good');
});

test('perfectly timed lofted shots mostly go for six; misses on the stumps often get out', () => {
  G._setRandom(seeded(21));
  const tally = { six: 0, out: 0 };
  for (let i = 0; i < 300; i++) {
    const room = roomWith(['a']);
    act(room, 'a', 'setTeam', { team: 'A' });
    act(room, 'a', 'setting', { key: 'teamSize', value: 2 });
    act(room, 'a', 'setting', { key: 'overs', value: 5 });
    act(room, 'a', 'start');
    while (room.phase === 'draft') G.onDeadline(room);
    const m = room.match;
    if (m.stage === 'pickBowler') G.onDeadline(room);
    // Bowl a plain delivery as whoever controls it (computer or not).
    const inn = current(m);
    const kind = ['off', 'leg'].includes(BY_ID[inn.bowler].type) ? 'spin' : 'pace';
    if (m.stage === 'bowl') {
      const bowler = controller(room, 'bowl');
      if (bowler) act(room, bowler, 'bowl', { variation: kind === 'spin' ? 'stock' : 'quick', line: 'off' });
      else G.onDeadline(room);
    }
    if (m.stage !== 'live') continue;
    G._internals.resolveBall(room, 'loft', 0);
    if (m.lastBall.runs === 6) tally.six++;
    if (m.lastBall.out) tally.out++;
  }
  assert.ok(tally.six > 120, `sixes: ${tally.six}`);
  assert.ok(tally.out < 90, `outs: ${tally.out}`);
});

test('boundary distances follow the field shape', () => {
  assert.ok(Math.abs(toBoundary(0) - 75.06) < 0.01, 'straight is longest (past the bowler)');
  assert.ok(Math.abs(toBoundary(180) - 54.94) < 0.01, 'behind the keeper is shortest');
});

test('shot animations put the ball where the result says', () => {
  G._setRandom(seeded(2));
  const { shotPath } = G._internals;
  const d = { line: 'stumps', variation: 'quick', length: 'good' };
  const four = shotPath({ kind: 'pace', shotKind: 'drive', quality: 'perfect', timing: 0, runs: 4, out: null, d });
  assert.equal(four.type, 'ground');
  assert.ok(four.dist > toBoundary(four.angle));
  const six = shotPath({ kind: 'pace', shotKind: 'loft', quality: 'perfect', timing: 0, runs: 6, out: null, d });
  assert.equal(six.type, 'air');
  assert.ok(six.dist > toBoundary(six.angle));
  const caught = shotPath({ kind: 'pace', shotKind: 'loft', quality: 'good', timing: 60, runs: 0, out: 'caught', d });
  assert.equal(caught.caught, true);
  assert.ok(caught.dist < toBoundary(caught.angle));
  assert.equal(shotPath({ kind: 'pace', shotKind: 'leave', quality: 'leave', timing: null, runs: 0, out: 'bowled', d }).type, 'stumps');
});

test('settings only take the listed choices, and only from the host', () => {
  const room = roomWith(['host', 'guest']);
  assert.match(act(room, 'guest', 'setting', { key: 'overs', value: 5 }), /host/);
  assert.match(act(room, 'host', 'setting', { key: 'overs', value: 7 }), /choices/);
  assert.match(act(room, 'host', 'setting', { key: 'colour', value: 1 }), /Unknown/);
  assert.equal(act(room, 'host', 'setting', { key: 'overs', value: 20 }), null);
});
