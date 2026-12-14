// The AI player. Shared by the trainer (tools/evolve.mjs) and the watch mode (remake/index.html?ai).
//
// It is a hand-written strategy with knobs, and evolution tunes the knobs. A raw neural network
// would have to discover from nothing that a blow only hurts when the blade is moving fast, or that
// clearing a level means saving 90 souls for the Gate spell; this way it only has to learn how much
// of each thing to do. Every gene is a number in -1..1 that maps onto a range.

export const GENE_RANGES = {
  weapon:      [0.5, 3.49],   // 1 sword, 2 mace, 3 axe
  engage:      [10, 70],      // how close to drive to the target
  backoff:     [0, 40],       // reverse if a foe is closer than this
  swingRange:  [40, 160],     // start sweeping the blade when the target is this close
  turnWithSwing: [-1, 1],     // > 0: turn the body along with the sweep for extra force
  aimTol:      [0.5, 6],      // how far off (in 32nds of a turn) before steering
  crossbowPull: [-150, 250],  // pretend crossbowmen are this much nearer
  magicianPull: [-150, 250],
  lootRange:   [0, 500],      // fetch souls and potions when no foe is nearer than this
  dodgeRange:  [0, 200],      // sidestep crossbow bolts and spells this close
  apocCrowd:   [2, 10],       // cast Apocalypse when this many foes are within 200
  apocReserve: [0, 80],       // ...and souls stay at least this high afterwards
  gateAt:      [90, 115],     // cast Gate once souls reach this
  gateCalm:    [40, 250],     // ...and no foe is closer than this
  dragonMin:   [1, 130],      // breathe fire when souls are at least this (130 = never)
  dragonCone:  [0.5, 6],      // ...and the target is this close to straight ahead
  wallLook:    [15, 70],      // how far ahead to look for walls
  sweepRest:   [-1, 1],       // > 0: when idle, hold the blade wound back instead of centred
  fleeLife:    [3, 6.5],      // at this much damage, back off from foes and fetch souls
  gateRush:    [0, 1],        // > 0.5: drive into an opening gateway even with foes around
  spinRange:   [0, 150],      // spin on the spot when a foe is this close: turning adds force to every blow
  spinDrive:   [-0.2, 1],     // > 0: keep driving while spinning
  soulDash:    [0, 300],      // grab a soul this close even in the middle of a fight (they fade fast)
  driveCone:   [1, 9],        // only accelerate when the goal is within this of straight ahead
};
export const GENES = Object.keys(GENE_RANGES);
export const WEIGHTS = GENES.length;

const decode = w => Object.fromEntries(GENES.map((k, i) => {
  const [lo, hi] = GENE_RANGES[k], v = Math.max(-1, Math.min(1, w[i] ?? 0));
  return [k, lo + (v + 1) / 2 * (hi - lo)];
}));

const dirToward = (b, o) => Math.atan2(-(o.y - b.y), o.x - b.x) * 16 / Math.PI;   // in 32nds, like the game
const rel = (a, b) => ((a - b) % 32 + 48) % 32 - 16;                                // a - b, in -16..16
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

function wallAhead(g, b, dir, d) {
  const a = dir * Math.PI / 16;
  for (const r of [d * 0.5, d]) {
    const x = Math.round(b.x + Math.cos(a) * r), y = Math.round(b.y - Math.sin(a) * r);
    if (x < 8 || y < 8 || x >= 687 || y >= 592 || g.obstacle[y * 800 + x]) return true;
  }
  return false;
}

export class Brain {
  constructor(weights) {
    this.p = decode(weights);
    this.phase = 'wind';     // the blade: 'wind' it back, then 'strike' through
    this.tapWait = 0;
    this.gateCast = 0;
  }

  drive(g, keys) {
    keys.clear();
    if (g.scene !== 'level') return;
    const b = g.body;
    if (!b || g.intro < 0) { keys.add('Enter'); return; }
    if (g.dying || g.leaving) return;
    const p = this.p;
    if (this.tapWait > 0) this.tapWait--;
    const want = { gas: 0, turn: 0, swing: 0 };
    const heading = b.race.reverse ? b.dir + 16 : b.dir;

    // --- choose what to go for ---
    const foes = g.enemies();
    const scored = foes.map(e => {
      let d = dist(b, e);
      if (e.kind === 'crossbowman') d -= p.crossbowPull;
      if (e.kind === 'magician') d -= p.magicianPull;
      return [d, e];
    }).sort((x, y) => x[0] - y[0]);
    const target = scored[0]?.[1];
    const nearestFoe = foes.reduce((m, e) => Math.min(m, dist(b, e)), Infinity);
    const gate = g.all('gateway')[0];
    const hurt = g.life >= p.fleeLife;
    const loot = [...g.all('soul'), ...g.all('Potion')].sort((x, y) => dist(b, x) - dist(b, y))[0];

    let goal = null, mode = 'fight';
    if (gate && (gate.playing(13) || gate.speed === 0) && (p.gateRush > 0.5 || nearestFoe > 80)) { goal = gate; mode = 'gate'; }
    else if (loot && (dist(b, loot) < Math.min(nearestFoe, p.lootRange) || dist(b, loot) < p.soulDash || (hurt && dist(b, loot) < 300))) { goal = loot; mode = 'loot'; }
    else if (target) goal = target;
    else if (loot) { goal = loot; mode = 'loot'; }

    // drifting souls and potions: aim where they will be when we get there
    if (mode === 'loot' && goal.speed > 0) {
      const ticks = Math.min(40, dist(b, goal) / 3.5), a = goal.dir * Math.PI / 16;
      const x = Math.max(20, Math.min(675, goal.x + Math.cos(a) * goal.speed / 8 * ticks));
      const y = Math.max(20, Math.min(580, goal.y - Math.sin(a) * goal.speed / 8 * ticks));
      goal = { x, y };
    }
    this.mode = mode; this.goal = goal;

    // --- steer ---
    if (goal) {
      const d = dist(b, goal), off = rel(dirToward(b, goal), heading);
      if (Math.abs(off) > p.aimTol) want.turn = off > 0 ? 1 : -1;
      const near = mode === 'fight' ? (hurt ? p.engage + 60 : p.engage) : 0;
      if (Math.abs(off) < p.driveCone && d > near) want.gas = 1;
      else if (Math.abs(off) >= p.driveCone && b.speed > 12) want.gas = -1;   // slow down to turn
      if (mode === 'fight' && (d < p.backoff || (hurt && d < near))) want.gas = -1;
    } else if (b.speed > 0) want.gas = -1;

    // dodge missiles coming at us: turn across their path
    const shots = [...g.all('crossbow bolt'), ...g.all('enemy spell'), ...g.all('enemy spell 2'), ...g.all('angel')];
    for (const s of shots) {
      if (dist(b, s) > p.dodgeRange) continue;
      if (Math.abs(rel(dirToward(s, b), s.dir)) >= 3) continue;   // not coming at us
      want.turn = rel(s.dir + 8, heading) > 0 ? 1 : -1;
      want.gas = 1;
      break;
    }
    // walls
    if (want.gas > 0 && wallAhead(g, b, heading, p.wallLook)) {
      const l = wallAhead(g, b, heading + 6, p.wallLook), r = wallAhead(g, b, heading - 6, p.wallLook);
      want.turn = l && !r ? -1 : 1;
      if (l && r) want.gas = -1;
    }

    // --- spinning: holding a turn builds "turn power", which adds a full swing to each blow ---
    let spinning = false;
    if (nearestFoe < p.spinRange && mode === 'fight') {
      spinning = true;
      want.turn = 1;
      want.swing = 1;
      want.gas = p.spinDrive > 0 && nearestFoe > 25 ? 1 : 0;
    }

    // --- stuck against something the wall probes missed: back off and turn for a moment ---
    if (this.escape > 0) { this.escape--; want.gas = -1; want.turn = this.escapeTurn; }
    else if (want.gas > 0) {
      if (Math.abs(b.x - (this.lastX ?? 0)) + Math.abs(b.y - (this.lastY ?? 0)) < 0.5) this.stuck = (this.stuck || 0) + 1;
      else this.stuck = 0;
      if (this.stuck > 12) { this.stuck = 0; this.escape = 25; this.escapeTurn = Math.random() < 0.5 ? 1 : -1; }
    } else this.stuck = 0;
    this.lastX = b.x; this.lastY = b.y;

    // --- the blade: wind it back on the far side, then sweep it through the target at speed ---
    if (spinning) {
      // already handled
    } else if (target && nearestFoe < p.swingRange) {
      const side = Math.sign(rel(dirToward(b, target), b.dir)) || 1;      // which side of the body the foe is on
      if (this.phase === 'wind') {
        want.swing = -side;                                              // away from the foe
        if (g.swing * side <= -8) this.phase = 'strike';
      } else {
        want.swing = side;                                               // through the foe
        if (g.swing * side >= 8) this.phase = 'wind';
      }
      // turning the same way as the strike puts the body into the blow
      if (this.phase === 'strike' && p.turnWithSwing > 0) want.turn = side;
      // keep blade's length away while winding up, so the blade is not resting in them
      if (this.phase === 'wind' && nearestFoe < p.engage) want.gas = -1;
    } else {
      this.phase = 'wind';
      const rest = p.sweepRest > 0 ? 9 * Math.sign(g.swing || 1) : 0;   // stay wound back, ready
      if (g.swing < rest - 1) want.swing = 1; else if (g.swing > rest + 1) want.swing = -1;
    }

    // --- spells: 1 Dragon, 3 Apocalypse, 4 Gate ---
    const crowd = foes.filter(e => dist(b, e) < 200).length;
    let spell = 0;
    if (gate) spell = 0;
    else if (g.soul >= p.gateAt && nearestFoe > p.gateCalm && !wallAhead(g, b, b.dir, 120) && g.t - this.gateCast > 3000) spell = 4;
    else if (g.soul >= 40 + p.apocReserve && crowd >= p.apocCrowd && g.soul < p.gateAt - 10) spell = 3;
    else if (g.soul >= p.dragonMin && target && g.soul < p.gateAt - 20 &&
             Math.abs(rel(dirToward(b, target), b.dir)) < p.dragonCone && dist(b, target) < 300) spell = 1;
    if (spell) {
      if (g.spell !== spell) { if (!this.tapWait) { keys.add('Space'); this.tapWait = 2; } }
      else if (spell === 1) keys.add('KeyW');
      else if (!this.tapWait && !g.keys.has('KeyW')) {
        keys.add('KeyW'); this.tapWait = 2;
        if (spell === 4) this.gateCast = g.t;
      }
    }

    // --- weapon ---
    const weapon = Math.round(p.weapon);
    if (g.weapon !== weapon && g.weapon !== 4 && !this.tapWait) { keys.add('Digit' + weapon); this.tapWait = 2; }

    // --- keys; driving keys are swapped while reversing ---
    const fwd = b.race.reverse ? 'ArrowDown' : 'ArrowUp', back = b.race.reverse ? 'ArrowUp' : 'ArrowDown';
    if (want.gas > 0) keys.add(fwd); else if (want.gas < 0) keys.add(back);
    if (want.turn > 0) keys.add('ArrowLeft'); else if (want.turn < 0) keys.add('ArrowRight');
    if (want.swing > 0) keys.add('KeyQ'); else if (want.swing < 0) keys.add('KeyE');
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
    let ticks = 0, alive = 0, best = 1, gates = 0, had = false, maxSoul = 0, souls = 0, prevSoul = 0;
    const limit = maxMinutes * 60 * 50;
    while (g.scene === 'level' && ticks < limit) {
      brain.drive(g, keys);
      applyKeys(g, keys);
      g.update();
      ticks++;
      if (g.body && !g.dying) alive++;
      const has = g.count('gateway') > 0;
      if (has && !had) gates++;
      had = has;
      best = Math.max(best, g.level);
      if (g.soul > maxSoul) maxSoul = g.soul;
      if (g.soul > prevSoul) souls++;
      prevSoul = g.soul;
    }
    const timedOut = g.scene === 'level';
    if (timedOut) g.gameOver(false);
    return { total: g.total, score: g.score, kills: g.kills, level: best, won: !!g.won, seconds: alive / 50, timedOut, gates, maxSoul, souls };
  } finally {
    Math.random = realRandom;
  }
}
