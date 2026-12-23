#!/usr/bin/env node
// Renders an icon set from SVG masters: PNGs at every Windows size, a multi-size .ico, and with
// --msix the MSIX/Store images. A folder holds icon.svg (48-unit master, scaled for every size
// without its own drawing) and optional icon-<px>.svg drawn on that size's pixel grid.
//
//   npm ci --prefix docs/brand/tools
//   node docs/brand/tools/export.mjs [folder ...] [--out <dir>] [--msix]
//
// Default: every docs/brand/directions/* folder into docs/brand/exports/<name>/.
// Sizes: Microsoft Learn, "Construct your Windows app's icon": the ICO holds every AppList
// target size (16-256), so Windows finds an exact match at every scale factor.
import { readFileSync, writeFileSync, mkdirSync, existsSync, readdirSync } from 'node:fs';
import { basename, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Resvg } from '@resvg/resvg-js';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
export const SIZES = [16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 256];

/** PNG of `svgFile` at size x size (or w x h). */
export function render(svgFile, w, h = w) {
  const r = new Resvg(readFileSync(svgFile, 'utf8'), { fitTo: { mode: 'width', value: w }, shapeRendering: 2, background: 'rgba(0,0,0,0)' });
  const img = r.render();
  if (img.height !== h) throw new Error(`${svgFile}: rendered ${img.width}x${img.height}, wanted ${w}x${h}`);
  return img.asPng();
}

/** The hand-drawn file for this size if there is one, else the master. */
export function iconSource(folder, s) {
  const own = join(folder, `icon-${s}.svg`);
  return existsSync(own) ? own : join(folder, 'icon.svg');
}

/** ICO with PNG-compressed entries (Windows Vista and later read these at every size). */
export function ico(entries) {
  const head = Buffer.alloc(6 + 16 * entries.length);
  head.writeUInt16LE(0, 0); head.writeUInt16LE(1, 2); head.writeUInt16LE(entries.length, 4);
  let offset = head.length;
  entries.forEach(({ size, png }, i) => {
    const o = 6 + 16 * i;
    head.writeUInt8(size >= 256 ? 0 : size, o); head.writeUInt8(size >= 256 ? 0 : size, o + 1); // 0 means 256
    head.writeUInt16LE(1, o + 4); head.writeUInt16LE(32, o + 6);                                 // planes, bpp
    head.writeUInt32LE(png.length, o + 8); head.writeUInt32LE(offset, o + 12);
    offset += png.length;
  });
  return Buffer.concat([head, ...entries.map((e) => e.png)]);
}

/** Reads an ICO back and checks every entry: PNG signature, IHDR size equals the directory size. */
export function checkIco(buf, sizes) {
  const n = buf.readUInt16LE(4);
  if (buf.readUInt16LE(2) !== 1 || n !== sizes.length) throw new Error(`ico: ${n} entries, expected ${sizes.length}`);
  for (let i = 0; i < n; i++) {
    const o = 6 + 16 * i, w = buf.readUInt8(o) || 256, len = buf.readUInt32LE(o + 8), at = buf.readUInt32LE(o + 12);
    const png = buf.subarray(at, at + len);
    if (png.readUInt32BE(0) !== 0x89504e47 || png.readUInt32BE(16) !== w || w !== sizes[i]) throw new Error(`ico entry ${i}: bad PNG or size ${w}`);
  }
  return n;
}

/** A square icon centred on a transparent canvas (MSIX tiles and the Store logo). */
function padded(folder, canvasW, canvasH, iconPx) {
  const src = readFileSync(iconSource(folder, iconPx), 'utf8').replace(/^<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '');
  const vb = /viewBox="0 0 (\d+) (\d+)"/.exec(readFileSync(iconSource(folder, iconPx), 'utf8'))[1];
  const k = iconPx / vb, x = (canvasW - iconPx) / 2, y = (canvasH - iconPx) / 2;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${canvasW}" height="${canvasH}" viewBox="0 0 ${canvasW} ${canvasH}"><g transform="translate(${x} ${y}) scale(${k})">${src}</g></svg>`;
  return new Resvg(svg, { fitTo: { mode: 'original' }, shapeRendering: 2 }).render().asPng();
}

export function exportFolder(folder, out, { msix = false } = {}) {
  mkdirSync(out, { recursive: true });
  const entries = SIZES.map((size) => ({ size, png: render(iconSource(folder, size), size) }));
  for (const e of entries) writeFileSync(join(out, `icon-${e.size}.png`), e.png);
  const buf = ico(entries);
  checkIco(buf, SIZES);
  writeFileSync(join(out, 'app_icon.ico'), buf);
  let files = entries.length + 1;
  if (msix) {
    const m = join(out, 'msix'); mkdirSync(m, { recursive: true });
    // AppList target sizes: one drawing serves default, dark (unplated) and light (lightunplated)
    for (const e of entries) for (const alt of ['', '_altform-unplated', '_altform-lightunplated']) {
      writeFileSync(join(m, `Square44x44Logo.targetsize-${e.size}${alt}.png`), e.png); files++;
    }
    const scales = { 100: 1, 200: 2, 400: 4 };
    for (const [name, sc] of Object.entries(scales)) {
      const tiles = { Square44x44Logo: [44, 44, 44], Square150x150Logo: [150, 150, 75], Wide310x150Logo: [310, 150, 75], StoreLogo: [50, 50, 50] };
      for (const [tile, [w, h, icon]] of Object.entries(tiles)) {
        writeFileSync(join(m, `${tile}.scale-${name}.png`), padded(folder, w * sc, h * sc, icon * sc)); files++;
      }
    }
  }
  return files;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  const msix = args.includes('--msix');
  const outAt = args.indexOf('--out'), outDir = outAt >= 0 ? resolve(args[outAt + 1]) : null;
  const folders = args.filter((a, i) => !a.startsWith('--') && i !== outAt + 1);
  const list = folders.length ? folders.map((p) => resolve(p)) : readdirSync(join(ROOT, 'directions')).map((d) => join(ROOT, 'directions', d));
  for (const folder of list) {
    const out = outDir && list.length === 1 ? outDir : join(outDir ?? join(ROOT, 'exports'), basename(folder));
    console.log(`${basename(folder)}: ${exportFolder(folder, out, { msix })} files -> ${out}`);
  }
}
