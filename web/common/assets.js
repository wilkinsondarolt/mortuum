// Loads the exported game (web/data): game.json, atlas sheets, sounds, for the Klik & Play player.
// (The remake, in godot/, reads the same files with godot/game/data.gd.)

export async function loadGame(base = '../data/') {
  const game = await (await fetch(base + 'game.json')).json();
  const sheets = await Promise.all(
    Array.from({ length: game.sheets }, (_, i) => loadImage(`${base}atlas_${i}.png`)));
  const assets = new Assets(game, sheets, base);
  return assets;
}

function loadImage(src) {
  return new Promise((res, rej) => {
    const im = new Image();
    im.onload = () => res(im);
    im.onerror = rej;
    im.src = src;
  });
}

export class Assets {
  constructor(game, sheets, base) {
    this.game = game;
    this.sheets = sheets;
    this.base = base;
    this.masks = new Map();
    this.sheetData = sheets.map(sh => {
      const c = document.createElement('canvas');
      c.width = sh.width; c.height = sh.height;
      const cx = c.getContext('2d', { willReadFrequently: true });
      cx.drawImage(sh, 0, 0);
      return cx.getImageData(0, 0, sh.width, sh.height).data;
    });
    this.audio = null;
    this.buffers = new Map();      // by sound handle
    this.loops = new Set();
  }

  image(id) { return this.game.images[id]; }

  // Draw image `id` so that its hotspot lands on (x, y).
  draw(ctx, id, x, y) {
    const im = this.game.images[id];
    if (!im) return;
    ctx.drawImage(this.sheets[im.s], im.x, im.y, im.w, im.h,
      Math.round(x - im.hx), Math.round(y - im.hy), im.w, im.h);
  }

  // Draw image `id` tiled over a rectangle (quick backdrop motif).
  tile(ctx, id, x, y, w, h) {
    const im = this.game.images[id];
    if (!im) return;
    ctx.save();
    ctx.beginPath(); ctx.rect(x, y, w, h); ctx.clip();
    for (let ty = y; ty < y + h; ty += im.h)
      for (let tx = x; tx < x + w; tx += im.w)
        ctx.drawImage(this.sheets[im.s], im.x, im.y, im.w, im.h, tx, ty, im.w, im.h);
    ctx.restore();
  }

  // 1 byte per pixel collision mask (1 = solid), cached.
  mask(id) {
    let m = this.masks.get(id);
    if (m) return m;
    const im = this.game.images[id];
    const data = this.sheetData[im.s];
    const W = this.sheets[im.s].width;
    m = new Uint8Array(im.w * im.h);
    for (let y = 0; y < im.h; y++)
      for (let x = 0; x < im.w; x++)
        m[y * im.w + x] = data[((im.y + y) * W + im.x + x) * 4 + 3] > 0 ? 1 : 0;
    this.masks.set(id, m);
    return m;
  }

  // --- audio ---
  async initAudio() {
    if (this.audio) return;
    this.audio = new AudioContext();
    const entries = Object.entries(this.game.sounds);
    await Promise.all(entries.map(async ([h, s]) => {
      const buf = await (await fetch(this.base + s.file)).arrayBuffer();
      this.buffers.set(+h, await this.audio.decodeAudioData(buf));
    }));
  }

  // `times` is how often a looping sound plays; 0 is for ever.
  play(handle, { loop = false, times = 1 } = {}) {
    if (!this.audio) return null;
    const buf = this.buffers.get(handle);
    if (!buf) return null;
    const src = this.audio.createBufferSource();
    src.buffer = buf;
    src.loop = loop;
    src.connect(this.audio.destination);
    src.start();
    if (loop) {
      if (times > 0) src.stop(this.audio.currentTime + buf.duration * times);
      this.loops.add(src);
      src.onended = () => this.loops.delete(src);
    }
    return src;
  }

  stopLoops() {
    for (const src of this.loops) src.stop();
    this.loops.clear();
  }
}
