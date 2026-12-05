// Browser side of the shared room system. A game page calls
//   const room = GameRoom('hand-cricket', { onState, onJoined, onLeft, onConnection })
// and then room.create(name), room.join(code, name), room.send(event, data).
// The seat token is kept in this browser so a refresh puts you back in your room.

(function () {
  const NAME_KEY = 'games:name';

  window.savedName = () => localStorage.getItem(NAME_KEY) || '';
  window.saveName = (n) => localStorage.setItem(NAME_KEY, n);

  window.GameRoom = function (gameId, handlers) {
    const KEY = 'games:seat:' + gameId;
    // WebSocket straight away: no slower long-polling step first.
    const socket = io('/' + gameId, { transports: ['websocket'] });
    let seat = null;
    try { seat = JSON.parse(localStorage.getItem(KEY)); } catch (_) { seat = null; }
    let playerId = null;

    function forget() {
      seat = null;
      playerId = null;
      localStorage.removeItem(KEY);
    }

    function emit(event, data) {
      return new Promise((resolve) => {
        socket.timeout(8000).emit(event, data || {}, (err, res) => {
          if (err) return resolve({ error: 'No answer from the server. Check your connection.' });
          resolve(res || {});
        });
      });
    }

    socket.on('connect', async () => {
      handlers.onConnection && handlers.onConnection(true);
      if (seat) {
        const res = await emit('join', { code: seat.code, token: seat.token });
        if (res.error) {
          forget();
          handlers.onLeft && handlers.onLeft(res.error);
        }
      } else {
        handlers.onLeft && handlers.onLeft(null);
      }
    });
    socket.on('disconnect', () => handlers.onConnection && handlers.onConnection(false));
    socket.on('joined', (j) => {
      seat = { code: j.code, token: j.token };
      playerId = j.playerId;
      localStorage.setItem(KEY, JSON.stringify(seat));
      handlers.onJoined && handlers.onJoined(j);
    });
    socket.on('state', (s) => handlers.onState && handlers.onState(s));
    socket.on('removed', () => {
      forget();
      handlers.onLeft && handlers.onLeft('You were removed from the room.');
    });

    return {
      get playerId() { return playerId; },
      get code() { return seat && seat.code; },
      create: (name) => emit('create', { name }),
      join: (code, name) => emit('join', { code, name }),
      send: (event, data) => emit(event, data),
      leave: async () => {
        await emit('leave');
        forget();
        handlers.onLeft && handlers.onLeft(null);
      },
      inviteLink: () => `${location.origin}/${gameId}/?room=${seat ? seat.code : ''}`,
    };
  };

  window.toast = function (msg) {
    let t = document.getElementById('toast');
    if (!t) {
      t = document.createElement('div');
      t.id = 'toast';
      t.className = 'toast';
      document.body.appendChild(t);
    }
    t.textContent = msg;
    t.hidden = false;
    clearTimeout(window.toast._t);
    window.toast._t = setTimeout(() => { t.hidden = true; }, 2200);
  };
})();
