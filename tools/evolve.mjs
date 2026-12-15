// Evolve an AI player for the Mortuum remake.
//
// Every generation, each brain in the population plays the same few games (same random seeds);
// the best survive unchanged, the rest are replaced by mixed and mutated copies of good ones.
// Games run in headless Godot workers (godot/ai/brain.gd), several at once, far faster than real
// time: each worker reads one game per line on stdin and answers with a RESULT line.
//
// usage: node tools/evolve.mjs [--gens 200] [--pop 80] [--seeds 4] [--workers 9] [--minutes 15] [--fresh] [--rescore]
// --rescore starts from the saved best but forgets its score, for when the game's rules changed.
// The best brain so far is saved to godot/ai/best.json; watch it with `npm run remake -- --ai`.
// Set GODOT to the Godot 4 binary if it is not on your PATH as `godot`.
import { spawn, spawnSync } from 'node:child_process';
import readline from 'node:readline';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const arg = (name, dflt) => {
  const i = process.argv.indexOf('--' + name);
  return i < 0 ? dflt : (process.argv[i + 1] === undefined || process.argv[i + 1].startsWith('--') ? true : +process.argv[i + 1]);
};
const GENS = arg('gens', 200), POP = arg('pop', 80), SEEDS = arg('seeds', 4);
const WORKERS = arg('workers', Math.max(1, os.cpus().length - 1)), MINUTES = arg('minutes', 15);
const ELITE = Math.max(2, Math.round(POP / 12));

const here = path.dirname(new URL(import.meta.url).pathname);
const project = path.resolve(here, '../godot');
const bestFile = path.join(project, 'ai/best.json');
const historyFile = path.join(project, 'ai/history.json');
const GODOT = process.env.GODOT || 'godot';

// --- fitness: how far it got matters most, then the game's own total, then staying alive ---
const fitnessOf = r => (r.level - 1) * 25000 + (r.won ? 100000 : 0) + r.total + r.seconds * 3 + Math.min(r.gates, r.level) * 3000 + r.maxSoul * 20 + r.souls * 300;

// --- random numbers for the evolution itself ---
const gauss = () => Math.sqrt(-2 * Math.log(1 - Math.random())) * Math.cos(2 * Math.PI * Math.random());

function child(a, b, rate, size) {
  const w = new Array(a.length);
  for (let i = 0; i < a.length; i++) {
    w[i] = Math.random() < 0.5 ? a[i] : b[i];
    if (Math.random() < rate) w[i] = Math.max(-1, Math.min(1, w[i] + gauss() * size));
  }
  return w;
}

// --- Godot workers ---
// Scripts find each other's class names through the import cache, which a fresh checkout lacks.
if (!fs.existsSync(path.join(project, '.godot'))) {
  console.log('importing the Godot project once…');
  spawnSync(GODOT, ['--headless', '--path', project, '--import'], { stdio: 'ignore' });
}

function startWorker() {
  const proc = spawn(GODOT, ['--headless', '--path', project, '--', '--train'], { stdio: ['pipe', 'pipe', 'pipe'] });
  const waiting = new Map();
  let errors = '', onReady;
  const ready = new Promise((res, rej) => {
    onReady = res;
    proc.on('error', e => rej(new Error(`could not start ${GODOT}: ${e.message} (set GODOT to the Godot 4 binary)`)));
    proc.on('exit', code => rej(new Error(`a Godot worker exited (${code}) before it was ready:\n${errors}`)));
  });
  proc.stderr.on('data', d => { errors += d; });
  readline.createInterface({ input: proc.stdout }).on('line', line => {
    if (line.startsWith('READY ')) onReady(JSON.parse(line.slice(6)));
    else if (line.startsWith('RESULT ')) {
      const r = JSON.parse(line.slice(7));
      waiting.get(r.id)?.(r);
      waiting.delete(r.id);
    }
  });
  let next = 0;
  return {
    ready,
    play(w, s, m) {
      const id = next++;
      return new Promise(res => { waiting.set(id, res); proc.stdin.write(JSON.stringify({ id, w, s, m }) + '\n'); });
    },
    stop() { proc.stdin.end('quit\n'); },
  };
}

const workers = Array.from({ length: WORKERS }, startWorker);
const GENES = (await Promise.all(workers.map(w => w.ready)))[0];
const WEIGHTS = GENES.length;
const randomBrain = () => Array.from({ length: WEIGHTS }, () => Math.random() * 2 - 1);   // genes live in -1..1

// run every (brain, seed) game, spreading them over the workers
async function evaluate(population, seeds) {
  const jobs = [];
  population.forEach((w, i) => seeds.forEach(s => jobs.push({ i, w, s })));
  const results = population.map(() => []);
  let next = 0;
  await Promise.all(workers.map(async wk => {
    while (next < jobs.length) {
      const { i, w, s } = jobs[next++];
      results[i].push(await wk.play(w, s, MINUTES));
    }
  }));
  return results.map(rs => ({
    fitness: rs.reduce((a, r) => a + fitnessOf(r), 0) / rs.length,
    level: Math.max(...rs.map(r => r.level)),
    won: rs.filter(r => r.won).length,
    total: Math.round(rs.reduce((a, r) => a + r.total, 0) / rs.length),
    kills: +(rs.reduce((a, r) => a + r.kills, 0) / rs.length).toFixed(1),
    seconds: Math.round(rs.reduce((a, r) => a + r.seconds, 0) / rs.length),
    gates: rs.reduce((a, r) => a + r.gates, 0),
    souls: Math.max(...rs.map(r => r.maxSoul)),
  }));
}

// --- start from the saved best, or from scratch ---
let saved = !arg('fresh', false) && fs.existsSync(bestFile) ? JSON.parse(fs.readFileSync(bestFile, 'utf8')) : null;
if (saved && saved.weights.length > WEIGHTS) saved = null;    // the brain's shape changed
if (saved) while (saved.weights.length < WEIGHTS) saved.weights.push(0);   // a gene was added: start it at 0
let history = saved && fs.existsSync(historyFile) ? JSON.parse(fs.readFileSync(historyFile, 'utf8')) : [];
let gen0 = saved ? saved.generation + 1 : 0;
let population = Array.from({ length: POP }, (_, i) =>
  saved ? (i === 0 ? saved.weights : child(saved.weights, saved.weights, 0.2, 0.3)) : i === 0 ? new Array(WEIGHTS).fill(0) : randomBrain());
let bestEver = saved && !arg('rescore', false) ? saved.fitness : -Infinity;
let stalled = 0;

console.log(`${WEIGHTS} genes, population ${POP}, ${SEEDS} games each, ${WORKERS} workers${saved ? `, resuming at generation ${gen0}` : ''}`);
let stop = false;
process.on('SIGINT', () => { if (stop) process.exit(1); stop = true; console.log('\nstopping after this generation…'); });

for (let gen = gen0; gen < gen0 + GENS && !stop; gen++) {
  const t0 = Date.now();
  const seeds = Array.from({ length: SEEDS }, () => Math.floor(Math.random() * 2 ** 31));
  const scores = await evaluate(population, seeds);
  const order = scores.map((s, i) => i).sort((a, b) => scores[b].fitness - scores[a].fitness);
  const top = scores[order[0]];
  const mean = scores.reduce((a, s) => a + s.fitness, 0) / POP;
  history.push({ gen, best: Math.round(top.fitness), mean: Math.round(mean), level: top.level, total: top.total, kills: top.kills, seconds: top.seconds });
  console.log(`gen ${String(gen).padStart(4)}  best ${String(Math.round(top.fitness)).padStart(7)}  mean ${String(Math.round(mean)).padStart(7)}`
    + `  | level ${top.level}${top.won ? ` won ${top.won}/${SEEDS}` : ''}  gates ${top.gates}  souls ${top.souls}  total ${top.total}  kills ${top.kills}  alive ${top.seconds}s  (${((Date.now() - t0) / 1000).toFixed(0)}s)`);

  // the champion of this generation is judged on fresh games, so keep it only if it beats the record
  if (top.fitness > bestEver) {
    bestEver = top.fitness; stalled = 0;
    fs.writeFileSync(bestFile, JSON.stringify({ generation: gen, fitness: Math.round(top.fitness), stats: top, genes: Object.fromEntries(GENES.map((k, i) => [k, +population[order[0]][i].toFixed(3)])), weights: population[order[0]].map(v => +v.toFixed(4)) }));
  } else stalled++;
  fs.writeFileSync(historyFile, JSON.stringify(history));

  // next generation: elites as they are, the rest bred from a tournament of the top half
  const pick = () => { let b = order[Math.floor(Math.random() * POP / 2)]; for (let k = 0; k < 2; k++) { const c = order[Math.floor(Math.random() * POP / 2)]; if (scores[c].fitness > scores[b].fitness) b = c; } return population[b]; };
  const size = stalled > 15 ? 0.5 : 0.25;            // shake things up when progress stalls
  const next = order.slice(0, ELITE).map(i => population[i]);
  while (next.length < POP - 2) next.push(child(pick(), pick(), 0.15, size));
  next.push(randomBrain(), randomBrain());            // a little fresh blood
  population = next;
}

for (const w of workers) w.stop();
