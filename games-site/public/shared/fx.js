// Sound, vibration and confetti for every game page. Sounds are synthesised
// (no files to download), so they play instantly.
(function () {
  const MUTE_KEY = 'games:muted';
  let ctx = null;
  let muted = localStorage.getItem(MUTE_KEY) === '1';

  function audio() {
    if (muted) return null;
    if (!ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return null;
      ctx = new AC();
    }
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
  }
  // Browsers only allow sound after the first tap.
  addEventListener('pointerdown', () => { if (!muted) audio(); }, { once: true });

  function tone(freq, dur, { type = 'sine', vol = 0.18, at = 0, slide = 0 } = {}) {
    const a = audio();
    if (!a) return;
    const t = a.currentTime + at;
    const o = a.createOscillator();
    const g = a.createGain();
    o.type = type;
    o.frequency.setValueAtTime(freq, t);
    if (slide) o.frequency.exponentialRampToValueAtTime(Math.max(40, freq + slide), t + dur);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(vol, t + 0.01);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g).connect(a.destination);
    o.start(t);
    o.stop(t + dur + 0.02);
  }

  function noise(dur, { vol = 0.25, at = 0, freq = 1800 } = {}) {
    const a = audio();
    if (!a) return;
    const t = a.currentTime + at;
    const buf = a.createBuffer(1, Math.ceil(a.sampleRate * dur), a.sampleRate);
    const d = buf.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / d.length, 3);
    const src = a.createBufferSource();
    src.buffer = buf;
    const f = a.createBiquadFilter();
    f.type = 'bandpass';
    f.frequency.value = freq;
    const g = a.createGain();
    g.gain.value = vol;
    src.connect(f).connect(g).connect(a.destination);
    src.start(t);
  }

  const sounds = {
    tap: () => tone(660, 0.06, { type: 'triangle', vol: 0.12 }),
    tick: () => tone(1200, 0.04, { type: 'square', vol: 0.05 }),
    shake: (i) => tone(220 + i * 60, 0.07, { type: 'triangle', vol: 0.1 }),
    bat: () => { noise(0.12, { vol: 0.5, freq: 2400 }); tone(140, 0.12, { type: 'sine', vol: 0.25, slide: -60 }); },
    four: () => { sounds.bat(); [523, 659, 784].forEach((f, i) => tone(f, 0.16, { type: 'triangle', at: 0.1 + i * 0.08 })); },
    six: () => { sounds.bat(); [523, 659, 784, 1047].forEach((f, i) => tone(f, 0.2, { type: 'triangle', vol: 0.2, at: 0.1 + i * 0.08 })); noise(0.8, { vol: 0.12, at: 0.2, freq: 900 }); },
    out: () => { noise(0.18, { vol: 0.5, freq: 900 }); tone(440, 0.5, { type: 'sawtooth', vol: 0.12, slide: -300, at: 0.05 }); },
    win: () => [523, 659, 784, 1047, 1319].forEach((f, i) => tone(f, 0.25, { type: 'triangle', vol: 0.18, at: i * 0.1 })),
    join: () => { tone(523, 0.1, { type: 'triangle' }); tone(784, 0.14, { type: 'triangle', at: 0.08 }); },
  };

  window.fx = {
    play(name, ...args) { try { sounds[name] && sounds[name](...args); } catch (_) { /* sound is optional */ } },
    buzz(pattern) { if (!muted && navigator.vibrate) navigator.vibrate(pattern); },
    get muted() { return muted; },
    setMuted(m) {
      muted = m;
      localStorage.setItem(MUTE_KEY, m ? '1' : '0');
      if (!m) audio();
    },
    // A burst of confetti from the top of the screen.
    confetti(colors = ['#ffc940', '#36d67f', '#4ea1ff', '#ff7a59', '#ffffff']) {
      if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
      const layer = document.createElement('div');
      layer.style.cssText = 'position:fixed;inset:0;pointer-events:none;z-index:70;overflow:hidden';
      document.body.appendChild(layer);
      for (let i = 0; i < 120; i++) {
        const p = document.createElement('i');
        const size = 6 + Math.random() * 7;
        const x = Math.random() * 100;
        const drift = (Math.random() - 0.5) * 240;
        const dur = 1800 + Math.random() * 1600;
        p.style.cssText = `position:absolute;top:-20px;left:${x}vw;width:${size}px;height:${size * 0.45}px;` +
          `background:${colors[i % colors.length]};border-radius:2px;opacity:.95`;
        layer.appendChild(p);
        p.animate([
          { transform: 'translate(0,0) rotate(0deg)' },
          { transform: `translate(${drift}px, 105vh) rotate(${720 * Math.random() + 360}deg)` },
        ], { duration: dur, delay: Math.random() * 400, easing: 'cubic-bezier(.25,.6,.4,1)', fill: 'forwards' });
      }
      setTimeout(() => layer.remove(), 4200);
    },
    // Wire up a 🔊/🔇 button.
    muteButton(btn) {
      const paint = () => { btn.textContent = muted ? '🔇' : '🔊'; btn.title = muted ? 'Sound off' : 'Sound on'; };
      paint();
      btn.addEventListener('click', () => { window.fx.setMuted(!muted); paint(); if (!muted) window.fx.play('tap'); });
    },
  };
})();
