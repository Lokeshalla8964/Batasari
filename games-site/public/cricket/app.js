// Cricket page: lobby, draft and the match controls. The 3D ground is in scene.js.
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const plural = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`;
const ov = (balls) => `${Math.floor(balls / 6)}.${balls % 6}`;
const initial = (name) => (Array.from(String(name).trim())[0] || '?').toUpperCase();
const teamColor = (t) => (t === 'A' ? 'var(--a)' : t === 'B' ? 'var(--b)' : '#9fb3a7');
const ROLE = { bat: 'Batter', wk: 'Keeper', ar: 'All-rounder', bowl: 'Bowler' };
const TYPE = { fast: 'Fast', medium: 'Medium pace', off: 'Off-spin', leg: 'Leg-spin' };
const TYPE_LEFT = { fast: 'Left-arm fast', medium: 'Left-arm swing', off: 'Left-arm spin', leg: 'Left-arm wrist spin' };
const style = (p) => (p.arm === 'L' ? TYPE_LEFT : TYPE)[p.type];
const DELIVERY_HINT = {
  quick: 'Full pace', slower: 'Fools early hitters', yorker: 'At the toes', bouncer: 'Short and fast',
  stock: 'Turns', flighted: 'Slow and loopy', quicker: 'Fast and flat', wrong: 'Turns the other way',
};
const FILTERS = [['all', 'All'], ['bat', 'Batters'], ['wk', 'Keepers'], ['ar', 'All-rounders'], ['pace', 'Pace'], ['spin', 'Spin']];

const data = await fetch('/api/games/cricket/data').then((r) => r.json());
const BY_ID = Object.fromEntries(data.roster.map((p) => [p.id, p]));
const cname = (id) => (BY_ID[id] ? BY_ID[id].name : '—');
const short = (id) => (BY_ID[id] ? BY_ID[id].short || BY_ID[id].name : '—');
const lefty = (id) => !!BY_ID[id] && BY_ID[id].hand === 'L';
const leftArm = (id) => !!BY_ID[id] && BY_ID[id].arm === 'L';

let state = null;
let leaving = false;
let filters = { soloGrid: 'all', draftGrid: 'all' };
let deadlineAt = null;
let stadium = null; // the 3D scene, created when the first match starts
let stadiumLoading = null;
let lastSetupKey = null;
let lastDeliveryId = null;
let lastResultSeq = null;
let contactAt = null;
let swung = false;
let leaveTimer = null;
let animUntil = 0;
let heldMatch = null; // the score before the ball being shown, until its result lands
let holdUntil = 0;
let chosenLine = 'stumps';
let overlayMode = null; // 'card' when the scorecard is opened by hand
let celebrated = null;
let lastDraftTurn = null;
let setupToken = 0;
let sentFor = null; // the ball we just sent a bowling choice for
let comm = { html: '', at: 0, until: 0 }; // the commentary line for the last ball

const room = GameRoom('cricket', {
  onConnection(ok) { $('conn').hidden = ok; },
  onJoined() { $('homeErr').textContent = ''; },
  onState,
  onLeft(msg) {
    state = null;
    render();
    $('homeErr').textContent = leaving ? '' : msg || '';
    leaving = false;
  },
});
fx.muteButton($('muteBtn'));
fx.muteButton($('muteBtn2'));

const me = () => room.playerId;
const isHost = () => !!state && state.hostId === me();
const person = (id) => (state && state.players.find((p) => p.id === id)) || null;
const personName = (id) => (id ? (person(id) || { name: 'A friend' }).name : 'The computer');

async function send(event, d, errEl) {
  const res = await room.send(event, d);
  if (errEl) $(errEl).textContent = res.error || '';
  return res;
}

function show(view) {
  for (const v of ['home', 'lobby', 'draft']) $(v).hidden = v !== view;
  const inMatch = view === 'match';
  $('match').hidden = !inMatch;
  document.body.classList.toggle('in-match', inMatch);
}

// ---------- state ----------
function onState(s) {
  const before = state;
  state = s;
  const msLeft = s.match ? s.match.msLeft : s.draft ? s.draft.msLeft : null;
  deadlineAt = msLeft != null ? performance.now() + msLeft : null;
  if (before && s.phase === 'lobby' && s.players.length > before.players.length) fx.play('join');
  if (s.match && before && before.match && s.match.lastBall && s.match.lastBall.seq !== (before.match.lastBall || {}).seq) {
    heldMatch = before.match; // keep showing the old score until the result appears
  }
  if (s.phase !== 'match' && s.phase !== 'finished') {
    lastSetupKey = lastDeliveryId = lastResultSeq = null;
    heldMatch = null;
  }
  render();
}

// ---------- start screen ----------
$('name').value = savedName();
const params = new URLSearchParams(location.search);
if (params.get('room')) {
  $('codeInput').value = params.get('room').toUpperCase().slice(0, 5);
  $('joinBtn').classList.add('primary');
}
function readName() {
  const n = $('name').value.trim();
  if (!n) { $('homeErr').textContent = 'Enter your name first.'; $('name').focus(); return null; }
  saveName(n);
  return n;
}
async function busy(btn, fn) {
  btn.disabled = true;
  try { await fn(); } finally { btn.disabled = false; }
}
$('createBtn').onclick = () => busy($('createBtn'), async () => {
  const n = readName();
  if (!n) return;
  const res = await room.create(n);
  $('homeErr').textContent = res.error || '';
});
const doJoin = () => busy($('joinBtn'), async () => {
  const n = readName();
  if (!n) return;
  const code = $('codeInput').value.trim().toUpperCase();
  if (!code) { $('homeErr').textContent = 'Enter the room code.'; $('codeInput').focus(); return; }
  const res = await room.join(code, n);
  $('homeErr').textContent = res.error || '';
});
$('joinBtn').onclick = doJoin;
$('codeInput').addEventListener('input', (e) => { e.target.value = e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, ''); });
$('codeInput').addEventListener('keydown', (e) => { if (e.key === 'Enter') doJoin(); });
$('name').addEventListener('keydown', (e) => {
  if (e.key !== 'Enter') return;
  if ($('codeInput').value.trim()) doJoin(); else $('createBtn').click();
});

// ---------- lobby ----------
async function invite() {
  const link = room.inviteLink();
  try {
    if (navigator.share && matchMedia('(pointer: coarse)').matches) {
      await navigator.share({ title: 'Cricket', text: `Join my cricket game — room ${state.code}`, url: link });
      return;
    }
    await navigator.clipboard.writeText(link);
    toast('Invite link copied — send it to your friends');
  } catch (e) {
    if (e && e.name === 'AbortError') return;
    prompt('Copy this link and send it to your friends', link);
  }
}
$('copyLink').onclick = invite;
$('roomCode').onclick = invite;
$('shuffleBtn').onclick = () => { fx.play('tap'); send('shuffle', {}, 'lobbyErr'); };
$('startBtn').onclick = () => busy($('startBtn'), () => send('start', {}, 'lobbyErr'));
$('leaveBtn').onclick = async () => {
  if (!confirm('Leave this room?')) return;
  leaving = true;
  const res = await send('remove', { playerId: me() }, 'lobbyErr');
  if (res.error) { leaving = false; return; }
  history.replaceState(null, '', location.pathname);
};
document.querySelectorAll('.join-team').forEach((b) => {
  b.onclick = () => { fx.play('tap'); send('setTeam', { team: b.dataset.team }, 'lobbyErr'); };
});
document.querySelectorAll('.team-name').forEach((inp) => {
  inp.addEventListener('change', () => {
    const team = inp.dataset.team;
    if (state && inp.value.trim() && inp.value.trim() !== state.teamNames[team]) send('teamName', { team, name: inp.value }, 'lobbyErr');
  });
  inp.addEventListener('keydown', (e) => { if (e.key === 'Enter') inp.blur(); });
});
for (const [key, values] of Object.entries(data.settings)) {
  const box = document.querySelector(`[data-setting="${key}"]`);
  if (!box) continue;
  box.innerHTML = values.map((v) => `<button data-set="${key}" data-value="${v}">${key === 'timer' ? v + 's' : v}</button>`).join('');
}
document.querySelectorAll('.filters').forEach((box) => {
  box.innerHTML = FILTERS.map(([k, label]) => `<button data-filter="${k}" data-grid="${box.dataset.for}">${label}</button>`).join('');
});

document.addEventListener('click', (e) => {
  const t = e.target.closest('button');
  if (!t) return;
  if (t.dataset.move) send('setTeam', { playerId: t.dataset.move, team: t.dataset.team }, 'lobbyErr');
  if (t.dataset.kick && confirm(`Remove ${person(t.dataset.kick).name} from the room?`)) send('remove', { playerId: t.dataset.kick }, 'lobbyErr');
  if (t.dataset.set) send('setting', { key: t.dataset.set, value: Number(t.dataset.value) }, 'lobbyErr');
  if (t.dataset.mode) { fx.play('tap'); send('setting', { key: 'mode', value: t.dataset.mode }, 'lobbyErr'); }
  if (t.dataset.filter) { filters[t.dataset.grid] = t.dataset.filter; render(); }
  if (t.dataset.choose) {
    const mine = person(me());
    fx.play('tap');
    send('chooseCricketer', { rosterId: mine && mine.pick === t.dataset.choose ? null : t.dataset.choose }, 'lobbyErr');
  }
  if (t.dataset.draft) { fx.play('tap'); fx.buzz(10); send('draftPick', { rosterId: t.dataset.draft }, 'draftErr'); }
});

function card(p, { taken, mine, owner, ownerColor, action }) {
  const kind = p.type === 'off' || p.type === 'leg' ? 'Spin' : 'Pace';
  return `<button class="pcard${taken ? ' taken' : ''}${mine ? ' mine' : ''}" ${action}="${p.id}">
    <span class="pn">${esc(p.name)}</span>
    <span class="pr"><span class="role ${p.role}">${ROLE[p.role]}</span>${p.hand === 'L' ? '<span class="lhb" title="Left-handed batter">LHB</span>' : ''}${owner ? `<span class="owner" style="--c:${ownerColor}">${esc(owner)}</span>` : ''}</span>
    <span class="ps">${p.bowl >= 60 ? esc(style(p)) : p.hand === 'L' ? 'Left-hand bat' : 'Right-hand bat'}</span>
    <span class="bar"><span>BAT</span><i><b style="width:${p.bat}%"></b></i><span>${p.bat}</span></span>
    <span class="bar bowl"><span>BOWL</span><i><b style="width:${p.bowl}%"></b></i><span>${p.bowl}</span></span>
    <span hidden>${kind}</span>
  </button>`;
}

function filtered(grid) {
  const f = filters[grid];
  return data.roster.filter((p) => {
    if (f === 'all') return true;
    if (f === 'pace') return p.bowl >= 60 && (p.type === 'fast' || p.type === 'medium');
    if (f === 'spin') return p.bowl >= 60 && (p.type === 'off' || p.type === 'leg');
    return p.role === f;
  });
}

function paintFilters(grid) {
  document.querySelectorAll(`[data-grid="${grid}"]`).forEach((b) => b.classList.toggle('on', b.dataset.filter === filters[grid]));
}

function playerRow(p) {
  const host = isHost();
  const solo = state.settings.mode === 'solo';
  let html = `<li class="${p.id === me() ? 'me' : ''} ${p.connected ? '' : 'off'}"><span class="av" style="--c:${teamColor(p.team)}">${esc(initial(p.name))}</span>`;
  html += `<span class="nm"><span>${esc(p.name)}</span>${solo && p.team ? `<small>${p.pick ? '🏏 ' + esc(cname(p.pick)) : 'Choosing a cricketer…'}</small>` : ''}</span>`;
  if (p.id === state.hostId) html += '<span class="tag">HOST</span>';
  if (host) {
    if (p.team !== 'A') html += `<button class="mini" data-move="${p.id}" data-team="A">→ A</button>`;
    if (p.team !== 'B') html += `<button class="mini" data-move="${p.id}" data-team="B">→ B</button>`;
    if (p.id !== me()) html += `<button class="mini ghost" data-kick="${p.id}" aria-label="Remove">✕</button>`;
  }
  return html + '</li>';
}

function renderLobby() {
  const solo = state.settings.mode === 'solo';
  document.body.classList.toggle('solo-mode', solo);
  $('roomCode').textContent = state.code;
  document.querySelectorAll('.mode').forEach((b) => b.classList.toggle('on', b.dataset.mode === state.settings.mode));
  $('modeNote').innerHTML = solo
    ? 'Mode: <b>One cricketer each</b> — choose the cricketer you will play.'
    : 'Mode: <b>Captains &amp; draft</b> — your side drafts a team and you take turns controlling it.';
  const mine = person(me()) || {};
  for (const key of ['A', 'B', 'none']) {
    const list = state.players.filter((p) => (key === 'none' ? !p.team : p.team === key));
    const ul = document.querySelector(`[data-list="${key}"]`);
    let html = list.map(playerRow).join('');
    if (!list.length) html = key !== 'none' && !solo ? '<li class="empty">Nobody yet — the computer will play this side</li>' : '<li class="empty">Nobody yet</li>';
    ul.innerHTML = html;
    if (key !== 'none') document.querySelector(`[data-count="${key}"]`).textContent = list.length;
  }
  $('benchCard').hidden = !state.players.some((p) => !p.team);
  document.querySelectorAll('.team-name').forEach((inp) => {
    const t = inp.dataset.team;
    if (document.activeElement !== inp) inp.value = state.teamNames[t];
    inp.disabled = !(isHost() || mine.team === t);
  });
  document.querySelectorAll('.join-team').forEach((b) => {
    const on = mine.team === b.dataset.team;
    b.disabled = on;
    b.textContent = on ? '✓ You are on this team' : `Join ${state.teamNames[b.dataset.team]}`;
  });
  document.querySelectorAll('[data-set]').forEach((b) => b.classList.toggle('on', Number(b.dataset.value) === state.settings[b.dataset.set]));

  // Solo mode: choose your cricketer.
  $('pickCard').hidden = !solo || !mine.team;
  if (solo && mine.team) {
    paintFilters('soloGrid');
    const owners = Object.fromEntries(state.players.filter((p) => p.pick).map((p) => [p.pick, p]));
    $('soloGrid').innerHTML = filtered('soloGrid').map((p) => {
      const o = owners[p.id];
      return card(p, { taken: o && o.id !== me(), mine: o && o.id === me(), owner: o ? o.name : '', ownerColor: o ? teamColor(o.team) : '', action: 'data-choose' });
    }).join('');
    $('myPick').textContent = mine.pick ? `You are ${cname(mine.pick)}` : 'Not chosen yet — you get a random one if you don’t pick';
  }

  const a = state.players.filter((p) => p.team === 'A').length;
  const b = state.players.filter((p) => p.team === 'B').length;
  let ready;
  let hint;
  if (solo) {
    ready = a > 0 && b > 0;
    hint = ready ? `${a} v ${b}. Everyone bats and bowls as their cricketer.` : 'Each team needs at least one friend.';
  } else {
    ready = a + b > 0;
    hint = !ready ? 'Join a team to start.' : !a || !b ? 'The empty side will be played by the computer.' : `Each side drafts ${state.settings.teamSize} players.`;
  }
  $('startBtn').disabled = !ready;
  $('startBtn').textContent = solo ? 'Start match 🏏' : 'Start the draft 🧢';
  $('startHint').textContent = hint;
  $('settingsSummary').textContent = `${solo ? 'One cricketer each' : `Captains & draft · ${state.settings.teamSize} a side`} · ${plural(state.settings.overs, 'over')}`;
}

// ---------- draft ----------
function renderDraft() {
  const d = state.draft;
  const mine = person(me()) || {};
  const myTurn = mine.team === d.team;
  if (lastDraftTurn !== null && d.turn !== lastDraftTurn) fx.play('tap');
  if (myTurn && lastDraftTurn !== d.turn) fx.buzz([20, 40, 20]);
  lastDraftTurn = d.turn;
  $('draftNo').textContent = `${Math.min(d.turn + 1, d.order.length)} of ${d.order.length}`;
  const title = $('draftTitle');
  title.textContent = myTurn ? 'Your pick! Choose a player' : d.computer ? `The computer is picking for ${state.teamNames[d.team]}…` : `${state.teamNames[d.team]} are picking…`;
  title.classList.toggle('go', myTurn);
  const size = state.settings.teamSize;
  for (const t of ['A', 'B']) {
    document.querySelector(`[data-dname="${t}"]`).textContent = state.teamNames[t];
    document.querySelector(`.dteam[data-team="${t}"]`).classList.toggle('turn', d.team === t);
    const picks = d.picks[t];
    document.querySelector(`[data-picks="${t}"]`).innerHTML =
      picks.map((id) => `<span>${esc(short(id))}</span>`).join('') +
      Array.from({ length: size - picks.length }, () => '<span class="slot">—</span>').join('');
  }
  paintFilters('draftGrid');
  const takenBy = {};
  for (const t of ['A', 'B']) for (const id of d.picks[t]) takenBy[id] = t;
  $('draftGrid').classList.toggle('locked', !myTurn);
  $('draftGrid').innerHTML = filtered('draftGrid').map((p) => card(p, {
    taken: !!takenBy[p.id], owner: takenBy[p.id] ? state.teamNames[takenBy[p.id]] : '', ownerColor: teamColor(takenBy[p.id]), action: 'data-draft',
  })).join('');
}

// ---------- match ----------
async function ensureStadium() {
  if (stadium) return stadium;
  if (!stadiumLoading) {
    stadiumLoading = import('./scene.js').then(({ createStadium }) => {
      stadium = createStadium($('stage'));
      return stadium;
    });
  }
  return stadiumLoading;
}

const currentInn = (m) => m.innings[m.innings.length - 1];
const kindOf = (id) => (BY_ID[id] && (BY_ID[id].type === 'off' || BY_ID[id].type === 'leg') ? 'spin' : 'pace');

function myRole(m) {
  if (!m.controllers) return null;
  if (m.controllers.bat === me()) return 'bat';
  if (m.controllers.bowl === me()) return 'bowl';
  return null;
}

function setupScene(m, inn, kind) {
  stadium.setup({
    field: m.field, battingTeam: inn.batting, bowlingTeam: inn.bowling, kind,
    left: lefty(inn.striker), nsLeft: lefty(inn.nonStriker), leftArm: leftArm(inn.bowler),
  });
}

async function renderMatch() {
  const m = state.match;
  await ensureStadium();
  if (state !== null && state.match !== m) return; // a newer update arrived while loading
  const inn = currentInn(m);
  const now = performance.now();

  // A new ball: put everyone in place (after any animation still playing).
  if (m.stage === 'pickBowler' || m.stage === 'bowl') {
    const key = `${m.innings.length}:${inn.balls}:${inn.bowler}`;
    if (key !== lastSetupKey) {
      lastSetupKey = key;
      const wait = Math.max(0, animUntil - now);
      const token = ++setupToken;
      setTimeout(() => {
        if (token !== setupToken) return; // the ball was bowled meanwhile
        setupScene(m, inn, kindOf(inn.bowler));
        swung = false;
      }, wait);
    }
  }

  // The ball is bowled: everyone plays it from now.
  if (m.stage === 'live' && m.delivery && m.delivery.id !== lastDeliveryId) {
    lastDeliveryId = m.delivery.id;
    setupToken++;
    comm.until = 0; // a new ball: the last ball's line goes
    const d = m.delivery;
    setupScene(m, inn, d.kind);
    lastSetupKey = `${m.innings.length}:${inn.balls}:${inn.bowler}`;
    swung = false;
    const t0 = now - d.elapsed;
    contactAt = stadium.deliver(d, t0);
    setTimeout(() => {
      $('speed').innerHTML = `${esc(d.label)} · <b>${d.kmh} km/h</b>`;
      $('speed').hidden = false;
    }, Math.max(0, t0 + d.runUpMs - performance.now()));
    clearTimeout(leaveTimer);
    if (m.controllers.bat === me()) {
      // No tap at all: the ball is left alone.
      leaveTimer = setTimeout(() => {
        if (!swung && state && state.match && state.match.stage === 'live') {
          swung = true;
          room.send('shot', { shot: 'leave', timing: null });
        }
      }, Math.max(0, contactAt + 450 - performance.now()));
    }
  }

  // The result of a ball.
  const lb = m.lastBall;
  if (lb && lb.seq !== lastResultSeq) {
    const fresh = m.stage === 'anim' && lastResultSeq !== null;
    lastResultSeq = lb.seq;
    if (fresh || (m.stage === 'anim' && lastDeliveryId === lb.delivery.id)) playResult(lb);
    else heldMatch = null;
  }

  renderScorebug();
  renderDock();
  renderOverlay();
}

function howOut(lb) {
  const f = lb.path && lb.path.fielder;
  const by = lb.by ? short(lb.by) : null;
  const at = String(f || 'the boundary').toLowerCase();
  switch (lb.out) {
    case 'bowled': return 'Bowled';
    case 'lbw': return 'LBW';
    case 'stumped': return by ? `Stumped by ${by}` : 'Stumped';
    case 'caughtBehind':
      if (f === 'Slip') return by ? `Caught by ${by} at slip` : 'Caught at slip';
      return by ? `Caught behind by ${by}` : 'Caught behind';
    case 'caught':
      if (f === 'Bowler') return 'Caught and bowled';
      return by ? `Caught by ${by} at ${at}` : `Caught at ${at}`;
    default: return 'Out';
  }
}

// ---------- commentary: one line per ball, in cricket words ----------
const WORDS = ['no', 'one', 'two', 'three'];
// Where the ball went. angle: 0 is straight back past the bowler, + is the off side.
function area(angle, deep) {
  const a = Math.abs(angle);
  const off = angle >= 0;
  if (a < 10) return 'straight';
  if (a < 35) return off ? (deep ? 'long-off' : 'mid-off') : (deep ? 'long-on' : 'mid-on');
  if (a < 75) return off ? (deep ? 'deep cover' : 'cover') : (deep ? 'deep midwicket' : 'midwicket');
  if (a < 112) return off ? (deep ? 'deep point' : 'point') : (deep ? 'deep square leg' : 'square leg');
  if (a < 145) return off ? (deep ? 'deep backward point' : 'gully') : (deep ? 'deep backward square' : 'backward square');
  return off ? 'third man' : 'fine leg';
}
function shotVerb(shot, angle) {
  const a = Math.abs(angle);
  const off = angle >= 0;
  if (shot === 'defend') return a > 112 ? 'Dabbed' : off ? 'Pushed' : 'Worked';
  if (a > 145) return off ? 'Guided' : 'Glanced';
  if (a > 112) return off ? 'Steered' : 'Tickled';
  if (a > 75) return off ? 'Cut' : 'Pulled';
  if (shot === 'loft') return a < 10 ? 'Launched' : off ? 'Lofted' : 'Swung';
  return off || a < 10 ? 'Driven' : 'Flicked';
}
function commentary(lb) {
  const who = `${short(lb.bowler)} to ${short(lb.striker)}`;
  const p = lb.path || {};
  const angle = p.angle || 0;
  const by = lb.by ? short(lb.by) : null;
  let line;
  if (lb.out) {
    line = {
      bowled: 'OUT! Bowled him! The stumps are rattled.',
      lbw: 'OUT! Trapped in front. That’s plumb LBW.',
      stumped: `OUT! Stumped${by ? ` by ${by}` : ''}! Out of the crease and beaten.`,
      caughtBehind: p.fielder === 'Slip' ? `OUT! Edged… and ${by || 'slip'} takes it at slip!` : `OUT! Edged and taken${by ? ` by ${by}` : ''} behind the stumps!`,
      caught: p.fielder === 'Bowler' ? 'OUT! Caught and bowled! Straight back to the bowler.' : `OUT! ${shotVerb(lb.shot, angle)} in the air… ${by ? `${by} takes it` : 'taken'} at ${String(p.fielder || 'the boundary').toLowerCase()}!`,
    }[lb.out] || 'OUT!';
  } else if (lb.runs === 6) {
    const where = Math.abs(angle) < 10 ? 'straight back over the bowler’s head' : `over ${area(angle, false).replace('cover', 'extra cover')}`;
    line = `SIX! ${shotVerb('loft', angle)} ${where}!`;
  } else if (lb.runs === 4) {
    const zone = area(angle, false);
    const where = Math.abs(angle) < 10 ? 'straight down the ground'
      : zone === 'cover' || zone === 'midwicket' || zone === 'square leg' ? `through ${zone === 'cover' ? 'the covers' : zone}`
        : zone === 'third man' || zone === 'fine leg' ? `down to ${zone}` : `past ${zone}`;
    line = `FOUR! ${shotVerb(lb.shot, angle)} ${where}.`;
  } else if (lb.runs > 0) {
    const zone = area(angle, p.dist > 38);
    line = `${shotVerb(lb.shot, angle)} ${zone === 'straight' ? 'straight' : `to ${zone}`} for ${lb.runs === 1 ? 'a single' : WORDS[lb.runs]}.`;
  } else if (lb.quality === 'leave') {
    line = 'Left alone.';
  } else if (lb.quality === 'miss') {
    line = 'Beaten! Swung and missed.';
  } else if (lb.shot === 'defend') {
    line = 'Solidly defended. No run.';
  } else {
    line = `${shotVerb(lb.shot, angle)} straight to ${String(p.fielder || 'a fielder').toLowerCase()}. No run.`;
  }
  return { who, line };
}

function playResult(lb) {
  const start = stadium.result(lb);
  const delay = Math.max(0, start - performance.now());
  animUntil = start + lb.animMs - 250;
  let bannerIn = 1100;
  let cls = 'runs';
  let text = '';
  let sub = '';
  const p = lb.path;
  if (lb.out) {
    cls = 'out';
    text = 'OUT!';
    sub = howOut(lb);
    sub = `${cname(lb.striker)} · ${sub}`;
    bannerIn = p.type === 'air' ? (0.45 + Math.sqrt(p.height) * 0.42) * 1000 + 100 : 450;
  } else if (lb.runs === 6) { cls = 'six'; text = 'SIX!'; bannerIn = 900; }
  else if (lb.runs === 4) { cls = 'four'; text = 'FOUR!'; bannerIn = 1100; }
  else if (lb.runs > 0) { text = plural(lb.runs, 'run').toUpperCase(); bannerIn = 1300; }
  holdUntil = performance.now() + delay + bannerIn;
  const c = commentary(lb);
  const at = performance.now() + delay + bannerIn;
  comm = { html: `<span class="who">${esc(c.who)},</span> ${esc(c.line)}`, at, until: at + 4200 };

  // Timing feedback straight away.
  const fb = { perfect: 'PERFECT TIMING', good: 'GOOD TIMING', early: 'TOO EARLY', late: 'TOO LATE', miss: 'MISSED IT', leave: 'LEFT ALONE' }[lb.quality];
  setTimeout(() => {
    const f = $('feedback');
    f.className = `feedback ${lb.quality}`;
    f.textContent = fb;
    f.hidden = false;
    if (lb.quality !== 'miss' && lb.quality !== 'leave') fx.play('bat');
    setTimeout(() => { f.hidden = true; }, 1300);
  }, delay);

  setTimeout(() => {
    renderScorebug(true);
    if (!text) return;
    const b = $('banner');
    b.className = `banner ${cls}`;
    b.innerHTML = `${text}${sub ? `<small>${esc(sub)}</small>` : ''}`;
    b.hidden = false;
    if (lb.out) { fx.play('out'); fx.buzz([40, 60, 40]); }
    else if (lb.runs === 6) { fx.play('six'); fx.buzz(40); fx.confetti(); }
    else if (lb.runs === 4) { fx.play('four'); fx.buzz(25); }
    setTimeout(() => { b.hidden = true; }, Math.max(900, lb.animMs - bannerIn - 500));
  }, delay + bannerIn);
  setTimeout(() => { $('speed').hidden = true; }, delay + 600);
}

function renderScorebug(bump) {
  if (!state || !state.match) return;
  const live = state.match;
  const m = heldMatch && performance.now() < holdUntil ? heldMatch : live;
  if (m === live) heldMatch = null;
  const inn = currentInn(m);
  const bug = $('scorebug');
  bug.style.setProperty('--tc', inn.batting === 'A' ? 'rgba(47,127,224,.75)' : 'rgba(242,107,58,.75)');
  $('sbTeam').textContent = state.teamNames[inn.batting];
  const score = `${inn.runs}/${inn.wkts}`;
  const el = $('sbScore');
  if (el.textContent !== score && bump) { el.classList.remove('bump'); void el.offsetWidth; el.classList.add('bump'); }
  el.textContent = score;
  $('sbOvers').textContent = `${ov(inn.balls)}/${state.settings.overs} ov`;
  if (live.target && m.innings.length === 2) {
    const need = live.target - inn.runs;
    const left = state.settings.overs * 6 - inn.balls;
    $('sbChase').textContent = need > 0 ? `Need ${need} from ${plural(left, 'ball')}` : 'Target reached';
  } else {
    $('sbChase').textContent = m.innings.length === 1 && inn.balls === 0 ? `${state.teamNames[live.tossWinner]} won the toss and bat` : '';
  }
  const bat = (id, on) => {
    if (!id) return '';
    const s = inn.bat[id];
    return `<span class="${on ? 'on-strike' : ''}">${esc(short(id))} <b>${s.r}</b>(${s.b})</span>`;
  };
  $('sbStriker').outerHTML = `<span id="sbStriker">${bat(inn.striker, true)}</span>`;
  $('sbNon').outerHTML = `<span id="sbNon">${bat(inn.nonStriker, false)}</span>`;
  if (inn.bowler && inn.bowl[inn.bowler]) {
    const f = inn.bowl[inn.bowler];
    $('sbBowler').innerHTML = `🎯 ${esc(short(inn.bowler))} <b>${f.w}-${f.r}</b> (${ov(f.balls)})`;
  } else $('sbBowler').textContent = '';
  const over = Math.floor((inn.balls - (inn.balls % 6 === 0 && inn.balls ? 6 : 0)) / 6);
  $('sbOver').innerHTML = inn.log.filter((b) => b.over === over).map((b) => {
    const c = b.out ? 'W' : b.runs === 6 ? 'b6' : b.runs === 4 ? 'b4' : '';
    return `<i class="${c}">${b.out ? 'W' : b.runs || '•'}</i>`;
  }).join('');
}

function renderDock() {
  const m = state.match;
  const inn = currentInn(m);
  const role = myRole(m);
  const playing = state.phase === 'match' && m.stage !== 'break';
  const animating = performance.now() < animUntil;
  const ballKey = `${m.innings.length}:${inn.balls}:${m.stage}`;
  const waiting = sentFor === ballKey; // our choice is on its way to the server
  const showBowlerPick = playing && m.stage === 'pickBowler' && role === 'bowl' && !animating && !waiting;
  const showBowl = playing && m.stage === 'bowl' && role === 'bowl' && !animating && !waiting;
  const showBat = playing && role === 'bat' && (m.stage === 'live' || m.stage === 'bowl' || m.stage === 'pickBowler');
  $('bowlerPick').hidden = !showBowlerPick;
  $('bowlPanel').hidden = !showBowl;
  $('batPanel').hidden = !showBat;

  const optsKey = showBowlerPick ? `${ballKey}:${m.bowlerOptions.join()}` : '';
  if (showBowlerPick && $('bowlerList').dataset.key !== optsKey) {
    $('bowlerList').dataset.key = optsKey;
    $('bowlerList').innerHTML = m.bowlerOptions.map((id) => {
      const p = BY_ID[id];
      const f = inn.bowl[id];
      return `<button data-bowler="${id}">${esc(p.name)}<span>${esc(style(p))} · ${p.bowl}${f ? ` · ${f.w}-${f.r}` : ''}</span></button>`;
    }).join('');
  }
  if (showBowl && m.deliveries) {
    const key = m.deliveries.map((d) => d.id).join();
    if ($('deliveryList').dataset.key !== key) {
      $('deliveryList').dataset.key = key;
      $('deliveryList').innerHTML = m.deliveries.map((d) => `<button data-variation="${d.id}">${esc(d.label)}<span>${DELIVERY_HINT[d.id] || ''}</span></button>`).join('');
    }
    document.querySelectorAll('#lineSeg button').forEach((b) => b.classList.toggle('on', b.dataset.line === chosenLine));
  }
  if (showBat) {
    const live = m.stage === 'live';
    document.querySelectorAll('.shot').forEach((b) => { b.disabled = !live || swung; });
    $('batPanel').classList.toggle('ready', live && !swung);
    $('batHint').textContent = live
      ? 'Tap as the ball reaches the bat · early → leg side, late → off side'
      : `${short(inn.striker)} on strike — get ready…`;
  }

  // What everyone else sees.
  let status = '';
  const bowlerName = inn.bowler ? short(inn.bowler) : '';
  const tNow = performance.now();
  const showComm = tNow >= comm.at && tNow < comm.until;
  if (!playing) status = '';
  else if (showComm) status = comm.html;
  else if (animating) status = '';
  else if (m.stage === 'pickBowler') status = role === 'bowl' ? '' : `${esc(personName(m.controllers.bowl))} is choosing a bowler…`;
  else if (m.stage === 'bowl') status = role === 'bowl' ? `<b>${esc(bowlerName)}</b> to bowl — choose the line and delivery` : `<b>${esc(bowlerName)}</b> is running in to <b>${esc(short(inn.striker))}</b>…`;
  else if (m.stage === 'live') status = role === 'bat' ? '' : `${esc(bowlerName)} to ${esc(short(inn.striker))}`;
  if (role === 'bat' && (m.stage === 'bowl' || m.stage === 'pickBowler') && !animating && !showComm) status = `You’re batting as <b>${esc(cname(inn.striker))}</b>`;
  $('status').innerHTML = status;
  $('timebar').hidden = !(playing && !animating && (m.stage === 'bowl' || m.stage === 'pickBowler') && m.controllers.bowl);
}

function markSent() {
  const m = state.match;
  const inn = currentInn(m);
  sentFor = `${m.innings.length}:${inn.balls}:${m.stage}`;
}

document.querySelector('#lineSeg').addEventListener('click', (e) => {
  const b = e.target.closest('button');
  if (!b) return;
  chosenLine = b.dataset.line;
  fx.play('tap');
  document.querySelectorAll('#lineSeg button').forEach((x) => x.classList.toggle('on', x === b));
});
$('deliveryList').addEventListener('click', async (e) => {
  const b = e.target.closest('button');
  if (!b || b.disabled) return;
  fx.play('tap');
  fx.buzz(15);
  $('bowlPanel').hidden = true;
  markSent();
  const res = await send('bowl', { variation: b.dataset.variation, line: chosenLine });
  if (res.error) { sentFor = null; toast(res.error); render(); }
});
$('bowlerList').addEventListener('click', async (e) => {
  const b = e.target.closest('button');
  if (!b) return;
  fx.play('tap');
  $('bowlerPick').hidden = true;
  markSent();
  const res = await send('pickBowler', { bowler: b.dataset.bowler });
  if (res.error) { sentFor = null; toast(res.error); render(); }
});

// Batting: the tap is timed on this device against the moment the ball arrives.
function playShot(kind, btn) {
  if (swung || !state || !state.match || state.match.stage !== 'live' || contactAt === null) return;
  swung = true;
  const timing = Math.round(performance.now() - contactAt);
  stadium.swing(kind, timing < 0 ? -40 : 40);
  if (btn) { btn.classList.add('hit'); setTimeout(() => btn.classList.remove('hit'), 200); }
  fx.buzz(18);
  clearTimeout(leaveTimer);
  renderDock();
  room.send('shot', { shot: kind, timing });
}
document.querySelectorAll('.shot').forEach((b) => {
  b.addEventListener('pointerdown', (e) => { e.preventDefault(); playShot(b.dataset.shot, b); });
});
addEventListener('keydown', (e) => {
  if (!state || state.phase !== 'match' || e.target.tagName === 'INPUT') return;
  const k = String(e.key || '').toLowerCase();
  const shotKey = { 1: 'defend', a: 'defend', 2: 'drive', s: 'drive', ' ': 'drive', 3: 'loft', d: 'loft' }[k];
  if (shotKey && !$('batPanel').hidden) {
    e.preventDefault();
    playShot(shotKey, document.querySelector(`.shot[data-shot="${shotKey}"]`));
  }
});

// ---------- overlay: break, result, scorecard ----------
$('cardBtn').onclick = () => { overlayMode = 'card'; renderOverlay(); };
$('closeSheet').onclick = () => { overlayMode = 'closed'; renderOverlay(); };
$('secondBtn').onclick = () => send('secondInnings');
$('againBtn').onclick = () => send('lobby');

function scorecardHtml(m) {
  return m.innings.map((inn) => {
    const won = m.result && m.result.winner === inn.batting;
    const bat = inn.order.map((id) => {
      const s = inn.bat[id];
      const status = s.out || (s.b || id === inn.striker || id === inn.nonStriker ? 'not out' : 'yet to bat');
      const owner = m.owners && m.owners[id] ? ` (${esc(personName(m.owners[id]))})` : '';
      return `<tr><td>${esc(cname(id))}${owner}<span class="st">${esc(status)}</span></td><td class="n">${s.r}</td><td class="n">${s.b}</td><td class="n">${s.f4}</td><td class="n">${s.s6}</td></tr>`;
    }).join('');
    const bowl = Object.entries(inn.bowl).map(([id, f]) =>
      `<tr><td>${esc(cname(id))}</td><td class="n">${ov(f.balls)}</td><td class="n">${f.r}</td><td class="n">${f.w}</td></tr>`).join('');
    return `<div class="inn-title${won ? ' win' : ''}"><span>${esc(state.teamNames[inn.batting])}</span><span>${inn.runs}/${inn.wkts} (${ov(inn.balls)})</span></div>
      <table><thead><tr><th>Batter</th><th class="n">R</th><th class="n">B</th><th class="n">4s</th><th class="n">6s</th></tr></thead><tbody>${bat}</tbody></table>
      ${bowl ? `<table><thead><tr><th>Bowler</th><th class="n">O</th><th class="n">R</th><th class="n">W</th></tr></thead><tbody>${bowl}</tbody></table>` : ''}`;
  }).join('');
}

function renderOverlay() {
  if (!state || !state.match) { $('overlay').hidden = true; return; }
  const m = state.match;
  const animating = performance.now() < animUntil;
  const brk = state.phase === 'match' && m.stage === 'break' && !animating;
  const end = state.phase === 'finished' && !animating;
  if ((brk || end) && overlayMode === null) overlayMode = 'auto';
  if (!brk && !end && overlayMode === 'auto') overlayMode = null;
  if (!brk && !end && overlayMode === 'closed') overlayMode = null;
  const open = overlayMode === 'auto' || overlayMode === 'card';
  $('overlay').hidden = !open;
  $('breakArea').hidden = !(brk && overlayMode === 'auto');
  $('endArea').hidden = !(end && overlayMode === 'auto');
  if (brk) {
    const first = m.innings[0];
    $('breakText').innerHTML = `${esc(state.teamNames[first.batting])} made ${first.runs}/${first.wkts}.<br>${esc(state.teamNames[first.bowling])} need <b>${first.runs + 1}</b> from ${plural(state.settings.overs * 6, 'ball')}.`;
  }
  if (end && m.result) {
    $('resultText').textContent = m.result.text;
    if (celebrated !== state.code + m.seq) {
      celebrated = state.code + m.seq;
      fx.play('win');
      fx.confetti();
    }
  }
  if (open) $('scorecard').innerHTML = scorecardHtml(m);
}
// Re-check after animations end (overlay and panels wait for them).
setInterval(() => { if (state && state.match) { renderDock(); renderOverlay(); } }, 250);

// The clocks: draft pick, choosing a bowler or delivery, the innings break.
function frame() {
  requestAnimationFrame(frame);
  if (!state || deadlineAt === null) return;
  const left = Math.max(0, deadlineAt - performance.now());
  const secs = Math.ceil(left / 1000);
  if (state.phase === 'draft') {
    $('draftClock').textContent = secs;
    $('draftClock').parentElement.classList.toggle('low', secs <= 5);
  }
  if (state.match) {
    const m = state.match;
    if (m.stage === 'bowl' || m.stage === 'pickBowler') {
      const total = state.settings.timer * 1000;
      $('timefill').style.transform = `scaleX(${Math.min(1, left / total)})`;
      $('timebar').classList.toggle('low', left < 5000);
    }
    if (m.stage === 'break') $('breakCountdown').textContent = `The chase starts in ${secs}s`;
  }
}
requestAnimationFrame(frame);

// ---------- top level ----------
function render() {
  if (!state) {
    show('home');
    $('overlay').hidden = true;
    document.body.classList.remove('is-host');
    return;
  }
  document.body.classList.toggle('is-host', isHost());
  if (params.get('room') !== state.code) {
    history.replaceState(null, '', `?room=${state.code}`);
    params.set('room', state.code);
  }
  if (state.phase === 'lobby') {
    show('lobby');
    overlayMode = null;
    $('overlay').hidden = true;
    renderLobby();
  } else if (state.phase === 'draft') {
    show('draft');
    renderDraft();
  } else {
    show('match');
    renderMatch();
  }
}

if (!room.code) render();
