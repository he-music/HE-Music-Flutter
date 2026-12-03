#!/usr/bin/env node
// npm install --prefix .artifacts/rive-tools rive-mcp-server@0.3.0 --ignore-scripts
import { execFileSync } from 'node:child_process';
import { writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const directory = resolve(process.env.RIVE_GENERATOR_DIR ?? '.artifacts/rive-tools/node_modules/rive-mcp-server');
const { createRiv } = await import(pathToFileURL(resolve(directory, 'dist/rivWriter.js')));
const { importSvg } = await import(pathToFileURL(resolve(directory, 'dist/svgImport.js')));
const width = 720, height = 1560, fps = 30, duration = 360;
const clamp = (value) => Math.min(1, Math.max(0, value));
const lerp = (a, b, t) => a + (b - a) * t;
const smooth = (value) => {
  const t = clamp(value);
  return t * t * (3 - 2 * t);
};
const envelope = (p, edge = .12) => clamp((p - .06) / edge) * clamp((.94 - p) / edge);

function board(dark) {
  const groups = [], shapes = [], images = [], tracks = [];
  const mode = dark ? 'dark' : 'light';
  const palette = dark ? ['FBAAFF', '86F9F5', 'FFC592'] : ['904F9F', '267A94', 'CA6766'];
  function animation(id, period, offset, sample, step = 2) {
    const keys = {};
    for (let frame = 0; frame <= duration; frame += step) {
      const values = sample(((frame + offset) % period) / period);
      for (const [property, value] of Object.entries(values)) {
        (keys[property] ??= []).push({ frame, value });
      }
    }
    for (const [property, keyframes] of Object.entries(keys)) {
      tracks.push({ target: id, property, keyframes });
    }
  }
  function svg(id, body) {
    const source = '<svg xmlns="http://www.w3.org/2000/svg" width="720" height="1560" viewBox="0 0 720 1560">' + body + '</svg>';
    shapes.push(...importSvg(source, { idPrefix: id + '_' }).shapes.map((shape) => ({ ...shape, parent: id })));
  }

  // Two rain depths. Each drop accelerates locally in perspective, building
  // opacity only while inside its lane. Two clear frames mask every reset.
  for (let i = 0; i < 27; i++) {
    const id = 'rain_' + i;
    const near = i >= 18;
    const length = (near ? 47 : 22) + (i * 17 % (near ? 31 : 23));
    const radius = near ? 2.6 : 1.6;
    const color = palette[i % 3];
    // Rain across the street, never in front of the near window mullions.
    const x = width * (.035 + (i * .137 % .51));
    const y = height * (.1 + (i * .153 % .7));
    const distance = near ? 380 : 235;
    const slope = near ? .12 : .075;
    groups.push({ id, opacity: 0 });
    shapes.push({
      id: id + '_streak', parent: id, type: 'polygon', closed: true,
      points: [{ x: -length * slope, y: -length }, { x: radius / 2, y: -1 },
        { x: -radius / 2, y: 1 }],
      fill: { gradient: {
        type: 'linear', start: { x: 0, y: -length }, end: { x: 0, y: 0 },
        stops: [{ color: '#00' + color, position: 0 }, { color: '#FF' + color, position: 1 }],
      } },
    });
    animation(id, near ? 60 : (i % 2 ? 72 : 90), i * 17, (p) => {
      const dy = distance * (.77 * p + .23 * p * p);
      return {
        x: x + slope * dy, y: y + dy,
        opacity: envelope(p) * (dark ? (near ? .72 : .54) : (near ? .55 : .35)),
      };
    });
  }

  // Street-level impacts: the outer and inner rings expand together and lose
  // strength on wet stone. Keep these below the title and above the player.
  const puddles = [[.20, .72], [.52, .76], [.69, .81], [.31, .84]];
  for (const [i, [x, y]] of puddles.entries()) {
    const id = 'ripple_' + i;
    const accent = palette[i % 3];
    groups.push({ id, x: width * x, y: height * y, opacity: 0 });
    svg(id, '<ellipse cx="0" cy="0" rx="30" ry="6.8" fill="none" stroke="#' + accent + '" stroke-width="1.8"/>'
      + '<ellipse cx="0" cy="0" rx="23" ry="4.6" fill="none" stroke="#' + accent + '" stroke-opacity=".45" stroke-width="1.2"/>');
    animation(id, i % 2 ? 90 : 120, 17 + 29 * i, (p) => {
      const age = clamp((p - .08) / .58);
      const radius = (.2 + 1.18 * (1 - (1 - age) ** 1.5)) * (.8 + i * .10);
      return {
        scaleX: radius, scaleY: radius,
        opacity: clamp((p - .08) / .06) * (1 - age) ** 1.35 * (dark ? .96 : .78),
      };
    });
  }

  // Window lens: use the exact wallpaper, not a generic glass sprite. Clip a
  // moving sample of the shop window to the bead's outline, then add the rim
  // and transmitted highlight. PNG is half resolution: a bead shows <30 px.
  function sampleWallpaper({ x, y, width, height }, halfSize = false) {
    return execFileSync('magick', [
      'assets/skins/prism_rain/wallpaper_' + mode + '.webp',
      '-crop', width + 'x' + height + '+' + x + '+' + y, '+repage',
      ...(halfSize ? ['-resize', '50%'] : []), '-strip', 'PNG24:-',
    ]);
  }
  const windowCrop = { x: 452, y: 158, width: 268, height: 672 };
  const windowTexture = sampleWallpaper(windowCrop, true);
  const beadShape = 'M-1-16C4-15 5-9 8-5C12 0 12 6 9 10C4 17-5 16-9 11C-13 6-11 0-8-5C-5-10-6-15-1-16Z';
  const rim = dark ? '#FFC394' : '#FFF6DA';
  const shade = dark ? '#180D39' : '#655273';

  // Both beads are on the same pane and use the same clock. The smaller one
  // slides into the main bead, which elongates and accelerates after joining.
  const mergeAt = .50;
  function mainDrop(p) {
    const creep = smooth((p - .08) / (mergeAt - .08));
    const slide = clamp((p - mergeAt) / .40) ** 1.42;
    return [lerp(567, 579, creep) + 12 * slide, lerp(338, 510, creep) + 270 * slide];
  }
  function windowDrop(id, size, offset, sample) {
    const artwork = id + '_art';
    const lens = id + '_lens';
    const z = 100 + images.length * 10;
    groups.push({ id, opacity: 0 });
    const extras = '<path d="M-8 3C-8 0-6-3-5-5" fill="none" stroke="#FFF9EF" stroke-width="1.55" stroke-opacity=".87" stroke-linecap="round"/>'
      + '<path d="M-3 11C0 13 6 12 8 7" fill="none" stroke="' + rim + '" stroke-width="1.7" stroke-opacity=".73" stroke-linecap="round"/>';
    const svgStart = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 720 1560">';
    const [mask, ...rimShapes] = importSvg(svgStart
      + '<path d="' + beadShape + '" fill="#140D33" fill-opacity="0"/>'
      + '<path d="M-10 7C-13 0-5-8-5-13Q-4-16 0-16" fill="none" stroke="' + shade + '" stroke-width="1" stroke-opacity=".38"/>'
      + extras + '</svg>', { idPrefix: artwork + '_' }).shapes;
    shapes.push({ ...mask, parent: id, z });
    shapes.push({
      id: id + '_wet_streak', parent: id, z: z - 1, type: 'polygon', closed: true,
      points: [{ x: -4.8, y: 2 }, { x: -2, y: -42 }, { x: -1, y: -78 }, { x: 2.8, y: -25 }, { x: 5.2, y: 3 }],
      fill: { gradient: {
        type: 'linear', start: { x: 0, y: -78 }, end: { x: 0, y: 4 },
        stops: [
          { color: '#00FFF2DC', position: 0 }, { color: '#22FFF2DC', position: .62 },
          { color: dark ? '#84FFCAA3' : '#63A48CC4', position: 1 },
        ],
      } },
    });
    for (const shape of rimShapes) shapes.push({ ...shape, parent: id, z: z + 2 });
    images.push({ id: lens, bytes: windowTexture, parent: id, clipBy: mask.id, opacity: dark ? .68 : .43, z: z + 1 });

    animation(id, duration, offset, (p) => {
      const { x, y, elongation, opacity } = sample(p);
      return { x, y, opacity, scaleX: size / Math.sqrt(elongation), scaleY: size * elongation };
    });
    animation(lens, duration, offset, (p) => {
      const { x, y, elongation } = sample(p);
      // Inverse of the bead transform: stretching changes the aperture, not
      // the world position of the source. Offset and magnify the source to
      // bend recognizable highlights and keep the lens registered to the pane.
      const sx = size / Math.sqrt(elongation), sy = size * elongation;
      const magnification = 1.38;
      return {
        x: (windowCrop.x + windowCrop.width / 2 - x + 8) * magnification / sx,
        y: (windowCrop.y + windowCrop.height / 2 - y - 11) * magnification / sy,
        scaleX: 2 * magnification / sx,
        scaleY: 2 * magnification / sy,
      };
    });
  }
  windowDrop('pane_bead', 1.46, 46, (p) => {
    const [x, y] = mainDrop(p);
    const joined = smooth((p - mergeAt) / .10);
    return { x, y, elongation: .94 + .47 * joined, opacity: envelope(p, .10) };
  });
  windowDrop('joining_bead', .90, 46, (p) => {
    const [x, y] = mainDrop(p);
    const approach = smooth((p - .25) / .25);
    return {
      x: lerp(547, x, approach), y: lerp(456, y, approach),
      elongation: .84 + .30 * approach,
      opacity: smooth((p - .14) / .11) * (1 - smooth((p - .47) / .036)),
    };
  });
  windowDrop('side_bead', .95, 213, (p) => ({
    x: lerp(615, 632, smooth(p)) + 4 * Math.sin(p * Math.PI * 3),
    y: lerp(250, 745, .34 * p + .66 * p ** 1.7),
    elongation: .95 + .36 * p,
    opacity: envelope(p, .09) * .86,
  }));

  // Separate exterior droplet from the edge of the awning. A single frame of
  // contact starts both the tiny spray and the light bending across the wet
  // pavement; nothing pulses on a separate clock.
  const impactX = 484, impactY = 1034, fallStart = .32, strike = .51;
  const eaveBead = 'eave_bead';
  groups.push({ id: eaveBead, opacity: 0 });
  svg(eaveBead, '<path d="' + beadShape + '" fill="' + rim + '" fill-opacity=".58" stroke="' + shade + '" stroke-width="1.5"/>'
    + '<path d="M-6 0Q-5-5-2-7" fill="none" stroke="#FFF7E6" stroke-width="2.4" stroke-linecap="round"/>');
  animation(eaveBead, 180, 11, (p) => {
    const fall = clamp((p - fallStart) / (strike - fallStart));
    return {
      x: lerp(432, impactX, fall),
      y: lerp(246, impactY, .24 * fall + .76 * fall ** 2),
      scaleX: lerp(.58, .27, fall), scaleY: lerp(.51, 1.45, fall),
      opacity: smooth((p - .20) / .12) * (1 - smooth((p - strike) / .008)),
    };
  }, 1);
  const footprint = 'eave_impact';
  groups.push({ id: footprint, x: impactX, y: impactY, opacity: 0 });
  svg(footprint, '<path d="M-54 2Q-45-10 0-11Q43-11 54-1" fill="none" stroke="#' + palette[1] + '" stroke-width="2.4" stroke-linecap="round"/>'
    + '<path d="M-54 2Q-44 11 0 11Q43 11 54-1" fill="none" stroke="' + rim + '" stroke-width="2.8" stroke-linecap="round"/>'
    + '<ellipse cx="0" cy="0" rx="37" ry="7" fill="none" stroke="' + rim + '" stroke-opacity=".48" stroke-width="1.5"/>');
  animation(footprint, 180, 11, (p) => {
    const age = clamp((p - strike) / .31);
    const scale = .13 + 1.32 * (1 - (1 - age) ** 1.55);
    return { opacity: smooth((p - strike) / .02) * (1 - age) ** 1.4, scaleX: scale, scaleY: scale };
  }, 1);
  const refraction = 'puddle_refraction';
  const patch = refraction + '_art';
  const crop = { x: impactX - 112, y: impactY - 34, width: 224, height: 68 };
  groups.push({ id: refraction, x: impactX, y: impactY, opacity: 0 });
  shapes.push({ id: refraction + '_mask', parent: refraction, type: 'ellipse', width: 99, height: 18,
    fill: { color: '#00000000' }, z: -2 });
  images.push({ id: patch, parent: refraction, bytes: sampleWallpaper(crop), clipBy: refraction + '_mask', z: -1 });
  function rippleAge(p) {
    const age = clamp((p - strike) / .29);
    return { age, spread: .18 + 1.27 * (1 - (1 - age) ** 1.5) };
  }
  animation(refraction, 180, 11, (p) => {
    const { age, spread } = rippleAge(p);
    return { scaleX: spread, scaleY: spread, opacity: smooth((p - strike) / .032) * (1 - age) ** 1.8 * .43 };
  });
  animation(patch, 180, 11, (p) => {
    const { age, spread } = rippleAge(p);
    const wave = Math.sin(age * Math.PI * 4) * (1 - age);
    return { x: 9 * wave / spread, y: 3.5 * wave / spread, scaleX: (1 + .2 * wave) / spread, scaleY: 1 / spread };
  });
  for (let i = 0; i < 5; i++) {
    const id = 'eave_splash_' + i;
    groups.push({ id, opacity: 0 });
    shapes.push({ id: id + '_core', parent: id, type: 'ellipse', width: 3.8 - i * .3, height: 4.7 - i * .3,
      fill: { color: i % 2 ? rim : '#' + palette[1] } });
    animation(id, 180, 11, (p) => {
      const age = clamp((p - strike) / (.09 + i * .009));
      return {
        x: impactX + (i - 2) * (3 + 16 * age),
        y: impactY - (23 + (i * 19 % 27)) * 4 * age * (1 - age),
        opacity: smooth((p - strike) / .008) * (1 - age) ** 1.1,
      };
    }, 1);
  }

  return {
    name: dark ? 'PrismRainNight' : 'PrismRainDay', width, height, groups, shapes, images,
    animations: [{ name: 'prism_rain', fps, duration, loop: 'loop', tracks }],
    stateMachine: {
      name: 'AmbientLoop', inputs: [],
      states: [{ name: 'weather', animation: 'prism_rain' }],
      transitions: [{ from: 'entry', to: 'weather' }],
    },
  };
}

const artboards = [board(false), board(true)];
for (const artboard of artboards) {
  for (const { target, property, keyframes } of artboard.animations[0].tracks) {
    if (keyframes[0].value !== keyframes.at(-1).value) {
      throw new Error('Loop seam: ' + artboard.name + '/' + target + '/' + property);
    }
  }
}
const { bytes, warnings } = createRiv({ artboards });
if (warnings.length) throw new Error(warnings.join('\n'));
await writeFile('assets/skins/prism_rain/ambient.riv', bytes);
console.log('Prism Rain: ' + bytes.length + ' bytes, 2 artboards, 12 second loop.');
