#!/usr/bin/env node
// npm install --prefix .artifacts/rive-tools rive-mcp-server@0.3.0 --ignore-scripts
// node scripts/generate_tidal_ambient.mjs
import { mkdir, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { reefFishArtwork, schoolFishArtwork } from './tidal_fish_art.mjs';
import { blueWhaleArtwork } from './tidal_blue_whale_art.mjs';
import { jellyFilaments, moonJellyArtwork } from './tidal_jellyfish_art.mjs';
const directory = resolve(process.env.RIVE_GENERATOR_DIR ?? '.artifacts/rive-tools/node_modules/rive-mcp-server');
const { createRiv } = await import(pathToFileURL(resolve(directory, 'dist/rivWriter.js')));
const { importSvg } = await import(pathToFileURL(resolve(directory, 'dist/svgImport.js')));
const width = 900, height = 1600, fps = 30;
const fishLoopSeconds = 24;
const nightOpeningFrame = 14 * fps;
const whaleStart = 25;
const whaleEnd = 44;
function smoothstep(value) {
  const t = Math.max(0, Math.min(1, value));
  return t * t * (3 - 2 * t);
}

function whaleVisibility(time) {
  return smoothstep((time - whaleStart + 1.5) / 3.6) * smoothstep((whaleEnd - time) / 3.4);
}

// Shape-preserving Hermite slopes. Positions continue through each waypoint
// without stopping at each segment boundary or backing up between them.
function poseAt(waypoints, time) {
  const index = waypoints.findIndex(([t], i) => i > 0 && time <= t) - 1;
  const a = waypoints[index], b = waypoints[index + 1];
  const span = b[0] - a[0], t = (time - a[0]) / span;
  function rate(i, channel) {
    return (waypoints[i + 1][channel] - waypoints[i][channel]) / (waypoints[i + 1][0] - waypoints[i][0]);
  }
  function slope(i, channel) {
    if (i === 0) return rate(i, channel);
    if (i === waypoints.length - 1) return rate(i - 1, channel);
    const before = rate(i - 1, channel), after = rate(i, channel);
    return before * after > 0 ? 2 * before * after / (before + after) : 0;
  }
  return a.slice(1).map((value, indexInPose) => {
    const channel = indexInPose + 1;
    return value * (1 + 2 * t) * (1 - t) ** 2 + b[channel] * t ** 2 * (3 - 2 * t)
      + span * (slope(index, channel) * t * (1 - t) ** 2 - slope(index + 1, channel) * (1 - t) * t ** 2);
  });
}
function artboard(dark) {
  const duration = fps * fishLoopSeconds * (dark ? 2 : 1);
  const groups = [], shapes = [], tracks = [];
  function svg(id, body) {
    const imported = importSvg(`<svg xmlns="http://www.w3.org/2000/svg" width="900" height="1600" viewBox="0 0 900 1600">${body}</svg>`, { idPrefix: `${id}_` }).shapes.map((shape) => ({ ...shape, parent: id }));
    shapes.push(...imported);
    return imported;
  }
  function cycle(target, property, base, amplitude, period, phase = 0) {
    const keyframes = [];
    for (let frame = 0; frame <= duration; frame += period < 90 ? 3 : 15) {
      keyframes.push({ frame, value: base + amplitude * Math.sin(frame / period * Math.PI * 2 + phase) });
    }
    return { target, property, keyframes };
  }

  function drawBlueWhale() {
    const id = 'blue_whale';
    const art = blueWhaleArtwork();
    const parts = [
      ['fluke', 'fluke'], ['rear', 'rear'],
      ['left_fin', 'flipper', -77, 40, -1], ['right_fin', 'flipper', 77, 40],
      ['throat', 'throat'], ['head', 'head'],
      ['left_eye', 'eye', -100, 13], ['right_eye', 'eye', 100, 13, -1],
      ['reflection', 'reflection', -100, 13],
    ];
    groups.push({ id, x: width / 2 });
    for (const [part, artwork, x = 0, y = 0, scaleX = 1] of parts) {
      const joint = id + '_' + part;
      groups.push({ id: joint, parent: id, x, y, scaleX });
      svg(joint, art[artwork]);
    }

    // [seconds, screen y, head scale, rear length, visibility]. Near the
    // camera, the head rises while the extended body and fluke follow.
    const route = [
      [0, 914, .28, .30, 0], [3, 932, .41, .33, .33], [5.5, 965, .62, .36, .64],
      [8, 1006, .81, .44, .75], [10.1, 1001, 1.08, .59, .83],
      [12.4, 845, 1.58, .88, .79], [14.5, 459, 2.17, 1.21, .66],
      [16.6, -89, 2.39, 1.47, .54], [19, -1030, 2.42, 1.51, 0],
    ];
    const channels = [
      ['y'], ['scaleX'], ['scaleY'], ['opacity'],
      ['scaleY', 'rear'], ['y', 'fluke'], ['scaleX', 'fluke'], ['scaleY', 'fluke'],
      ['rotation', 'left_fin'], ['rotation', 'right_fin'],
      ['scaleY', 'left_fin'], ['scaleY', 'right_fin'], ['scaleY', 'throat'],
      ['scaleY', 'left_eye'], ['scaleY', 'right_eye'],
      ['opacity', 'left_eye'], ['opacity', 'right_eye'], ['opacity', 'reflection'],
    ];
    const keys = channels.map(() => []);
    for (let frame = 0; frame <= duration; frame += 3) {
      const elapsed = frame / fps - whaleStart;
      const at = elapsed >= 0 && elapsed <= whaleEnd - whaleStart ? elapsed : 0;
      const phase = at * Math.PI / 1.85;
      const glide = smoothstep((at - 5.55) / .82) * smoothstep((8.45 - at) / 1.15);
      const effort = (1 - .84 * glide) * smoothstep(at / 1.8) * smoothstep((19 - at) / 2.4);
      const travel = Math.max(0, Math.min(19, at - .18 * effort * Math.sin(phase - 1.4)));
      const [y, size, rearLength, opacity] = poseAt(route, travel);
      const tailStroke = Math.sin(phase - 1.2) * effort;
      const rearStretch = rearLength * (1 + .11 * tailStroke);
      const finStroke = 5 + 9 * effort * Math.sin(phase - .26);
      const finFlex = .92 + .17 * effort * Math.cos(phase - .26);
      const blink = 1 - .94 * Math.exp(-((at - 8.8) ** 2) / .027);
      const open = smoothstep((at - 3.0) / .38) * blink;
      const lid = .08 + .92 * open;
      const glint = smoothstep((at - 3.15) / .42) * smoothstep((5.5 - at) / 1.1);
      const values = [
        y + 8 * effort * Math.sin(phase + .65), size, size, opacity,
        rearStretch, 199 * rearStretch, .68 + .13 * Math.min(1, rearLength),
        .47 + .28 * rearLength + .23 * tailStroke,
        -finStroke, finStroke, finFlex, finFlex, .78 + .22 * smoothstep((at - 7) / 5),
        lid, lid, open, .74 * open, glint,
      ];
      keys.forEach((keyframes, index) => keyframes.push({ frame, value: values[index] }));
    }
    channels.forEach(([property, part], index) => {
      const target = part ? id + '_' + part : id;
      tracks.push({ target, property, keyframes: keys[index] });
    });
  }
  if (dark) drawBlueWhale();

  function drawSchool() {
    const art = schoolFishArtwork(dark);
    const start = dark ? 13 : 3.5;
    // [seconds, center x, center y, spacing]. A curved rise leads into a
    // turn. At night, the school spreads as it departs before the encounter.
    const route = [
      [0, -135, 945, .86], [1.9, 125, 927, .96], [3.6, 387, 867, 1.03],
      [5.3, 634, 792, .93], [6.45, 696, 711, .72], [7.5, 622, 650, .91],
      [9.1, 392, 618, 1.06], [11.7, -139, 674, dark ? 1.62 : 1.13],
    ];
    const end = route.at(-1)[0];
    const members = [
      [-78, -12, .56, -.47], [-57, 28, .64, -.30], [-37, -38, .67, -.19],
      [-31, 7, .76, -.09], [-14, 50, .63, -.02], [-5, -14, .78, .03],
      [18, 19, .85, .13], [26, -46, .69, .18], [41, -6, .84, .24],
      [53, 37, .96, .32], [69, -27, .81, .37], [87, 4, 1.01, .48],
    ];
    for (const [index, [offsetX, offsetY, size, delay]] of members.entries()) {
      const id = 'school_fish_' + index;
      const tail = id + '_tail';
      groups.push({ id, scaleY: size }, { id: tail, parent: id, x: -16 });
      svg(tail, art.tail);
      svg(id, art.body);

      const channels = [
        [id, 'x'], [id, 'y'], [id, 'scaleX'], [id, 'rotation'], [id, 'opacity'],
        [tail, 'rotation'], [tail, 'scaleX'],
      ];
      const keys = channels.map(() => []);
      for (let frame = 0; frame <= duration; frame += 3) {
        const time = frame / fps - start;
        if (frame !== 0 && frame !== duration && (time < -1 || time > end + 1)) continue;
        const at = Math.max(0, Math.min(end, time - delay));
        const [x, y, spacing] = poseAt(route, at);
        const [aheadX, aheadY] = poseAt(route, Math.min(end, at + .12));
        const [behindX, behindY] = poseAt(route, Math.max(0, at - .12));
        const dx = aheadX - behindX, dy = aheadY - behindY;
        const facing = dx / Math.hypot(dx, dy * 1.28);
        const pitch = Math.atan2(dy, Math.max(1, Math.abs(dx))) * 180 / Math.PI;
        const beat = at * Math.PI * 2 / (.73 + index % 4 * .072) + index * 1.74;
        const fade = smoothstep(Math.min(at / 1.3, (end - at) / 1.5));
        const values = [
          x + offsetX * spacing + 4 * Math.sin(at * 1.4 + index),
          y + offsetY * spacing + 5 * Math.cos(at * 1.7 + index * 1.93),
          size * facing, Math.max(-34, Math.min(34, pitch)) * facing,
          fade * (dark ? .77 : .82) * (.55 + size * .40),
          Math.sin(beat) * 22, .72 + .24 * Math.cos(beat),
        ];
        keys.forEach((keyframes, i) => keyframes.push({ frame, value: values[i] }));
      }
      // Put the hidden endpoint back at the start on the last sample.
      keys.forEach((keyframes) => { keyframes.at(-1).value = keyframes[0].value; });
      channels.forEach(([target, property], i) => tracks.push({ target, property, keyframes: keys[i] }));
    }
  }
  drawSchool();

  function swimmingFish({ species, scale, starts, waypoints, tailBase, flares, face, beat, opacity }) {
    const id = 'ornamental_' + species;
    const facing = id + '_facing', tail = id + '_tail', dorsal = id + '_dorsal';
    const body = id + '_body', pectoral = id + '_pectoral';
    const art = reefFishArtwork(species, dark);
    const [tailX, tailY] = art.tailJoint, [finX, finY] = art.pectoralJoint;
    const size = scale * (dark ? .94 : 1);
    groups.push(
      { id, scaleX: size, scaleY: size },
      { id: facing, parent: id, scaleX: face },
      { id: tail, parent: facing, x: tailX, y: tailY },
      { id: dorsal, parent: facing },
      { id: body, parent: facing },
      { id: pectoral, parent: facing, x: finX, y: finY },
    );
    svg(tail, art.tail);
    svg(dorsal, art.dorsal);
    svg(body, art.body);
    svg(pectoral, art.pectoral);

    const channels = [
      [id, 'x'], [id, 'y'], [id, 'opacity'], [facing, 'scaleX'], [facing, 'rotation'],
      [tail, 'rotation'], [tail, 'scaleX'], [dorsal, 'scaleY'], [pectoral, 'rotation'], [pectoral, 'scaleY'],
    ];
    const keys = channels.map(() => []);
    const start = starts[dark ? 1 : 0];
    const end = waypoints.at(-1)[0];
    for (let frame = 0; frame <= duration; frame += 3) {
      const time = (frame / fps + fishLoopSeconds - start) % fishLoopSeconds;
      const at = Math.min(time, end);
      const [x, y, effort, yaw] = poseAt(waypoints, at);
      const fade = smoothstep(Math.min(at / .85, (end - at) / 1.05));
      const pitch = poseAt(waypoints, Math.min(end, at + .18))[1] - poseAt(waypoints, Math.max(0, at - .18))[1];
      const stroke = at * Math.PI * 2 / beat;
      const fin = Math.sin(stroke * .57 + .6);
      const visibility = dark ? .85 * (1 - .94 * whaleVisibility(frame / fps)) : 1;
      const values = [
        x, y + flares * Math.sin(at * 2.1), opacity * visibility * fade,
        face * yaw, Math.max(-8, Math.min(8, pitch * .85)) + .75 * Math.sin(at * 2.1),
        Math.sin(stroke) * (tailBase + effort * 11), .91 + Math.sin(stroke - .9) * (.035 + effort * .09),
        .97 + fin * .035, fin * flares, .83 + Math.sin(stroke * .57 + 1.3) * flares * .024,
      ];
      keys.forEach((keyframes, index) => keyframes.push({ frame, value: values[index] }));
    }
    channels.forEach(([target, property], index) => tracks.push({ target, property, keyframes: keys[index] }));
  }
  // Spread the passes across the open right side, midwater, and the reef.
  // [seconds since entry, x, y, tail effort, side-on width].
  const fish = [
    { species: 'lionfish', scale: 1.17, starts: [0, 3], face: -1, beat: 1.38, flares: 12, tailBase: 2, opacity: 1,
      waypoints: [[0, 912, 1085, .4, .9], [1.3, 722, 1055, .38, .97], [3, 574, 1060, .15, .93],
        [4.4, 546, 1068, .09, .79], [5.5, 512, 1054, .25, .91], [7, 292, 1012, .48, 1], [8.8, -120, 1060, .28, .93]] },
    { species: 'mandarin', scale: .75, starts: [6.3, 10.7], face: 1, beat: .58, flares: 5, tailBase: 5, opacity: .75,
      waypoints: [[0, 310, 806, .58, .9], [1.25, 465, 727, .69, .98], [2.2, 502, 704, .18, .84],
        [3.05, 599, 641, .85, .98], [4.25, 632, 626, .18, .86], [5.7, 773, 655, .63, .96], [6.9, 928, 691, .28, .95]] },
    { species: 'angelfish', scale: .98, starts: [11.1, 16], face: -1, beat: .9, flares: 6, tailBase: 3, opacity: .87,
      waypoints: [[0, 1020, 975, .59, .92], [1.75, 731, 900, .51, .99], [3.15, 527, 855, .14, .82],
        [4.4, 395, 869, .09, .94], [5.45, 268, 910, .71, 1], [7.5, -125, 1014, .22, .94]] },
    // A deliberately fantastical visitor: the real betta is a freshwater fish.
    { species: 'betta', scale: 1.15, starts: [16.6, 21.1], face: 1, beat: 1.64, flares: 9, tailBase: 7, opacity: .98,
      waypoints: [[0, -88, 1193, .53, .9], [1.45, 133, 1142, .47, .97], [3.2, 383, 1129, .14, .86],
        [4.7, 514, 1089, .41, 1], [5.85, 687, 1111, .15, .95], [7.35, 1076, 1175, .37, .93]] },
  ];
  fish.forEach(swimmingFish);
  // Day bubbles rise with buoyancy, with colored outlines visible on bright water.
  if (!dark) {
    for (let i = 0; i < 11; i++) {
      const id = `bubble_${i}`, r = 5 + i % 4 * 2;
      groups.push({ id });
      svg(id, `<circle cx="0" cy="0" r="${r}" fill="#F5FFF5" fill-opacity=".18" stroke="#387F8A" stroke-width="1.8"/><path d="M${-r * .55} 0 Q${-r * .55} ${-r * .6} 0 ${-r * .62}" fill="none" stroke="#FFFBE5" stroke-width="2"/>`);
      const properties = ['x', 'y', 'opacity'];
      const keys = Object.fromEntries(properties.map((key) => [key, []]));
      const period = i % 3 === 0 ? 720 : 360;
      for (let frame = 0; frame <= duration; frame += 6) {
        const progress = ((frame + i * 67) % period) / period;
        const values = {
          x: width * (.19 + (i * .173 % .64)) + Math.sin(progress * Math.PI * 4 + i) * 20,
          y: height * (1.02 - progress * .96),
          // A zero-opacity interval covers both keyframes around every reset.
          opacity: .76 * Math.max(0, Math.min(1, (progress - .05) / .10, (.94 - progress) / .12)),
        };
        for (const property of properties) keys[property].push({ frame, value: values[property] });
      }
      tracks.push(...properties.map((property) => ({ target: id, property, keyframes: keys[property] })));
    }
  } else {
    // Sparse luminous plankton follows the current, using fixed irregular seeds.
    for (let i = 0; i < 15; i++) {
      const id = `plankton_${i}`, phase = i * 2.399;
      const x = width * (.15 + i * .137 % .70), y = height * (.17 + i * .193 % .69);
      groups.push({ id, x, y });
      const color = i % 4 === 0 ? '#C9BCEB' : '#8DEADB';
      shapes.push({
        id: `${id}_halo`, parent: id, type: 'ellipse', width: 26, height: 26,
        fill: { gradient: { type: 'radial', start: { x: 0, y: 0 }, end: { x: 13, y: 0 },
          stops: [{ color, position: 0 }, { color: '#008DEADB', position: 1 }] } }, opacity: .5,
      });
      shapes.push({ id: `${id}_core`, parent: id, type: 'ellipse', width: 3.5, height: 3.5, fill: { color } });
      tracks.push(cycle(id, 'x', x, 25, 720, phase));
      tracks.push(cycle(id, 'y', y, 30, 360, phase + 1));
      tracks.push(cycle(id, 'opacity', .56, .30, 240, phase));
    }
    const jellyArt = moonJellyArtwork();
    for (let i = 0; i < 2; i++) {
      const near = i === 0;
      const id = `jellyfish_${i}`;
      const bell = `${id}_bell`;
      const x = width * (near ? .23 : .77);
      const y = height * (near ? .645 : .68);
      const size = near ? 1.13 : .79;
      const pulsePeriod = near ? 120 : 144;
      const pulseOffset = near ? 16 : 80;
      const wavePeriod = near ? 240 : 288;
      groups.push({ id, x, y, opacity: near ? .94 : .64, scaleX: size, scaleY: size });

      function sample(target, property, step, valueAt) {
        const keyframes = [];
        for (let frame = 0; frame <= duration; frame += step) {
          keyframes.push({ frame, value: valueAt(frame) });
        }
        tracks.push({ target, property, keyframes });
      }

      function pulse(frame, lag = 0) {
        const phase = ((frame + pulseOffset - lag + pulsePeriod) % pulsePeriod) / pulsePeriod;
        // Jet thrust is short. Refilling the bell takes most of the cycle.
        return smoothstep((phase - .06) / .20) * (1 - smoothstep((phase - .26) / .59));
      }

      tracks.push(cycle(id, 'x', x, near ? 31 : 23, 720, i * 2));
      tracks.push(cycle(id, 'rotation', near ? -8 : 9, 4, wavePeriod, i * 1.4));
      sample(id, 'y', 4, (frame) => y + 34 * Math.cos(frame / 720 * Math.PI * 2 + i * 2) - 13 * pulse(frame, 8));

      // The tips fall behind the bell as it pulses, so bends travel down each strand.
      for (const [index, [rootX, rootY, length, curve]] of jellyFilaments.entries()) {
        const strand = `${id}_strand_${index}`;
        const span = length / 4;
        const points = Array.from({ length: 5 }, (_, point) => ({
          x: rootX,
          y: rootY + point * span,
          cubic: { rotation: 90, inDistance: point === 0 ? 0 : span / 3, outDistance: point === 4 ? 0 : span / 3 },
        }));
        shapes.push({
          id: strand, parent: id, type: 'polygon', subpaths: [{ closed: false, points }],
          stroke: { color: '#A9DBDF', opacity: .31 + index * .038, width: .65 + index * .085, cap: 'round' },
        });
        for (let point = 0; point < points.length; point++) {
          const depth = point / (points.length - 1);
          sample(`${strand}#p0_${point}`, 'x', 8, (frame) => {
            const wave = frame / wavePeriod * Math.PI * 2 - depth * 3.8 + index * .42;
            const attached = rootX * (1 - .20 * pulse(frame, depth * 22));
            return attached + depth * (10 * curve * depth + (2 + 6 * depth) * Math.sin(wave));
          });
        }
      }

      for (const [index, art] of jellyArt.oralArms.entries()) {
        const arm = `${id}_arm_${index}`;
        groups.push({ id: arm, parent: id, x: index === 0 ? -5 : 4 });
        svg(arm, art);
        tracks.push(cycle(arm, 'rotation', index === 0 ? 2 : -3, 6, wavePeriod, i + index * .8));
        sample(arm, 'scaleY', 8, (frame) => 1 + .08 * pulse(frame, 25 + index * 8));
      }

      groups.push({ id: bell, parent: id });
      svg(bell, jellyArt.bell);
      sample(bell, 'scaleX', 4, (frame) => 1 - .20 * pulse(frame));
      sample(bell, 'scaleY', 4, (frame) => 1 + .14 * pulse(frame));
    }
  }
  // Foreground sea ribbons bend around their rooted origin; wallpaper stays still.
  for (let i = 0; i < 2; i++) {
    const id = `sea_ribbon_${i}`;
    groups.push({ id, x: width * (i === 0 ? .17 : .83), y: height * .93 });
    svg(id, `<path d="M0 0 Q-45-75-6-180 Q-22-83 10 0Z M8 0 Q55-78 23-140 Q32-61 18 0Z" fill="${dark ? '#297084' : '#418D89'}" fill-opacity=".68"/>`);
    tracks.push(cycle(id, 'rotation', i === 0 ? -7 : 8, dark ? 3 : 5, 360, i * 2));
  }
  return {
    name: dark ? 'TidalNight' : 'TidalDay', width, height, groups, shapes,
    animations: [{ name: 'tidal_current', fps, duration, loop: 'loop', tracks }],
    stateMachine: { name: 'AmbientLoop', inputs: [], states: [{ name: 'current', animation: 'tidal_current' }], transitions: [{ from: 'entry', to: 'current' }] },
  };
}
// Start on the school pass from the fixed-camera cut. Rotate the full loop so
// the water and the other animals keep moving continuously after the whale.
function startNightAtSchool({ duration, tracks }) {
  for (const track of tracks) {
    const keys = track.keyframes;
    const firstAtOrAfter = keys.findIndex(({ frame }) => frame >= nightOpeningFrame);
    const before = keys[firstAtOrAfter - 1];
    const after = keys[firstAtOrAfter];
    const fraction = (nightOpeningFrame - before.frame) / (after.frame - before.frame);
    // These tracks use linear interpolation, including across the new seam.
    const openingValue = before.value + (after.value - before.value) * fraction;
    track.keyframes = [
      { frame: 0, value: openingValue },
      ...keys.filter(({ frame }) => frame > nightOpeningFrame)
        .map((key) => ({ ...key, frame: key.frame - nightOpeningFrame })),
      ...keys.slice(1, firstAtOrAfter)
        .map((key) => ({ ...key, frame: duration - nightOpeningFrame + key.frame })),
      { frame: duration, value: openingValue },
    ];
  }
}

const day = artboard(false);
const night = artboard(true);
const spec = { artboards: [day, night] };
for (const board of spec.artboards) {
  const tracks = board.animations[0].tracks;
  for (const track of tracks) {
    if (Math.abs(track.keyframes[0].value - track.keyframes.at(-1).value) > 1e-6) {
      throw new Error(`Loop seam: ${board.name}/${track.target}/${track.property}`);
    }
  }
  for (const track of tracks.filter((track) => track.target.startsWith('bubble_') && track.property === 'y')) {
    const opacity = tracks.find((candidate) => candidate.target === track.target && candidate.property === 'opacity').keyframes;
    for (let i = 1; i < track.keyframes.length; i++) {
      if (Math.abs(track.keyframes[i].value - track.keyframes[i - 1].value) > height / 2
          && (opacity[i].value !== 0 || opacity[i - 1].value !== 0)) {
        throw new Error(`Visible reset: ${track.target} at frame ${track.keyframes[i].frame}`);
      }
    }
  }
  const fishOpacity = tracks.filter((track) => track.target.startsWith('ornamental_') && track.property === 'opacity');
  for (const track of fishOpacity) {
    const x = tracks.find((candidate) => candidate.target === track.target && candidate.property === 'x').keyframes;
    for (let i = 1; i < track.keyframes.length; i++) {
      if (Math.abs(x[i].value - x[i - 1].value) > width / 2
          && Math.max(track.keyframes[i].value, track.keyframes[i - 1].value) > .06) {
        throw new Error('Visible fish reset: ' + board.name + '/' + track.target);
      }
    }
  }
  for (let i = 0; i < fishOpacity[0].keyframes.length; i++) {
    if (fishOpacity.filter((track) => track.keyframes[i].value > .35).length > 2) {
      throw new Error('Crowded ornamental pass: ' + board.name + ' at sample ' + i);
    }
  }
}
startNightAtSchool(night.animations[0]);
const { bytes, warnings } = createRiv(spec);
if (warnings.length) throw new Error(warnings.join('\n'));
await mkdir('assets/skins/tidal_sanctuary', { recursive: true });
await writeFile('assets/skins/tidal_sanctuary/ambient.riv', bytes);
console.log('Tidal ambient: ' + bytes.length + ' bytes; ' + width + '×' + height
  + ' artboards, 24s day / 48s night at ' + fps + 'fps.');
