// Mortuum, rewritten by hand.
//
// Same art, sounds and level layouts as the 1995 original (read from ../data/game.json, the
// export of MORT10.GAM), but the rules are plain code instead of Klik & Play events. The
// numbers come from the original event lists in docs/events/: speeds are in 1/8 pixel per
// update, 50 updates a second, 32 directions with 0 pointing right and counting
// counter-clockwise.

import { loadGame } from '../common/assets.js';

const TICK = 20;                     // ms per update
const FIELD = { x1: 0, y1: 0, x2: 695, y2: 600 };   // the arena; the HUD panel is to the right
const SPAWN_ZONE = { x1: 45, y1: 49, x2: 644, y2: 549 };
const START = { x: 350, y: 300 };

const COS = [], SIN = [];
for (let d = 0; d < 32; d++) { COS[d] = Math.cos(d * Math.PI / 16); SIN[d] = -Math.sin(d * Math.PI / 16); }
const ACCEL = [0.0078125, 0.01171875, 0.015625, 0.0234375, 0.03125, 0.0390625, 0.046875, 0.0625,
  0.078125, 0.09375, 0.1875, 0.21875, 0.25, 0.28125, 0.3125, 0.34375, 0.375, 0.40625, 0.4375,
  0.46875, 0.5625, 0.625, 0.6875, 0.75, 0.8125, 0.875, 0.9375, 1.0, 1.0625, 1.125, 1.25, 1.3125,
  1.375, 1.4375, 1.5, 1.5625, 1.625, 1.6875, 1.75, 1.875, 2.0, 2.125, 2.1875, 2.3125, 2.4375,
  2.5, 2.625, 2.6875, 2.8125, 2.875, 3.0];
const accel = v => ACCEL[Math.min(v, ACCEL.length - 1)] ?? 0;

const rand = n => n > 0 ? Math.floor(Math.random() * n) : 0;
const wrap32 = d => ((Math.round(d) % 32) + 32) % 32;
const dirTo = (x0, y0, x1, y1) => wrap32(Math.atan2(-(y1 - y0), x1 - x0) / (Math.PI / 16));
const colorref = c => `rgb(${c & 255},${(c >> 8) & 255},${(c >> 16) & 255})`;
const randomDirFromMask = mask => {
  const ds = [];
  for (let d = 0; d < 32; d++) if (mask & (1 << d)) ds.push(d);
  return ds.length ? ds[rand(ds.length)] : 0;
};
const FOUR_WAYS = 0x01010101, EIGHT_WAYS = 0x11111111;

const WEAPONS = {
  1: { name: 'sword', anim: 0, thrust: 40, swing: 10, crush: 3, inertia: 0 },
  2: { name: 'mace', anim: 12, thrust: 15, swing: 15, crush: 1, inertia: 2 },
  3: { name: 'axe', anim: 13, thrust: 25, swing: 23, crush: 2, inertia: 5 },
  4: { name: 'hammer', anim: 14, thrust: 70, swing: 35, crush: 1, inertia: -1 },   // potion
};
const SPELLS = [
  null,
  { name: 'Dragon', cost: 1 },
  { name: 'Lightning', cost: 11 },
  { name: 'Apocalypse', cost: 40 },
  { name: 'Gate', cost: 90 },
];
// How a wound turns into a knock-back, per enemy, from the original events.
const ENEMIES = {
  spearman: { tough: 60, lethal: 150, stunPer: 10, stunTick: 80, push: 5, score: 100, carnage: 50 },
  crossbowman: { tough: 49, lethal: 120, stunPer: 9, stunTick: 100, push: 5, score: 150, carnage: 75 },
  magician: { tough: 90, lethal: 120, stunPer: 30, stunTick: 250, push: 6, score: 500, carnage: 200 },
};
const RANKS = [[1000000, 'ALMIGHTY LORD OF DEATH'], [750000, 'AVATAR OF DOOM'], [500000, 'DARK LORD'],
  [225000, 'SPECTRE OF DREAD'], [100000, 'RENOWNED SLAUGHTERER'], [50000, 'WALKING NIGHTMARE'],
  [10000, 'HORROR FROM THE GRAVE'], [3000, 'SMALL-TIME SLAYER'], [499, 'UNDEAD WEENIE'], [-1, 'NECROMORON']];

// Spawning grows harder level by level: [troops divisor, wizard random, wizard divisor, nascent range]
const LEVEL_TUNING = [
  null, null,
  [35000, 12, 20000, 21], [35000, 12, 20000, 21], [30000, 12, 20000, 25], [30000, 12, 15000, 25],
  [30000, 12, 15000, 25], [30000, 15, 12000, 20], [30000, 15, 10000, 23], [30000, 15, 12000, 23],
  [30000, 15, 10000, 23], [30000, 15, 10000, 23],
];

// --- sprites ------------------------------------------------------------------------------------

class Sprite {
  constructor(game, def, x, y, kind = def.name) {
    this.game = game;
    this.def = def;
    this.kind = kind;
    this.x = x; this.y = y;
    const mv = def.movement || {};
    this.mv = mv;
    this.dir = mv.dirs ? randomDirFromMask(mv.dirs) : 0;
    this.speed = mv.moveAtStart ? (mv.speed || 0) : 0;
    this.decel = mv.deceleration ? accel(mv.deceleration) : 0;
    this.dead = false;
    this.anim = -1; this.forced = -1; this.frame = 0; this.counter = 0;
    this.done = false; this.finished = -1;
    this.born = game.t;
    this.chooseAnim();
  }

  anims() { return this.def.animations || {}; }
  has(a) { const d = this.anims()[a]; return d && Object.keys(d).length > 0; }

  autoAnim() {
    if (this.speed > 0 && this.has(1)) return 1;
    if (this.has(0)) return 0;
    const keys = Object.keys(this.anims());
    return keys.length ? +keys[0] : 0;
  }

  chooseAnim() {
    const a = this.forced >= 0 && this.has(this.forced) ? this.forced : this.autoAnim();
    if (a !== this.anim) { this.anim = a; this.frame = 0; this.counter = 0; this.done = false; this.repeats = this.entry()?.repeat ?? 0; }
  }

  force(a) { this.forced = a; this.anim = -1; this.chooseAnim(); }
  playing(a) { return this.anim === a && !this.done; }

  entry() {
    const dirs = this.anims()[this.anim];
    if (!dirs) return null;
    if (dirs[this.dir]) return dirs[this.dir];
    let best = null, bd = 99;
    for (const k of Object.keys(dirs)) {
      const d = Math.min((+k - this.dir + 32) % 32, (this.dir - +k + 32) % 32);
      if (d < bd || (d === bd && +k > this.dir)) { bd = d; best = dirs[k]; }
    }
    return best;
  }

  image() {
    const e = this.entry();
    return e && e.frames.length ? e.frames[Math.min(this.frame, e.frames.length - 1)] : null;
  }

  animate() {
    this.finished = -1;
    this.chooseAnim();
    const e = this.entry();
    if (!e || this.done || (e.frames.length <= 1 && e.repeat === 0)) return;
    this.counter += e.minSpeed + (e.maxSpeed - e.minSpeed) * Math.min(100, this.speed) / 100;
    while (this.counter >= 100) {
      this.counter -= 100;
      if (++this.frame < e.frames.length) continue;
      if (e.repeat === 0 || --this.repeats > 0) { this.frame = Math.min(e.backTo, e.frames.length - 1); continue; }
      this.frame = e.frames.length - 1;
      this.done = true;
      this.finished = this.anim;
      if (this.forced === this.anim) this.forced = -1;
      break;
    }
  }

  // Straight-line motion at the current speed, slowing down if the movement says so.
  glide() {
    if (this.speed <= 0) return;
    this.x += COS[this.dir] * this.speed / 8;
    this.y += SIN[this.dir] * this.speed / 8;
    if (this.decel) {
      this.speed = Math.max(0, this.speed - this.decel);
      if (this.speed === 0) this.stopped = true;
    }
  }

  lookAt(x, y) { this.dir = dirTo(this.x, this.y, x, y); }

  bbox() {
    const id = this.image();
    if (!id) return null;
    const im = this.game.assets.image(id);
    const x1 = Math.round(this.x - im.hx), y1 = Math.round(this.y - im.hy);
    return { id, im, x1, y1, x2: x1 + im.w, y2: y1 + im.h };
  }

  near(o, r) { return Math.abs(this.x - o.x) < r && Math.abs(this.y - o.y) < r; }
}

// --- the game -------------------------------------------------------------------------------

export class Mortuum {
  constructor(assets, canvas) {
    this.assets = assets;
    this.data = assets.game;
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
    this.ctx.imageSmoothingEnabled = false;
    this.keys = new Set();
    this.pressed = new Set();
    this.muted = false;
    this.paused = false;
    this.help = false;
    this.channels = new Map();
    this.highScore = +(localStorage.getItem('mortuum.highscore') || 0);
    this.backgrounds = new Map();
    this.installInput();
    this.title();
  }

  installInput() {
    const game = ['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space', 'KeyQ', 'KeyE', 'KeyW',
      'Digit1', 'Digit2', 'Digit3', 'F1', 'Escape', 'KeyP', 'KeyM', 'Enter', 'AltLeft', 'AltRight'];
    addEventListener('keydown', e => {
      if (game.includes(e.code)) e.preventDefault();
      if (!this.keys.has(e.code)) this.pressed.add(e.code);
      this.keys.add(e.code);
    });
    addEventListener('keyup', e => this.keys.delete(e.code));
    // the title screen's START and HELP buttons
    this.canvas.addEventListener('click', e => {
      const r = this.canvas.getBoundingClientRect();
      const x = (e.clientX - r.left) * 800 / r.width, y = (e.clientY - r.top) * 600 / r.height;
      if (this.help) { this.help = false; return; }
      if (this.scene !== 'title' || y < 545 || y > 595) return;
      if (x > 60 && x < 220) { this.sound('foghorn'); this.newGame(1); }
      if (x > 590 && x < 750) this.help = true;
    });
    addEventListener('blur', () => { this.keys.clear(); if (this.scene === 'level') this.paused = true; });
  }

  down(code) { return this.keys.has(code); }
  hit(code) { return this.pressed.has(code); }

  sound(name) {
    if (this.muted) return;
    // like the original, a sample restarts rather than stacking on itself
    this.channels.get(name)?.stop();
    const src = this.assets.play(name);
    if (src) this.channels.set(name, src);
  }

  // --- scenes ---

  title() {
    this.scene = 'title';
    this.t = 0;
    this.frameData = this.data.frames[0];
    this.background = this.backgroundOf(0);
  }

  newGame(level = 1) {
    this.score = 0;
    this.kills = 0;
    this.muscle = 1;
    this.soul = 0;
    this.startLevel(level);
  }

  startLevel(level) {
    this.scene = 'level';
    this.level = level;
    const frameIndex = level + 1;
    const fr = this.data.frames[frameIndex];
    this.frameData = fr;
    this.background = this.backgroundOf(frameIndex);
    this.obstacle = this.obstacleOf(frameIndex);
    this.defs = {};
    for (const o of fr.objects) if (o.type !== 'deleted') this.defs[o.name.trim()] = o;
    this.t = 0;
    this.ents = [];
    this.sprites = {};
    this.paused = false;
    this.title_ = fr.objects.find(o => o.type === 'text' && o.name.startsWith('Level'));
    this.tuning = LEVEL_TUNING[frameIndex];

    // player state
    this.life = 5;            // 1 healthy .. 6 dead (the original counts damage up)
    this.shield = 4;          // 1 none .. 4 full, 5 potion: untouchable
    this.shieldTimer = 0;
    this.weapon = 1;
    this.powerup = null;      // { kind, until, saved }
    this.spell = 1;
    this.intro = -100;        // counts up to 0 while the player materialises
    this.dying = 0;
    this.gone = false;
    this.leaving = false;
    this.swing = 0;           // sword angle relative to the body, -9..9
    this.swingSpeed = 0;      // how hard the sword is moving
    this.swingAcc = 0;        // momentum until the next step of the swing
    this.turnPower = 0;       // body rotation added to a swing, -10..10
    this.hitLock = 0;
    this.controlsBack = 0;    // times on the level clock, which starts again at 0
    this.glowUntil = 0;
    this.messages = [];
    this.victory = false;

    // what the level places at the start
    for (const inst of fr.instances) {
      if (parseInt(inst.extra.slice(28, 32), 16) !== 0xffff) continue;
      const def = fr.objects[inst.def];
      if (!def || def.type !== 'active') continue;
      if (inst.x < -20 || inst.y < -20 || inst.x > 820 || inst.y > 620) continue;
      const s = this.add(def.name.trim(), inst.x, inst.y);
      if (s.kind === 'door') s.lookAt(363, 299);
      if (s.kind === 'magician') this.initEnemy(s);
    }
    this.body = null;
    this.sound('breathe');
  }

  gameOver(won) {
    this.scene = 'over';
    this.t = 0;
    this.won = won;
    this.frameData = this.data.frames[1];
    this.background = this.backgroundOf(1);
    this.bonus = Math.floor(this.kills * this.kills * this.level / 3);
    this.total = this.score + this.bonus;
    this.newHigh = this.total > this.highScore;
    this.previousHigh = this.highScore;
    if (this.newHigh) {
      this.highScore = this.total;
      localStorage.setItem('mortuum.highscore', String(this.total));
    }
    this.rank = RANKS.find(([min]) => this.total > min)[1];
  }

  // --- level images ---

  placedBackdrops(frameIndex) {
    const fr = this.data.frames[frameIndex];
    return fr.instances
      .filter(i => parseInt(i.extra.slice(28, 32), 16) === 0xffff)
      .map(i => ({ inst: i, def: fr.objects[i.def] }))
      .filter(({ def }) => def && (def.type === 'backdrop' || def.type === 'quick_backdrop'));
  }

  drawBackdrop(ctx, def, x, y) {
    if (def.type === 'backdrop') return this.assets.draw(ctx, def.image, x, y);
    if (def.fill === 1) return this.assets.tile(ctx, def.image, x, y, def.w, def.h);
    if (def.fill === 2) {
      const g = ctx.createLinearGradient(x, y, x, y + def.h);
      g.addColorStop(0, colorref(def.color1)); g.addColorStop(1, colorref(def.color2));
      ctx.fillStyle = g;
    } else ctx.fillStyle = colorref(def.color1);
    ctx.fillRect(x, y, def.w, def.h);
  }

  backgroundOf(frameIndex) {
    if (this.backgrounds.has(frameIndex)) return this.backgrounds.get(frameIndex);
    const c = document.createElement('canvas');
    c.width = 800; c.height = 600;
    const cx = c.getContext('2d');
    cx.fillStyle = '#000'; cx.fillRect(0, 0, 800, 600);
    for (const { inst, def } of this.placedBackdrops(frameIndex)) this.drawBackdrop(cx, def, inst.x, inst.y);
    this.backgrounds.set(frameIndex, c);
    return c;
  }

  obstacleOf(frameIndex) {
    const c = document.createElement('canvas');
    c.width = 800; c.height = 600;
    const cx = c.getContext('2d', { willReadFrequently: true });
    for (const { inst, def } of this.placedBackdrops(frameIndex))
      if (def.obstacle) this.drawBackdrop(cx, def, inst.x, inst.y);
    const d = cx.getImageData(0, 0, 800, 600).data;
    const m = new Uint8Array(800 * 600);
    for (let i = 0; i < m.length; i++) m[i] = d[i * 4 + 3] > 0 ? 1 : 0;
    return m;
  }

  // --- entities ---

  add(name, x, y) {
    const def = this.defs[name];
    if (!def) return null;
    const s = new Sprite(this, def, x, y, name);
    this.ents.push(s);
    return s;
  }

  all(kind) { return this.ents.filter(e => e.kind === kind && !e.dead); }
  count(kind) { let n = 0; for (const e of this.ents) if (e.kind === kind && !e.dead) n++; return n; }
  enemies() { return this.ents.filter(e => !e.dead && ENEMIES[e.kind]); }

  fx(name, x, y) { return this.add(name, x, y); }
  explode(x, y) { return this.fx('Explode', x, y); }
  blast(x, y) { return this.fx('Explosion 3', x, y); }

  shoot(from, name, speed, dir = from.dir) {
    const p = this.add(name, from.x, from.y);
    if (!p) return null;
    p.dir = wrap32(dir); p.speed = speed;
    p.chooseAnim();
    return p;
  }

  initEnemy(e) { e.stun = 0; e.wounds = 0; e.aggro = 0; e.cooldown = 0; e.charge = 0; e.cast = 0; e.hitCool = 0; }

  // --- collision ---

  hitsWall(s) {
    const b = s.bbox();
    if (!b) return false;
    if (b.x1 < FIELD.x1 || b.y1 < FIELD.y1 || b.x2 > FIELD.x2 || b.y2 > FIELD.y2) return true;
    const mask = this.assets.mask(b.id);
    for (let y = Math.max(0, b.y1); y < Math.min(600, b.y2); y++) {
      const row = y * 800, mrow = (y - b.y1) * b.im.w - b.x1;
      for (let x = Math.max(0, b.x1); x < Math.min(800, b.x2); x++)
        if (this.obstacle[row + x] && mask[mrow + x]) return true;
    }
    return false;
  }

  // How many of the thing's pixels are in a wall or off the arena.
  wallOverlap(s) {
    const b = s.bbox();
    if (!b) return 0;
    const mask = this.assets.mask(b.id);
    let n = 0;
    for (let y = b.y1; y < b.y2; y++) {
      const row = y * 800, mrow = (y - b.y1) * b.im.w - b.x1, offY = y < FIELD.y1 || y >= FIELD.y2;
      for (let x = b.x1; x < b.x2; x++)
        if (mask[mrow + x] && (offY || x < FIELD.x1 || x >= FIELD.x2 || this.obstacle[row + x])) n++;
    }
    return n;
  }

  touch(a, b) {
    if (!a || !b || a === b || a.dead || b.dead) return false;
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

  outside(s) {
    const b = s.bbox();
    return !b || b.x2 <= 0 || b.y2 <= 0 || b.x1 >= FIELD.x2 || b.y1 >= 600;
  }

  // Turn a moving thing away from whatever it ran into, probing the four diagonals.
  bounce(s, ox = s.x, oy = s.y) {
    s.x = ox; s.y = oy;
    const free = (dx, dy) => { s.x = ox + dx; s.y = oy + dy; const r = !this.hitsWall(s); s.x = ox; s.y = oy; return r; };
    const tries = [16, -16, 8, -8, 12, -12, 4, -4, 20, -20, 24, -24, 28, -28];
    const base = (s.dir + 16) % 32;
    let best = base;
    for (const t of [0, ...tries]) {
      const d = wrap32(base + t);
      if (free(COS[d] * 8, SIN[d] * 8)) { best = d; break; }
    }
    s.dir = best;
    s.dir = wrap32(s.dir + rand(3) - 1);
  }

  push(a, b) {   // two bodies that touch get shoved apart
    const d = dirTo(b.x, b.y, a.x, a.y);
    a.dir = d; b.dir = (d + 16) % 32;
  }

  // --- the update loop ---

  run() {
    let last = performance.now(), acc = 0;
    const frame = now => {
      acc += Math.min(250, now - last);
      last = now;
      while (acc >= TICK) { acc -= TICK; this.update(); }
      this.render();
      requestAnimationFrame(frame);
    };
    requestAnimationFrame(frame);
  }

  every(ms) { return Math.floor(this.t / ms) !== Math.floor((this.t - TICK) / ms); }

  update() {
    if (this.hit('KeyM')) this.muted = !this.muted;
    if (this.hit('F1')) this.help = !this.help;
    if (this.scene === 'level' && (this.hit('KeyP') || this.hit('Escape') || this.hit('AltLeft') || this.hit('AltRight'))) this.paused = !this.paused;
    if (this.paused || this.help) { this.pressed.clear(); return; }
    this.t += TICK;
    if (this.scene === 'title') this.updateTitle();
    else if (this.scene === 'level') this.updateLevel();
    else this.updateOver();
    this.pressed.clear();
  }

  updateTitle() {
    if (this.hit('Space') || this.hit('Enter')) { this.sound('foghorn'); this.newGame(1); return; }
    for (let n = 1; n <= 9; n++) if (this.hit('Digit' + n)) { this.sound('foghorn'); this.newGame(n); return; }
    if (this.hit('Digit0')) { this.sound('foghorn'); this.newGame(10); }
    if (this.every(26000) && this.t < 300000) this.sound('ominous');
  }

  updateOver() {
    if (this.t > 1000 && (this.hit('Space') || this.hit('Enter'))) this.title();
    if (this.t > 5000 && this.every(6000)) this.sound('foghorn');
  }

  updateLevel() {
    this.updateIntro();
    if (this.body) {
      this.updatePlayer();
      this.updateSword();
      this.updateSpells();
      this.updateHealth();
    }
    this.updateSpawning();
    this.updateEnemies();
    this.updateProjectiles();
    this.updateThings();
    for (const e of this.ents) if (!e.dead) e.animate();
    this.ents = this.ents.filter(e => !e.dead);
    this.messages = this.messages.filter(m => m.until > this.t);
    this.updateEnding();
  }

  // The player is summoned in the middle of the arena: eight heartbeats, then a flash.
  updateIntro() {
    if (this.intro >= 0) return;
    if (this.hit('Enter') && this.intro < -1) this.intro = -1;
    if (this.intro < -20 && this.every(1000)) {
      this.intro += 10;
      this.fx('pentaflash', START.x, START.y);
      this.sound('breathe');
    } else if (this.intro >= -20 && this.intro < -1 && this.every(200)) {
      this.intro++;
      for (const [x, y] of [[350, 279], [370, 295], [368, 317], [332, 317], [330, 295]]) this.fx('flash', x, y);
      if (this.intro === -5) for (const [x, y] of [[350, 263], [388, 290], [373, 326], [328, 329], [317, 292]]) this.fx('pentaflash', x, y);
    }
    if (this.intro === -1) {
      this.intro = 0;
      for (const p of this.all('pentaflash')) p.dead = true;
      this.body = this.add('body', START.x, START.y);
      this.sword = this.add('sword', START.x, START.y);
      this.skull = this.add('skull', START.x, START.y);
      this.body.dir = 8; this.body.speed = 0;
      this.sword.speed = 0; this.skull.speed = 0;
      this.body.race = { rot: 0, reverse: false };
      for (const [x, y] of [[349, 262], [389, 293], [375, 329], [330, 331], [316, 295], [351, 300]]) this.explode(x, y);
      this.blast(350, 300);
      this.sound('cannon2');
    }
  }

  // Race-car steering: up pushes, down brakes then reverses, left/right turn.
  updatePlayer() {
    const b = this.body, mv = b.mv, r = b.race;
    if (this.dying || this.leaving) return;
    const stunned = this.t < (this.controlsBack || 0);
    let up = !stunned && this.down('ArrowUp'), dn = !stunned && this.down('ArrowDown');
    const left = !stunned && this.down('ArrowLeft'), right = !stunned && this.down('ArrowRight');
    if (up && dn) up = dn = false;
    const forward = r.reverse ? dn : up, back = r.reverse ? up : dn;
    if (back) {
      if (b.speed === 0 && !r.held) { r.reverse = !r.reverse; b.speed = accel(mv.accel); }
      else b.speed = Math.max(0, b.speed - accel(mv.decel));
    } else if (forward) b.speed = Math.min(mv.speed, b.speed + accel(mv.accel));
    r.held = up || dn;
    if (left !== right) {
      r.rot += mv.rotation;
      while (r.rot > 100) { r.rot -= 100; b.dir = wrap32(b.dir + (left ? 1 : -1)); }
    }
    if (this.every(100) && b.speed > 0) b.speed--;
    if (b.speed > 0) {
      const ox = b.x, oy = b.y, s = r.reverse ? -1 : 1;
      b.x += s * COS[b.dir] * b.speed / 8;
      b.y += s * SIN[b.dir] * b.speed / 8;
      // Turning swaps in a rotated image whose mask can reach into a wall, so the body may already
      // overlap one before it moves. Refuse only moves that dig deeper, or it is stuck for good.
      const nx = b.x, ny = b.y, doorAt = () => this.all('door').some(d => this.touch(b, d));
      const now = this.wallOverlap(b), wasDoor = (b.x = ox, b.y = oy, doorAt());
      const before = now ? this.wallOverlap(b) : 0;
      b.x = nx; b.y = ny;
      if (now > before || (!wasDoor && doorAt())) { b.x = ox; b.y = oy; b.speed = 0; }
    }
    // turning while swinging adds force to the blow
    if (left && this.every(80) && this.turnPower < 10) this.turnPower++;
    if (right && this.every(80) && this.turnPower > -10) this.turnPower--;
    if (this.every(200)) this.turnPower -= Math.sign(this.turnPower);
  }

  knockBack(dir, ms = 400) {
    const b = this.body;
    b.speed = Math.max(b.speed, 6);
    b.race.reverse = false;
    b.dir = wrap32(dir);
    this.controlsBack = this.t + ms;
  }

  weaponStats() {
    const w = WEAPONS[this.weapon];
    return { ...w, swing: w.swing + this.muscle, thrust: this.weapon === 4 ? w.thrust + this.muscle : w.thrust };
  }

  updateSword() {
    const w = this.weaponStats();
    if (!this.powerup || this.powerup.kind !== 'hammer') {
      for (const n of [1, 2, 3]) if (this.hit('Digit' + n) && this.weapon !== n) {
        this.weapon = n; this.sound('sharpen');
      }
    }
    // Q swings counter-clockwise, E clockwise; holding the key builds momentum.
    const q = this.down('KeyQ') && !this.dying, e = this.down('KeyE') && !this.dying;
    if (this.hit('KeyQ') && this.swing < 9) { this.swingSpeed = 1; this.swing++; }
    if (this.hit('KeyE') && this.swing > -9) { this.swingSpeed = 1; this.swing--; }
    const push = 15 + this.muscle * 2 - w.inertia * 2 + this.swingSpeed;
    if (q && this.swing < 9) this.swingAcc += push;
    if (e && this.swing > -9) this.swingAcc -= push;
    while (this.swingAcc > 50) { this.swing = Math.min(9, this.swing + 1); this.swingSpeed++; this.swingAcc -= 50; }
    while (this.swingAcc < -50) { this.swing = Math.max(-9, this.swing - 1); this.swingSpeed++; this.swingAcc += 50; }
    if (this.every(200) && this.swingSpeed > 0) this.swingSpeed--;
    if (this.swingSpeed > 4 && !this.whooshed) {
      this.sound(this.weapon >= 3 ? 'whoosh04' : 'swipe1');
      this.whooshed = true;
    }
    if (this.swingSpeed <= 4) this.whooshed = false;

    const b = this.body, s = this.sword, k = this.skull;
    s.x = k.x = b.x; s.y = k.y = b.y;
    s.dir = wrap32(b.dir + this.swing);
    k.dir = b.dir;
    const anim = WEAPONS[this.weapon].anim;
    if (s.forced !== anim) s.force(anim);
    if (k.anim === 12 && this.t > (this.glowUntil || 0)) k.force(0);

    if ((q || e) && this.swingSpeed + this.muscle - w.inertia > 10 && this.count('flash') < 15) {
      this.fx('flash', s.x, s.y).dir = this.weapon;
    }
    if (this.hitsWallBlade(s)) {
      if (this.swingSpeed > 1) this.fx('flash', s.x, s.y).dir = this.weapon;
      this.swingSpeed = 1; this.swingAcc = 0;
    }

    // a blow lands
    if (this.hitLock > 0) this.hitLock--;
    for (const en of this.enemies()) {
      if (this.hitLock > 0 || en.hitCool > this.t || !this.touch(s, en)) continue;
      this.strike(en, q, e, w);
      break;
    }
    for (const bolt of this.all('crossbow bolt')) {
      if (this.swingSpeed > 6 && this.touch(s, bolt)) { bolt.dead = true; this.sound('ball8'); }
    }
    for (const a of this.all('angel')) {
      if (this.swingSpeed > 3 && !a.slain && this.touch(s, a)) { a.slain = this.t; this.sound('axehit'); this.bounce(a); }
    }
  }

  hitsWallBlade(s) {
    const b = s.bbox();
    if (!b) return false;
    const mask = this.assets.mask(b.id);
    for (let y = Math.max(0, b.y1); y < Math.min(600, b.y2); y++) {
      const row = y * 800, mrow = (y - b.y1) * b.im.w - b.x1;
      for (let x = Math.max(0, b.x1); x < Math.min(800, b.x2); x++)
        if (this.obstacle[row + x] && mask[mrow + x]) return true;
    }
    return false;
  }

  // Damage = the thrust of the weapon plus the body's speed, plus the swing and the turn.
  strike(en, q, e, w) {
    const s = this.sword;
    let damage = w.thrust + this.muscle * 6 + Math.round(this.body.speed);
    let pushDir = s.dir;
    if (q) { damage += this.swingSpeed * w.swing; pushDir = s.dir + 8; this.swingSpeed = 1; }
    if (e) { damage += this.swingSpeed * w.swing; pushDir = s.dir - 8; this.swingSpeed = 1; }
    if (this.turnPower) {
      damage += Math.abs(this.turnPower) * w.swing;
      pushDir = s.dir + (this.turnPower > 0 ? 8 : -8);
      this.turnPower = 0;
    }
    this.fx('sword hit', en.x, en.y);
    this.hitLock = 2;
    en.hitCool = this.t + 120;
    this.sound(this.weapon >= 3 ? 'axehit' : 'hit4');
    this.wound(en, damage, pushDir, w.crush);
  }

  wound(en, damage, dir, crush) {
    const k = ENEMIES[en.kind];
    if (damage <= k.tough) {
      // glances off: both recoil
      en.stun = Math.max(en.stun, 3 * k.stunTick);
      this.bounce(en);
      this.knockBack(this.body.dir + 16);
      return;
    }
    en.wounds += damage - k.tough;
    en.stun = Math.floor(damage / k.stunPer) * k.stunTick;
    en.dir = wrap32(dir);
    en.speed = Math.min(100, Math.floor(damage / k.push / crush));
    en.aggro = 3;
    if (en.kind !== 'magician') en.force(13);
    else { en.force(1); en.cast = 0; }
    this.fx('blood splat', en.x, en.y);
    this.bloodTrail = Math.floor(damage / 30);
    this.shrapnelSpeed = 30 + Math.floor(damage / 10);
    if (en.kind === 'spearman') this.score += 10;
  }

  kill(en, how = 'blade') {
    if (en.dead) return;
    en.dead = true;
    const k = ENEMIES[en.kind];
    this.score += k.score;
    this.kills++;
    this.sound(['aiiee', 'damn', 'glack', 'uff', 'koff', 'screech'][rand(6)]);
    for (let i = 0; i < (en.kind === 'spearman' ? 6 : 6); i++) {
      const sh = this.fx('shrapnel', en.x + rand(5) - 2, en.y + rand(5) - 2);
      if (sh) { sh.dir = rand(32); sh.speed = Math.max(5, (this.shrapnelSpeed || 40) + rand(30) - 15); }
    }
    for (let i = 0; i < 2; i++) { const b = this.fx('blood splat', en.x, en.y); if (b) b.dir = rand(32); }
    if (how !== 'apocalypse') this.add('soul', en.x, en.y - 7);
    if (en.kind === 'magician') {
      this.explode(en.x, en.y - 5); this.blast(en.x + 2, en.y - 2);
      const p = this.add('Potion', en.x, en.y);
      if (p) p.frame = rand(12);
    }
  }

  // --- spells ---

  updateSpells() {
    if (this.dying || this.leaving) return;
    if (this.hit('Space')) { this.spell = this.spell % 4 + 1; this.sound('click3'); }
    const sp = SPELLS[this.spell];
    if (this.hit('KeyW') && this.soul > 0) {
      this.fx('pentaflash', this.skull.x, this.skull.y);
      this.glow();
      this.sound(['spell1', 'spell2', 'spell3'][rand(3)]);
    }
    if (this.soul < sp.cost) return;
    if (this.spell === 1 && this.down('KeyW') && this.count('player spell') < 12) {
      this.soul = Math.max(0, this.soul - rand(2));
      const f = this.shoot(this.skull, 'player spell', 43);
      if (f) { f.force(1); f.spell = 'fire'; }
      this.sound('fireball');
    }
    if (!this.hit('KeyW')) return;
    if (this.spell === 2) {
      this.soul -= 3;
      const l = this.shoot(this.body, 'player spell', 86);
      if (l) { l.force(12); l.spell = 'lightning'; }
      this.sound('whoosh04');
    } else if (this.spell === 3) {
      this.soul -= 40;
      this.sound('cannon2');
      for (const en of this.enemies()) {
        this.explode(en.x, en.y); this.blast(en.x, en.y);
        this.score += ENEMIES[en.kind].carnage - ENEMIES[en.kind].score;
        this.kill(en, 'apocalypse');
      }
    } else if (this.spell === 4) {
      this.soul -= 90;
      this.sound('cannon2');
      const g = this.add('gateway', this.skull.x, this.skull.y);
      if (g) { g.dir = this.body.dir; g.speed = 60; }
    }
  }

  glow() { this.skull.force(12); this.glowUntil = this.t + 600; }

  // --- health: damage counts up to 6; the shield soaks blows and grows back ---

  hurt(amount, from) {
    if (!this.body || this.dying || this.intro < 0 || this.leaving) return;
    if (from !== undefined) this.knockBack(from);
    if (this.shield === 5) { this.sound('aahh'); this.fx('pentaflash', this.skull.x, this.skull.y); return; }
    if (this.shield > 1) {
      this.shield = Math.max(1, this.shield - amount);
      this.sound('exert1');
      this.explode(this.body.x, this.body.y); this.blast(this.body.x, this.body.y);
    } else {
      this.life = Math.min(6, this.life + amount);
      this.sound('hurt1');
      this.fx('blood splat', this.body.x, this.body.y);
      this.fx('blood splat', this.skull.x, this.skull.y);
      this.explode(772, 206);
    }
    this.shieldTimer = this.t + 10000;
  }

  updateHealth() {
    if (this.dying) return this.updateDeath();
    // the summoning leaves you weak; you recover during the first seconds
    if (this.t > 3000 && this.t < 17000 && this.every(1500) && this.life > 1) { this.life--; this.blast(771, 212); }
    // souls heal you, ten at a time
    if (this.t > 31000 && this.every(8000) && this.life > 1 && this.soul > 9) {
      this.soul -= 10; this.life--; this.sound('breathe');
      this.blast(772, 211); this.blast(746, 45);
    }
    if (this.shield < 4 && this.t >= this.shieldTimer) { this.shield++; this.shieldTimer = this.t + 10000; }
    // a full pentagram makes you stronger
    if (this.soul >= 120 && this.every(12000) && this.muscle < 5) {
      this.muscle++; this.soul = 0;
      if (this.powerup && this.powerup.kind === 'might') this.powerup.saved++;
      this.sound('whoosh04');
      for (const [x, y] of [[746, 135], [761, 144], [733, 132]]) this.explode(x, y);
      this.fx('pentaflash', this.skull.x, this.skull.y);
      for (const a of this.all('angel')) a.dead = true;
    }
    this.soul = Math.min(120, this.soul);
    this.updatePowerup();
    if (this.life >= 6) { this.dying = 30; this.sound('hit1'); }
  }

  updateDeath() {
    const b = this.body;
    if (this.every(250) && this.dying > 10) {
      this.dying--;
      this.sound('hurt1');
      this.explode(b.x, b.y);
      const s = this.shoot(b, 'player spell', 25, rand(32));
      if (s) { s.force(1); s.spell = 'fire'; }
    }
    if (this.every(600)) this.blast(b.x, b.y);
    if (this.dying === 10) {
      this.dying = 9;
      this.sound('cannon2');
      for (const s of [b, this.sword, this.skull]) s.dead = true;
      for (const [dx, dy] of [[9, 5], [-11, -10], [0, 9]]) this.explode(b.x + dx, b.y + dy);
      this.blast(b.x, b.y);
      for (let i = 0; i < 6; i++) { const s = this.fx('shrapnel', b.x, b.y); if (s) { s.dir = rand(32); s.speed = 40 + rand(30); } }
      this.body = null;
      this.gone = this.t;
    }
  }

  // Potions: what you get depends on the frame the bottle shows when you grab it.
  updatePowerup() {
    const b = this.body;
    for (const p of this.all('Potion')) {
      if (!this.touch(b, p)) continue;
      p.dead = true;
      this.explode(p.x, p.y);
      this.sound('phantom3');
      this.glow();
      if (this.powerup) { this.score += 1000; this.powerup.until += 5000; continue; }
      const f = p.frame;
      if (f < 5) {
        this.powerup = { kind: 'might', until: this.t + 20000, saved: this.muscle, grow: this.t + 10000 };
        this.message('MIGHT', 20000);
      } else if (f < 9) {
        this.powerup = { kind: 'shield', until: this.t + 25000, saved: this.shield };
        this.shield = 5;
        this.message('SHIELD', 25000);
      } else {
        this.powerup = { kind: 'hammer', until: this.t + 30000, saved: this.weapon };
        this.weapon = 4;
        this.explode(this.sword.x, this.sword.y);
        this.message('HAMMER', 30000);
      }
    }
    const pu = this.powerup;
    if (!pu) return;
    if (pu.kind === 'might' && this.t < pu.grow && this.every(1000) && this.muscle < 5) {
      this.muscle++; this.sound('aahh'); this.blast(746, 131);
    }
    if (this.t >= pu.until) {
      if (pu.kind === 'might') this.muscle = pu.saved;
      if (pu.kind === 'shield') this.shield = 4;
      if (pu.kind === 'hammer') this.weapon = pu.saved;
      this.powerup = null;
      this.sound('phantom3');
    }
  }

  message(text, ms) { this.messages = [{ text, until: this.t + ms }]; }

  // --- enemies ---

  // Every five seconds a door may open and spit out a 'nascent', which becomes a spearman,
  // a crossbowman or (rarely, later on) a magician once it is inside the arena.
  updateSpawning() {
    const [troopDiv, wizRand, wizDiv, range] = this.tuning;
    const doors = this.all('door');
    if (!doors.length || this.victory) return;
    const army = this.count('spearman') + this.count('crossbowman') + this.count('magician');
    const spawn = kind => {
      const d = doors[rand(doors.length)];
      d.force(12);
      const n = this.shoot(d, 'nascent', 9);
      if (n) { n.becomes = kind; n.decel = 0; }
      this.sound('whizz2');
    };
    if (this.every(5000) && !this.count('nascent') && rand(11) + army < 8 + this.t / troopDiv)
      spawn(rand(range) < 14 ? 'spearman' : 'crossbowman');
    if (this.every(16660) && this.t > 61000 && this.count('magician') < 3 && !this.count('nascent') &&
        10 + army < rand(wizRand) + this.t / wizDiv)
      spawn('magician');
    // angels come for those who linger
    if (this.t > 301000 && this.every(4000) && !this.count('angel') && rand(100) + this.t / 6000 > 120 && this.body) {
      const a = this.add('angel', rand(695), rand(2) ? -50 : 650);
      if (a) { a.speed = Math.min(100, 10 + this.t / 6000); a.lookAt(this.body.x, this.body.y); a.dir = wrap32(a.dir); this.sound('wingflap'); }
    }
  }

  updateEnemies() {
    const body = this.body;
    for (const n of this.all('nascent')) {
      n.glide();
      const inside = n.x > SPAWN_ZONE.x1 + 20 && n.x < SPAWN_ZONE.x2 - 20 && n.y > SPAWN_ZONE.y1 + 20 && n.y < SPAWN_ZONE.y2 - 20;
      if (inside) {
        n.dead = true;
        const e = this.add(n.becomes, n.x, n.y);
        if (e) { this.initEnemy(e); e.dir = n.dir; e.speed = 8; }
      }
    }
    for (const en of this.enemies()) {
      const ox = en.x, oy = en.y;
      if (en.stun > 0) en.stun = Math.max(0, en.stun - TICK);
      if (en.kind === 'spearman') this.spearman(en, body);
      else if (en.kind === 'crossbowman') this.crossbowman(en, body);
      else this.magician(en, body);
      en.glide();
      if (this.hitsWall(en) || this.all('door').some(d => this.touch(en, d))) {
        if (en.speed > 20) en.speed = en.kind === 'spearman' ? 1 : 1;
        this.bounce(en, ox, oy);
        if (en.kind !== 'spearman' && en.stun === 0) en.dir = randomDirFromMask(FOUR_WAYS);
      }
      // a crushing blow kills once the body comes to rest
      if (en.wounds > ENEMIES[en.kind].lethal && en.speed < 40) {
        this.kill(en);
        this.sound('axehit');
        continue;
      }
      for (const other of this.enemies()) {
        if (other !== en && this.touch(en, other)) { this.push(en, other); break; }
      }
      if (body && this.touch(en, body) && !(en.kind === 'spearman' && en.playing(12))) {
        en.x = ox; en.y = oy;
        this.bounce(en);
        body.speed = 0;
      }
    }
    for (const t of this.all('teleporter')) {
      const ox = t.x, oy = t.y;
      t.glide();
      if (this.hitsWall(t)) this.bounce(t, ox, oy);
      if (this.every(2000)) t.charge -= rand(4);
      if (t.charge < 1) {
        t.dead = true;
        const m = this.add('magician', t.x, t.y + 2);
        if (m) { this.initEnemy(m); m.wounds = t.wounds; m.speed = 8; m.dir = randomDirFromMask(FOUR_WAYS); }
        this.sound('whoosh04');
      }
    }
    for (const a of this.all('angel')) {
      a.glide();
      if (a.slain && this.t - a.slain > 600) {
        a.dead = true;
        for (const [dx, dy] of [[-3, -4], [-4, -17], [-18, -8], [14, -7]]) this.explode(a.x + dx, a.y + dy);
        this.blast(a.x - 2, a.y - 8);
        this.sound('screech');
        this.score += 75;
        continue;
      }
      if (!a.slain && !a.struck && body && this.every(750)) { a.lookAt(body.x, body.y); this.sound('wingflap'); }
      if (!a.slain && !a.struck && body && this.touch(a, body)) {
        a.struck = true;
        this.hurt(2, dirTo(a.x, a.y, body.x, body.y));
      }
      if (this.t - a.born > 3000 && this.outside(a)) a.dead = true;
    }
  }

  // Spearmen wander, grow bolder as you come near, then charge.
  spearman(en, body) {
    if (en.stun > 0) { if (en.stun <= TICK && en.playing(13)) en.force(1); return; }
    if (this.every(1000) && en.speed < 10) en.speed++;
    if (this.every(1000) && rand(3) === 0 && en.aggro < rand(10)) en.dir = randomDirFromMask(EIGHT_WAYS);
    if (!body || this.dying) return;
    if (this.every(200) && en.near(body, 130) && en.aggro < 10) en.aggro++;
    if (this.every(300) && rand(10) < en.aggro && rand(4) === 0) en.lookAt(body.x, body.y);
    if (this.every(200) && en.near(body, 80) && rand(10) < en.aggro && !en.playing(12)) {
      en.lookAt(body.x, body.y);
      en.force(12);
      en.speed = 10;
      en.aggro++;
      this.sound(rand(2) ? 'warcry' : 'warcry2');
    }
    if (en.playing(12) && this.every(250)) en.lookAt(body.x, body.y);
    if (en.playing(12) && this.touch(en, body)) {
      this.sound('hit1');
      this.hurt(1, dirTo(en.x, en.y, body.x, body.y));
      en.dir = (en.dir + 16) % 32;
      en.stun = 20 * 80;
      en.force(1);
      en.aggro = 3;
    }
  }

  // Crossbowmen walk in straight lines and shoot when you line up with them.
  crossbowman(en, body) {
    if (en.stun > 0) { if (en.stun <= TICK && en.playing(13)) en.force(1); return; }
    if (this.every(1000) && en.cooldown > 0) en.cooldown--;
    if (this.every(3000) && rand(3) === 0 && !en.playing(12)) { en.dir = randomDirFromMask(FOUR_WAYS); en.speed = 8; }
    if (en.finished === 12) {
      en.speed = rand(8) + 1;
      this.sound('arrow1');
      this.shoot(en, 'crossbow bolt', 60);
    }
    if (!body || this.dying) return;
    const lined = Math.abs(en.x - body.x) < 20 || Math.abs(en.y - body.y) < 20;
    if (this.every(800) && lined && en.cooldown === 0 && !this.count('crossbow bolt')) {
      en.lookAt(body.x, body.y);
      en.dir = Math.round(en.dir / 8) * 8 % 32;
      en.cooldown = 3;
      en.speed = 1;
      en.force(12);
      this.sound(rand(2) ? 'warcry' : 'warcry2');
    }
  }

  // Magicians cast two kinds of bolt, and blink away when you get close.
  magician(en, body) {
    if (en.stun > 0) return;
    if (en.finished === 12) {
      if (en.cast === 1) {
        en.dead = true;
        const t = this.add('teleporter', en.x, en.y);
        if (t) { t.charge = 2; t.wounds = en.wounds; t.dir = rand(32); t.speed = 100; }
        return;
      }
      if (en.cast === 2) this.shoot(en, 'enemy spell', 40);
      if (en.cast === 3) this.shoot(en, 'enemy spell 2', 33);
      en.cast = 0; en.speed = 8; en.dir = randomDirFromMask(FOUR_WAYS);
    }
    if (en.cast) return;
    if (this.every(1000)) en.charge += rand(10);
    if (!body || this.dying) return;
    if (this.every(500) && en.near(body, 120) && !this.count('teleporter') && this.t > (en.blinkAt || 0)) {
      en.blinkAt = this.t + 1000;
      en.cast = 1; en.lookAt(body.x, body.y); en.force(12); en.speed = 0;
      this.sound('whoosh');
    } else if (en.charge > 20 && this.every(1000)) {
      en.charge = 0;
      en.cast = 2 + rand(2); en.lookAt(body.x, body.y); en.force(12); en.speed = 0;
      this.sound('whoosh');
    }
  }

  // --- projectiles ---

  updateProjectiles() {
    const body = this.body;
    for (const p of this.all('player spell')) {
      p.glide();
      if (p.spell === 'fire' && p.finished === 1) { p.dead = true; this.explode(p.x, p.y); continue; }
      if (this.outside(p)) { p.dead = true; continue; }
      if (this.hitsWall(p)) {
        if (p.spell === 'fire') { p.dead = true; this.explode(p.x, p.y); continue; }
        if (this.every(100)) this.blast(p.x, p.y);
      }
      for (const en of this.enemies()) {
        if (!this.touch(p, en)) continue;
        p.dead = true;
        this.explode(p.x, p.y);
        const big = p.spell === 'lightning';
        if (big) { this.blast(p.x, p.y); this.sound('hit1'); }
        en.wounds += big ? 20 + rand(200) : rand(30);
        en.stun = (big ? rand(60) : rand(20)) * ENEMIES[en.kind].stunTick;
        en.dir = p.dir; en.speed = Math.max(en.speed, 10);
        if (en.kind === 'magician') { en.cast = 0; en.force(1); } else en.force(13);
        if (en.wounds > ENEMIES[en.kind].lethal) { this.kill(en); }
        break;
      }
      if (p.dead) continue;
      for (const a of this.all('angel')) if (this.touch(p, a)) { p.dead = true; a.slain = this.t; this.explode(p.x, p.y); }
      for (const name of ['crossbow bolt', 'enemy spell', 'enemy spell 2'])
        for (const q of this.all(name)) if (this.touch(p, q)) { p.dead = q.dead = true; this.explode(p.x, p.y); }
    }
    for (const bolt of this.all('crossbow bolt')) {
      bolt.glide();
      if (this.hitsWall(bolt) || this.outside(bolt) || this.all('door').some(d => this.touch(bolt, d))) { bolt.dead = true; continue; }
      if (body && this.touch(bolt, body)) {
        bolt.dead = true; this.sound('hit1'); this.hurt(1, bolt.dir); continue;
      }
      for (const en of this.all('spearman')) {
        if (!this.touch(bolt, en)) continue;
        bolt.dead = true;
        en.stun = rand(25) * 80; en.wounds += rand(50) + 30; en.force(13); this.bounce(en);
        if (en.wounds > ENEMIES.spearman.lethal) this.kill(en);
        break;
      }
    }
    for (const name of ['enemy spell', 'enemy spell 2']) {
      for (const s of this.all(name)) {
        s.glide();
        if (this.outside(s)) { s.dead = true; continue; }
        if (this.hitsWall(s) || this.all('door').some(d => this.touch(s, d))) { s.dead = true; this.blast(s.x, s.y); continue; }
        if (body && this.touch(s, body)) {
          s.dead = true; this.explode(s.x, s.y);
          this.sound(name === 'enemy spell' ? 'hit1' : 'cannon2');
          this.hurt(name === 'enemy spell' ? 1 : 2, s.dir);
          continue;
        }
        if (name === 'enemy spell 2') {
          for (const en of this.enemies()) if (en.kind !== 'magician' && this.touch(s, en)) { s.dead = true; this.explode(s.x, s.y); break; }
        }
      }
    }
  }

  // --- souls, potions, debris, the gateway ---

  updateThings() {
    const body = this.body;
    for (const name of ['soul', 'shrapnel', 'blood splat', 'Potion', 'gateway']) {
      for (const s of this.all(name)) {
        const ox = s.x, oy = s.y;
        s.glide();
        if (this.hitsWall(s)) {
          if (name === 'blood splat') { s.speed = 0; s.x = ox; s.y = oy; } else this.bounce(s, ox, oy);
        }
      }
    }
    for (const s of this.all('soul')) {
      if (s.finished === 1) { s.dead = true; this.explode(s.x, s.y); continue; }
      if (body && !this.dying && this.touch(body, s)) {
        s.dead = true;
        this.explode(s.x, s.y);
        this.score += 50;
        this.soul = Math.min(120, this.soul + 10);
        this.glow();
        this.sound(rand(3) ? 'aahh' : 'yes1');
      }
      for (const m of this.all('magician')) if (this.touch(m, s)) { s.dead = true; m.wounds = Math.max(0, m.wounds - 100); this.explode(s.x, s.y); }
    }
    for (const s of this.all('shrapnel')) if (s.speed === 0) s.dead = true;
    for (const s of this.all('blood splat')) if (s.speed === 0 && this.t - s.born > 300) s.dead = true;
    for (const p of this.all('Potion')) {
      if (p.speed === 0 && !p.rest) p.rest = this.t;
      if (p.rest && this.t - p.rest > 3000) { p.dead = true; this.explode(p.x, p.y); this.blast(p.x, p.y); }
    }
    if (this.bloodTrail > 0 && this.count('blood splat') < 12 && this.sword) {
      this.bloodTrail--;
      const b = this.fx('blood splat', this.sword.x, this.sword.y);
      if (b) b.dir = rand(32);
    }
    for (const name of ['Explode', 'Explosion 3', 'flash', 'sword hit', 'pentaflash']) {
      for (const f of this.all(name)) if (f.finished >= 0 || (f.done && f.anim >= 0)) f.dead = true;
    }
    for (const d of this.all('door')) if (d.finished === 12) d.force(0);
    const trim = (name, max) => { const l = this.all(name); for (let i = 0; i < l.length - max; i++) l[i].dead = true; };
    trim('Explode', 6); trim('blood splat', 12); trim('shrapnel', 12);
    for (const p of this.all('pentaflash')) if (this.skull && this.intro >= 0) { p.x = this.skull.x; p.y = this.skull.y; }

    // gateway: opens where it comes to rest; step in while it is open to leave the level
    for (const g of this.all('gateway')) {
      if (g.speed === 0 && g.forced !== 13 && !g.opened) { g.opened = true; g.force(13); this.sound('cannon2'); }
      // the gate is a ring, so standing in its middle counts as touching it
      if (g.playing(13) && body && !this.leaving && (this.touch(body, g) || g.near(body, 24))) {
        this.leaving = this.t;
        this.message('ENTERING GATEWAY...', 10000);
        this.sound('cannon2');
        for (const [dx, dy] of [[-1, -11], [14, -1], [0, 9], [-11, 0]]) this.explode(g.x + dx, g.y + dy);
        this.blast(g.x, g.y);
        for (const s of [body, this.sword, this.skull]) s.hidden = true;
      }
      if (g.finished === 13 && !this.leaving) { g.dead = true; this.explode(g.x, g.y); }
    }
    if (this.leaving && this.t - this.leaving > 2000) this.nextLevel();
  }

  updateEnding() {
    if (this.gone && this.t - this.gone > 4000) this.gameOver(false);
    // the last level has no doors: kill the three wizards and a gateway opens home
    if (this.level === 10 && !this.victory && this.body && this.t > 5000 && !this.count('magician') && !this.count('teleporter')) {
      this.victory = true;
      this.score += 50000;
      this.message('VICTORY! FREE AT LAST!', 15000);
      this.add('gateway', 352, 301).speed = 0;
      this.sound('cannon2');
    }
  }

  nextLevel() {
    if (this.powerup) {
      if (this.powerup.kind === 'might') this.muscle = this.powerup.saved;
      this.powerup = null;
    }
    if (this.level >= 10) { this.level = 10; this.gameOver(true); return; }
    this.startLevel(this.level + 1);
  }

  // --- drawing ---

  render() {
    const ctx = this.ctx;
    ctx.drawImage(this.background, 0, 0);
    if (this.scene === 'title') this.renderTitle(ctx);
    else if (this.scene === 'level') this.renderLevel(ctx);
    else this.renderOver(ctx);
    if (this.help) this.renderHelp(ctx);
    if (this.muted) this.label(ctx, 'sound off (M)', 690, 590, 12, '#888', 'right');
  }

  renderTitle(ctx) {
    for (const inst of this.frameData.instances) {
      const def = this.frameData.objects[inst.def];
      if (parseInt(inst.extra.slice(28, 32), 16) !== 0xffff || !def) continue;
      if (def.type === 'active' && inst.x > -20 && inst.x < 820 && inst.y > -20 && inst.y < 620) {
        const im = def.animations?.[0]?.[0]?.frames?.[0] || def.animations?.[1]?.[0]?.frames?.[0];
        if (im) this.assets.draw(ctx, im, inst.x, inst.y);
      }
    }
    for (const inst of this.frameData.instances) {
      const def = this.frameData.objects[inst.def];
      if (!def || def.type !== 'text' || parseInt(inst.extra.slice(28, 32), 16) !== 0xffff) continue;
      if (inst.x < -20 || inst.x > 800 || inst.y < -20 || inst.y > 600) continue;
      const text = def.text.paragraphs[0].text;
      if (/High Score/.test(text)) continue;
      this.knpText(ctx, def, inst, 0);
    }
    this.label(ctx, 'High score: ' + this.highScore.toLocaleString('en-US') + '      ·      keys 1 – 0 start at levels 1 to 10',
      400, 281, 17, '#ffd0ff', 'center', true);
    ctx.globalAlpha = 0.65 + 0.35 * Math.sin(this.t / 300);
    this.label(ctx, 'Press SPACE to enter the Mortuum', 400, 254, 24, '#ffd040', 'center', true);
    ctx.globalAlpha = 1;
  }

  renderLevel(ctx) {
    const z = s => s.kind === 'door' ? 0 : s.kind === 'blood splat' ? 1 : s.kind === 'soul' || s.kind === 'Potion' ? 2
      : s.kind === 'body' ? 5 : s.kind === 'sword' ? 6 : s.kind === 'skull' ? 7 : s.kind === 'Explode' || s.kind === 'Explosion 3' || s.kind === 'flash' ? 8 : 4;
    const list = this.ents.filter(e => !e.dead && !e.hidden).sort((a, b) => z(a) - z(b));
    ctx.save();
    ctx.beginPath(); ctx.rect(0, 0, 800, 600); ctx.clip();
    for (const s of list) {
      const id = s.image();
      if (!id) continue;
      if (s.kind === 'body' && this.powerup?.kind === 'shield') ctx.globalAlpha = 0.6 + 0.4 * Math.sin(this.t / 80);
      this.assets.draw(ctx, id, s.x, s.y);
      ctx.globalAlpha = 1;
    }
    ctx.restore();
    this.renderHud(ctx);
    if (this.t < 10000 && this.title_) {
      const inst = this.frameData.instances.find(i => this.frameData.objects[i.def] === this.title_);
      if (inst) this.knpText(ctx, this.title_, inst, 0);
    }
    for (const m of this.messages) {
      const big = m.text.length > 12 ? 40 : 30;
      this.label(ctx, m.text, m.text === 'MIGHT' || m.text === 'SHIELD' || m.text === 'HAMMER' ? 746 : 347,
        m.text.length > 7 ? 230 : 256, m.text.length > 7 ? big : 22, '#ffe000', 'center', true);
    }
    if (this.intro < 0 && this.t > 1000) this.label(ctx, 'Enter: skip', 347, 580, 12, '#777', 'center');
    if (this.paused) {
      ctx.fillStyle = 'rgba(0,0,0,.55)'; ctx.fillRect(0, 0, 800, 600);
      this.label(ctx, 'PAUSED', 400, 270, 40, '#ffe000', 'center', true);
      this.label(ctx, 'P / Esc to resume', 400, 320, 16, '#ccc', 'center');
    }
  }

  counterImage(name, value) {
    const d = this.defs[name];
    if (!d) return null;
    const c = d.counter, f = c.frames;
    const v = Math.max(c.min, Math.min(c.max, value));
    return f[Math.round((v - c.min) * (f.length - 1) / Math.max(1, c.max - c.min))];
  }

  placed(name) {
    const fr = this.frameData;
    const def = this.defs[name];
    const inst = def && fr.instances.find(i => fr.objects[i.def] === def && parseInt(i.extra.slice(28, 32), 16) === 0xffff);
    return inst;
  }

  // Text objects are named after their first words, with a trailing '...'.
  textNamed(prefix) {
    const fr = this.frameData;
    const def = fr.objects.find(o => o.type === 'text' && o.name.trim().startsWith(prefix));
    const inst = def && fr.instances.find(i => fr.objects[i.def] === def);
    return inst ? { def, inst } : null;
  }

  renderHud(ctx) {
    const draw = (name, value) => {
      const inst = this.placed(name), id = this.counterImage(name, value);
      if (inst && id) this.assets.draw(ctx, id, inst.x, inst.y);
    };
    draw('pentagram', 1 + Math.floor(this.soul / 10));
    draw('muscle counter', this.muscle);
    draw('shield', this.shield);
    draw('lifemeter', this.life);
    const cost = SPELLS[this.spell].cost, ready = this.soul >= cost;
    draw('spell on-off', ready ? 2 : 1);
    draw('spell selected', this.spell);
    const bar = (name, value) => {
      const inst = this.placed(name);
      if (!inst) return;
      const ex = inst.extra, c1 = parseInt(ex.slice(6, 8) + ex.slice(4, 6) + ex.slice(2, 4) + ex.slice(0, 2), 16);
      const w = parseInt(ex.slice(22, 24) + ex.slice(20, 22), 16), h = parseInt(ex.slice(26, 28) + ex.slice(24, 26), 16);
      const f = Math.max(0, Math.min(1, value / 120));
      ctx.fillStyle = colorref(c1);
      ctx.fillRect(inst.x, inst.y + h * (1 - f), w, h * f);
    };
    bar('soul power', this.soul);
    bar('power needed', cost);
    const spellName = this.textNamed('Dragon');
    if (spellName) this.knpText(ctx, spellName.def, spellName.inst, this.spell - 1, ready ? 0xff0000 : 0x008000);
    const scoreLabel = this.textNamed('S C O R E');
    if (scoreLabel) this.knpText(ctx, scoreLabel.def, scoreLabel.inst, 0);
    const score = this.defs['Score 1'];
    const si = this.placed('Score 1');
    if (score && si) {
      let x = si.x;
      const digits = score.score.digits, s = String(this.score);
      for (let i = s.length - 1; i >= 0; i--) {
        const id = digits[+s[i]], im = id && this.assets.image(id);
        if (!im) continue;
        x -= im.w;
        this.assets.draw(ctx, id, x + im.hx, si.y - im.h + im.hy);
      }
    }
    this.label(ctx, `Level ${this.level}`, 747, 16, 14, '#ffe000', 'center', true);
    this.label(ctx, `${this.kills} slain`, 747, 283, 12, '#c0c0c0', 'center');
  }

  renderOver(ctx) {
    const y = 40;
    this.label(ctx, this.won ? 'YOU WIN!' : 'GAME OVER', 400, y + 30, 64, '#ff2020', 'center', true);
    this.label(ctx, 'Rank:', 155, y + 99, 18, '#800000');
    this.label(ctx, this.rank, 390, y + 99, 18, '#00ff40', 'center', true);
    this.label(ctx, `You made it to level ${this.level} and killed ${this.kills} of your puny foes...`, 400, y + 140, 18, '#00ffff', 'center');
    const row = (label, value, yy, color = '#008000') => {
      this.label(ctx, label, 200, yy, 20, color, 'left', true);
      this.label(ctx, value.toLocaleString('en-US'), 560, yy, 20, '#ffff00', 'right', true);
    };
    row('SCORE:', this.score, y + 200);
    row('+ CARNAGE BONUS:', this.bonus, y + 230);
    row('TOTAL SCORE:', this.total, y + 275, '#00ff00');
    this.label(ctx, this.newHigh ? 'You got the new high score!' : `You didn't beat the high score of ${this.previousHigh.toLocaleString('en-US')} points!`,
      400, y + 330, 18, '#00ffff', 'center');
    if (this.won) {
      this.paragraph(ctx, 'Freed from the Mortuum at last, you swiftly devastate the living world. Your enemies suffer eternal torments and the land writhes beneath your iron fist. Congratulations...', 400, y + 380, 620, 16, '#ff8080');
    }
    if (this.t > 1000) this.label(ctx, 'Press SPACE to continue', 400, 575, 20, '#ffff00', 'center', true);
  }

  renderHelp(ctx) {
    ctx.fillStyle = 'rgba(0,0,0,.85)'; ctx.fillRect(60, 40, 680, 520);
    ctx.strokeStyle = '#a00000'; ctx.lineWidth = 3; ctx.strokeRect(60, 40, 680, 520);
    this.label(ctx, 'MORTUUM', 400, 85, 36, '#ff2020', 'center', true);
    const lines = [
      ['Arrows', 'walk; left and right turn you, down backs off'],
      ['Q / E', 'swing your weapon left / right; hold to swing harder'],
      ['1 2 3', 'sword (thrusts), mace (heavy swings), axe (slow, brutal)'],
      ['Space', 'choose a spell'],
      ['W', 'cast it, if your pentagram holds enough souls'],
      ['P / Esc', 'pause      M  sound      F1  this help'],
      ['', ''],
      ['Souls', 'drift up from the slain; touch them to fill the pentagram'],
      ['Spells', 'Dragon 1 · Lightning 11 · Apocalypse 40 · Gate 90 souls'],
      ['Gate', 'the only way out: open one and step in while it glows'],
      ['Shield', 'soaks blows and grows back; the skull shows your wounds'],
      ['Potions', 'magicians drop them: might, shield or hammer'],
      ['', 'A full pentagram makes you stronger.'],
    ];
    lines.forEach(([k, v], i) => {
      this.label(ctx, k, 200, 140 + i * 30, 17, '#ffd040', 'right', true);
      this.label(ctx, v, 220, 140 + i * 30, 17, '#e0e0e0');
    });
    this.label(ctx, 'F1 to close', 400, 540, 14, '#888', 'center');
  }

  // Text in the style of the original: a font from the game's font bank.
  knpText(ctx, def, inst, paragraph = 0, color) {
    const ps = def.text.paragraphs;
    const p = ps[Math.min(paragraph, ps.length - 1)];
    const fh = p.font === 0xffff ? ps[0].font : p.font;
    const font = this.data.fonts[fh] || { face: 'Arial', height: -14, weight: 400 };
    const size = Math.abs(font.height) || 14;
    const face = font.face.includes('Courier') ? '"Courier New", monospace'
      : font.face.includes('Times') ? '"Times New Roman", serif' : 'Arial, sans-serif';
    ctx.font = `${font.italic ? 'italic ' : ''}${font.weight >= 700 ? 'bold ' : ''}${size}px ${face}`;
    ctx.fillStyle = colorref(color ?? p.color);
    ctx.textBaseline = 'top';
    const ex = inst.extra;
    const w = parseInt(ex.slice(22, 24) + ex.slice(20, 22), 16) || 200;
    const center = def.text.unk & 1;
    ctx.textAlign = center ? 'center' : 'left';
    const x = center ? inst.x + w / 2 : inst.x;
    let y = inst.y;
    for (const line of p.text.split(/\r?\n/)) {
      for (const l of this.wrapLines(ctx, line, w)) { ctx.fillText(l, x, y, w); y += Math.round(size * 1.15); }
    }
    ctx.textAlign = 'left';
  }

  wrapLines(ctx, text, width) {
    if (ctx.measureText(text).width <= width * 1.35) return [text];
    const out = [];
    let line = '';
    for (const word of text.split(' ')) {
      const t = line ? line + ' ' + word : word;
      if (ctx.measureText(t).width > width && line) { out.push(line); line = word; } else line = t;
    }
    out.push(line);
    return out;
  }

  label(ctx, text, x, y, size, color, align = 'left', bold = false) {
    ctx.font = `${bold ? 'bold ' : ''}${size}px "Times New Roman", serif`;
    ctx.textAlign = align;
    ctx.textBaseline = 'alphabetic';
    ctx.fillStyle = '#000';
    ctx.fillText(text, x + 1, y + 1);
    ctx.fillStyle = color;
    ctx.fillText(text, x, y);
    ctx.textAlign = 'left';
  }

  paragraph(ctx, text, x, y, width, size, color) {
    ctx.font = `${size}px "Times New Roman", serif`;
    const lines = [];
    let line = '';
    for (const word of text.split(' ')) {
      const t = line ? line + ' ' + word : word;
      if (ctx.measureText(t).width > width && line) { lines.push(line); line = word; } else line = t;
    }
    lines.push(line);
    lines.forEach((l, i) => this.label(ctx, l, x, y + i * (size + 4), size, color, 'center'));
  }
}

export async function start(canvas) {
  const assets = await loadGame('../data/');
  const game = new Mortuum(assets, canvas);
  game.run();
  return game;
}
