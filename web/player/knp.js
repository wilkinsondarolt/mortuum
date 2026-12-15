// A Klik & Play runtime: plays the frames, objects and events exported by tools/export.py.
//
// Semantics follow Klik & Play / early Click & Create as far as they could be inferred from
// Mortuum's own event lists and from the Anaconda reimplementation of the later runtime:
// 50 logic updates per second, 32 directions (0 = right, counter-clockwise), speeds in
// 1/8 pixel per update, timers in milliseconds.

const TICK_MS = 20;
const TIMER_PER_TICK = 20;   // 50 updates a second, timer counts ms

const ACCELERATORS = [0.0078125, 0.01171875, 0.015625, 0.0234375, 0.03125, 0.0390625,
  0.046875, 0.0625, 0.078125, 0.09375, 0.1875, 0.21875, 0.25, 0.28125, 0.3125, 0.34375, 0.375,
  0.40625, 0.4375, 0.46875, 0.5625, 0.625, 0.6875, 0.75, 0.8125, 0.875, 0.9375, 1.0, 1.0625,
  1.125, 1.25, 1.3125, 1.375, 1.4375, 1.5, 1.5625, 1.625, 1.6875, 1.75, 1.875, 2.0, 2.125,
  2.1875, 2.3125, 2.4375, 2.5, 2.625, 2.6875, 2.8125, 2.875, 3.0, 3.0625, 3.1875, 3.3125, 3.375,
  3.5, 3.625, 3.6875, 3.8125, 3.875, 4.0, 4.375, 4.75, 5.125, 5.625, 6.0, 6.375, 6.75, 7.125,
  7.625, 8.0, 8.75, 9.5, 10.5, 11.25, 12.0, 12.75, 13.5, 14.5, 15.25, 16.0, 25.5625, 19.1953125,
  20.375, 22.390625, 24.0, 25.59765625, 27.1953125, 28.7734375, 30.390625, 32.0, 38.421875,
  45.59375, 52.015625, 58.4375, 64.859375, 71.28125, 77.703125, 84.0, 100.0, 100.0];
const accel = v => v <= 100 ? ACCELERATORS[v] : v;

// Ball bounce table from the Click & Create runtime (via Anaconda): [freeMask * 32 + dir]
const REBOND = [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,
  30,31,30,31,0,1,4,3,2,1,0,31,30,29,28,27,26,25,24,23,22,21,20,24,25,26,27,27,28,28,28,28,29,29,
  24,23,22,21,20,19,18,17,16,15,14,13,12,16,17,18,19,19,20,20,20,20,21,21,22,23,24,25,28,27,26,25,
  0,31,30,29,28,27,26,25,24,23,22,21,20,19,18,17,16,20,21,22,22,23,24,24,24,24,25,26,27,28,29,30,
  8,7,6,5,4,8,9,10,11,11,12,12,12,12,13,13,14,15,16,17,20,19,18,17,16,15,14,13,12,11,10,9,0,1,2,
  3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,16,15,14,13,12,
  11,10,9,8,12,13,14,15,15,16,16,16,16,17,17,18,19,20,21,24,23,22,21,20,19,18,17,16,17,18,19,20,
  21,22,23,24,23,22,21,20,19,18,17,16,17,18,19,20,21,22,23,24,23,22,21,20,19,18,17,3,3,4,4,4,4,5,
  5,6,7,8,9,12,11,10,9,8,7,6,5,4,3,2,1,0,31,30,29,28,0,1,2,0,0,1,1,2,3,4,5,8,7,6,5,4,3,2,1,0,31,
  30,29,28,27,26,25,24,28,29,30,31,31,0,0,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,
  21,22,23,24,25,26,27,28,29,30,31,0,31,30,29,28,27,26,25,24,25,26,27,28,29,30,31,0,31,30,29,28,
  27,25,25,24,25,26,27,28,29,30,31,0,4,5,6,7,7,8,8,8,8,9,9,10,11,12,13,16,15,14,13,12,11,10,9,8,7,
  6,5,4,3,2,1,0,1,2,3,4,5,6,7,8,7,6,5,4,3,2,1,0,1,2,3,4,5,6,7,8,7,6,5,4,3,2,1,16,15,14,13,12,11,
  10,9,8,9,10,11,12,13,14,15,16,15,14,13,12,11,10,9,8,9,10,11,12,13,14,15,0,1,2,3,4,5,6,7,8,9,10,
  11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31];
const BALL_DIR_MASK = [0xfffffffc, 0xfffffffe, 0xffffffff];

const COS = [], SIN = [];
for (let d = 0; d < 32; d++) {
  COS[d] = Math.cos(d * Math.PI / 16);
  SIN[d] = -Math.sin(d * Math.PI / 16);   // screen y grows downwards
}

const VK = { ArrowLeft: 0x25, ArrowUp: 0x26, ArrowRight: 0x27, ArrowDown: 0x28, Space: 0x20,
  Enter: 0x0d, Escape: 0x1b, ShiftLeft: 0x10, ShiftRight: 0x10, ControlLeft: 0x11,
  ControlRight: 0x11, AltLeft: 0x12, AltRight: 0x12, F1: 0x70, Tab: 0x09, Backspace: 0x08 };
function vkFromEvent(e) {
  if (VK[e.code] !== undefined) return VK[e.code];
  if (/^Key[A-Z]$/.test(e.code)) return e.code.charCodeAt(3);
  if (/^Digit\d$/.test(e.code)) return e.code.charCodeAt(5);
  if (/^Numpad\d$/.test(e.code)) return 0x60 + +e.code[6];
  return null;
}

const rand = n => n > 0 ? Math.floor(Math.random() * n) : 0;
const idiv = (a, b) => b === 0 ? 0 : Math.trunc(a / b);

function compare(op, a, b) {
  switch (op) {
    case 0: return a === b;
    case 1: return a !== b;
    case 2: return a <= b;
    case 3: return a < b;
    case 4: return a >= b;
    case 5: return a > b;
  }
  return false;
}

function dirFromMask(mask, current = 0) {
  const dirs = [];
  for (let d = 0; d < 32; d++) if (mask & (1 << d)) dirs.push(d);
  if (!dirs.length) return current;
  return dirs[rand(dirs.length)];
}

function dirTo(x0, y0, x1, y1) {
  const a = Math.atan2(-(y1 - y0), x1 - x0);
  return ((Math.round(a / (Math.PI / 16)) % 32) + 32) % 32;
}

function colorref(c) {
  return `rgb(${c & 255},${(c >> 8) & 255},${(c >> 16) & 255})`;
}

// --- instances -----------------------------------------------------------------------------

class Instance {
  constructor(rt, def, x, y, order) {
    this.rt = rt;
    this.def = def;
    this.oi = def.index;
    this.type = def.type;
    this.x = x; this.y = y;
    this.order = order;
    this.visible = true;
    this.dead = false;
    this.dir = 0;
    this.speed = 0;
    this.values = [0, 0, 0];   // KNP's three per-object values (A, B, C)
    this.anim = 0; this.animFrame = 0; this.animCounter = 0; this.forcedAnim = -1;
    this.repeatsLeft = 0; this.animDone = false; this.finishedAnim = -1;
    this.bouncing = false; this.reversing = false; this.oldSpeed = 0; this.lastBounce = -1;
    this.rotationCounter = 0;
    this.paragraph = 0; this.color = null;
    this.counter = 0;
    this.mv = def.movement || { type: 0 };
    if (this.type === 'counter') this.counter = def.counter.value;
    if (this.type === 'active') this.initMovement();
  }

  initMovement() {
    const m = this.mv;
    this.maxSpeed = m.speed || 0;
    if (m.type === 4) {            // ball
      this.dir = dirFromMask(m.dirs);
      this.oldSpeed = m.speed;
      if (m.moveAtStart) this.speed = m.speed;
      this.decel = m.deceleration ? accel(m.deceleration) : 0;
    } else if (m.type === 2) {     // race car
      this.dir = dirFromMask(m.dirs);
      this.accel = accel(m.accel); this.decel = accel(m.decel);
    } else if (m.type === 3) {     // eight directions
      this.dir = dirFromMask(m.dirs0);
    } else if (m.type === 5) {     // path
      this.path = parsePath(m.raw);
      this.pathStep = 0; this.pathDone = 0;
      this.pathOrigin = null;
      if (m.moveAtStart) this.speed = this.path.minSpeed;
    }
    this.chooseAnim();
  }

  // --- animation ---
  animDirs(a) { return this.def.animations ? this.def.animations[a] : null; }

  autoAnim() {
    const has = a => this.animDirs(a) && Object.keys(this.animDirs(a)).length;
    if (this.speed > 0 && has(1)) return 1;
    if (has(0)) return 0;
    if (has(1)) return 1;
    const keys = Object.keys(this.def.animations || {});
    return keys.length ? +keys[0] : 0;
  }

  chooseAnim() {
    const a = this.forcedAnim >= 0 && this.animDirs(this.forcedAnim) ? this.forcedAnim : this.autoAnim();
    if (a !== this.anim) {
      this.anim = a; this.animFrame = 0; this.animCounter = 0; this.animDone = false;
      const d = this.dirEntry();
      this.repeatsLeft = d ? d.repeat : 0;
    }
  }

  dirEntry() {
    const dirs = this.animDirs(this.anim);
    if (!dirs) return null;
    if (dirs[this.dir]) return dirs[this.dir];
    let best = null, bd = 99;
    for (const k of Object.keys(dirs)) {
      const d = Math.min((+k - this.dir + 32) % 32, (this.dir - +k + 32) % 32);
      if (d < bd || (d === bd && +k > this.dir)) { bd = d; best = dirs[k]; }
    }
    return best;
  }

  imageId() {
    if (this.type === 'active') {
      const d = this.dirEntry();
      if (!d || !d.frames.length) return null;
      return d.frames[Math.min(this.animFrame, d.frames.length - 1)];
    }
    if (this.type === 'counter' && this.def.counter.display === 4) {
      const c = this.def.counter, f = c.frames;
      const i = Math.max(0, Math.min(f.length - 1, Math.round((this.counter - c.min) * (f.length - 1) / Math.max(1, c.max - c.min))));
      return f[i];
    }
    return null;
  }

  updateAnim() {
    this.finishedAnim = -1;
    this.chooseAnim();
    const d = this.dirEntry();
    if (!d || this.animDone || d.frames.length <= 1 && d.repeat === 0) return;
    const sp = Math.min(100, Math.max(0, this.speed));
    const rate = d.minSpeed + (d.maxSpeed - d.minSpeed) * sp / 100;
    this.animCounter += rate;
    while (this.animCounter >= 100) {
      this.animCounter -= 100;
      this.animFrame++;
      if (this.animFrame >= d.frames.length) {
        if (d.repeat === 0) { this.animFrame = Math.min(d.backTo, d.frames.length - 1); continue; }
        this.repeatsLeft--;
        if (this.repeatsLeft > 0) { this.animFrame = Math.min(d.backTo, d.frames.length - 1); continue; }
        this.animFrame = d.frames.length - 1;
        this.animDone = true;
        this.finishedAnim = this.anim;
        if (this.forcedAnim === this.anim) this.forcedAnim = -1;
        break;
      }
    }
  }

  forceAnim(a) {
    this.forcedAnim = a;
    this.anim = -1;
    this.chooseAnim();
  }

  // --- geometry ---
  bbox() {
    const id = this.imageId();
    if (!id) return null;
    const im = this.rt.assets.image(id);
    const x1 = Math.round(this.x - im.hx), y1 = Math.round(this.y - im.hy);
    return { id, im, x1, y1, x2: x1 + im.w, y2: y1 + im.h };
  }

  actionPoint() {
    const id = this.imageId();
    if (!id) return { x: this.x, y: this.y };
    const im = this.rt.assets.image(id);
    return { x: this.x - im.hx + im.ax, y: this.y - im.hy + im.ay };
  }

  setDir(d) {
    this.dir = ((Math.round(d) % 32) + 32) % 32;
  }

  setSpeed(s) {
    this.speed = Math.max(0, Math.min(100, Math.round(s)));
  }
}

function parsePath(hex) {
  const b = new Uint8Array(hex.match(/../g).map(h => parseInt(h, 16)));
  const dv = new DataView(b.buffer);
  const n = dv.getUint16(4, true);
  const p = { minSpeed: dv.getUint16(6, true), maxSpeed: dv.getUint16(8, true),
    loop: b[10], reposition: b[11], reverse: b[12], steps: [] };
  for (let i = 0; i < n && 14 + i * 14 + 14 <= b.length; i++) {
    const o = 14 + i * 14;
    p.steps.push({ speed: b[o], dir: b[o + 1], dx: dv.getInt16(o + 2, true),
      dy: dv.getInt16(o + 4, true), length: dv.getUint16(o + 10, true), pause: dv.getUint16(o + 12, true) });
  }
  return p;
}

// --- runtime ---------------------------------------------------------------------------------

export class Runtime {
  constructor(assets, canvas) {
    this.assets = assets;
    this.game = assets.game;
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
    this.keysDown = new Set();
    this.keysPressed = new Set();
    this.mouse = { x: 0, y: 0, clicked: 0, down: 0 };
    // four players, each with a score and lives; Mortuum keeps the level number and
    // other state in the spare players
    this.scores = [0, 0, 0, 0];
    this.livesOf = [3, 3, 3, 3];
    this.controlsIgnored = false;
    this.paused = false;
    this.pendingFrame = null;
    this.onFrameChange = null;
    this.onEnd = null;
    this.ended = false;
    this.debug = false;
    this.installInput();
  }

  installInput() {
    window.addEventListener('keydown', e => {
      const vk = vkFromEvent(e);
      if (vk === null) return;
      if (!this.keysDown.has(vk)) this.keysPressed.add(vk);
      this.keysDown.add(vk);
      if (!(e.metaKey || e.ctrlKey)) e.preventDefault();
      if (vk === 0x12) { this.paused = !this.paused; }   // Alt pauses, as in the original
    });
    window.addEventListener('keyup', e => {
      const vk = vkFromEvent(e);
      if (vk !== null) this.keysDown.delete(vk);
    });
    // a key released in another window never reports it
    window.addEventListener('blur', () => this.keysDown.clear());
    const pos = e => {
      const r = this.canvas.getBoundingClientRect();
      this.mouse.x = Math.round((e.clientX - r.left) * this.canvas.width / r.width);
      this.mouse.y = Math.round((e.clientY - r.top) * this.canvas.height / r.height);
    };
    this.canvas.addEventListener('mousemove', pos);
    this.canvas.addEventListener('mousedown', e => { pos(e); this.mouse.clicked |= 1 << e.button; });
  }

  // --- frames ---
  startFrame(index) {
    const fr = this.game.frames[index];
    this.frameIndex = index;
    this.frame = fr;
    this.ended = false;
    this.assets.stopLoops();
    this.timer = 0;
    this.loop = 0;
    this.order = 0;
    this.instances = [];
    this.groupState = fr.events.map(() => ({ lastTrue: false, restrictUntil: -1 }));
    this.condState = new Map();
    this.controlsIgnored = false;
    for (const inst of fr.instances) {
      const placed = (parseInt(inst.extra.slice(28, 32), 16)) === 0xffff;
      if (!placed) continue;
      const def = fr.objects[inst.def];
      if (!def || def.type === 'deleted') continue;
      const o = this.create(def, inst.x, inst.y);
      o.inst = inst;
      if (inst.type & 0x800) o.visible = false;
      if (def.type === 'text' || (def.type === 'counter' && def.counter.display === 2)) {
        const ex = hexBytes(inst.extra);
        o.color1 = ex.getUint32(0, true); o.color2 = ex.getUint32(4, true);
        o.w = ex.getUint16(10, true); o.h = ex.getUint16(12, true);
      }
    }
    this.buildObstacles();
    if (this.onFrameChange) this.onFrameChange(index, fr);
  }

  create(def, x, y) {
    const o = new Instance(this, def, x, y, this.order++);
    o.bornLoop = this.loop;
    this.instances.push(o);
    return o;
  }

  buildObstacles() {
    const W = this.frame.width, H = this.frame.height;
    const c = document.createElement('canvas');
    c.width = W; c.height = H;
    const cx = c.getContext('2d', { willReadFrequently: true });
    for (const o of this.instances) {
      if (!o.def.obstacle || (o.type !== 'backdrop' && o.type !== 'quick_backdrop')) continue;
      this.drawBackdrop(cx, o);
    }
    const d = cx.getImageData(0, 0, W, H).data;
    this.obstacle = new Uint8Array(W * H);
    for (let i = 0; i < W * H; i++) this.obstacle[i] = d[i * 4 + 3] > 0 ? 1 : 0;
  }

  // --- main loop ---
  run() {
    let last = performance.now(), acc = 0;
    const step = now => {
      acc += Math.min(250, now - last);
      last = now;
      while (acc >= TICK_MS) {
        if (!this.paused && !this.ended) this.tick();
        acc -= TICK_MS;
      }
      this.render();
      requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  }

  tick() {
    this.loop++;
    this.timer += TIMER_PER_TICK;
    for (const o of this.instances) if (!o.dead) this.move(o);
    for (const o of this.instances) if (!o.dead && o.type === 'active') o.updateAnim();
    this.runEvents();
    this.instances = this.instances.filter(o => !o.dead);
    this.keysPressed.clear();
    this.mouse.clicked = 0;
    if (this.pendingFrame !== null) {
      const f = this.pendingFrame;
      this.pendingFrame = null;
      if (f < 0) {
        this.ended = true;
        this.assets.stopLoops();
        if (this.onEnd) this.onEnd();
        return;
      }
      this.startFrame(f);
    }
  }

  // --- movement ---
  move(o) {
    if (o.type !== 'active') return;
    const m = o.mv;
    if (m.type === 4 || m.type === 3 && m.player !== 1 || m.type === 0 && o.speed > 0) {
      // ball, or a non-player 8-direction object: straight line at current speed
      if (o.speed > 0) {
        const px = o.speed / 8;
        o.x += COS[o.dir] * px; o.y += SIN[o.dir] * px;
        if (m.type === 4 && o.decel) {
          o.speed = Math.max(0, o.speed - o.decel);
          if (o.speed === 0) o.stoppedNow = true;
        }
      }
    } else if (m.type === 2) {
      this.moveRace(o);
    } else if (m.type === 3) {
      this.moveEight(o);
    } else if (m.type === 5) {
      this.movePath(o);
    }
  }

  controls() {
    const k = this.keysDown;
    if (this.controlsIgnored) return { up: false, down: false, left: false, right: false };
    return { up: k.has(0x26), down: k.has(0x28), left: k.has(0x25), right: k.has(0x27) };
  }

  moveRace(o) {
    const m = o.mv;
    let { up, down, left, right } = m.player === 1 ? this.controls() : {};
    if (up && down) up = down = false;
    if (left && right) left = right = false;
    let acc = 0;
    if (o.reversing) { if (up) acc = 1; if (down) acc = 2; } else { if (up) acc = 2; if (down) acc = 1; }
    if (acc === 1 || o.bouncing) {
      if (!o.bouncing && m.f16 && o.speed === 0 && !o.lastUpDown) {
        o.reversing = !o.reversing;
        o.speed = Math.min(o.maxSpeed, o.speed + o.accel);
      } else {
        o.speed = Math.max(0, o.speed - o.decel);
      }
    } else if (acc === 2) {
      o.speed = Math.min(o.maxSpeed, o.speed + o.accel);
    }
    const add = right ? -1 : left ? 1 : 0;
    if (add) {
      o.rotationCounter += m.rotation;
      while (o.rotationCounter > 100) { o.rotationCounter -= 100; o.setDir(o.dir + add); }
    }
    if (o.speed > 0) {
      let cx = COS[o.dir], cy = SIN[o.dir];
      if (o.bouncing || o.reversing) { cx = -cx; cy = -cy; }
      const px = o.speed / 8;
      o.x += cx * px; o.y += cy * px;
    }
    if (o.speed === 0 && o.bouncing) o.bouncing = false;
    o.lastUpDown = up || down;
  }

  moveEight(o) {
    const { up, down, left, right } = this.controls();
    let d = null;
    if (right && !left) d = up ? 4 : down ? 28 : 0;
    else if (left && !right) d = up ? 12 : down ? 20 : 16;
    else if (up && !down) d = 8;
    else if (down && !up) d = 24;
    if (d === null || o.bouncing) o.speed = Math.max(0, o.speed - accel(o.mv.decel || 0));
    else { o.speed = Math.min(o.mv.speed2 || 50, o.speed + accel(o.mv.accel || 0)); o.setDir(d); }
    if (o.speed > 0) {
      const px = o.speed / 8, s = o.bouncing ? -1 : 1;
      o.x += s * COS[o.dir] * px; o.y += s * SIN[o.dir] * px;
    }
    if (o.speed === 0) o.bouncing = false;
  }

  movePath(o) {
    const p = o.path;
    if (!p || !p.steps.length || o.speed === 0) return;
    if (o.pathPause > 0) { o.pathPause -= TIMER_PER_TICK; return; }
    if (!o.pathOrigin) o.pathOrigin = { x: o.x, y: o.y };
    let dist = o.speed / 8;
    while (dist > 0) {
      const st = p.steps[o.pathStep];
      const len = Math.max(1, st.length || Math.hypot(st.dx, st.dy));
      o.setDir(st.dir);
      const d = Math.min(dist, len - o.pathDone);
      o.x += st.dx / len * d; o.y += st.dy / len * d;
      o.pathDone += d; dist -= d;
      if (o.pathDone < len - 1e-6) continue;
      o.pathDone = 0;
      if (st.pause > 0) { o.pathPause = st.pause * 10; dist = 0; }   // hundredths of a second
      if (++o.pathStep < p.steps.length) continue;
      o.pathStep = 0;
      if (p.loop && p.reposition) { o.x = o.pathOrigin.x; o.y = o.pathOrigin.y; }
      if (!p.loop) { o.speed = 0; return; }
    }
  }

  bounce(o) {
    if (o.lastBounce === this.loop) return;
    o.lastBounce = this.loop;
    const m = o.mv;
    if (m.type === 2 || m.type === 3) { o.bouncing = true; return; }
    if (m.type !== 4 && o.speed === 0) return;
    const ox = o.x, oy = o.y;
    const free = (x, y) => { o.x = x; o.y = y; const r = !this.overlapsObstacle(o) && !this.leaving(o, 15); o.x = ox; o.y = oy; return r; };
    let r = 0;
    if (free(ox - 8, oy - 8)) r |= 1;
    if (free(ox + 8, oy - 8)) r |= 2;
    if (free(ox + 8, oy + 8)) r |= 4;
    if (free(ox - 8, oy + 8)) r |= 8;
    const angles = m.angles ?? 2;
    let v = REBOND[r * 32 + o.dir] & BALL_DIR_MASK[Math.min(2, angles)];
    const freeDir = d => free(ox + COS[d] * 8, oy + SIN[d] * 8);
    if (!freeDir(v)) {
      const step = [4, 4, 4][angles] || 4;
      let a = step, found = false;
      while (a <= 16) {
        if (freeDir((v - a + 32) % 32)) { v = (v - a + 32) % 32; found = true; break; }
        if (freeDir((v + a) % 32)) { v = (v + a) % 32; found = true; break; }
        a += step;
      }
      if (!found) v = rand(32) & BALL_DIR_MASK[Math.min(2, angles)];
    }
    if (m.randomizer && rand(100) < m.randomizer) v = (v + rand(3) - 1 + 32) % 32;
    o.setDir(v);
  }

  // --- collision ---
  overlapsObstacle(o) {
    const b = o.bbox();
    if (!b) return false;
    const W = this.frame.width, H = this.frame.height;
    const mask = this.assets.mask(b.id);
    const x0 = Math.max(0, b.x1), y0 = Math.max(0, b.y1), x1 = Math.min(W, b.x2), y1 = Math.min(H, b.y2);
    for (let y = y0; y < y1; y++) {
      const row = y * W, mrow = (y - b.y1) * b.im.w - b.x1;
      for (let x = x0; x < x1; x++) if (this.obstacle[row + x] && mask[mrow + x]) return true;
    }
    return false;
  }

  // As in Klik & Play, an object made by this loop's events cannot collide until it has moved and
  // been drawn once. Mortuum depends on it: a 'sword hit' made when the blade touches a crossbowman
  // or a magician must live one loop, so the events that add up the blow's damage see it.
  collide(a, b) {
    if (a === b || a.dead || b.dead) return false;
    if (a.bornLoop === this.loop || b.bornLoop === this.loop) return false;
    const A = a.bbox(), B = b.bbox();
    if (!A || !B) return false;
    const x0 = Math.max(A.x1, B.x1), y0 = Math.max(A.y1, B.y1);
    const x1 = Math.min(A.x2, B.x2), y1 = Math.min(A.y2, B.y2);
    if (x0 >= x1 || y0 >= y1) return false;
    const ma = this.assets.mask(A.id), mb = this.assets.mask(B.id);
    for (let y = y0; y < y1; y++) {
      const ra = (y - A.y1) * A.im.w - A.x1, rb = (y - B.y1) * B.im.w - B.x1;
      for (let x = x0; x < x1; x++) if (ma[ra + x] && mb[rb + x]) return true;
    }
    return false;
  }

  // Which playfield borders does the object cross? 1 left, 2 right, 4 top, 8 bottom.
  borders(o) {
    const b = o.bbox();
    if (!b) return 0;
    const W = this.frame.width, H = this.frame.height;
    let r = 0;
    if (b.x1 < 0) r |= 1;
    if (b.x2 > W) r |= 2;
    if (b.y1 < 0) r |= 4;
    if (b.y2 > H) r |= 8;
    return r;
  }

  leaving(o, mask) { return (this.borders(o) & mask) !== 0; }

  outside(o) {
    const b = o.bbox();
    if (!b) return false;
    return b.x2 <= 0 || b.y2 <= 0 || b.x1 >= this.frame.width || b.y1 >= this.frame.height;
  }

  // --- events ---
  all(oi) { return this.instances.filter(o => o.oi === oi && !o.dead); }

  runEvents() {
    const evs = this.frame.events;
    for (let gi = 0; gi < evs.length; gi++) {
      const g = evs[gi];
      const gs = this.groupState[gi];
      const sel = new Map();
      let ok = true, notAlways = false, restrict = false;
      for (const c of g.conditions) {
        if (c.type === -1 && c.num === -7) { notAlways = true; continue; }
        if (c.type === -1 && c.num === -4) { restrict = c; continue; }
        if (!this.condition(c, sel, gs)) { ok = false; break; }
      }
      const wasTrue = gs.lastTrue;
      gs.lastTrue = ok;
      if (!ok) continue;
      if (notAlways && wasTrue) continue;
      if (restrict) {
        if (this.timer < gs.restrictUntil) continue;
        gs.restrictUntil = this.timer + restrict.params[0].value;
      }
      for (const a of g.actions) this.action(a, sel);
    }
  }

  // Current selection for an object; `null` means "every instance".
  pick(sel, oi) { return sel.has(oi) ? sel.get(oi) : this.all(oi); }

  filter(sel, oi, pred, neg) {
    const list = this.pick(sel, oi).filter(o => neg ? !pred(o) : pred(o));
    sel.set(oi, list);
    return list.length > 0;
  }

  condition(c, sel, gs) {
    const neg = !!(c.flags2 & 1);
    const P = c.params;
    const t = c.type, n = c.num;
    const res = v => neg ? !v : v;
    switch (t) {
      case -1:
        if (n === -1) return res(true);
        if (n === -2) return res(false);
        if (n === -3) return res(compare(P[1].comparison, this.expr(P[0].expr, sel), this.expr(P[1].expr, sel)));
        if (n === -6) { const k = 'once' + c.id; if (this.condState.get(k)) return res(false); this.condState.set(k, 1); return res(true); }
        return res(true);
      case -4: {
        const v = P[0] && P[0].value;
        if (n === -1) return res(this.timer > v);
        if (n === -2) return res(this.timer < v);
        if (n === -3) return res(this.timer >= v && this.timer - TIMER_PER_TICK < v);
        if (n === -4) {
          const k = 'every' + c.id;
          let next = this.condState.get(k);
          if (next === undefined) { next = v; this.condState.set(k, next); }
          if (this.timer >= next) { this.condState.set(k, next + Math.max(v, TIMER_PER_TICK)); return res(true); }
          return res(false);
        }
        return res(false);
      }
      case -6:
        if (n === -1) return res(this.keysPressed.has(P[0].value));
        if (n === -2) return res(this.keysDown.has(P[0].value));
        if (n === -5) return res(this.mouse.clicked !== 0);
        if (n === -6) {
          const z = P[1] || P[0];
          return res(this.mouse.clicked !== 0 && this.mouse.x >= z.x1 && this.mouse.x <= z.x2 && this.mouse.y >= z.y1 && this.mouse.y <= z.y2);
        }
        return res(false);
      case -7:
        if (n === -3) return res(compare(P[0].comparison, this.livesOf[c.oi & 3], this.expr(P[0].expr, sel)));
        return res(false);
      case 7:
        if (n === -1) {
          const want = this.expr(P[0].expr, sel);
          return this.filter(sel, c.oi, o => compare(P[0].comparison, o.counter, want), neg);
        }
        return res(false);
      case 3: case 5:
        return res(false);
    }
    // active objects
    const oi = c.oi;
    const cmpEach = getter => this.filter(sel, oi, o => compare(P[0].comparison, getter(o), this.exprFor(P[0].expr, sel, o)), neg);
    switch (n) {
      case -2: return res(compare(P[0].comparison, this.all(oi).length, this.expr(P[0].expr, sel)));
      case -3: return res(this.all(oi).length === 0);
      case -6: return this.filter(sel, oi, o => o.bouncing, neg);
      case -7: return this.filter(sel, oi, o => o.speed === 0, neg);
      case -10: return this.filter(sel, oi, o => this.outside(o), neg);
      case -11: return this.filter(sel, oi, o => {
        const now = this.borders(o) & P[0].value, k = o.enterMask || 0;
        o.enterMask = now;
        return k && !now;
      }, neg);
      case -12: return this.filter(sel, oi, o => this.leaving(o, P[0].value), neg);
      case -13: return this.filter(sel, oi, o => o.finishedAnim === P[0].value, neg);
      case -14: return this.filter(sel, oi, o => o.anim === P[0].value, neg);
      case -15: {
        const list = this.pick(sel, oi);
        if (!list.length) return false;
        sel.set(oi, [list[rand(list.length)]]);
        return true;
      }
      case -17: return this.filter(sel, oi, o => this.overlapsObstacle(o), neg);
      case -18: {
        const other = P[0].oi;
        const as = this.pick(sel, oi);
        const bs = other === oi ? as : this.pick(sel, other);
        const hitA = new Set(), hitB = new Set();
        for (const a of as) for (const b of bs) if (this.collide(a, b)) { hitA.add(a); hitB.add(b); }
        if (neg) return res(hitA.size === 0);
        if (!hitA.size) return false;
        sel.set(oi, [...hitA]);
        if (other !== oi) sel.set(other, [...hitB]);
        return true;
      }
      case -19: return cmpEach(o => o.values[0]);
      case -20: return cmpEach(o => o.speed);
      case -21: return cmpEach(o => Math.round(o.y));
      case -22: return cmpEach(o => Math.round(o.x));
      case -25: return cmpEach(o => o.values[1]);
      case -26: return cmpEach(o => o.values[2]);
      case -27: {
        const z = P[0];
        const inZone = this.pick(sel, oi).filter(o => o.x >= z.x1 && o.x <= z.x2 && o.y >= z.y1 && o.y <= z.y2);
        const ok = compare(P[1].comparison, inZone.length, this.expr(P[1].expr, sel));
        if (ok) sel.set(oi, inZone);
        return res(ok);
      }
      case -32: return cmpEach(o => o.animFrame);
    }
    if (this.debug) console.warn('unknown condition', t, n);
    return res(false);
  }

  // --- expressions ---
  expr(tokens, sel, self = null) { return this.exprFor(tokens, sel, self); }

  exprFor(tokens, sel, self) {
    // operands and operators alternate; * / mod bind tighter than + -
    const vals = [], ops = [];
    const prec = op => (op === 6 || op === 8 || op === 10) ? 2 : 1;
    const apply = () => {
      const b = vals.pop(), a = vals.pop(), op = ops.pop();
      vals.push(op === 2 ? a + b : op === 4 ? a - b : op === 6 ? a * b : op === 8 ? idiv(a, b) : op === 10 ? (b ? a % b : 0) : a);
    };
    for (const t of tokens) {
      if (t.op !== undefined) {
        while (ops.length && prec(ops[ops.length - 1]) >= prec(t.op)) apply();
        ops.push(t.op);
      } else vals.push(this.operand(t, sel, self));
    }
    while (ops.length) apply();
    return vals.length ? vals[0] : 0;
  }

  operand(t, sel, self) {
    if (t.sys !== undefined) return t.sys === 1 ? rand(t.value) : t.value;
    switch (t.obj_type) {
      case -4: return this.timer;
      case -6: return t.num === 0 ? this.mouse.x : this.mouse.y;
      case -7: return t.num === 0 ? this.scores[t.oi & 3] : this.livesOf[t.oi & 3];
    }
    let o = self && self.oi === t.oi ? self : null;
    if (!o) { const l = this.pick(sel, t.oi); o = l[0]; }
    if (!o) return 0;
    if (t.obj_type === 7) return o.counter;
    switch (t.num) {
      case 0: return Math.round(o.x);
      case 1: return Math.round(o.y);
      case 3: return Math.round(o.speed);
      case 6: return this.all(t.oi).length;
      case 7: return o.values[0];
      case 10: return o.dir;
      case 11: return o.values[1];
      case 12: return o.values[2];
    }
    if (this.debug) console.warn('unknown expression', t.obj_type, t.num);
    return 0;
  }

  position(p, sel, self) {
    // POSITION parameter: absolute, or relative to the (first selected) parent object
    if (p.parent >= 0) {
      const par = self && self.oi === p.parent ? self : this.pick(sel, p.parent)[0];
      if (par) return { x: par.x + p.x, y: par.y + p.y, parent: par };
    }
    return { x: p.x, y: p.y, parent: null };
  }

  // --- actions ---
  action(a, sel) {
    const P = a.params;
    switch (a.type) {
      case -1: return;
      case -2: {
        const s = P[0];
        // by handle: some events carry the stale name of a sample that was since replaced
        if (a.num === 0) this.assets.play(s.handle);
        else if (a.num === 4) this.assets.play(s.handle, { loop: true, times: this.expr(P[1].expr, sel) });
        return;
      }
      case -3:   // the first jump wins; the rest of the event list still runs before it happens
        if (this.pendingFrame !== null) return;
        if (a.num === 0) this.pendingFrame = this.frameIndex + 1 < this.game.frames.length ? this.frameIndex + 1 : 0;
        else if (a.num === 2) this.pendingFrame = this.game.frameHandles[P[0].value] ?? P[0].value;
        else if (a.num === 4) this.pendingFrame = -1;
        return;
      case -5: if (a.num === 0) this.createAction(P[0], sel); return;
      case -7: {
        const v = () => this.expr(P[0].expr, sel);
        const p = a.oi & 3;
        switch (a.num) {
          case 0: this.scores[p] = v(); break;
          case 1: this.livesOf[p] = v(); break;
          case 2: if (p === 0) this.controlsIgnored = true; break;
          case 3: if (p === 0) this.controlsIgnored = false; break;
          case 4: this.scores[p] += v(); break;
          case 5: this.livesOf[p] += v(); break;
          case 6: this.scores[p] -= v(); break;
          case 7: this.livesOf[p] -= v(); break;
        }
        return;
      }
    }
    const targets = this.pick(sel, a.oi);
    if (a.type === 7) {
      for (const o of targets) {
        const v = this.exprFor(P[0].expr, sel, o);
        const c = o.def.counter;
        if (a.num === 0) o.counter = v; else if (a.num === 1) o.counter += v; else if (a.num === 2) o.counter -= v;
        o.counter = Math.max(c.min, Math.min(c.max, o.counter));
      }
      return;
    }
    if (a.type === 3) {
      for (const o of targets) {
        if (a.num === 0) o.visible = false;
        else if (a.num === 1) { const p = this.position(P[0].position, sel, o); o.x = p.x; o.y = p.y; o.visible = true; }
        else if (a.num === 3) o.color = P[0].value;
        else if (a.num === 4) o.paragraph = P[0].value;
      }
      return;
    }
    if (a.type !== 2) return;
    for (const o of [...targets]) this.activeAction(a, o, sel);
  }

  activeAction(a, o, sel) {
    const P = a.params;
    const ev = () => this.exprFor(P[0].expr, sel, o);
    switch (a.num) {
      case 2:   // set direction: mask of possible directions, or a number
        if (P[0].code === 29) o.setDir(dirFromMask(P[0].value, o.dir));
        else o.setDir(ev());
        break;
      case 3: { const p = this.position(P[0].position, sel, o); o.x = p.x; o.y = p.y; break; }
      case 4: o.x = ev(); break;
      case 5: o.y = ev(); break;
      case 6: if (o.speed > 0) o.oldSpeed = o.speed; o.speed = 0; break;
      case 7: o.speed = o.oldSpeed || o.maxSpeed; break;
      case 8: o.setSpeed(ev()); break;
      case 10: o.setDir(o.dir + 16); break;       // reverse
      case 11: this.bounce(o); break;
      case 18: o.forceAnim(P[0].value); break;
      case 24: o.dead = true; break;
      case 25: { const p = this.position(P[0].position, sel, o); o.setDir(dirTo(o.x, o.y, p.x, p.y)); break; }
      case 26: this.shoot(o, P[0], sel, null); break;
      case 44: this.shoot(o, P[0], sel, P[1]); break;
      case 27: o.values[0] = ev(); break;
      case 28: o.values[0] += ev(); break;
      case 29: o.values[0] -= ev(); break;
      case 37: o.values[1] = ev(); break;
      case 38: o.values[1] += ev(); break;
      case 39: o.values[1] -= ev(); break;
      case 40: o.values[2] = ev(); break;
      case 41: o.values[2] += ev(); break;
      case 42: o.values[2] -= ev(); break;
      default:
        if (this.debug) console.warn('unknown action', a.type, a.num);
    }
  }

  createAction(p, sel) {
    const def = this.frame.objects[p.oi];
    if (!def || def.type === 'deleted') return;
    const pos = p.position;
    const parents = pos.parent >= 0 ? this.pick(sel, pos.parent) : [null];
    const made = [];
    for (const par of parents.length ? parents : [null]) {
      const x = par ? par.x + pos.x : pos.x, y = par ? par.y + pos.y : pos.y;
      const o = this.create(def, x, y);
      if (par && (pos.flags & 2)) o.setDir(par.dir);
      made.push(o);
      if (!par) break;
    }
    sel.set(def.index, made);
  }

  shoot(o, p, sel, toward) {
    const def = this.frame.objects[p.oi];
    if (!def) return;
    const ap = o.actionPoint();
    const s = this.create(def, ap.x, ap.y);
    s.mv = { type: 4, speed: p.speed, deceleration: 0, angles: 2, dirs: 0 };
    s.decel = 0;
    s.setDir(o.dir);
    if (toward) {
      const t = this.position(toward.position, sel, o);
      s.setDir(dirTo(s.x, s.y, t.x, t.y));
    }
    s.speed = p.speed;
    sel.set(def.index, [s]);
  }

  // --- rendering ---
  drawBackdrop(ctx, o) {
    const d = o.def;
    if (d.type === 'backdrop') {
      this.assets.draw(ctx, d.image, o.x, o.y);
    } else {
      const w = d.w, h = d.h;
      if (d.fill === 1) this.assets.tile(ctx, d.image, o.x, o.y, w, h);
      else if (d.fill === 2) {
        const g = ctx.createLinearGradient(o.x, o.y, o.x, o.y + h);
        g.addColorStop(0, colorref(d.color1)); g.addColorStop(1, colorref(d.color2));
        ctx.fillStyle = g; ctx.fillRect(o.x, o.y, w, h);
      } else {
        ctx.fillStyle = colorref(d.color1); ctx.fillRect(o.x, o.y, w, h);
      }
    }
  }

  render() {
    const ctx = this.ctx;
    if (!this.frame) return;
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, this.canvas.width, this.canvas.height);
    const list = this.instances.filter(o => o.visible && !o.dead);
    for (const o of list) if (o.type === 'backdrop' || o.type === 'quick_backdrop') this.drawBackdrop(ctx, o);
    for (const o of list) {
      if (o.type === 'active') {
        const id = o.imageId();
        if (id) this.assets.draw(ctx, id, o.x, o.y);
      } else if (o.type === 'counter') this.drawCounter(ctx, o);
      else if (o.type === 'score') this.drawScore(ctx, o);
      else if (o.type === 'text') this.drawText(ctx, o);
    }
    if (this.paused) {
      ctx.fillStyle = 'rgba(0,0,0,0.5)'; ctx.fillRect(0, 0, this.canvas.width, this.canvas.height);
      ctx.fillStyle = '#ddd'; ctx.font = 'bold 28px "Times New Roman", serif'; ctx.textAlign = 'center';
      ctx.fillText('Paused (Alt)', this.canvas.width / 2, this.canvas.height / 2);
      ctx.textAlign = 'left';
    }
  }

  drawCounter(ctx, o) {
    const c = o.def.counter;
    if (c.display === 4) {
      const id = o.imageId();
      if (id) this.assets.draw(ctx, id, o.x, o.y);
    } else if (c.display === 2) {
      const w = o.w || 10, h = o.h || 50;
      const f = Math.max(0, Math.min(1, (o.counter - c.min) / Math.max(1, c.max - c.min)));
      ctx.fillStyle = colorref(o.color1 ?? c.bar.color);
      ctx.fillRect(o.x, o.y + h * (1 - f), w, h * f);
    } else if (c.display === 1) {
      this.drawDigits(ctx, String(o.counter), c.frames || [], o.x, o.y);
    }
  }

  drawScore(ctx, o) {
    this.drawDigits(ctx, String(this.scores[Math.max(0, o.def.score.player - 1) & 3]), o.def.score.digits, o.x, o.y);
  }

  drawDigits(ctx, s, digits, x, y) {
    // right-aligned at x, as Klik & Play counters are anchored on their right edge
    let cx = x;
    for (let i = s.length - 1; i >= 0; i--) {
      const ch = s[i];
      const id = ch === '-' ? digits[10] : digits[+ch];
      const im = id && this.assets.image(id);
      if (!im) continue;
      cx -= im.w;
      this.assets.draw(ctx, id, cx + im.hx, y - im.h + im.hy);
    }
  }

  drawText(ctx, o) {
    const t = o.def.text;
    const paras = t.paragraphs;
    const para = paras[Math.min(o.paragraph, paras.length - 1)];
    if (!para) return;
    const fh = para.font === 0xffff ? paras[0].font : para.font;
    const font = this.game.fonts[fh] || { face: 'Arial', height: -14, weight: 400 };
    const size = Math.abs(font.height) || 14;
    const face = font.face.includes('Courier') ? '"Courier New", Courier, monospace'
      : font.face.includes('Times') ? '"Times New Roman", Times, serif' : `"${font.face}", Arial, sans-serif`;
    ctx.font = `${font.italic ? 'italic ' : ''}${font.weight >= 700 ? 'bold ' : ''}${size}px ${face}`;
    // Later paragraphs all store the same navy, a default that is never shown: the text keeps its
    // object's colour (paragraph 0's) unless an event set another.
    const own = para === paras[0] || para.color !== 0x800000 ? para.color : paras[0].color;
    ctx.fillStyle = colorref(o.color ?? own);
    ctx.textBaseline = 'alphabetic';
    // t.unk is 5 on every text, yet the original draws them all from their top left corner (the
    // level title starts at its x; the help pages are padded with spaces to line up)
    const w = o.w || o.def.w || 200;
    ctx.textAlign = 'left';
    const lines = wrap(ctx, para.text, w);
    const lh = Math.round(size * 1.15);
    let ty = o.y + ctx.measureText('M').fontBoundingBoxAscent;
    for (const line of lines) {
      ctx.fillText(line, o.x, ty, w);
      ty += lh;
    }
  }
}

function wrap(ctx, text, width) {
  const out = [];
  for (const hard of text.split(/\r?\n/)) {
    // browser fonts run wider than Windows 3.1 ones: squeeze a line that only just overflows
    if (ctx.measureText(hard).width <= width * 1.35) { out.push(hard); continue; }
    let line = '';
    for (const word of hard.split(' ')) {
      const test = line ? line + ' ' + word : word;
      if (ctx.measureText(test).width > width && line) { out.push(line); line = word; } else line = test;
    }
    out.push(line);
  }
  return out;
}

function hexBytes(hex) {
  const b = new Uint8Array(hex.match(/../g).map(h => parseInt(h, 16)));
  return new DataView(b.buffer);
}
