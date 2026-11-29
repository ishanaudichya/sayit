/* SaeIt — marketing site. No dependencies, no network, no microphone. */
(() => {
  'use strict';

  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
  const lerp = (a, b, t) => a + (b - a) * t;
  const easeOut = t => 1 - Math.pow(1 - t, 3);
  // ?still renders every scene in its settled state (also what reduced-motion users get).
  const still = new URLSearchParams(location.search).has('still');
  const reduce = still || matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (still) document.documentElement.classList.add('still');

  let vw = innerWidth;
  let vh = innerHeight;
  const frameTasks = [];
  const resizeTasks = [];

  /* ── Meter: the app's capsule-bar input meter, scaled up to the page ── */
  class Meter {
    constructor(canvas, { pitch = 11, bar = 3, max = 0.92 } = {}) {
      this.canvas = canvas;
      this.ctx = canvas.getContext('2d');
      this.pitch = pitch;
      this.bar = bar;
      this.max = max;
      this.active = false;
      this.level = 0;
      this.energy = 0;
      this.pointer = -9999;
      this.pointerGain = 0;
      this.visible = false;
      this.heights = [];
      new IntersectionObserver(([e]) => { this.visible = e.isIntersecting; }).observe(canvas);
      this.resize();
    }
    resize() {
      const r = this.canvas.getBoundingClientRect();
      const dpr = Math.min(devicePixelRatio || 1, 2);
      this.w = r.width;
      this.h = r.height;
      this.canvas.width = Math.round(r.width * dpr);
      this.canvas.height = Math.round(r.height * dpr);
      this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      this.n = Math.max(8, Math.floor(r.width / this.pitch));
      this.heights = new Array(this.n).fill(this.bar);
      this.draw(0, 0.016);
    }
    kick(v = 1) { this.energy = Math.min(1.3, this.energy + v * 0.85); }
    draw(t, dt) {
      const { ctx, w, h, n, bar } = this;
      if (!w || !h) return;
      this.level += ((this.active ? 0.3 : 0) - this.level) * Math.min(1, dt * 7);
      this.energy *= Math.pow(0.012, dt);
      this.pointerGain += ((this.pointer > -999 ? 1 : 0) - this.pointerGain) * Math.min(1, dt * 6);
      const L = Math.min(1, this.level + this.energy * 0.7);
      const span = h * this.max - bar;
      const step = w / n;
      ctx.clearRect(0, 0, w, h);
      for (let i = 0; i < n; i++) {
        const u = n > 1 ? i / (n - 1) : 0.5;
        const window = 0.22 + 0.78 * Math.pow(Math.sin(Math.PI * u), 0.75);
        const a = 0.5 + 0.5 * Math.sin(i * 0.37 + t * 5.3);
        const b = 0.5 + 0.5 * Math.sin(i * 0.113 - t * 3.1 + 1.7);
        const c = 0.5 + 0.5 * Math.sin(i * 0.71 + t * 8.9 + 0.4);
        let v = a * 0.48 + b * 0.34 + c * 0.24;
        v *= v;
        const x = step * (i + 0.5);
        const d = (x - this.pointer) / 110;
        const bump = this.pointerGain * Math.exp(-d * d) * 0.16;
        const target = bar + (L * v * window + bump) * span;
        this.heights[i] += (target - this.heights[i]) * Math.min(1, dt * 18);
        const hh = this.heights[i];
        const lit = clamp((hh - bar) / 26);
        ctx.fillStyle = lit > 0.02
          ? `rgba(184,192,255,${0.3 + 0.7 * lit})`
          : 'rgba(237,235,228,0.2)';
        const y = (h - hh) / 2;
        if (ctx.roundRect) {
          ctx.beginPath();
          ctx.roundRect(x - bar / 2, y, bar, hh, bar / 2);
          ctx.fill();
        } else {
          ctx.fillRect(x - bar / 2, y, bar, hh);
        }
      }
    }
  }

  const meters = {};
  $$('[data-meter]').forEach(c => {
    const m = new Meter(c, c.dataset.meter === 'hero' ? { pitch: 11, bar: 3 } : { pitch: 9, bar: 2.5, max: 0.8 });
    meters[c.dataset.meter] = m;
    resizeTasks.push(() => m.resize());
    const host = c.closest('section');
    host.addEventListener('pointermove', e => { m.pointer = e.clientX - c.getBoundingClientRect().left; });
    host.addEventListener('pointerleave', () => { m.pointer = -9999; });
  });
  frameTasks.push((t, dt) => {
    for (const k in meters) if (meters[k].visible) meters[k].draw(t, dt);
  });

  /* ── Dictation rig: hold → listening → preparing → inserted ── */
  function makeRig({ key, pill, meter, begin, word, finish, prepMs = () => 260 }) {
    const label = $('.pill-label', pill);
    let state = 'ready';
    let held = false;
    let auto = false;
    let i = 0;
    let n = 0;
    let timer = 0;

    const setPill = (s, text) => { pill.dataset.state = s; label.textContent = text; };

    function start() {
      clearTimeout(timer);
      state = 'listening';
      i = 0;
      n = begin();
      meter.active = true;
      setPill('listening', 'Listening');
      tick();
    }
    function tick() {
      if (i >= n) {
        if (held) { timer = setTimeout(tick, 70); return; }
        return end();
      }
      word(i++);
      meter.kick(0.7 + Math.random() * 0.5);
      timer = setTimeout(tick, held || auto ? 150 + Math.random() * 150 : 42);
    }
    function end() {
      state = 'preparing';
      auto = false;
      meter.active = false;
      setPill('preparing', 'Preparing text');
      timer = setTimeout(() => {
        finish();
        state = 'inserted';
        setPill('inserted', 'Inserted');
        timer = setTimeout(() => { state = 'ready'; setPill('ready', 'Ready'); }, 1500);
      }, prepMs());
    }
    function press() {
      if (held) return;
      held = true;
      key.classList.add('down');
      if (state === 'ready' || state === 'inserted') start();
    }
    function release() {
      held = false;
      key.classList.remove('down');
    }

    key.addEventListener('pointerdown', e => {
      if (e.button) return;
      try { key.setPointerCapture(e.pointerId); } catch (_) {}
      press();
    });
    key.addEventListener('pointerup', release);
    key.addEventListener('pointercancel', release);
    key.addEventListener('contextmenu', e => e.preventDefault());
    key.addEventListener('keydown', e => {
      if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); if (!e.repeat) press(); }
    });
    key.addEventListener('keyup', e => { if (e.key === ' ' || e.key === 'Enter') release(); });
    key.addEventListener('blur', release);

    return {
      play() { if (state === 'ready') { auto = true; start(); } },
      get busy() { return state === 'listening' || state === 'preparing'; },
    };
  }

  /* ── Hero: a waveform that resolves into the headline ──
     The h1 is real text. A canvas on top erases it column by column and redraws
     each column as a bar, so the words can melt into a voice meter and back. */
  const heroTitle = $('[data-hero-title]');
  const heroLines = [
    ['Stop paying', 'for dictation.'],
    ['Nothing leaves', 'your Mac.'],
    ['Hold fn. Talk.', 'Let go.'],
    ['Free. Forever.', 'Seriously.'],
  ];
  let heroIndex = 0;
  const heroCaret = document.createElement('i');
  heroCaret.className = 'caret';

  function setHeroText(lines) {
    heroTitle.textContent = '';
    lines.forEach((line, i) => {
      const row = document.createElement('span');
      row.className = 'hl';
      row.setAttribute('aria-hidden', 'true');
      row.textContent = line;
      if (i === lines.length - 1) row.append(heroCaret);
      heroTitle.append(row);
    });
    heroTitle.setAttribute('aria-label', lines.join(' '));
    fitHero();
  }
  function fitHero() {
    heroTitle.style.removeProperty('--fit');
    const room = heroTitle.clientWidth;
    let widest = 0;
    $$('.hl', heroTitle).forEach(row => {
      const r = document.createRange();
      r.selectNodeContents(row);
      widest = Math.max(widest, r.getBoundingClientRect().width);
    });
    if (widest > room * 0.99) heroTitle.style.setProperty('--fit', (room * 0.99 / widest).toFixed(4));
  }

  class HeroStage {
    constructor(stage, canvas) {
      this.stage = stage;
      this.canvas = canvas;
      this.ctx = canvas.getContext('2d');
      this.ok = false;        // true once the canvas can reproduce the headline's letterforms
      this.mode = 'wave';     // wave → form → solid → melt → wave
      this.F = 0;             // 0 = waveform, 1 = letter shapes
      this.M = 0;             // 0 = thin bars, 1 = solid type
      this.pending = null;
      this.wantForm = false;
      this.active = false;
      this.level = 0;
      this.energy = 0;
      this.pointer = null;
      this.runs = [];
      this.hover = new Float32Array(0);
      this.visible = true;
      this.clean = false;
      new IntersectionObserver(([e]) => { this.visible = e.isIntersecting; }).observe(stage);
      const hero = stage.closest('section');
      hero.addEventListener('pointermove', e => {
        if (e.pointerType === 'touch') return;
        const r = canvas.getBoundingClientRect();
        this.pointer = { x: e.clientX - r.left, y: e.clientY - r.top };
      });
      hero.addEventListener('pointerleave', () => { this.pointer = null; });
    }
    kick(v = 1) { this.energy = Math.min(1.3, this.energy + v * 0.85); }

    layout() {
      const r = this.canvas.getBoundingClientRect();
      if (!r.width || !r.height) return;
      const dpr = this.dpr = Math.min(devicePixelRatio || 1, 2);
      this.w = r.width;
      this.h = r.height;
      this.canvas.width = Math.round(r.width * dpr);
      this.canvas.height = Math.round(r.height * dpr);
      this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      const pitch = clamp(r.width / 205, 4.5, 8);
      this.n = Math.ceil(r.width / pitch);
      this.bar = Math.max(1.8, pitch * 0.4);
      // Column edges land on device pixels so erased strips never leave seams.
      this.edges = new Float32Array(this.n + 1);
      for (let i = 0; i <= this.n; i++) this.edges[i] = Math.round(i * pitch * dpr) / dpr;
      this.hover = new Float32Array(this.n);
      this.sample();
    }

    // Redraw the headline off-screen, one glyph at a time at its measured DOM position,
    // then read each column to find the vertical runs of ink.
    sample() {
      const { w, h, n } = this;
      if (!w) return;
      const cs = getComputedStyle(heroTitle);
      const size = parseFloat(cs.fontSize);
      const spacing = parseFloat(cs.letterSpacing) || 0;
      const off = document.createElement('canvas');
      off.width = Math.ceil(w);
      off.height = Math.ceil(h);
      const o = off.getContext('2d', { willReadFrequently: true });
      o.font = `${cs.fontWeight} condensed ${size}px ${cs.fontFamily}`;
      o.fillStyle = '#fff';
      const base = this.canvas.getBoundingClientRect();
      const range = document.createRange();
      let domWidth = 0;
      let canvasWidth = 0;
      for (const row of $$('.hl', heroTitle)) {
        const node = row.firstChild;
        if (!node || node.nodeType !== 3) continue;
        const probe = document.createElement('i');
        probe.style.cssText = 'display:inline-block;width:0;height:0;vertical-align:baseline';
        row.insertBefore(probe, node);
        const baseline = probe.getBoundingClientRect().top - base.top;
        probe.remove();
        const text = node.textContent;
        for (let i = 0; i < text.length; i++) {
          const ch = text[i];
          if (ch === ' ') continue;
          range.setStart(node, i);
          range.setEnd(node, i + 1);
          const r = range.getBoundingClientRect();
          o.fillText(ch, r.left - base.left, baseline);
          domWidth += r.width - spacing;
          canvasWidth += o.measureText(ch).width;
        }
      }
      // If the canvas could not match the condensed face, fall back to plain text.
      this.ok = domWidth > 0 && Math.abs(canvasWidth / domWidth - 1) < 0.05;
      const t = heroTitle.getBoundingClientRect();
      this.cy = (t.top + t.bottom) / 2 - base.top;
      this.top = t.top - base.top;
      this.bottom = t.bottom - base.top;
      this.runs = [];
      if (!this.ok) return;
      const W = off.width;
      const H = off.height;
      const data = o.getImageData(0, 0, W, H).data;
      for (let i = 0; i < n; i++) {
        const x = Math.min(W - 1, Math.round((this.edges[i] + this.edges[i + 1]) / 2));
        const col = [];
        let start = -1;
        for (let y = 0; y < H; y++) {
          const on = data[(y * W + x) * 4 + 3] > 120;
          if (on && start < 0) start = y;
          if (!on && start >= 0) { if (y - start > 1) col.push(start, y); start = -1; }
        }
        if (start >= 0) col.push(start, H);
        this.runs.push(col);
      }
      this.clean = false;
    }

    next(lines) {
      this.pending = lines;
      this.wantForm = false;
      this.mode = 'melt';
    }
    form() { this.wantForm = true; }

    frame(t, dt) {
      if (!this.ok || !this.w) return;
      const approach = (v, to, up, down) => v < to ? Math.min(to, v + dt / up) : Math.max(to, v - dt / down);
      if (this.mode === 'melt') {
        this.M = approach(this.M, 0, 1, 0.22);
        if (this.M === 0) this.F = approach(this.F, 0, 1, 0.34);
        if (this.M === 0 && this.F === 0) {
          if (this.pending) { setHeroText(this.pending); this.pending = null; this.sample(); }
          this.mode = 'wave';
        }
      }
      if (this.mode === 'wave' && this.wantForm) { this.wantForm = false; this.mode = 'form'; }
      if (this.mode === 'form') {
        this.F = approach(this.F, 1, 0.8, 1);
        if (this.F > 0.5) this.M = approach(this.M, 1, 0.6, 1);
        if (this.F === 1 && this.M === 1) this.mode = 'solid';
      }

      this.level += ((this.active ? 0.3 : 0) - this.level) * Math.min(1, dt * 7);
      this.energy *= Math.pow(0.012, dt);
      const L = Math.min(1, this.level + this.energy * 0.7);

      const { ctx, w, h, n, bar, edges, hover, cy } = this;
      const p = this.pointer;
      const near = p && p.y > this.top - 40 && p.y < this.bottom + 40;
      let touched = this.mode !== 'solid';
      for (let i = 0; i < n; i++) {
        let to = 0;
        if (near) { const d = ((edges[i] + edges[i + 1]) / 2 - p.x) / 150; to = Math.exp(-d * d * d * d); }
        hover[i] += (to - hover[i]) * Math.min(1, dt * (to > hover[i] ? 11 : 4.5));
        if (hover[i] > 0.1) touched = true;
      }
      if (!touched || !this.visible) {
        if (!this.clean) { ctx.clearRect(0, 0, w, h); this.clean = true; }
        return;
      }
      this.clean = false;
      ctx.clearRect(0, 0, w, h);

      const span = Math.min(h * 0.82, (this.bottom - this.top) * 1.15);
      const solid = this.mode === 'solid';
      for (let i = 0; i < n; i++) {
        const u = n > 1 ? i / (n - 1) : 0;
        const Fe = solid ? 1 : easeOut(clamp(this.F * 1.6 - u * 0.6));
        const Ms = solid ? 1 : easeOut(clamp(this.M * 1.6 - u * 0.6));
        const melt = Math.max(1 - Ms, hover[i]);
        if (melt < 0.1) continue;

        const x0 = edges[i];
        const x1 = edges[i + 1];
        ctx.fillStyle = '#0b0c11';
        ctx.fillRect(x0, 0, x1 - x0, h);

        const xc = (x0 + x1) / 2;
        const window = 0.2 + 0.8 * Math.pow(Math.sin(Math.PI * u), 0.7);
        const a = 0.5 + 0.5 * Math.sin(i * 0.37 + t * 5.3);
        const b = 0.5 + 0.5 * Math.sin(i * 0.113 - t * 3.1 + 1.7);
        const c = 0.5 + 0.5 * Math.sin(i * 0.71 + t * 8.9 + 0.4);
        let v = a * 0.48 + b * 0.34 + c * 0.24;
        v *= v;
        const waveH = bar + L * v * window * span;
        const thin = clamp((melt - 0.1) / 0.35);
        const bw = lerp(x1 - x0 + 0.7, bar, thin * thin * (3 - 2 * thin));
        const tint = clamp(Math.max(1 - Fe, hover[i] * 0.75));
        const swell = hover[i] * (2.5 + 2.5 * Math.sin(t * 6 + i * 0.5)) * Fe;
        ctx.fillStyle = `rgb(${Math.round(lerp(237, 184, tint))},${Math.round(lerp(235, 192, tint))},${Math.round(lerp(228, 255, tint))})`;
        const radius = Math.min(bw / 2, bar) * thin;
        const col = this.runs[i] || [];
        if (!col.length) {
          if (Fe > 0.985) continue;
          const hh = lerp(waveH, bar, Fe);
          ctx.globalAlpha = (1 - Fe) * (hh > bar + 1 ? 1 : 0.3);
          this.cap(xc, cy - hh / 2, cy + hh / 2, bw, radius);
          ctx.globalAlpha = 1;
          continue;
        }
        for (let k = 0; k < col.length; k += 2) {
          this.cap(xc, lerp(cy - waveH / 2, col[k], Fe) - swell, lerp(cy + waveH / 2, col[k + 1], Fe) + swell, bw, radius);
        }
      }
    }
    cap(x, y0, y1, bw, radius) {
      const { ctx } = this;
      const hh = Math.max(bw < 3 ? bw : 1, y1 - y0);
      if (radius > 0.4 && ctx.roundRect) {
        ctx.beginPath();
        ctx.roundRect(x - bw / 2, y0, bw, hh, Math.min(radius, hh / 2));
        ctx.fill();
      } else {
        ctx.fillRect(x - bw / 2, y0, bw, hh);
      }
    }
  }

  const heroStageEl = $('[data-hero-stage]');
  const heroStage = new HeroStage(heroStageEl, $('[data-hero-canvas]'));
  const heroReady = () => heroStageEl.classList.add('ready');

  const heroRig = makeRig({
    key: $('[data-key="hero"]'),
    pill: $('[data-pill="hero"]'),
    meter: heroStage,
    begin() {
      const lines = heroLines[heroIndex % heroLines.length];
      // The first headline is already in the page: it only needs to be spoken and formed.
      const first = heroIndex === 0;
      heroIndex++;
      if (!first) {
        if (heroStage.ok) heroStage.next(lines);
        else heroStage.pending = lines;
      }
      return lines.join(' ').split(' ').length;
    },
    word() {},
    finish() {
      if (heroStage.ok) { heroStage.form(); return; }
      if (heroStage.pending) { setHeroText(heroStage.pending); heroStage.pending = null; }
    },
    prepMs: () => 240,
  });

  setHeroText(heroLines[0]);
  if (reduce) {
    heroIndex = 1;
    heroReady();
    resizeTasks.push(fitHero);
  } else {
    // The first headline arrives the same way every later one does: spoken, then formed.
    resizeTasks.push(() => { fitHero(); heroStage.layout(); });
    frameTasks.push((t, dt) => heroStage.frame(t, dt));
    const start = () => {
      fitHero();
      heroStage.layout();
      heroReady();
      if (!heroStage.ok) { heroIndex = 1; return; }
      setTimeout(() => heroRig.play(), 250);
    };
    if (document.fonts && document.fonts.ready) {
      Promise.race([document.fonts.ready, new Promise(r => setTimeout(r, 2000))]).then(start);
    } else {
      start();
    }
  }

  /* ── Text that firms up as you scroll, the way a live transcript does ── */
  const volatile = $$('[data-volatile]').map(el => {
    const words = el.textContent.trim().split(/\s+/);
    el.textContent = '';
    const spans = words.map((text, i) => {
      if (i) el.append(' ');
      const s = document.createElement('span');
      s.className = 'w';
      s.textContent = text;
      el.append(s);
      return s;
    });
    return { el, spans, at: -1 };
  });
  function updateVolatile() {
    for (const v of volatile) {
      const r = v.el.getBoundingClientRect();
      if (r.bottom < -vh || r.top > vh * 2) continue;
      const p = clamp((vh * 0.86 - r.top) / (r.height + vh * 0.34));
      const at = reduce ? v.spans.length + 3 : Math.floor(p * (v.spans.length + 4));
      if (at === v.at) continue;
      v.at = at;
      v.spans.forEach((s, i) => { s.className = i < at - 3 ? 'w f' : i < at ? 'w v' : 'w'; });
    }
  }

  /* ── Pinned scenes ── */
  const scenes = $$('[data-scene]').map(el => ({ el, name: el.dataset.scene, p: 0, cur: -1 }));
  const sceneHandlers = {};

  // Round trip
  (() => {
    const trackA = $('[data-track="a"]');
    const trackB = $('[data-track="b"]');
    const fillA = $('[data-fill="a"]');
    const fillB = $('[data-fill="b"]');
    const nodesA = $$('.node', trackA);
    const nodesB = $$('.node', trackB);
    const stopA = $('[data-a-stop]');
    const stopB = $('[data-b-stop]');
    const left = $('[data-a-left]');
    const quip = $('[data-quip]');
    const quips = [
      [0.00, 'Done. It never left the room.'],
      [0.30, 'Still done.'],
      [0.46, 'Waiting for the other one.'],
      [0.62, 'No rush.'],
      [0.78, 'Works on a plane, by the way.'],
      [0.92, 'And it’s free.'],
    ];
    let pitch = 0;
    const measure = () => { pitch = nodesA[1].offsetLeft - nodesA[0].offsetLeft; };
    measure();
    resizeTasks.push(measure);
    let lastA = -1, lastB = -1, lastQuip = '';

    sceneHandlers.trip = p => {
      const pa = clamp(p / 0.9);
      const total = (nodesA.length - 1) * pitch;
      const x = pa * total;
      const shift = clamp(x - vw * 0.3, 0, Math.max(0, total - vw * 0.3));
      trackA.style.transform = `translate3d(${-shift}px,0,0)`;
      fillA.style.transform = `scaleX(${pa})`;
      const a = Math.min(nodesA.length - 1, Math.floor(x / pitch + 0.04));
      if (a !== lastA) {
        lastA = a;
        nodesA.forEach((n, i) => n.classList.toggle('on', i <= a));
        stopA.textContent = a + 1;
        const gone = a >= 1;
        left.classList.toggle('gone', gone);
        left.textContent = gone ? 'Left your Mac' : 'On your Mac';
      }
      const pb = clamp(p / 0.14);
      fillB.style.transform = `scaleX(${pb})`;
      const b = Math.min(2, Math.floor(pb * 2 + 0.04));
      if (b !== lastB) {
        lastB = b;
        nodesB.forEach((n, i) => n.classList.toggle('on', i <= b));
        stopB.textContent = b + 1;
      }
      let text = quips[0][1];
      for (const [at, q] of quips) if (p >= at) text = q;
      if (text !== lastQuip) { lastQuip = text; quip.textContent = text; }
    };
  })();

  // Stack
  (() => {
    const iso = $('[data-iso]');
    const plates = $$('[data-plate]');
    const layers = $$('[data-layer]');
    let last = -2;
    sceneHandlers.stack = p => {
      const open = vw > 860 ? Math.min(vw * 0.09, vh * 0.15, 132) : Math.min(vw * 0.16, vh * 0.085, 70);
      iso.style.setProperty('--gap', lerp(6, open, easeOut(clamp(p / 0.2))).toFixed(2) + 'px');
      const active = p < 0.08 ? -1 : Math.min(4, Math.floor((p - 0.08) / 0.92 * 5.15));
      if (active === last) return;
      last = active;
      plates.forEach(el => {
        const k = +el.dataset.plate;
        el.classList.toggle('on', k === active);
        el.classList.toggle('ghost', active >= 0 && k > active);
      });
      layers.forEach(el => el.classList.toggle('on', +el.dataset.layer === Math.max(0, active)));
    };
  })();

  function updateScenes(dt) {
    for (const s of scenes) {
      const r = s.el.getBoundingClientRect();
      if (r.bottom < -vh * 0.5 || r.top > vh * 1.5) continue;
      s.p = clamp(-r.top / Math.max(1, r.height - vh));
      const next = reduce || s.cur < 0 ? s.p : s.cur + (s.p - s.cur) * Math.min(1, dt * 16);
      if (Math.abs(next - s.cur) < 0.00005) continue;
      s.cur = next;
      sceneHandlers[s.name](s.cur);
    }
  }

  /* ── Marquees: drift, and lean into your scroll ── */
  const marquees = $$('[data-marquee-track]').map(track => {
    track.append(...[...track.children].map(n => n.cloneNode(true)));
    const m = { track, half: 0, x: 0, speed: +track.dataset.speed || 46 };
    const measure = () => { m.half = track.scrollWidth / 2; };
    measure();
    resizeTasks.push(measure);
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(measure);
    return m;
  });

  /* ── Ledger: the line nearest the middle of the screen is the live one ── */
  const zeroItems = $$('[data-zero] li');
  function updateZero() {
    if (!zeroItems.length) return;
    const list = zeroItems[0].parentElement.getBoundingClientRect();
    if (list.bottom < 0 || list.top > vh) return;
    let best = null;
    let bestD = Infinity;
    for (const li of zeroItems) {
      const r = li.getBoundingClientRect();
      const d = Math.abs((r.top + r.bottom) / 2 - vh / 2);
      if (d < bestD) { bestD = d; best = li; }
    }
    for (const li of zeroItems) li.classList.toggle('on', li === best);
  }

  /* ── Chrome + HUD follow the section beneath them ── */
  const themed = $$('main [data-theme]');
  const lastSection = themed[themed.length - 1];
  const chrome = $('[data-chrome]');
  const hud = $('[data-hud]');
  const hudIndex = $('[data-hud-index]');
  const hudName = $('[data-hud-name]');
  let footReveal = 0;
  function updateChrome() {
    let top = null, bottom = null, mid = null;
    for (const el of themed) {
      const r = el.getBoundingClientRect();
      if (r.top <= 34 && r.bottom > 34) top = el;
      if (r.top <= vh - 23 && r.bottom > vh - 23) bottom = el;
      if (r.top <= vh / 2 && r.bottom > vh / 2 && el.dataset.index) mid = el;
    }
    // Past the last section, the footer underneath is showing.
    const end = lastSection.getBoundingClientRect().bottom;
    footReveal = clamp((vh - end) / (vh * 0.8));
    chrome.dataset.on = top ? top.dataset.theme : 'ink';
    hud.dataset.on = bottom ? bottom.dataset.theme : 'ink';
    hud.classList.toggle('off', footReveal > 0.04);
    if (mid && hudIndex.textContent !== mid.dataset.index) hudIndex.textContent = mid.dataset.index;
    if (mid && hudName.textContent !== mid.dataset.name) hudName.textContent = mid.dataset.name;
  }

  /* ── Footer wordmark: the meter line, bent into the name ── */
  class Wordmark {
    constructor(canvas) {
      this.canvas = canvas;
      this.ctx = canvas.getContext('2d');
      this.host = canvas.parentElement;
      this.pointer = null;
      this.runs = [];
      this.energy = new Float32Array(0);
      this.host.addEventListener('pointermove', e => {
        const r = canvas.getBoundingClientRect();
        this.pointer = { x: e.clientX - r.left, y: e.clientY - r.top };
      });
      this.host.addEventListener('pointerleave', () => { this.pointer = null; });
      this.host.addEventListener('pointerdown', e => {
        const r = canvas.getBoundingClientRect();
        this.burst(e.clientX - r.left, 1);
      });
      this.resize();
    }
    resize() {
      const r = this.canvas.getBoundingClientRect();
      if (!r.width || !r.height) return;
      const dpr = Math.min(devicePixelRatio || 1, 2);
      const w = this.w = Math.round(r.width);
      const h = this.h = Math.round(r.height);
      this.canvas.width = Math.round(w * dpr);
      this.canvas.height = Math.round(h * dpr);
      this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      this.pitch = clamp(w / 190, 5, 9);
      this.bar = Math.max(2, this.pitch * 0.44);
      this.n = Math.floor(w / this.pitch);

      // Draw the name off-screen, then read each bar's column to find where the letters are.
      const off = document.createElement('canvas');
      off.width = w;
      off.height = h;
      const o = off.getContext('2d', { willReadFrequently: true });
      const family = getComputedStyle(document.documentElement).getPropertyValue('--display') || 'sans-serif';
      const text = 'SaeIt';
      const gutter = Math.max(18, Math.min(60, w * 0.034));
      let size = 400;
      o.font = `800 ${size}px ${family}`;
      let m = o.measureText(text);
      const inkH = m.actualBoundingBoxAscent + m.actualBoundingBoxDescent;
      const inkW = m.actualBoundingBoxLeft + m.actualBoundingBoxRight;
      size *= Math.min((h * 0.9) / inkH, (w - gutter * 2) / inkW);
      o.font = `800 ${size}px ${family}`;
      m = o.measureText(text);
      const top = (h - (m.actualBoundingBoxAscent + m.actualBoundingBoxDescent)) / 2;
      o.fillStyle = '#fff';
      o.fillText(text, gutter + m.actualBoundingBoxLeft, top + m.actualBoundingBoxAscent);
      const data = o.getImageData(0, 0, w, h).data;
      this.runs = [];
      for (let i = 0; i < this.n; i++) {
        const x = Math.min(w - 1, Math.round(this.pitch * (i + 0.5)));
        const col = [];
        let start = -1;
        for (let y = 0; y < h; y++) {
          const on = data[(y * w + x) * 4 + 3] > 110;
          if (on && start < 0) start = y;
          if (!on && start >= 0) { if (y - start > 2) col.push([start, y]); start = -1; }
        }
        if (start >= 0) col.push([start, h]);
        this.runs.push(col);
      }
      this.energy = new Float32Array(this.n);
      this.frame(0, 0.016, 0, true);
    }
    burst(x, amount) {
      for (let i = 0; i < this.n; i++) {
        const d = (this.pitch * (i + 0.5) - x) / 150;
        this.energy[i] = Math.min(1.4, this.energy[i] + amount * Math.exp(-d * d));
      }
    }
    frame(t, dt, velocity, force) {
      if (!force && footReveal <= 0) return;
      const { ctx, w, h, n, bar, pitch, energy } = this;
      if (!w) return;
      const cy = h / 2;
      const reveal = reduce ? 1 : footReveal;
      if (this.pointer) {
        for (let i = 0; i < n; i++) {
          const d = (pitch * (i + 0.5) - this.pointer.x) / 95;
          energy[i] = Math.min(1.2, energy[i] + Math.exp(-d * d) * dt * 7);
        }
      }
      const drive = reduce ? 0 : Math.min(0.5, Math.abs(velocity) / 5000);
      const decay = Math.pow(0.07, dt);
      ctx.clearRect(0, 0, w, h);
      let prev = 0;
      for (let i = 0; i < n; i++) {
        const e = energy[i];
        // Let a disturbance travel sideways before it fades.
        const next = i + 1 < n ? energy[i + 1] : 0;
        energy[i] = (e + (prev + next - 2 * e) * Math.min(0.45, dt * 14)) * decay;
        prev = e;
        const live = Math.min(1.2, e + drive);
        const x = pitch * (i + 0.5);
        const u = n > 1 ? i / (n - 1) : 0;
        const R = easeOut(clamp(reveal * 1.7 - u * 0.7));
        const wave = reduce ? 0 : Math.sin(t * 2.3 + i * 0.23) * 0.5 + Math.sin(t * 5.1 - i * 0.41) * 0.5;
        const swell = (1.6 + live * 30) * (0.55 + 0.45 * wave);
        const tint = clamp(live * 1.5);
        ctx.fillStyle = `rgb(${Math.round(lerp(237, 184, tint))},${Math.round(lerp(235, 192, tint))},${Math.round(lerp(228, 255, tint))})`;
        const col = this.runs[i];
        if (!col.length || R < 0.02) {
          const hh = bar + live * 46 * (0.6 + 0.4 * wave);
          ctx.globalAlpha = 0.24 + 0.76 * clamp(live * 2);
          this.cap(x, cy - hh / 2, cy + hh / 2);
          ctx.globalAlpha = 1;
          continue;
        }
        for (const [y0, y1] of col) {
          this.cap(x, lerp(cy, y0, R) - swell, lerp(cy, y1, R) + swell);
        }
      }
    }
    cap(x, y0, y1) {
      const { ctx, bar } = this;
      const hh = Math.max(bar, y1 - y0);
      if (ctx.roundRect) {
        ctx.beginPath();
        ctx.roundRect(x - bar / 2, y0, bar, hh, bar / 2);
        ctx.fill();
      } else {
        ctx.fillRect(x - bar / 2, y0, bar, hh);
      }
    }
  }
  const wordCanvas = $('[data-wordmark]');
  const wordmark = wordCanvas ? new Wordmark(wordCanvas) : null;
  if (wordmark) {
    resizeTasks.push(() => wordmark.resize());
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(() => wordmark.resize());
  }

  const clock = $('[data-clock]');
  if (clock) {
    const tick = () => { clock.textContent = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }); };
    tick();
    setInterval(tick, 20000);
  }

  /* ── Reveals ── */
  const revealer = new IntersectionObserver(entries => {
    for (const e of entries) {
      if (!e.isIntersecting) continue;
      e.target.classList.add('in');
      revealer.unobserve(e.target);
    }
  }, { rootMargin: '0px 0px -12% 0px', threshold: 0.08 });
  $$('[data-reveal], [data-lines]').forEach(el => revealer.observe(el));
  $$('.rows .row').forEach((row, i) => row.style.setProperty('--i', i % 4));

  /* ── Demo ── */
  (() => {
    const out = $('[data-out]');
    const said = $('[data-said]');
    const app = $('[data-app]');
    const tone = $('[data-tone]');
    const smartSwitch = $('[data-smart]');
    const tabs = $$('[data-sample]');
    if (!out) return;

    // [text, dropped-by-smart-formatting]
    const samples = {
      chat: {
        app: 'Slack', tone: 'relaxed',
        heard: [['Um, ', 1], ['hey, can we push the standup to ', 0], ['to 10:30? No wait, ', 1], ['11', 0]],
        direct: 'Um, hey, can we push the standup to to 10:30? No wait, 11.',
        smart: 'hey, can we push the standup to 11?',
      },
      email: {
        app: 'Mail', tone: 'composed',
        heard: [['Uh, ', 1], ['hi Priya, thanks for sending the contract over. ', 0], ['I’ll, ', 1], ['I’ll have comments back by ', 0], ['Wednesday, sorry, ', 1], ['Thursday', 0]],
        direct: 'Uh, hi Priya, thanks for sending the contract over. I’ll, I’ll have comments back by Wednesday, sorry, Thursday.',
        smart: 'Hi Priya, thanks for sending the contract over. I’ll have comments back by Thursday.',
      },
      prompt: {
        app: 'Claude', tone: 'precise',
        heard: [['Write a function that ', 0], ['um, ', 1], ['debounces a callback in TypeScript ', 0], ['and, ', 1], ['and add tests', 0]],
        direct: 'Write a function that, um, debounces a callback in TypeScript and, and add tests.',
        smart: 'Write a function that debounces a callback in TypeScript, and add tests.',
      },
    };
    let current = 'chat';
    let smart = true;
    let words = [];
    let rig;

    const reset = () => {
      const s = samples[current];
      app.textContent = s.app;
      tone.textContent = smart ? `tone: ${s.tone}` : 'verbatim';
      out.classList.remove('landed');
      out.innerHTML = '<span class="ph">Hold the key and watch this line.</span>';
      said.textContent = 'Nothing yet.';
    };

    tabs.forEach(tab => tab.addEventListener('click', () => {
      if (rig.busy) return;
      current = tab.dataset.sample;
      tabs.forEach(t => t.setAttribute('aria-pressed', String(t === tab)));
      reset();
    }));
    smartSwitch.addEventListener('click', () => {
      if (rig.busy) return;
      smart = !smart;
      smartSwitch.setAttribute('aria-checked', String(smart));
      reset();
    });

    rig = makeRig({
      key: $('[data-key="demo"]'),
      pill: $('[data-pill="demo"]'),
      meter: meters.demo,
      begin() {
        out.classList.remove('landed');
        out.textContent = '';
        words = samples[current].direct.split(' ').map((text, i) => {
          const w = document.createElement('span');
          w.className = 'w';
          w.textContent = text;
          w.hidden = true;
          if (i) out.append(' ');
          out.append(w);
          return w;
        });
        return words.length;
      },
      word(i) {
        words[i].hidden = false;
        if (words[i - 3]) words[i - 3].classList.add('f');
      },
      finish() {
        const s = samples[current];
        out.textContent = smart ? s.smart : s.direct;
        void out.offsetWidth;
        out.classList.add('landed');
        said.textContent = '';
        let dropped = 0;
        s.heard.forEach(([text, cut]) => {
          if (cut && smart) {
            const el = document.createElement('s');
            el.textContent = text;
            said.append(el);
            dropped += text.trim().split(/\s+/).length;
          } else {
            said.append(text);
          }
        });
        const note = document.createElement('span');
        note.className = 'mono';
        note.textContent = smart ? `${dropped} words dropped, on your Mac` : 'typed as spoken';
        said.append(note);
      },
      prepMs: () => (smart ? 420 : 140),
    });
  })();

  /* ── Copy build commands ── */
  const copy = $('[data-copy]');
  if (copy) {
    copy.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText($('[data-build]').textContent.trim());
        copy.textContent = 'Copied';
      } catch (_) {
        copy.textContent = 'Select and copy';
      }
      setTimeout(() => { copy.textContent = 'Copy'; }, 1600);
    });
  }

  /* ── Smooth scroll: wheel input eases toward its target.
     Touch, keyboard and the scrollbar stay native, and take over the moment they are used. ── */
  const smooth = reduce ? null : (() => {
    let target = scrollY;
    let current = scrollY;
    let running = false;
    const limit = () => Math.max(0, document.documentElement.scrollHeight - innerHeight);
    const to = y => { current = scrollY; target = clamp(y, 0, limit()); running = true; };

    addEventListener('wheel', e => {
      if (e.ctrlKey || e.metaKey || e.defaultPrevented) return;
      if (Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
      e.preventDefault();
      let d = e.deltaY;
      if (e.deltaMode === 1) d *= 34;
      else if (e.deltaMode === 2) d *= innerHeight;
      if (!running) target = current = scrollY;
      target = clamp(target + d, 0, limit());
      running = true;
    }, { passive: false });
    addEventListener('scroll', () => { if (!running) target = current = scrollY; }, { passive: true });
    for (const type of ['touchstart', 'keydown', 'mousedown']) {
      addEventListener(type, () => { running = false; }, { passive: true });
    }
    document.addEventListener('click', e => {
      const link = e.target.closest && e.target.closest('a[href^="#"]');
      if (!link) return;
      const id = link.getAttribute('href').slice(1);
      const el = id ? document.getElementById(id) : null;
      if (id && !el) return;
      e.preventDefault();
      to(!el || id === 'top' ? 0 : el.getBoundingClientRect().top + scrollY);
    });

    return {
      step(dt) {
        if (!running) return;
        current += (target - current) * (1 - Math.exp(-dt * 9));
        if (Math.abs(target - current) < 0.5) { current = target; running = false; }
        scrollTo(0, current);
      },
    };
  })();

  /* ── One loop ── */
  let lastT = performance.now();
  let lastY = scrollY;
  let velocity = 0;
  function frame(now) {
    const dt = Math.min(0.05, (now - lastT) / 1000) || 0.016;
    lastT = now;
    const t = now / 1000;

    if (smooth) smooth.step(dt);
    const y = scrollY;
    velocity += ((y - lastY) / dt - velocity) * Math.min(1, dt * 8);
    lastY = y;

    updateScenes(dt);
    updateVolatile();
    updateZero();
    updateChrome();
    for (const task of frameTasks) task(t, dt);

    if (!reduce) {
      for (const m of marquees) {
        if (!m.half) continue;
        m.x -= (m.speed + Math.abs(velocity) * 0.22) * dt * (velocity < -40 ? -1 : 1);
        m.x = ((m.x % m.half) - m.half) % m.half;
        m.track.style.transform = `translate3d(${m.x}px,0,0)`;
      }
    }
    if (wordmark) wordmark.frame(t, dt, velocity);
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);

  let resizeTimer = 0;
  addEventListener('resize', () => {
    vw = innerWidth;
    vh = innerHeight;
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(() => {
      resizeTasks.forEach(fn => fn());
      scenes.forEach(s => { s.cur = -1; });
    }, 120);
  });
})();
