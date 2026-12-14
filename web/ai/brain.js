// The AI player: what it sees of the game, a small neural network, and the keys it presses.
// Shared by the trainer (tools/evolve.mjs) and the watch mode (remake/index.html?ai).

export const INPUTS = 54, HIDDEN = 20, OUTPUTS = 5;
export const WEIGHTS = (INPUTS + 1) * HIDDEN + (HIDDEN + 1) * OUTPUTS;

const TAU = Math.PI * 2;
const angleOf = (x0, y0, x1, y1) => Math.atan2(-(y1 - y0), x1 - x0);   // same convention as the game
const dirAngle = d => d * Math.PI / 16;
const close = (d, range) => Math.max(0, 1 - d / range);

// where something is, seen from the body: [sin, cos] of its bearing relative to a heading, and closeness
function bearing(out, b, heading, o, range) {
  if (!o) { out.push(0, 0, 0); return; }
  const a = angleOf(b.x, b.y, o.x, o.y) - heading;
  out.push(Math.sin(a), Math.cos(a), close(Math.hypot(o.x - b.x, o.y - b.y), range));
}

function nearest(b, list, n) {
  return list.map(o => [Math.hypot(o.x - b.x, o.y - b.y), o]).sort((p, q) => p[0] - q[0]).slice(0, n).map(p => p[1]);
}

// is there wall this far along a direction?
function wallAt(g, b, angle, dist) {
  const x = Math.round(b.x + Math.cos(angle) * dist), y = Math.round(b.y - Math.sin(angle) * dist);
  if (x < 0 || y < 0 || x >= 695 || y >= 600) return 1;
  return g.obstacle[y * 800 + x] ? 1 : 0;
}

export function senses(g) {
  const b = g.body, out = [];
  const heading = dirAngle(b.race.reverse ? b.dir + 16 : b.dir);   // where the body is going
  const blade = dirAngle(g.sword ? g.sword.dir : b.dir);            // where the blade points
  const foes = nearest(b, g.enemies(), 3);
  for (let i = 0; i < 3; i++) {
    const e = foes[i];
    bearing(out, b, heading, e, 400);
    bearing(out, b, blade, e, 150);
    out.push(e ? (e.kind === 'crossbowman' ? 1 : e.kind === 'magician' ? -1 : 0) : 0);
  }                                                                                            // 21
  const shots = [...g.all('crossbow bolt'), ...g.all('enemy spell'), ...g.all('enemy spell 2'), ...g.all('angel')];
  for (const s of nearest(b, shots, 2).concat([null, null]).slice(0, 2)) bearing(out, b, heading, s, 250);   // 27
  bearing(out, b, heading, nearest(b, g.all('nascent'), 1)[0], 300);                          // 30
  const loot = nearest(b, [...g.all('soul'), ...g.all('Potion')], 1)[0];
  bearing(out, b, heading, loot, 500);                                                         // 33
  const gate = g.all('gateway')[0];
  bearing(out, b, heading, gate, 700);
  out.push(gate ? (gate.playing(13) ? 1 : 0.5) : 0);                                           // 37
  for (const a of [0, 0.5, -0.5, 1.2, -1.2]) out.push(wallAt(g, b, heading + a, 30), wallAt(g, b, heading + a, 70));   // 47
  out.push(
    b.speed / 40, b.race.reverse ? 1 : -1, g.swing / 9, g.swingSpeed / 10,
    (g.life - 3.5) / 2.5, g.soul / 60 - 1, (g.spell - 2.5) / 1.5,
  );                                                                                           // 54
  return out;
}

export class Brain {
  constructor(weights) {
    this.w = Float32Array.from(weights);
    this.h = new Float32Array(HIDDEN);
    this.o = new Float32Array(OUTPUTS);
    this.cooldown = 0;
  }

  think(x) {
    const w = this.w;
    let k = 0;
    for (let j = 0; j < HIDDEN; j++) {
      let s = w[k++];
      for (let i = 0; i < INPUTS; i++) s += w[k++] * (x[i] || 0);
      this.h[j] = Math.tanh(s);
    }
    for (let j = 0; j < OUTPUTS; j++) {
      let s = w[k++];
      for (let i = 0; i < HIDDEN; i++) s += w[k++] * this.h[i];
      this.o[j] = Math.tanh(s);
    }
    return this.o;
  }

  // Decide the keys for this tick. Called just before game.update().
  drive(g, keys) {
    keys.clear();
    if (g.scene !== 'level') return;
    if (!g.body || g.intro < 0) { keys.add('Enter'); return; }   // skip the summoning
    const [gas, turn, swing, cast, nextSpell] = this.think(senses(g));
    if (gas > 0.2) keys.add('ArrowUp'); else if (gas < -0.2) keys.add('ArrowDown');
    if (turn > 0.2) keys.add('ArrowLeft'); else if (turn < -0.2) keys.add('ArrowRight');
    if (swing > 0.2) keys.add('KeyQ'); else if (swing < -0.2) keys.add('KeyE');
    if (cast > 0.5) keys.add('KeyW');
    // changing spell is a key tap: hold it no more than one tick in five
    if (this.cooldown > 0) this.cooldown--;
    else if (nextSpell > 0.5) { keys.add('Space'); this.cooldown = 5; }
  }
}

// Feed held keys to the game the same way a keyboard does: a key that goes down this tick is "pressed".
export function applyKeys(g, keys) {
  for (const k of keys) if (!g.keys.has(k)) g.pressed.add(k);
  g.keys = new Set(keys);
}

export function mulberry32(seed) {
  return () => {
    seed |= 0; seed = seed + 0x6D2B79F5 | 0;
    let t = Math.imul(seed ^ seed >>> 15, 1 | seed);
    t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;
    return ((t ^ t >>> 14) >>> 0) / 4294967296;
  };
}

// Play one whole game without drawing. Returns how it went.
export function playGame(g, weights, seed, maxMinutes = 15) {
  const brain = new Brain(weights), keys = new Set(), realRandom = Math.random;
  Math.random = mulberry32(seed);
  try {
    g.muted = true;
    g.newGame(1);
    let ticks = 0, alive = 0, best = 1;
    const limit = maxMinutes * 60 * 50;
    while (g.scene === 'level' && ticks < limit) {
      brain.drive(g, keys);
      applyKeys(g, keys);
      g.update();
      ticks++;
      if (g.body && !g.dying) alive++;
      best = Math.max(best, g.level);
    }
    const timedOut = g.scene === 'level';
    if (timedOut) g.gameOver(false);
    return { total: g.total, score: g.score, kills: g.kills, level: best, won: !!g.won, seconds: alive / 50, timedOut };
  } finally {
    Math.random = realRandom;
  }
}
