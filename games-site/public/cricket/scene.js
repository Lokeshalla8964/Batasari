// The 3D ground: stadium, players and every animation of a ball.
//
// World: metres. The middle of the pitch is (0,0,0). The batter's stumps are
// at z = +10.06, the bowler's at z = -10.06. The off side (for the right-handed
// batters) is +x. The TV camera sits behind the bowler, looking down the pitch.

import * as THREE from 'three';

const HALF = 10.06;
const BOUNDARY = 65;
const BAT_Z = 8.95; // where bat meets ball
const deg = (d) => (d * Math.PI) / 180;
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const lerp = (a, b, t) => a + (b - a) * t;
const ease = (t) => t * t * (3 - 2 * t);
const easeOut = (t) => 1 - (1 - t) * (1 - t);

// Angle (0 = past the bowler, + = off side) and distance from the batter -> x, z.
function fromBatter(angle, r) {
  return new THREE.Vector3(Math.sin(deg(angle)) * r, 0, HALF - Math.cos(deg(angle)) * r);
}

// ---------- textures drawn in code ----------
function canvasTex(w, h, draw, repeat) {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  if (repeat) {
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.repeat.set(repeat[0], repeat[1]);
  }
  return t;
}

const grassTex = () => canvasTex(1024, 1024, (g, w, h) => {
  // Mowing stripes and a soft floodlit glow in the middle.
  const stripes = 18;
  for (let i = 0; i < stripes; i++) {
    g.fillStyle = i % 2 ? '#2f7d3b' : '#358a42';
    g.fillRect((i * w) / stripes, 0, w / stripes + 1, h);
  }
  const grd = g.createRadialGradient(w / 2, h / 2, w * 0.05, w / 2, h / 2, w * 0.5);
  grd.addColorStop(0, 'rgba(255,255,220,0.12)');
  grd.addColorStop(0.85, 'rgba(0,0,0,0)');
  grd.addColorStop(1, 'rgba(0,0,0,0.35)');
  g.fillStyle = grd;
  g.fillRect(0, 0, w, h);
  for (let i = 0; i < 9000; i++) {
    g.fillStyle = `rgba(${Math.random() < 0.5 ? '20,60,25' : '90,160,90'},${Math.random() * 0.12})`;
    g.fillRect(Math.random() * w, Math.random() * h, 2, 2);
  }
});

const pitchTex = () => canvasTex(256, 1024, (g, w, h) => {
  g.fillStyle = '#c8b27a';
  g.fillRect(0, 0, w, h);
  for (let i = 0; i < 5000; i++) {
    g.fillStyle = `rgba(${Math.random() < 0.5 ? '120,95,50' : '235,220,170'},${Math.random() * 0.18})`;
    g.fillRect(Math.random() * w, Math.random() * h, 2, 2);
  }
  // Worn patches where bowlers land.
  for (const y of [0.2, 0.8]) {
    const grd = g.createRadialGradient(w / 2, h * y, 4, w / 2, h * y, w * 0.45);
    grd.addColorStop(0, 'rgba(120,90,50,0.35)');
    grd.addColorStop(1, 'rgba(120,90,50,0)');
    g.fillStyle = grd;
    g.fillRect(0, 0, w, h);
  }
  // Creases: the pitch texture is 22 m long, 256 px wide = 3.05 m.
  g.strokeStyle = 'rgba(255,255,255,0.95)';
  g.lineWidth = 3;
  const pxPerM = h / 22;
  for (const end of [-1, 1]) {
    const stumpsY = h / 2 + end * HALF * pxPerM;
    const popY = stumpsY - end * 1.22 * pxPerM;
    g.beginPath(); g.moveTo(0, popY); g.lineTo(w, popY); g.stroke();
    g.beginPath(); g.moveTo(w * 0.22, stumpsY); g.lineTo(w * 0.78, stumpsY); g.stroke();
    for (const x of [w * 0.22, w * 0.78]) {
      g.beginPath(); g.moveTo(x, popY + end * 0.3 * pxPerM); g.lineTo(x, stumpsY + end * 0.9 * pxPerM); g.stroke();
    }
  }
});

const crowdTex = () => canvasTex(2048, 256, (g, w, h) => {
  g.fillStyle = '#0c1019';
  g.fillRect(0, 0, w, h);
  const colors = ['#1e5bd8', '#f5a623', '#ffffff', '#e94e3c', '#2bb673', '#f2d24b', '#7a4fd8', '#0f9ad6'];
  for (let row = 0; row < 26; row++) {
    for (let i = 0; i < 260; i++) {
      if (Math.random() < 0.12) continue;
      const x = (i + (row % 2) * 0.5) * (w / 260) + Math.random() * 2;
      const y = row * (h / 26) + 3;
      g.fillStyle = colors[Math.floor(Math.random() * colors.length)];
      g.globalAlpha = 0.3 + Math.random() * 0.4;
      g.beginPath(); g.arc(x, y + 2, 2.6, 0, Math.PI * 2); g.fill();
      g.fillStyle = '#c99a6b';
      g.beginPath(); g.arc(x, y - 1.5, 1.6, 0, Math.PI * 2); g.fill();
    }
  }
  g.globalAlpha = 1;
}, [4, 1]);

const boardTex = () => canvasTex(1024, 64, (g, w, h) => {
  const ads = [['PLAY WITH FRIENDS', '#ffc940', '#14213d'], ['GAME NIGHT', '#ffffff', '#c0392b'], ['SIX!', '#14213d', '#ffc940'], ['CRICKET LIVE', '#ffffff', '#1f7a4a']];
  const seg = w / ads.length;
  ads.forEach(([text, fg, bg], i) => {
    g.fillStyle = bg;
    g.fillRect(i * seg, 0, seg, h);
    g.fillStyle = fg;
    g.font = '900 34px system-ui, sans-serif';
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText(text, i * seg + seg / 2, h / 2 + 2);
  });
}, [-10, 1]);

const blobTex = () => canvasTex(64, 64, (g) => {
  const grd = g.createRadialGradient(32, 32, 2, 32, 32, 31);
  grd.addColorStop(0, 'rgba(0,0,0,0.55)');
  grd.addColorStop(1, 'rgba(0,0,0,0)');
  g.fillStyle = grd;
  g.fillRect(0, 0, 64, 64);
});

const glowTex = () => canvasTex(128, 128, (g) => {
  const grd = g.createRadialGradient(64, 64, 2, 64, 64, 63);
  grd.addColorStop(0, 'rgba(255,255,245,1)');
  grd.addColorStop(0.25, 'rgba(255,250,220,0.55)');
  grd.addColorStop(1, 'rgba(255,240,200,0)');
  g.fillStyle = grd;
  g.fillRect(0, 0, 128, 128);
});

// ---------- people ----------
const SKINS = [0x8d5524, 0xa86b3c, 0xc68642, 0x7a4a24, 0xb57a4e];
const geo = {
  torso: new THREE.CapsuleGeometry(0.17, 0.36, 4, 10),
  head: new THREE.SphereGeometry(0.115, 14, 12),
  cap: new THREE.SphereGeometry(0.122, 14, 8, 0, Math.PI * 2, 0, Math.PI / 2),
  upper: new THREE.CapsuleGeometry(0.055, 0.22, 3, 8),
  lower: new THREE.CapsuleGeometry(0.045, 0.22, 3, 8),
  thigh: new THREE.CapsuleGeometry(0.075, 0.32, 3, 8),
  shin: new THREE.CapsuleGeometry(0.06, 0.32, 3, 8),
  hand: new THREE.SphereGeometry(0.05, 8, 6),
  shoe: new THREE.BoxGeometry(0.1, 0.07, 0.24),
  pad: new THREE.BoxGeometry(0.15, 0.48, 0.1),
  glove: new THREE.SphereGeometry(0.07, 8, 6),
  brim: new THREE.CylinderGeometry(0.13, 0.13, 0.015, 14, 1, false, -Math.PI / 2, Math.PI),
};

function limb(upperGeo, lowerGeo, upperMat, lowerMat, len, endGeo, endMat) {
  const pivot = new THREE.Group();
  const upper = new THREE.Mesh(upperGeo, upperMat);
  upper.position.y = -len / 2;
  pivot.add(upper);
  const joint = new THREE.Group();
  joint.position.y = -len;
  pivot.add(joint);
  const lower = new THREE.Mesh(lowerGeo, lowerMat);
  lower.position.y = -len / 2;
  joint.add(lower);
  if (endGeo) {
    const end = new THREE.Mesh(endGeo, endMat);
    end.position.y = -len - 0.02;
    joint.add(end);
    return { pivot, joint, end };
  }
  return { pivot, joint };
}

function makePerson({ shirt, pants = 0xeeeeee, hat, kind = 'fielder' }) {
  const skin = new THREE.MeshLambertMaterial({ color: SKINS[Math.floor(Math.random() * SKINS.length)] });
  const shirtMat = new THREE.MeshLambertMaterial({ color: shirt });
  const pantsMat = new THREE.MeshLambertMaterial({ color: pants });
  const shoeMat = new THREE.MeshLambertMaterial({ color: 0xf5f5f5 });
  const root = new THREE.Group();
  const hips = new THREE.Group();
  hips.position.y = 0.95;
  root.add(hips);
  const torso = new THREE.Mesh(geo.torso, shirtMat);
  torso.position.y = 0.32;
  hips.add(torso);
  const head = new THREE.Group();
  head.position.y = 0.78;
  hips.add(head);
  head.add(new THREE.Mesh(geo.head, skin));
  const hatMat = new THREE.MeshLambertMaterial({ color: hat ?? shirt });
  const cap = new THREE.Mesh(geo.cap, hatMat);
  cap.position.y = 0.02;
  head.add(cap);
  const brim = new THREE.Mesh(geo.brim, hatMat);
  brim.position.set(0, 0.03, 0.06);
  head.add(brim);
  if (kind === 'batter') {
    // Helmet grille.
    const grille = new THREE.Mesh(new THREE.TorusGeometry(0.1, 0.008, 4, 12, Math.PI), new THREE.MeshLambertMaterial({ color: 0x999999 }));
    grille.position.set(0, -0.04, 0.06);
    grille.rotation.set(Math.PI / 2.4, 0, 0);
    head.add(grille);
  }
  const handGeo = kind === 'batter' || kind === 'keeper' ? geo.glove : geo.hand;
  const handMat = kind === 'batter' || kind === 'keeper' ? shoeMat : skin;
  const armL = limb(geo.upper, geo.lower, shirtMat, kind === 'umpire' ? shirtMat : skin, 0.3, handGeo, handMat);
  const armR = limb(geo.upper, geo.lower, shirtMat, kind === 'umpire' ? shirtMat : skin, 0.3, handGeo, handMat);
  armL.pivot.position.set(0.23, 0.6, 0);
  armR.pivot.position.set(-0.23, 0.6, 0);
  hips.add(armL.pivot, armR.pivot);
  const legL = limb(geo.thigh, geo.shin, pantsMat, pantsMat, 0.45, geo.shoe, shoeMat);
  const legR = limb(geo.thigh, geo.shin, pantsMat, pantsMat, 0.45, geo.shoe, shoeMat);
  legL.end.position.z = 0.06;
  legR.end.position.z = 0.06;
  legL.pivot.position.set(0.1, 0, 0);
  legR.pivot.position.set(-0.1, 0, 0);
  hips.add(legL.pivot, legR.pivot);
  if (kind === 'batter' || kind === 'keeper') {
    for (const leg of [legL, legR]) {
      const pad = new THREE.Mesh(geo.pad, shoeMat);
      pad.position.set(0, -0.2, 0.05);
      leg.joint.add(pad);
    }
  }
  const p = { root, hips, torso, head, armL, armR, legL, legR, kind, phase: Math.random() * 6, home: new THREE.Vector3(), facing: 0 };
  if (kind === 'batter') {
    const bat = new THREE.Group();
    const handle = new THREE.Mesh(new THREE.CylinderGeometry(0.018, 0.018, 0.3, 8), new THREE.MeshLambertMaterial({ color: 0x222222 }));
    handle.position.y = -0.15;
    const blade = new THREE.Mesh(new THREE.BoxGeometry(0.11, 0.56, 0.045), new THREE.MeshLambertMaterial({ color: 0xe8cf98 }));
    blade.position.y = -0.58;
    bat.add(handle, blade);
    const batPivot = new THREE.Group();
    batPivot.position.set(0, 0.42, 0.2);
    batPivot.add(bat);
    hips.add(batPivot);
    p.batPivot = batPivot;
  }
  return p;
}

// Poses: every person is set from scratch each frame.
function resetPose(p) {
  p.hips.position.y = 0.95;
  p.hips.rotation.set(0, 0, 0);
  p.torso.rotation.set(0, 0, 0);
  p.root.rotation.x = 0;
  p.root.rotation.z = 0;
  for (const l of [p.armL, p.armR, p.legL, p.legR]) {
    l.pivot.rotation.set(0, 0, 0);
    l.joint.rotation.set(0, 0, 0);
  }
  p.armL.pivot.rotation.z = 0.12;
  p.armR.pivot.rotation.z = -0.12;
}

function poseRun(p, phase, amount = 1) {
  const s = Math.sin(phase) * amount;
  p.legL.pivot.rotation.x = -s * 0.9;
  p.legR.pivot.rotation.x = s * 0.9;
  p.legL.joint.rotation.x = Math.max(0, Math.sin(phase + 1.2)) * 1.3 * amount;
  p.legR.joint.rotation.x = Math.max(0, -Math.sin(phase + 1.2)) * 1.3 * amount;
  p.armL.pivot.rotation.x = s * 0.8;
  p.armR.pivot.rotation.x = -s * 0.8;
  p.armL.joint.rotation.x = -0.9 * amount;
  p.armR.joint.rotation.x = -0.9 * amount;
  p.hips.position.y = 0.95 + Math.abs(Math.cos(phase)) * 0.06 * amount;
  p.hips.rotation.x = 0.12 * amount;
}

function poseReady(p, t) {
  // Fielders walk in a little and crouch, hands ready.
  p.hips.position.y = 0.86;
  p.hips.rotation.x = 0.25;
  p.legL.pivot.rotation.x = -0.35;
  p.legR.pivot.rotation.x = -0.35;
  p.legL.joint.rotation.x = 0.6;
  p.legR.joint.rotation.x = 0.6;
  p.armL.pivot.rotation.x = -0.6;
  p.armR.pivot.rotation.x = -0.6;
  p.armL.joint.rotation.x = -0.4;
  p.armR.joint.rotation.x = -0.4;
  p.hips.position.y += Math.sin(t * 2 + p.phase) * 0.01;
}

function poseKeeper(p) {
  p.hips.position.y = 0.5;
  p.hips.rotation.x = 0.55;
  for (const l of [p.legL, p.legR]) {
    l.pivot.rotation.x = -1.25;
    l.joint.rotation.x = 2.1;
  }
  p.legL.pivot.rotation.z = 0.25;
  p.legR.pivot.rotation.z = -0.25;
  p.armL.pivot.rotation.x = -1.1;
  p.armR.pivot.rotation.x = -1.1;
  p.armL.pivot.rotation.z = -0.2;
  p.armR.pivot.rotation.z = 0.2;
}

function poseCatch(p, high) {
  p.armL.pivot.rotation.x = high ? -2.8 : -1.5;
  p.armR.pivot.rotation.x = high ? -2.8 : -1.5;
  p.armL.pivot.rotation.z = -0.15;
  p.armR.pivot.rotation.z = 0.15;
  p.armL.joint.rotation.x = -0.3;
  p.armR.joint.rotation.x = -0.3;
}

function poseCheer(p, t) {
  p.armL.pivot.rotation.x = -2.9 + Math.sin(t * 9) * 0.2;
  p.armR.pivot.rotation.x = -2.9 - Math.sin(t * 9) * 0.2;
  p.armL.pivot.rotation.z = 0.5;
  p.armR.pivot.rotation.z = -0.5;
  p.hips.position.y = 0.95 + Math.max(0, Math.sin(t * 9)) * 0.12;
}

// Batting: stance, then the bat swings through for each shot.
// The bat hangs down from the hands; rotation.z sweeps it toward the bowler (+) or keeper (-).
function poseStance(p, t) {
  p.hips.position.y = 0.9;
  p.hips.rotation.x = 0.18;
  p.legL.pivot.rotation.z = 0.12;
  p.legR.pivot.rotation.z = -0.12;
  p.legL.joint.rotation.x = 0.25;
  p.legR.joint.rotation.x = 0.25;
  p.armL.pivot.rotation.x = -0.9;
  p.armR.pivot.rotation.x = -0.75;
  p.armL.pivot.rotation.z = -0.35;
  p.armR.pivot.rotation.z = 0.45;
  p.batPivot.rotation.set(0.15, 0, -0.35 + Math.sin(t * 3) * 0.03);
}

const SWING = {
  // [backlift, contact, follow-through] bat angles, and seconds for the whole swing.
  defend: { keys: [-0.9, 0.05, 0.25], dur: 0.55, lift: 0 },
  drive: { keys: [-2.3, 0.1, 2.3], dur: 0.7, lift: 0.3 },
  loft: { keys: [-2.6, 0.25, 3.0], dur: 0.8, lift: 0.8 },
};
const CONTACT_AT = 0.32; // fraction of the swing when bat meets ball

function poseSwing(p, kind, u, angle) {
  const s = SWING[kind] || SWING.drive;
  const [a, b, c] = s.keys;
  const z = u < CONTACT_AT ? lerp(a, b, ease(u / CONTACT_AT)) : lerp(b, c, ease((u - CONTACT_AT) / (1 - CONTACT_AT)));
  p.hips.position.y = 0.9 - (kind === 'defend' ? 0.04 : 0.02);
  p.hips.rotation.x = 0.2;
  p.legL.pivot.rotation.x = kind === 'defend' || kind === 'drive' ? -0.45 * Math.min(1, u * 3) : 0;
  p.legL.joint.rotation.x = 0.4;
  p.legR.joint.rotation.x = 0.2;
  // Turn the shoulders toward where the ball is going.
  const aim = clamp(-deg(angle || 0) * 0.45, -0.9, 0.9);
  p.hips.rotation.y = aim * Math.min(1, u * 2);
  p.batPivot.rotation.set(-0.2 - s.lift * Math.max(0, u - CONTACT_AT), aim * 0.4, z);
  const arm = clamp(z, -1.5, 1.5);
  p.armL.pivot.rotation.x = -1.0 - Math.abs(arm) * 0.5;
  p.armR.pivot.rotation.x = -0.9 - Math.abs(arm) * 0.5;
  p.armL.pivot.rotation.z = -0.3 + arm * 0.5;
  p.armR.pivot.rotation.z = 0.4 + arm * 0.5;
}

// ---------- the stadium ----------
export function createStadium(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.75));
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;

  const scene = new THREE.Scene();
  scene.background = canvasTex(4, 256, (g, w, h) => {
    const grd = g.createLinearGradient(0, 0, 0, h);
    grd.addColorStop(0, '#02040b');
    grd.addColorStop(0.55, '#0b1530');
    grd.addColorStop(1, '#25335c');
    g.fillStyle = grd;
    g.fillRect(0, 0, w, h);
  });
  scene.fog = new THREE.Fog(0x0b1530, 140, 300);

  const camera = new THREE.PerspectiveCamera(32, 1, 0.1, 600);

  scene.add(new THREE.HemisphereLight(0xcfe3ff, 0x2a4a2a, 1.25));
  const sun = new THREE.DirectionalLight(0xfff5e0, 1.6);
  sun.position.set(-30, 60, -40);
  scene.add(sun);
  const fill = new THREE.DirectionalLight(0xdfe8ff, 0.55);
  fill.position.set(40, 40, 50);
  scene.add(fill);

  // Ground and pitch
  const ground = new THREE.Mesh(new THREE.CircleGeometry(78, 96), new THREE.MeshLambertMaterial({ map: grassTex() }));
  ground.rotation.x = -Math.PI / 2;
  scene.add(ground);
  const pitch = new THREE.Mesh(new THREE.PlaneGeometry(3.05, 22), new THREE.MeshLambertMaterial({ map: pitchTex() }));
  pitch.rotation.x = -Math.PI / 2;
  pitch.position.y = 0.01;
  scene.add(pitch);
  // 30-yard circle, dotted
  const dotGeo = new THREE.CircleGeometry(0.16, 8);
  const dotMat = new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.6 });
  for (let i = 0; i < 64; i++) {
    const a = (i / 64) * Math.PI * 2;
    const d = new THREE.Mesh(dotGeo, dotMat);
    d.rotation.x = -Math.PI / 2;
    d.position.set(Math.cos(a) * 27.4, 0.02, Math.sin(a) * 30);
    scene.add(d);
  }
  // Boundary rope and advertising boards
  const rope = new THREE.Mesh(new THREE.TorusGeometry(BOUNDARY, 0.11, 6, 160), new THREE.MeshLambertMaterial({ color: 0xffffff }));
  rope.rotation.x = Math.PI / 2;
  rope.position.y = 0.1;
  scene.add(rope);
  const boards = new THREE.Mesh(
    new THREE.CylinderGeometry(70.5, 70.5, 1.1, 120, 1, true),
    new THREE.MeshBasicMaterial({ map: boardTex(), side: THREE.BackSide }),
  );
  boards.position.y = 0.55;
  scene.add(boards);
  // Stands: three tiers of crowd and a roof edge.
  const crowd = crowdTex();
  const tiers = [[72, 84, 0, 9], [84, 96, 9, 20], [96, 104, 20, 31]];
  for (const [r1, r2, y1, y2] of tiers) {
    const pts = [new THREE.Vector2(r1, y1), new THREE.Vector2(r2, y2)];
    const g = new THREE.LatheGeometry(pts, 120);
    const m = new THREE.Mesh(g, new THREE.MeshLambertMaterial({ map: crowd, side: THREE.DoubleSide }));
    scene.add(m);
  }
  const roof = new THREE.Mesh(new THREE.CylinderGeometry(108, 104, 1.2, 120, 1, true), new THREE.MeshLambertMaterial({ color: 0x1c2233, side: THREE.DoubleSide }));
  roof.position.y = 32;
  scene.add(roof);
  // Sight screens (black, for the white ball)
  for (const z of [-70, 69]) {
    const s = new THREE.Mesh(new THREE.PlaneGeometry(12, 5), new THREE.MeshBasicMaterial({ color: 0x0b1222, side: THREE.DoubleSide }));
    s.position.set(0, 2.5, z);
    scene.add(s);
  }
  // Floodlight towers
  const glow = glowTex();
  for (const a of [45, 135, 225, 315]) {
    const x = Math.cos(deg(a)) * 112;
    const z = Math.sin(deg(a)) * 112;
    const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.6, 1.2, 55, 8), new THREE.MeshLambertMaterial({ color: 0x3a4050 }));
    pole.position.set(x, 27, z);
    scene.add(pole);
    const panel = new THREE.Mesh(new THREE.BoxGeometry(10, 6, 1), new THREE.MeshBasicMaterial({ color: 0xfffbe8 }));
    panel.position.set(x, 56, z);
    panel.lookAt(0, 0, 0);
    scene.add(panel);
    const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: glow, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true }));
    sprite.scale.set(46, 46, 1);
    sprite.position.set(x * 0.98, 56, z * 0.98);
    scene.add(sprite);
  }

  // Stumps at both ends
  const stumpGeo = new THREE.CylinderGeometry(0.019, 0.019, 0.71, 8);
  const stumpMat = new THREE.MeshLambertMaterial({ color: 0xf2efe6 });
  const bailGeo = new THREE.CylinderGeometry(0.012, 0.012, 0.11, 6);
  function makeStumps(z) {
    const parts = [];
    for (const x of [-0.11, 0, 0.11]) {
      const s = new THREE.Mesh(stumpGeo, stumpMat);
      s.position.set(x, 0.355, z);
      scene.add(s);
      parts.push({ mesh: s, home: s.position.clone(), vel: new THREE.Vector3(), spin: new THREE.Vector3() });
    }
    for (const x of [-0.055, 0.055]) {
      const b = new THREE.Mesh(bailGeo, stumpMat);
      b.rotation.z = Math.PI / 2;
      b.position.set(x, 0.72, z);
      scene.add(b);
      parts.push({ mesh: b, home: b.position.clone(), bail: true, vel: new THREE.Vector3(), spin: new THREE.Vector3() });
    }
    return parts;
  }
  const strikerStumps = makeStumps(HALF);
  const bowlerStumps = makeStumps(-HALF);

  // Ball, its shadow, its trail, and a mark where it pitches
  const blob = blobTex();
  const ball = new THREE.Mesh(new THREE.SphereGeometry(0.065, 16, 12), new THREE.MeshStandardMaterial({ color: 0xffffff, emissive: 0x666666, roughness: 0.4 }));
  scene.add(ball);
  const ballShadow = new THREE.Mesh(new THREE.PlaneGeometry(0.45, 0.45), new THREE.MeshBasicMaterial({ map: blob, transparent: true, depthWrite: false }));
  ballShadow.rotation.x = -Math.PI / 2;
  scene.add(ballShadow);
  const trail = [];
  for (let i = 0; i < 8; i++) {
    const m = new THREE.Mesh(new THREE.SphereGeometry(0.05 - i * 0.004, 8, 6), new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.32 - i * 0.035, depthWrite: false }));
    scene.add(m);
    trail.push(m);
  }
  const trailPos = [];
  const pitchMark = new THREE.Mesh(new THREE.RingGeometry(0.12, 0.2, 24), new THREE.MeshBasicMaterial({ color: 0xffd34d, transparent: true, opacity: 0, depthWrite: false }));
  pitchMark.rotation.x = -Math.PI / 2;
  pitchMark.position.y = 0.025;
  scene.add(pitchMark);

  // People
  const TEAM_COLORS = { A: { shirt: 0x2f7fe0, hat: 0x163c78 }, B: { shirt: 0xf26b3a, hat: 0x7a2a10 } };
  const shadows = [];
  function addShadow(p, size = 1) {
    const s = new THREE.Mesh(new THREE.PlaneGeometry(1.1 * size, 1.1 * size), new THREE.MeshBasicMaterial({ map: blob, transparent: true, depthWrite: false }));
    s.rotation.x = -Math.PI / 2;
    s.position.y = 0.015;
    scene.add(s);
    shadows.push({ s, p });
  }
  function person(opts) {
    const p = makePerson(opts);
    scene.add(p.root);
    addShadow(p);
    return p;
  }
  function recolor(p, colors) {
    p.torso.material.color.setHex(colors.shirt);
    p.armL.pivot.children[0].material.color.setHex(colors.shirt);
    p.head.children[1].material.color.setHex(colors.hat);
  }

  const batters = [person({ shirt: TEAM_COLORS.A.shirt, hat: 0x111827, kind: 'batter' }), person({ shirt: TEAM_COLORS.A.shirt, hat: 0x111827, kind: 'batter' })];
  const bowler = person({ shirt: TEAM_COLORS.B.shirt, hat: TEAM_COLORS.B.hat, kind: 'bowler' });
  const keeper = person({ shirt: TEAM_COLORS.B.shirt, hat: TEAM_COLORS.B.hat, kind: 'keeper' });
  const fielders = Array.from({ length: 9 }, () => person({ shirt: TEAM_COLORS.B.shirt, hat: TEAM_COLORS.B.hat }));
  const umpires = [person({ shirt: 0xf4f4f4, pants: 0x1b1b1b, hat: 0x1b1b1b, kind: 'umpire' }), person({ shirt: 0xf4f4f4, pants: 0x1b1b1b, hat: 0x1b1b1b, kind: 'umpire' })];

  // ---------- state of the current ball ----------
  let fieldSpots = []; // [{ name, angle, r }]
  let fielderByName = {};
  let ballState = null; // what drives the ball this frame
  let swingState = null; // { kind, start, angle }
  let shotState = null; // the result being shown
  let striker = batters[0];
  let nonStriker = batters[1];
  let bowlerKind = 'pace';
  // Left-handers and left-arm bowlers: everything measured from the batter
  // (lines, shots, the field, the square-leg umpire) is mirrored, as on TV.
  let hand = 1; // the striker: 1 right-handed, -1 left-handed
  let nsHand = 1; // the non-striker
  let arm = 1; // the bowler: 1 right-arm, -1 left-arm
  const atBatter = (angle, r) => { const v = fromBatter(angle, r); v.x *= hand; return v; };
  // TV camera: high behind the bowler with a long lens, like a broadcast.
  // frameTV() aims it and sets the zoom to suit the screen.
  const TV = { pos: new THREE.Vector3(0, 14, -62), look: new THREE.Vector3(0, 0.6, 4) };
  let baseFov = 14;
  let cam = { pos: TV.pos.clone(), look: TV.look.clone(), mode: 'tv', fov: baseFov };
  const camTarget = { pos: cam.pos.clone(), look: cam.look.clone() };
  const effects = []; // short one-off animations: { start, dur, fn }

  function now() { return performance.now(); }

  function place(p, v, facingPoint) {
    p.home.copy(v);
    p.root.position.copy(v);
    if (facingPoint) p.facing = Math.atan2(facingPoint.x - v.x, facingPoint.z - v.z);
    p.root.rotation.y = p.facing;
  }

  function faceTo(p, target) {
    p.facing = Math.atan2(target.x - p.root.position.x, target.z - p.root.position.z);
    p.root.rotation.y = p.facing;
  }

  function resetStumps() {
    for (const part of [...strikerStumps, ...bowlerStumps]) {
      part.mesh.position.copy(part.home);
      part.mesh.rotation.set(0, 0, part.bail ? Math.PI / 2 : 0);
      part.vel.set(0, 0, 0);
      part.flying = false;
    }
  }

  // Put everyone in position for the next ball.
  function reset() {
    ballState = null;
    swingState = null;
    shotState = null;
    effects.length = 0;
    resetStumps();
    ball.visible = false;
    pitchMark.material.opacity = 0;
    trailPos.length = 0;
    place(striker, new THREE.Vector3(-0.42 * hand, 0, HALF - 1.05));
    striker.facing = hand * Math.PI / 2;
    striker.root.rotation.y = striker.facing;
    striker.root.scale.x = hand;
    // The non-striker waits on the other side from the bowler's arm.
    place(nonStriker, new THREE.Vector3(-1.25 * arm, 0, -HALF - 0.6), new THREE.Vector3(-1.25 * arm, 0, 0));
    nonStriker.root.scale.x = nsHand;
    const bowlerStart = bowlerKind === 'spin' ? -HALF - 6 : -HALF - 16;
    place(bowler, new THREE.Vector3(0.45 * arm, 0, bowlerStart), new THREE.Vector3(0.45 * arm, 0, 0));
    bowler.root.scale.x = arm;
    const kp = atBatter(180, bowlerKind === 'spin' ? 1.6 : 5);
    place(keeper, kp, new THREE.Vector3(0, 0, 0));
    keeper.facing = Math.PI;
    keeper.root.rotation.y = Math.PI;
    fieldSpots.forEach((f, i) => {
      const fp = atBatter(f.angle, f.r);
      place(fielders[i], fp, new THREE.Vector3(0, 0, HALF));
    });
    umpires[0].home.set(-0.7 * arm, 0, -HALF - 1.7);
    umpires[1].home.set(-26 * hand, 0, HALF - 0.5);
    for (const u of umpires) place(u, u.home, new THREE.Vector3(0, 0, 0));
    umpires[0].facing = 0;
    // Every ball starts on the TV camera: a cut, not a long pan back.
    cutToTV();
  }

  // ---------- public: set up a ball ----------
  function setup({ field, battingTeam, bowlingTeam, kind, left, nsLeft, leftArm }) {
    bowlerKind = kind || 'pace';
    hand = left ? -1 : 1;
    nsHand = nsLeft ? -1 : 1;
    arm = leftArm ? -1 : 1;
    fieldSpots = field || [];
    fielderByName = {};
    fieldSpots.forEach((f, i) => { fielderByName[f.name] = fielders[i]; });
    fielderByName.Keeper = keeper;
    fielderByName.Bowler = bowler;
    const bat = TEAM_COLORS[battingTeam] || TEAM_COLORS.A;
    const bwl = TEAM_COLORS[bowlingTeam] || TEAM_COLORS.B;
    for (const b of batters) recolor(b, { shirt: bat.shirt, hat: 0x111827 });
    for (const f of [bowler, keeper, ...fielders]) recolor(f, bwl);
    reset();
  }

  // Ball path for a delivery: release -> pitch -> bat. Returns a function of time.
  function deliveryPath(d) {
    const lineX = ({ off: 0.32, stumps: 0.02, leg: -0.24 }[d.line] ?? 0) * hand;
    const pitchZ = { yorker: 8.3, full: 5.6, good: 3.2, short: -2.2 }[d.length] ?? 3;
    const arriveY = { yorker: 0.12, full: 0.42, good: 0.72, short: 1.45 }[d.length] ?? 0.7;
    const release = new THREE.Vector3(0.55 * arm, d.kind === 'spin' ? 1.95 : 2.2, -HALF + 0.6);
    const turn = (d.turn || 0) * 0.28 * hand;
    const swing = (d.swing || 0) * 0.18 * hand;
    const bounce = new THREE.Vector3(lineX - turn, 0.03, pitchZ);
    const arrive = new THREE.Vector3(lineX, arriveY, BAT_Z);
    const d1 = release.distanceTo(bounce);
    const d2 = bounce.distanceTo(arrive);
    const tb = d1 / (d1 + d2) * (d.kind === 'spin' ? 1.05 : 0.97);
    const loop = d.kind === 'spin' ? (d.variation === 'flighted' ? 0.9 : 0.5) : 0.1;
    return {
      bounce,
      arrive,
      at(u) {
        // u: 0 at release, 1 at the bat. Past 1 it carries on toward the keeper.
        const v = new THREE.Vector3();
        if (u <= tb) {
          const s = u / tb;
          v.lerpVectors(release, bounce, s);
          v.y = lerp(release.y, 0.03, s) + loop * 4 * s * (1 - s);
          v.x += swing * Math.sin(s * Math.PI) - swing * s * 0.3;
        } else {
          const s = (u - tb) / (1 - tb);
          v.lerpVectors(bounce, arrive, s);
          v.y = lerp(0.03, arriveY, s) + (d.length === 'short' ? 0.5 : 0.25) * 4 * s * (1 - s) * (1 - s * 0.5);
        }
        return v;
      },
    };
  }

  // ---------- public: bowl ----------
  // t0: performance.now() at which the run-up starts. Returns the contact time.
  function deliver(d, t0) {
    reset();
    const path = deliveryPath(d);
    const release = t0 + d.runUpMs;
    const contact = release + d.flightMs;
    ballState = { d, path, t0, release, contact, mode: 'delivery', marked: false };
    ball.visible = false;
    return contact;
  }

  // The batter's own tap: swing at once, before the server answers.
  function swing(kind, angle = 0) {
    if (swingState) return;
    // The bat meets the ball a moment after the tap.
    swingState = { kind, start: now() - SWING[kind].dur * 1000 * CONTACT_AT * 0.85, angle };
  }

  // ---------- public: show what happened ----------
  function result(lb) {
    if (!ballState) {
      // We missed the delivery (joined late): just show the result from the bat.
      const fake = deliveryPath(lb.delivery);
      ballState = { d: lb.delivery, path: fake, t0: now() - 5000, release: now() - 2000, contact: now(), mode: 'delivery' };
    }
    const start = Math.max(now(), ballState.contact);
    shotState = { lb, start, path: lb.path, done: false };
    const p = lb.path;
    if (!swingState && lb.shot !== 'leave' && lb.quality !== 'miss') {
      swingState = { kind: lb.shot, start: start - SWING[lb.shot].dur * 1000 * CONTACT_AT, angle: p.angle || 0 };
    } else if (!swingState && lb.quality === 'miss') {
      swingState = { kind: lb.shot, start: start - 60, angle: 0 };
    }
    if (swingState) swingState.angle = p.angle || 0;
    return start;
  }

  // ---------- per-frame ----------
  function setBall(v) {
    ball.visible = true;
    ball.position.copy(v);
    ballShadow.position.set(v.x, 0.02, v.z);
    const sz = clamp(1 - v.y / 30, 0.3, 1);
    ballShadow.scale.setScalar(sz);
    ballShadow.visible = true;
    trailPos.unshift(v.clone());
    if (trailPos.length > trail.length * 2) trailPos.length = trail.length * 2;
  }

  function ballGroundPath(p, origin) {
    const dir = new THREE.Vector3(Math.sin(deg(p.angle)) * hand, 0, -Math.cos(deg(p.angle)));
    const T = 0.7 + p.dist / 26; // seconds to stop / reach the rope
    return { dir, T, at(t) {
      const u = clamp(t / T, 0, 1);
      const s = p.dist * easeOut(u);
      const v = origin.clone().addScaledVector(dir, s);
      const hop = Math.abs(Math.sin(u * 14)) * 0.5 * Math.exp(-u * 6);
      v.y = 0.04 + hop;
      return v;
    } };
  }

  function ballAirPath(p, origin) {
    const dir = new THREE.Vector3(Math.sin(deg(p.angle)) * hand, 0, -Math.cos(deg(p.angle)));
    const T = 0.45 + Math.sqrt(p.height) * 0.42;
    const land = origin.clone().addScaledVector(dir, p.dist);
    return { dir, T, land, at(t) {
      const u = clamp(t / T, 0, 1);
      const v = new THREE.Vector3().lerpVectors(origin, land, u);
      v.y = lerp(origin.y, p.caught ? 1.6 : 0.05, u) + p.height * 4 * u * (1 - u);
      return v;
    } };
  }

  // Run the batters between the wickets `runs` times starting at time t0.
  function animateRuns(runs, t0) {
    if (!runs || runs >= 4) return;
    const per = 1.25;
    effects.push({ start: t0, dur: per * runs, fn: (u, t) => {
      const leg = Math.min(runs - 1, Math.floor(u * runs));
      const f = u * runs - leg;
      for (const [b, fromEnd] of [[striker, 1], [nonStriker, -1]]) {
        const dirSign = leg % 2 === 0 ? fromEnd : -fromEnd;
        const zFrom = dirSign * (HALF - 1.1);
        const z = lerp(zFrom, -zFrom, ease(f));
        b.root.position.set(fromEnd === 1 ? -0.9 : 0.9, 0, z);
        b.facing = dirSign > 0 ? Math.PI : 0;
        b.root.rotation.y = b.facing;
        resetPose(b);
        poseRun(b, t * 13);
        b.posed = true;
      }
    } });
  }

  function update(t) {
    const tn = now();
    const secs = tn / 1000;
    for (const p of [...batters, bowler, keeper, ...fielders, ...umpires]) {
      resetPose(p);
      p.posed = false;
      if (p.batPivot) p.batPivot.rotation.set(0, 0, 0);
    }

    // Bowler run-up and delivery stride
    if (ballState) {
      const { d, t0, release, contact } = ballState;
      const runUp = d.runUpMs;
      if (tn < release) {
        const u = clamp((tn - t0) / runUp, 0, 1);
        const startZ = bowler.home.z;
        const endZ = -HALF - 0.4;
        bowler.root.position.z = lerp(startZ, endZ, d.kind === 'spin' ? ease(u) : u * u * 0.4 + u * 0.6);
        const speed = d.kind === 'spin' ? 9 : 15;
        poseRun(bowler, (tn / 1000) * speed, d.kind === 'spin' ? 0.7 : 1);
        // Bowling arm comes over in the last 350 ms.
        const w = clamp(1 - (release - tn) / 350, 0, 1);
        if (w > 0) {
          bowler.armR.pivot.rotation.x = lerp(0.6, Math.PI, w);
          bowler.armL.pivot.rotation.x = lerp(-0.5, -2.6, w);
        }
        bowler.posed = true;
      } else if (tn < release + 900) {
        const u = (tn - release) / 900;
        bowler.root.position.z = -HALF - 0.4 + easeOut(u) * 3.5;
        bowler.armR.pivot.rotation.x = lerp(Math.PI, 2 * Math.PI - 0.3, easeOut(Math.min(1, u * 2.5)));
        bowler.armL.pivot.rotation.x = lerp(-2.6, 0.4, easeOut(Math.min(1, u * 2)));
        bowler.hips.rotation.x = 0.35 * (1 - u);
        poseRun(bowler, (tn / 1000) * 10, 0.6 * (1 - u));
        bowler.posed = true;
      } else if (!bowler.posed) {
        bowler.root.position.z = -HALF + 3.1;
      }

      // The ball itself, until the shot takes over
      if (tn >= release && (!shotState || tn < shotState.start)) {
        const u = (tn - release) / (contact - release);
        if (!shotState && u > 1.0) {
          // No result yet: hold the ball at the bat for a moment.
          setBall(ballState.path.at(1));
        } else {
          setBall(ballState.path.at(Math.min(u, 1)));
        }
        if (!ballState.marked && u >= 0.5 && ballState.path.bounce) {
          ballState.marked = true;
          pitchMark.position.x = ballState.path.bounce.x;
          pitchMark.position.z = ballState.path.bounce.z;
          pitchMark.material.opacity = 0.9;
        }
      } else if (tn < release) {
        ball.visible = false;
        ballShadow.visible = false;
      }
    }
    pitchMark.material.opacity *= 0.985;

    // The result
    if (shotState && tn >= shotState.start) showResult(shotState, (tn - shotState.start) / 1000, secs);

    // Batter: stance, or the swing
    if (!striker.posed) {
      if (swingState) {
        const s = SWING[swingState.kind] || SWING.drive;
        const u = clamp((tn - swingState.start) / (s.dur * 1000), 0, 1);
        poseSwing(striker, swingState.kind, u, swingState.angle);
      } else {
        poseStance(striker, secs);
      }
    }
    if (!nonStriker.posed) {
      // Backing up as the bowler runs in.
      if (ballState && tn > ballState.release - 300 && !shotState) {
        const u = clamp((tn - ballState.release + 300) / 900, 0, 1);
        nonStriker.root.position.z = -HALF - 0.6 + u * 1.6;
        poseRun(nonStriker, secs * 8, 0.4 * (1 - u));
      }
    }
    if (!keeper.posed) poseKeeper(keeper);
    for (const f of fielders) {
      if (f.posed) continue;
      if (ballState && !shotState && tn > ballState.release - 500) {
        // Walk in with the bowler.
        const u = clamp((tn - ballState.release + 500) / 1200, 0, 1);
        const toBat = new THREE.Vector3(0, 0, HALF).sub(f.home).normalize();
        f.root.position.copy(f.home).addScaledVector(toBat, easeOut(u) * 1.2);
        poseRun(f, secs * 7, 0.35 * (1 - u));
        if (u >= 1) poseReady(f, secs);
      } else poseReady(f, secs);
    }
    for (const e of effects) {
      const u = clamp((tn - e.start) / (e.dur * 1000), 0, 1);
      if (tn >= e.start) e.fn(u, secs);
    }

    // Stumps flying
    for (const part of [...strikerStumps, ...bowlerStumps]) {
      if (!part.flying) continue;
      part.vel.y -= 9.8 / 60;
      part.mesh.position.addScaledVector(part.vel, 1 / 60);
      part.mesh.rotation.x += part.spin.x / 60;
      part.mesh.rotation.z += part.spin.z / 60;
      if (part.mesh.position.y < 0.03) {
        part.mesh.position.y = 0.03;
        part.vel.multiplyScalar(0.4);
        part.vel.y = Math.abs(part.vel.y) * 0.3;
        part.spin.multiplyScalar(0.6);
      }
    }

    // Trail behind the ball
    for (let i = 0; i < trail.length; i++) {
      const p = trailPos[i * 2 + 1];
      trail[i].visible = ball.visible && !!p;
      if (p) trail[i].position.copy(p);
    }

    for (const { s, p } of shadows) s.position.set(p.root.position.x, 0.015, p.root.position.z);
    updateCamera();
    renderer.render(scene, camera);
  }

  // Where the ball, fielders and batters are, t seconds into the result.
  // Where someone was when the shot was played (the bowler is mid follow-through).
  function startOf(st, f) {
    if (!st.from) st.from = new Map();
    if (!st.from.has(f)) st.from.set(f, f.root.position.clone());
    return st.from.get(f);
  }

  function showResult(st, t, secs) {
    const { lb, path: p } = st;
    const origin = ballState ? ballState.path.at(1) : new THREE.Vector3(0, 0.7, BAT_Z);

    if (p.type === 'stumps' || p.type === 'keeper' || p.type === 'pad' || p.type === 'stumped') {
      // Ball carries on past the bat.
      const d = ballState.d;
      const speed = 22 / (d.flightMs / 1000);
      if (p.type === 'pad') {
        const v = origin.clone();
        v.z += Math.min(t, 0.08) * speed * 0.5;
        v.y = Math.max(0.05, origin.y - t * 3);
        v.x += t * 0.8;
        setBall(v);
      } else {
        const endZ = p.type === 'stumps' ? HALF : HALF + (bowlerKind === 'spin' ? 1.4 : 4.6);
        const travel = (endZ - origin.z) / speed;
        const u = clamp(t / travel, 0, 1);
        const v = new THREE.Vector3(lerp(origin.x, p.type === 'stumps' ? 0 : -0.1, u), lerp(origin.y, p.type === 'stumps' ? 0.35 : 0.8, u), lerp(origin.z, endZ, u));
        if (t > travel && p.type !== 'stumps') {
          v.copy(keeper.root.position).add(new THREE.Vector3(0, 0.75, -0.45));
          if (p.type === 'stumped' && t > travel + 0.15 && !st.stumpsHit) {
            st.stumpsHit = true;
            knockStumps(strikerStumps, 0.4);
          }
        }
        setBall(v);
        if (p.type === 'stumps' && u >= 1 && !st.stumpsHit) {
          st.stumpsHit = true;
          knockStumps(strikerStumps, 1);
          ball.visible = false;
        }
        if (st.stumpsHit && p.type === 'stumps') ball.visible = false;
      }
      if (lb.out) celebrate(t, secs, p.type === 'pad');
      return;
    }

    if (p.type === 'ground') {
      if (!st.ground) st.ground = ballGroundPath(p, origin);
      const g = st.ground;
      setBall(g.at(t));
      const f = fielderByName[p.fielder];
      if (f) {
        // Run to where the ball stops (or chase it to the rope for a four).
        const stop = g.at(g.T);
        const target = p.four ? stop.clone().setLength(Math.min(stop.length(), BOUNDARY - 2)) : stop;
        const arrive = p.four ? g.T + 0.4 : g.T * 0.95;
        const u = clamp(t / arrive, 0, 1);
        const from = startOf(st, f);
        const pos = new THREE.Vector3().lerpVectors(from, target, easeOut(u));
        pos.y = 0;
        f.root.position.copy(pos);
        faceTo(f, target.distanceTo(from) > 0.5 ? target : origin);
        if (u < 1) poseRun(f, secs * 14);
        else if (p.four) { f.root.rotation.z = 0; poseCatch(f, false); f.hips.position.y = 0.55; }
        f.posed = true;
        // Pick it up and throw it back.
        if (!p.four && t > g.T + 0.2) {
          const thr = clamp((t - g.T - 0.2) / 0.7, 0, 1);
          const from = stop.clone();
          const to = keeper.root.position.clone();
          const v = new THREE.Vector3().lerpVectors(from, to, thr);
          v.y = 1.5 + Math.sin(thr * Math.PI) * Math.min(6, from.distanceTo(to) / 6);
          setBall(v);
          f.armR.pivot.rotation.x = thr < 0.3 ? 2.8 : -1.5;
          if (thr >= 1) ball.visible = false;
        }
      }
      if (!st.ran) { st.ran = true; animateRuns(lb.runs, st.start + 250); }
      if (lb.runs === 4) cheer(t, secs, 1.2);
      return;
    }

    if (p.type === 'air') {
      if (!st.air) st.air = ballAirPath(p, origin);
      const a = st.air;
      const f = p.fielder ? fielderByName[p.fielder] : null;
      if (p.caught && f) {
        const catchAt = a.T;
        const landing = a.land.clone();
        landing.y = 0;
        const u = clamp(t / (catchAt * 0.92), 0, 1);
        if (f !== keeper) {
          const pos = new THREE.Vector3().lerpVectors(startOf(st, f), landing, ease(u));
          f.root.position.copy(pos);
          faceTo(f, origin);
          if (u < 1) poseRun(f, secs * 13, 0.9);
          poseCatch(f, p.height > 6);
        } else {
          keeper.hips.position.y = lerp(0.5, 0.9, u);
          poseCatch(keeper, false);
        }
        f.posed = true;
        if (t <= catchAt) setBall(a.at(t));
        else {
          // Ball in the hands, then thrown up in celebration.
          const hands = f.root.position.clone().add(new THREE.Vector3(0, 1.75, 0));
          const up = Math.max(0, t - catchAt - 0.5);
          hands.y += up > 0 ? Math.sin(Math.min(1, up / 1.1) * Math.PI) * 6 : 0;
          setBall(hands);
          if (t > catchAt + 0.3) { resetPose(f); poseCheer(f, secs); f.root.position.copy(landing); }
          celebrate(t - catchAt, secs, false);
        }
      } else {
        setBall(a.at(Math.min(t, a.T + 0.6)));
        if (p.six) {
          cheer(t, secs, 2);
          if (t > a.T) ball.visible = false;
        } else if (t > a.T) {
          const g = ballGroundPath({ angle: p.angle, dist: 3 }, a.land);
          setBall(g.at(t - a.T));
        }
        // Nearest fielder watches it sail over.
        const near = fielders.reduce((best, x) => (x.home.distanceTo(a.land) < best.home.distanceTo(a.land) ? x : best), fielders[0]);
        if (near) {
          const u = clamp(t / a.T, 0, 1);
          near.root.position.lerpVectors(near.home, a.land.clone().setLength(Math.min(a.land.length(), BOUNDARY - 1.5)).setY(0), easeOut(u) * 0.8);
          faceTo(near, a.land);
          poseRun(near, secs * 13, 1 - u);
          if (u >= 1) poseCatch(near, true);
          near.posed = true;
        }
        if (!st.ran) { st.ran = true; animateRuns(lb.runs, st.start + 250); }
      }
    }
  }

  function celebrate(t, secs, appeal) {
    if (t < 0) return;
    resetPose(bowler);
    poseCheer(bowler, secs);
    bowler.posed = true;
    if (appeal || t > 0.6) {
      // Umpire raises the finger.
      const u = umpires[0];
      u.armR.pivot.rotation.x = -2.9;
      u.armR.joint.rotation.x = 0;
      u.posed = true;
    }
    if (t > 0.4) {
      for (const f of fielders.slice(0, 4)) {
        if (f.posed) continue;
        poseCheer(f, secs + f.phase);
        f.posed = true;
      }
    }
  }

  function cheer(t, secs, signal) {
    if (t < 0.8) return;
    const u = umpires[0];
    if (signal === 2) {
      u.armR.pivot.rotation.x = -2.9;
      u.armL.pivot.rotation.x = -2.9;
    } else {
      // Four: arm waved across the body.
      u.armR.pivot.rotation.x = -1.6;
      u.armR.pivot.rotation.z = Math.sin(secs * 8) * 0.6;
    }
    u.posed = true;
  }

  function knockStumps(parts, force) {
    for (const part of parts) {
      part.flying = true;
      part.vel.set((Math.random() - 0.5) * 3 * force, (part.bail ? 4 : 2) * force + Math.random(), (2 + Math.random() * 3) * force);
      part.spin.set((Math.random() - 0.3) * 12, 0, (Math.random() - 0.5) * 10);
    }
  }

  // ---------- camera ----------
  let lastCamT = now();
  function cutToTV() {
    cam.mode = 'tv';
    cam.pos.copy(TV.pos);
    cam.look.copy(TV.look);
    cam.fov = baseFov;
  }
  function updateCamera() {
    const st = shotState;
    const tn = now();
    let mode = 'tv';
    let fov = baseFov;
    if (st && tn > st.start + 150 && (st.path.type === 'air' || (st.path.type === 'ground' && st.path.dist > 14))) {
      // Stay at the bowler's end, rise and pan with the ball, lens widening.
      const b = ball.visible ? ball.position : (st.air ? st.air.land : ball.position);
      const far = Math.hypot(b.x, b.z - HALF);
      camTarget.look.set(b.x, Math.max(0.5, b.y * 0.8), b.z);
      camTarget.pos.set(b.x * 0.2, 12 + far * 0.15, -40 + Math.min(0, b.z) * 0.2);
      fov = (camera.aspect < 0.9 ? 32 : 24) + Math.min(14, far * 0.15);
      mode = 'follow';
    } else if (st && tn > st.start + 350 && st.lb.out && (st.path.type === 'stumps' || st.path.type === 'pad' || st.path.type === 'stumped')) {
      // Cut to a close-up of the stumps.
      camTarget.pos.set(4.2 * hand, 1.6, HALF - 5.5);
      camTarget.look.set(-0.2 * hand, 0.55, HALF);
      fov = 38;
      mode = 'close';
    } else {
      camTarget.pos.copy(TV.pos);
      camTarget.look.copy(TV.look);
    }
    if (mode !== cam.mode && (mode === 'close' || cam.mode === 'close')) {
      // A cut, like TV, rather than flying through the players.
      cam.pos.copy(camTarget.pos);
      cam.look.copy(camTarget.look);
      cam.fov = fov;
    }
    cam.mode = mode;
    // Ease towards the target at the same speed whatever the frame rate.
    const dt = Math.min(0.1, Math.max(0, tn - lastCamT) / 1000);
    lastCamT = tn;
    const k = 1 - Math.exp(-dt * (mode === 'follow' ? 4.4 : 6.3));
    cam.pos.lerp(camTarget.pos, k);
    cam.look.lerp(camTarget.look, k);
    cam.fov = lerp(cam.fov, fov, k);
    camera.position.copy(cam.pos);
    camera.lookAt(cam.look);
    if (Math.abs(camera.fov - cam.fov) > 0.01) {
      camera.fov = cam.fov;
      camera.updateProjectionMatrix();
    }
  }

  // Fit the TV shot to the screen: everything from the top of the bowler's
  // stumps up to the keeper's head, in the part of the screen that the
  // scoreboard (top) and the buttons (bottom) leave clear, and at least a few
  // metres either side of the batter on a narrow phone.
  function frameTV(w, h) {
    const aspect = w / h;
    const narrow = aspect < 0.9;
    const top = narrow ? Math.min(0.24, 124 / h) : 0.04;
    const bottom = Math.min(0.3, (narrow ? 150 : 118) / h);
    const below = (y, z) => Math.atan2(TV.pos.y - y, z - TV.pos.z); // angle under the horizon
    const aLow = below(0.75, -HALF);
    const aHigh = below(1.6, HALF + 4);
    const usable = Math.max(0.3, 1 - top - bottom - 0.08);
    const toBatter = HALF - TV.pos.z;
    const fBand = (aLow - aHigh) / usable;
    const fWide = 2 * Math.atan(3.4 / toBatter / aspect);
    const f = Math.min(deg(40), Math.max(fBand, fWide, deg(7)));
    // The middle of the band goes in the middle of the clear part.
    const yMid = (top + 1 - bottom) / 2; // 0 = top of the screen
    const aim = (aLow + aHigh) / 2 - Math.atan((yMid - 0.5) * 2 * Math.tan(f / 2));
    TV.look.set(0, TV.pos.y - Math.tan(aim) * 50, TV.pos.z + 50);
    baseFov = f * 180 / Math.PI;
  }

  function resize() {
    const w = canvas.clientWidth;
    const h = canvas.clientHeight;
    if (!w || !h) return;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    frameTV(w, h);
    if (cam.mode === 'tv') cutToTV();
    camera.fov = cam.fov;
    camera.updateProjectionMatrix();
  }

  let running = true;
  function loop(t) {
    if (!running) return;
    requestAnimationFrame(loop);
    update(t);
  }
  resize();
  setup({ field: [], battingTeam: 'A', bowlingTeam: 'B', kind: 'pace' });
  requestAnimationFrame(loop);
  addEventListener('resize', resize);

  return {
    setup,
    deliver,
    swing,
    result,
    reset,
    resize,
    stop() { running = false; },
  };
}
