// Private rooms for any game on the site. Each game gets its own Socket.IO
// namespace (/<game id>) and only supplies its rules:
//
//   id, title, blurb, players            shown on the home page
//   createRoom(code, hostId, hostName)    -> room ({ code, hostId, players: [{ id, name, connected }] , ... })
//   addPlayer(room, playerId, name)       -> error string or null
//   publicState(room)                     -> what every player in the room may see
//   actions: { event(room, playerId, data) -> error string or null }
//   deadline(room), onDeadline(room)      optional: a time limit the game wants enforced
//
// Creating, joining by code, coming back after a refresh, going offline and
// clearing out empty rooms are handled here, the same way for every game.

const crypto = require('crypto');

const CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no 0/O or 1/I
const CODE_LENGTH = 5;
const ROOM_IDLE_MS = 2 * 60 * 60 * 1000; // a room nobody is in is removed after 2 hours
const MAX_ROOMS = 5000;
const HOST_GRACE_MS = 20 * 1000; // an offline host hands over to someone online after this

function cleanName(name) {
  return String(name || '').replace(/\s+/g, ' ').trim().slice(0, 20);
}

function mountGame(io, game) {
  const nsp = io.of('/' + game.id);
  const rooms = new Map(); // code -> room
  const sessions = new Map(); // secret token -> { code, playerId }
  const lastActive = new Map(); // code -> time of the last change
  const timers = new Map(); // code -> pending deadline timeout

  function newCode() {
    let code;
    do {
      code = Array.from({ length: CODE_LENGTH }, () => CODE_CHARS[crypto.randomInt(CODE_CHARS.length)]).join('');
    } while (rooms.has(code));
    return code;
  }

  function newSession(code, playerId) {
    const token = crypto.randomBytes(24).toString('hex');
    sessions.set(token, { code, playerId });
    return token;
  }

  function broadcast(room) {
    lastActive.set(room.code, Date.now());
    nsp.to(room.code).emit('state', game.publicState(room));
    schedule(room);
  }

  // Run the game's onDeadline when its deadline passes, unless it has moved.
  function schedule(room) {
    clearTimeout(timers.get(room.code));
    timers.delete(room.code);
    const at = game.deadline && game.deadline(room);
    if (!at) return;
    const t = setTimeout(() => {
      timers.delete(room.code);
      if (rooms.get(room.code) !== room || game.deadline(room) !== at) return;
      game.onDeadline(room);
      broadcast(room);
    }, Math.max(0, at - Date.now()));
    t.unref();
    timers.set(room.code, t);
  }

  function handOverHost(room) {
    const host = room.players.find((p) => p.id === room.hostId);
    if (host && host.connected) return;
    const next = room.players.find((p) => p.connected);
    if (!next) return;
    room.hostId = next.id;
    broadcast(room);
  }

  function socketsOf(playerId) {
    return [...nsp.sockets.values()].filter((s) => s.data.playerId === playerId);
  }

  // After an action, anyone no longer in the room loses their seat.
  function dropRemoved(room) {
    const ids = new Set(room.players.map((p) => p.id));
    for (const [token, s] of sessions) {
      if (s.code !== room.code || ids.has(s.playerId)) continue;
      sessions.delete(token);
      for (const sock of socketsOf(s.playerId)) {
        sock.emit('removed');
        sock.leave(room.code);
        sock.data.playerId = null;
      }
    }
  }

  const sweeper = setInterval(() => {
    const now = Date.now();
    for (const [code, room] of rooms) {
      if (room.players.some((p) => p.connected)) continue;
      if (now - (lastActive.get(code) || 0) < ROOM_IDLE_MS) continue;
      rooms.delete(code);
      lastActive.delete(code);
      clearTimeout(timers.get(code));
      timers.delete(code);
      for (const [t, s] of sessions) if (s.code === code) sessions.delete(t);
    }
  }, 10 * 60 * 1000);
  sweeper.unref();

  nsp.on('connection', (socket) => {
    let me = null; // { code, playerId }

    function reply(cb, err) {
      if (typeof cb === 'function') cb(err ? { error: err } : { ok: true });
    }

    function seat(room, playerId, token) {
      if (me && me.code !== room.code) socket.leave(me.code);
      me = { code: room.code, playerId };
      socket.data.playerId = playerId;
      socket.join(room.code);
      socket.emit('joined', { token, playerId, code: room.code });
      broadcast(room);
    }

    socket.on('create', ({ name } = {}, cb) => {
      const n = cleanName(name);
      if (!n) return reply(cb, 'Enter your name.');
      if (rooms.size >= MAX_ROOMS) return reply(cb, 'Too many rooms open right now. Try again soon.');
      const code = newCode();
      const playerId = crypto.randomUUID();
      const room = game.createRoom(code, playerId, n);
      rooms.set(code, room);
      seat(room, playerId, newSession(code, playerId));
      reply(cb);
    });

    socket.on('join', ({ code, name, token } = {}, cb) => {
      const c = String(code || '').trim().toUpperCase();
      const room = rooms.get(c);
      if (!room) return reply(cb, 'No room with that code.');

      // Coming back after a refresh or a dropped connection.
      const s = token && sessions.get(token);
      if (s && s.code === c) {
        const p = room.players.find((x) => x.id === s.playerId);
        if (p) {
          p.connected = true;
          seat(room, p.id, token);
          return reply(cb);
        }
      }
      if (token && !name) return reply(cb, 'Your seat in that room is gone.');

      const n = cleanName(name);
      if (!n) return reply(cb, 'Enter your name.');
      const playerId = crypto.randomUUID();
      const err = game.addPlayer(room, playerId, n);
      if (err) return reply(cb, err);
      seat(room, playerId, newSession(c, playerId));
      reply(cb);
    });

    socket.on('leave', (_data, cb) => {
      if (me) socket.leave(me.code);
      me = null;
      socket.data.playerId = null;
      reply(cb);
    });

    for (const [event, rule] of Object.entries(game.actions)) {
      socket.on(event, (data, cb) => {
        const room = me && rooms.get(me.code);
        if (!room || !room.players.some((p) => p.id === me.playerId)) return reply(cb, 'You are not in a room.');
        const err = rule(room, me.playerId, data && typeof data === 'object' ? data : {});
        if (!err) {
          dropRemoved(room);
          broadcast(room);
        }
        reply(cb, err);
      });
    }

    socket.on('disconnect', () => {
      const room = me && rooms.get(me.code);
      const p = room && room.players.find((x) => x.id === me.playerId);
      if (!p) return;
      // Another tab of the same player may still be open.
      if (socketsOf(p.id).some((s) => s !== socket)) return;
      p.connected = false;
      broadcast(room);
      if (room.hostId === p.id) {
        setTimeout(() => { if (rooms.get(room.code) === room) handOverHost(room); }, HOST_GRACE_MS).unref();
      }
    });
  });

  // For tests: run a room's pending deadline now instead of waiting for it.
  function fastForward(code) {
    const room = rooms.get(code);
    if (!room || !game.deadline || !game.deadline(room)) return false;
    clearTimeout(timers.get(code));
    timers.delete(code);
    game.onDeadline(room);
    broadcast(room);
    return true;
  }

  return { rooms, fastForward };
}

module.exports = { mountGame, cleanName };
