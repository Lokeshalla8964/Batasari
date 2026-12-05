// Real players over real connections: create a room, join by code, pick
// teams, draft, play a whole cricket match, and come back after a dropped
// connection. Timed steps (animations, the toss) are skipped with the
// server's fastForward hook, so the test does not wait for them.
const test = require('node:test');
const assert = require('node:assert/strict');
const { io: connect } = require('socket.io-client');
const { createServer } = require('../server');
const ROSTER_IDS = require('../games/cricket/roster').ROSTER.map((p) => p.id);

let server;
let io;
let games;
let url;

test.before(async () => {
  ({ server, io, games } = createServer());
  await new Promise((r) => server.listen(0, r));
  url = `http://localhost:${server.address().port}`;
});
test.after(() => new Promise((r) => io.close(() => r())));

function client() {
  const socket = connect(url + '/cricket', { transports: ['websocket'], forceNew: true, reconnection: false });
  const c = { socket, state: null, joined: null, version: 0, waiters: [] };
  socket.on('state', (s) => {
    c.state = s;
    c.version += 1;
    c.waiters = c.waiters.filter((w) => !(w.fn(s) && (w.resolve(s), true)));
  });
  socket.on('joined', (j) => { c.joined = j; });
  c.send = (event, data) => socket.timeout(3000).emitWithAck(event, data || {});
  c.until = (fn) => (c.state && fn(c.state) ? Promise.resolve(c.state) : new Promise((resolve) => c.waiters.push({ fn, resolve })));
  return c;
}

// Everyone on a side does what the game asks of them until the match ends.
async function playOut(code, clients) {
  const byId = Object.fromEntries(clients.map((c) => [c.joined.playerId, c]));
  const watcher = clients[0];
  const actions = { draft: 0, bowlerPicks: 0, bowled: 0, shots: 0 };
  for (let step = 0; step < 2000; step++) {
    const s = watcher.state;
    if (s.phase === 'finished') return { s, actions };
    const v = watcher.version;
    let res = null;
    if (s.phase === 'draft' && !s.draft.computer) {
      const team = s.draft.team;
      const captain = clients.find((c) => s.players.find((p) => p.id === c.joined.playerId).team === team);
      const taken = new Set([...s.draft.picks.A, ...s.draft.picks.B]);
      res = await captain.send('draftPick', { rosterId: ROSTER_IDS.find((id) => !taken.has(id)) });
      actions.draft += 1;
    } else if (s.phase === 'match' && s.match.stage === 'pickBowler' && s.match.controllers.bowl) {
      res = await byId[s.match.controllers.bowl].send('pickBowler', { bowler: s.match.bowlerOptions[0] });
      actions.bowlerPicks += 1;
    } else if (s.phase === 'match' && s.match.stage === 'bowl' && s.match.controllers.bowl) {
      res = await byId[s.match.controllers.bowl].send('bowl', { variation: s.match.deliveries[0].id, line: 'stumps' });
      actions.bowled += 1;
    } else if (s.phase === 'match' && s.match.stage === 'live' && s.match.controllers.bat) {
      res = await byId[s.match.controllers.bat].send('shot', { shot: 'drive', timing: 0 });
      actions.shots += 1;
    } else {
      assert.ok(games.cricket.fastForward(code), `nothing to do at ${s.phase}/${s.match && s.match.stage}`);
    }
    if (res) assert.deepEqual(res, { ok: true });
    await watcher.until(() => watcher.version > v);
  }
  throw new Error('the match never finished');
}


test('the home page lists cricket and serves its page and data', async () => {
  const games = await (await fetch(url + '/api/games')).json();
  assert.equal(games[0].id, 'cricket');
  assert.equal(games[0].url, '/cricket/');
  assert.equal((await fetch(url + '/cricket/')).status, 200);
  assert.equal((await fetch(url + '/vendor/three/three.module.min.js')).status, 200);
  const data = await (await fetch(url + '/api/games/cricket/data')).json();
  assert.ok(data.roster.length >= 22, 'enough cricketers for two full XIs');
  assert.equal(new Set(data.roster.map((p) => p.id)).size, data.roster.length);
});

test('two captains draft and play a whole match online', async () => {
  const host = client();
  const friend = client();
  assert.deepEqual(await host.send('create', { name: 'Ravi' }), { ok: true });
  const code = host.joined.code;
  assert.match(code, /^[A-Z2-9]{5}$/);

  assert.equal((await friend.send('join', { code: 'NOPE1', name: 'Asha' })).error, 'No room with that code.');
  assert.deepEqual(await friend.send('join', { code: code.toLowerCase(), name: 'Asha' }), { ok: true });
  await host.until((s) => s.players.length === 2);

  assert.deepEqual(await host.send('setTeam', { team: 'A' }), { ok: true });
  assert.deepEqual(await friend.send('setTeam', { team: 'B' }), { ok: true });
  assert.deepEqual(await host.send('setting', { key: 'overs', value: 1 }), { ok: true });
  assert.deepEqual(await host.send('setting', { key: 'teamSize', value: 3 }), { ok: true });
  assert.match((await friend.send('setting', { key: 'overs', value: 20 })).error, /host/i);
  assert.match((await friend.send('start')).error, /host/i);
  assert.deepEqual(await host.send('start'), { ok: true });
  await friend.until((s) => s.phase === 'draft');

  const { s: end, actions } = await playOut(code, [host, friend]);
  assert.equal(actions.draft, 6, 'three picks each');
  assert.ok(actions.bowled >= 2 && actions.shots >= 2, 'both friends bowled and batted');
  const m = end.match;
  assert.equal(m.teams.A.length, 3);
  assert.equal(m.teams.B.length, 3);
  assert.equal(new Set([...m.teams.A, ...m.teams.B]).size, 6, 'no cricketer drafted twice');
  assert.equal(m.innings.length, 2);
  for (const inn of m.innings) {
    assert.ok(inn.balls <= 6);
    assert.equal(Object.values(inn.bat).reduce((t, b) => t + b.r, 0), inn.runs);
  }
  assert.ok(m.result.text.length > 5);
  const seen = await friend.until((s) => s.phase === 'finished');
  assert.equal(seen.match.result.text, m.result.text, 'both friends see the same result');

  assert.deepEqual(await host.send('lobby'), { ok: true });
  await friend.until((s) => s.phase === 'lobby');
  host.socket.close();
  friend.socket.close();
});

test('one cricketer each: friends pick a player and play them', async () => {
  const host = client();
  const friend = client();
  await host.send('create', { name: 'Kiran' });
  const code = host.joined.code;
  await friend.send('join', { code, name: 'Dev' });
  await host.until((s) => s.players.length === 2);
  assert.deepEqual(await host.send('setting', { key: 'mode', value: 'solo' }), { ok: true });
  assert.deepEqual(await host.send('setting', { key: 'overs', value: 1 }), { ok: true });
  await host.send('setTeam', { team: 'A' });
  await friend.send('setTeam', { team: 'B' });
  assert.deepEqual(await host.send('chooseCricketer', { rosterId: 'p01' }), { ok: true });
  assert.match((await friend.send('chooseCricketer', { rosterId: 'p01' })).error, /already chose/);
  assert.deepEqual(await friend.send('chooseCricketer', { rosterId: 'p32' }), { ok: true });
  assert.deepEqual(await host.send('start'), { ok: true });
  const { s: end } = await playOut(code, [host, friend]);
  assert.ok(end.match.teams.A.includes('p01'));
  assert.ok(end.match.teams.B.includes('p32'));
  host.socket.close();
  friend.socket.close();
});

test('a player who drops out gets their seat back', async () => {
  const host = client();
  await host.send('create', { name: 'Host' });
  const code = host.joined.code;

  const p = client();
  await p.send('join', { code, name: 'Meera' });
  const { token, playerId } = p.joined;
  p.socket.close();
  await host.until((s) => s.players.find((x) => x.id === playerId)?.connected === false);

  const back = client();
  assert.deepEqual(await back.send('join', { code, token }), { ok: true });
  assert.equal(back.joined.playerId, playerId);
  const s = await host.until((x) => x.players.find((y) => y.id === playerId)?.connected);
  assert.equal(s.players.length, 2);
  // The secret seat token is never sent to other players.
  assert.equal(JSON.stringify(s).includes(token), false);

  // A removed player cannot use the old token.
  const removed = new Promise((r) => back.socket.once('removed', r));
  await host.send('remove', { playerId });
  await removed;
  const again = client();
  assert.match((await again.send('join', { code, token })).error, /seat/);
  for (const c of [host, back, again]) c.socket.close();
});
