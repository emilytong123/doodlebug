#!/usr/bin/env node
/* Generates the DoodleBug app icons as PNGs without any dependencies. */
import { deflateSync } from 'node:zlib';
import { writeFileSync, mkdirSync, copyFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const OUT = join(HERE, '..', 'icons');
mkdirSync(OUT, { recursive: true });

/* ── tiny PNG encoder ─────────────────────────────────────────────── */
const CRC_TABLE = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  CRC_TABLE[n] = c >>> 0;
}
function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([len, body, crc]);
}
function encodePNG(width, height, rgba, { opaque = false } = {}) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;                    // bit depth
  ihdr[9] = opaque ? 2 : 6;       // RGB or RGBA
  const channels = opaque ? 3 : 4;
  const stride = width * channels;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    const rowStart = y * (stride + 1);
    raw[rowStart] = 0; // filter: none
    if (opaque) {
      for (let x = 0; x < width; x++) {
        const s = (y * width + x) * 4;
        const d = rowStart + 1 + x * 3;
        raw[d] = rgba[s];
        raw[d + 1] = rgba[s + 1];
        raw[d + 2] = rgba[s + 2];
      }
    } else {
      rgba.copy(raw, rowStart + 1, y * width * 4, (y + 1) * width * 4);
    }
  }
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

/* ── drawing helpers (rendered at 4× then box-downsampled) ─────────── */
const SS = 4;
const BG_TOP = [8, 40, 93];
const BG_BOTTOM = [1, 17, 46];
const GOLD = [245, 182, 78];

function lerp(a, b, t) { return a + (b - a) * t; }
function clamp01(v) { return v < 0 ? 0 : v > 1 ? 1 : v; }

function insideRoundedRect(x, y, cx, cy, halfW, halfH, r) {
  const dx = Math.abs(x - cx) - (halfW - r);
  const dy = Math.abs(y - cy) - (halfH - r);
  if (dx <= 0 && dy <= 0) return true;
  const ax = Math.max(dx, 0);
  const ay = Math.max(dy, 0);
  return ax * ax + ay * ay <= r * r;
}

function distToSegment(px, py, ax, ay, bx, by) {
  const vx = bx - ax, vy = by - ay;
  const wx = px - ax, wy = py - ay;
  const len2 = vx * vx + vy * vy;
  const t = len2 === 0 ? 0 : clamp01((wx * vx + wy * vy) / len2);
  return Math.hypot(px - (ax + vx * t), py - (ay + vy * t));
}

function drawIcon(size, { maskable = false, square = false } = {}) {
  const S = size * SS;
  const fullBleed = maskable || square;
  const design = maskable ? 0.76 : 0.92;   // shrink artwork inside the safe zone
  const scale = design;

  // background: rounded square normally, full bleed when masked by the OS
  const bgRadius = S * 0.225;
  const bgHalf = S * 0.5;
  const frameHalf = S * 0.5 * scale * 0.70;
  const frameRadius = S * 0.16 * scale;
  const stroke = S * 0.035 * scale;

  const waveAmp = S * 0.08 * scale;
  const waveX0 = S * 0.5 - S * 0.2 * scale;
  const waveX1 = S * 0.5 + S * 0.2 * scale;
  // two eyes above the wave, so the mark reads as a face
  const eyeOffset = S * 0.155 * scale;
  const dotY = S * 0.5 - S * 0.115 * scale;
  // Mouth centre is exactly halfway between the eyes and the face square's
  // bottom edge.
  const frameBottomY = S * 0.5 + frameHalf;
  const waveY = (dotY + frameBottomY) / 2;
  const dotR = S * 0.029 * scale;

  // ── rasterise the amber artwork into a mask first (fast) ──
  const mask = new Uint8Array(S * S);

  // One full sine period (0 → 2π): centre → crest → centre → trough → centre.
  // No mirrored second pass.
  const steps = 260;
  function stampSegment(ax, ay, bx, by, rad) {
    const x0 = Math.max(0, Math.floor(Math.min(ax, bx) - rad - 1));
    const x1 = Math.min(S - 1, Math.ceil(Math.max(ax, bx) + rad + 1));
    const y0 = Math.max(0, Math.floor(Math.min(ay, by) - rad - 1));
    const y1 = Math.min(S - 1, Math.ceil(Math.max(ay, by) + rad + 1));
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        if (distToSegment(x + 0.5, y + 0.5, ax, ay, bx, by) <= rad) {
          mask[y * S + x] = 1;
        }
      }
    }
  }
  function stampWave() {
    let prevX = waveX0;
    let prevY = waveY;
    for (let s = 1; s <= steps; s++) {
      const t = s / steps;
      const wx = lerp(waveX0, waveX1, t);
      // SVG y grows downward, so subtract sine to put the first hump above.
      const wy = waveY - Math.sin(t * Math.PI * 2) * waveAmp;
      stampSegment(prevX, prevY, wx, wy, stroke * 0.55);
      prevX = wx;
      prevY = wy;
    }
  }
  stampWave();

  // eyes
  for (const dotX of [S * 0.5 - eyeOffset, S * 0.5 + eyeOffset]) {
    const x0 = Math.max(0, Math.floor(dotX - dotR - 1));
    const x1 = Math.min(S - 1, Math.ceil(dotX + dotR + 1));
    const y0 = Math.max(0, Math.floor(dotY - dotR - 1));
    const y1 = Math.min(S - 1, Math.ceil(dotY + dotR + 1));
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        if (Math.hypot(x + 0.5 - dotX, y + 0.5 - dotY) <= dotR) mask[y * S + x] = 1;
      }
    }
  }

  // rounded frame: per-pixel test
  {
    const cx = S / 2, cy = S / 2;
    for (let y = 0; y < S; y++) {
      for (let x = 0; x < S; x++) {
        if (mask[y * S + x]) continue;
        const px = x + 0.5, py = y + 0.5;
        const outer = insideRoundedRect(px, py, cx, cy, frameHalf, frameHalf, frameRadius);
        if (!outer) continue;
        const inner = insideRoundedRect(
          px, py, cx, cy,
          frameHalf - stroke, frameHalf - stroke,
          Math.max(1, frameRadius - stroke)
        );
        if (!inner) {
          mask[y * S + x] = 1;
        } else {
          const dx = Math.abs(px - cx);
          const dy = Math.abs(py - cy);
          if (dx > frameHalf - frameRadius && dy > frameHalf - frameRadius) {
            const ox = dx - (frameHalf - frameRadius);
            const oy = dy - (frameHalf - frameRadius);
            const d = Math.hypot(ox, oy);
            if (d <= frameRadius && d >= frameRadius - stroke) mask[y * S + x] = 1;
          }
        }
      }
    }
  }

  // ── compose pixels ──
  const buf = Buffer.alloc(S * S * 4);
  for (let y = 0; y < S; y++) {
    const ty = y / S;
    const bg = [
      Math.round(lerp(BG_TOP[0], BG_BOTTOM[0], ty)),
      Math.round(lerp(BG_TOP[1], BG_BOTTOM[1], ty)),
      Math.round(lerp(BG_TOP[2], BG_BOTTOM[2], ty)),
    ];
    // subtle gold glow near the top
    const glow = Math.max(0, 1 - Math.hypot((ty - 0.0) * 1.8, 0.35)) * 0.08;

    for (let x = 0; x < S; x++) {
      const i = (y * S + x) * 4;
      let r = bg[0], g = bg[1], b = bg[2], a = 255;

      if (!fullBleed && !insideRoundedRect(x + 0.5, y + 0.5, S / 2, S / 2, bgHalf, bgHalf, bgRadius)) {
        a = 0;
      } else {
        r = Math.round(r + (GOLD[0] - r) * glow);
        g = Math.round(g + (GOLD[1] - g) * glow);
        b = Math.round(b + (GOLD[2] - b) * glow);
        if (mask[y * S + x]) {
          r = GOLD[0]; g = GOLD[1]; b = GOLD[2]; a = 255;
        }
      }

      buf[i] = r; buf[i + 1] = g; buf[i + 2] = b; buf[i + 3] = a;
    }
  }

  // box downsample SS×SS
  const out = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < SS; sy++) {
        for (let sx = 0; sx < SS; sx++) {
          const i = ((y * SS + sy) * S + (x * SS + sx)) * 4;
          r += buf[i]; g += buf[i + 1]; b += buf[i + 2]; a += buf[i + 3];
        }
      }
      const n = SS * SS;
      const i = (y * size + x) * 4;
      out[i] = Math.round(r / n);
      out[i + 1] = Math.round(g / n);
      out[i + 2] = Math.round(b / n);
      out[i + 3] = Math.round(a / n);
    }
  }
  return out;
}

function write(name, size, opts) {
  const rgba = drawIcon(size, opts);
  const opaque = !!(opts && (opts.square || opts.maskable));
  writeFileSync(join(OUT, name), encodePNG(size, size, rgba, { opaque }));
  console.log(`✓ ${name} (${size}×${size})`);
}

write('icon-180.png', 180);
write('icon-192.png', 192);
write('icon-512.png', 512);
write('icon-maskable-512.png', 512, { maskable: true });
write('icon-1024.png', 1024, { square: true });

// Keep the iOS app icon and the in-app brand mark in lockstep with the web set.
const assets = join(HERE, '..', '..', 'ios', 'DoodleBug', 'Assets.xcassets');
const appIconDir = join(assets, 'AppIcon.appiconset');
const brandDir = join(assets, 'BrandMark.imageset');
mkdirSync(appIconDir, { recursive: true });
mkdirSync(brandDir, { recursive: true });
copyFileSync(join(OUT, 'icon-1024.png'), join(appIconDir, 'AppIcon-1024.png'));
copyFileSync(join(OUT, 'icon-1024.png'), join(brandDir, 'BrandMark.png'));
console.log('✓ iOS AppIcon-1024.png + BrandMark/BrandMark.png');
