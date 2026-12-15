// Original side-view silhouettes. All species face right; fins are returned
// separately in their local joint coordinates for the Rive generator.
const path = (d, attrs) => '<path d="' + d + '" ' + attrs + '/>';
const fill = (d, color, opacity = 1) => path(d, 'fill="' + color + '" fill-opacity="' + opacity + '"');
const line = (d, color, width, opacity = 1) => path(d, 'fill="none" stroke="' + color +
  '" stroke-width="' + width + '" stroke-opacity="' + opacity + '" stroke-linecap="round"');
const grad = (id, x, y, colors) => '<defs><linearGradient id="' + id + '" gradientUnits="userSpaceOnUse" x1="0" y1="-12" x2="' + x +
  '" y2="' + y + '">' + colors.map(([offset, color, opacity = 1]) => '<stop offset="' + offset +
  '" stop-color="' + color + '" stop-opacity="' + opacity + '"/>').join('') + '</linearGradient></defs>';
const paint = (id) => 'url(#' + id + ')';
const dot = (x, y, r, color, opacity = 1) => '<circle cx="' + x + '" cy="' + y + '" r="' + r +
  '" fill="' + color + '" fill-opacity="' + opacity + '"/>';
const eye = (x, y, rim, light, size = 4) =>
  dot(x, y, size, rim) + dot(x + .75, y, size * .64, '#121B2A') + dot(x + 1.45, y - 1.05, size * .22, light, .9);

function lionfish(dark) {
  const [ivory, clay, shadow, edge] = dark
    ? ['#C9B8AC', '#A06363', '#4C374F', '#E6BDC0'] : ['#F2D0A6', '#AC5444', '#633243', '#FFE0B1'];
  const tips = [[-63, 46], [-73, 38], [-78, 26], [-77, 10], [-71, -6], [-61, -21], [-49, -34], [-32, -42]];
  const fan = grad('fan', -63, 27, [[0, shadow, .95], [.36, clay, .92], [.75, clay, .58], [1, ivory, .24]]) +
    fill('M5 0 C-12-7-20-29-32-42 Q-38-41-49-34 Q-56-31-61-21 Q-69-18-71-6 Q-76 0-77 10 Q-82 18-78 26 Q-79 33-73 38 Q-72 43-63 46 C-35 40-24 15 5 0Z', paint('fan')) +
    tips.map(([x, y]) => line('M3 0 Q' + (x * .51) + ' ' + (y * .66 + 5) + ' ' + x + ' ' + y, edge, 1.65, .83)
      + dot(x * .69, y * .68 + 2, 1.85, shadow, .76)).join('') +
    line('M-25-25 Q-51-2-52 33 M-37-31 Q-61-8-64 32', shadow, 4.4, .44);
  return {
    tailJoint: [-46, 0], pectoralJoint: [14, 8],
    tail: grad('tail', -34, 13, [[0, shadow], [.58, clay, .88], [1, ivory, .44]]) +
      fill('M3-6 C-7-6-20-19-36-18 Q-42-4-38 15 C-25 23-10 8 3 6Z', paint('tail')) +
      line('M-5-2 Q-21-13-36-14 M-5 0 Q-22-1-39 0 M-7 3 Q-21 10-37 13', edge, 1.3, .66),
    dorsal: grad('spines', -29, -26, [[0, shadow], [1, ivory, .34]]) +
      fill('M-40-6 Q-26-23-25-30 Q-20-26-18-36 Q-13-32-9-42 Q-6-38-2-47 Q2-43 6-53 Q9-47 14-54 Q15-47 21-48 Q23-41 24-24 L12-16Z', paint('spines')) +
      [[-34, -29], [-25, -38], [-16, -45], [-7, -51], [3, -56], [12, -61], [21, -57]].map(([x, y]) =>
        line('M' + (x - 12) + ' -9 Q' + (x - 4) + ' -30 ' + x + ' ' + y, edge, 2.3, .84)).join(''),
    body: grad('skin', -9, 26, [[0, ivory], [.45, clay], [.77, clay], [1, shadow]]) +
      fill('M-51-7 C-38-10-35-14-23-19 C-8-26 11-29 25-24 C37-21 43-14 46-7 L53 2 Q49 7 41 8 Q47 10 39 15 C22 25-12 25-32 14 Q-46 8-51 7Z', paint('skin')) +
      fill('M-41-10 L-35-13 Q-31 4-35 12 L-42 10 Q-39 0-41-10Z M-28-17 L-20-20 Q-15-7-20 19 L-26 17 Q-23 1-28-17Z M-12-23 L-5-25 Q2-8-3 23 L-11 22 Q-7 3-12-23Z M4-26 L10-26 Q15-8 16-2 L10 20 L4 23 Q9 0 4-26Z M18-26 L23-25 Q22-11 32-1 Q25 5 24 17 L19 20 Q23 6 25 0 Q17-11 18-26Z M29-23 L35-20 Q34-15 40-9 L35-6 Q31-12 29-23Z', ivory, .88) +
      line('M16-13 Q25-6 17 7 M42 4 Q46 5 50 4 M30-19 Q26-26 29-32 M27-20 Q20-28 21-33', shadow, 1.8, .78) +
      line('M31-19 Q31-28 34-31 M37-16 Q39-22 42-24', edge, 1.5, .88) +
      eye(34, -10, ivory, edge, 4.9),
    pectoral: fan,
  };
}

function mandarin(dark) {
  const [orange, copper, shade, aqua, blue, light] = dark
    ? ['#C88067', '#9D554E', '#493953', '#65BEBC', '#327982', '#CFE6C1']
    : ['#F8AC63', '#CE6543', '#703F55', '#79DDD0', '#21888F', '#E1F2BA'];
  const curls = [
    'M-41-3 C-28-11-26 5-35 4 C-48 3-31 14-23 5 C-15-4-20-13-11-14',
    'M-23-11 C-16-14-11-7-13-3 C-19 8-4 10 1 4 C7-4-4-10 5-13',
    'M1 13 C10 10 15 8 12 2 C9-4 9-10 17-11 Q23-12 27-6',
    'M20 12 Q24 1 32 3 Q38 5 43 2 M33-10 Q37-11 41-7',
  ];
  return {
    tailJoint: [-49, 1], pectoralJoint: [10, 6],
    tail: fill('M4-4 C-9-5-18-18-29-15 Q-36-1-30 17 Q-14 16 4 5Z', blue, .88) +
      line('M-4-1 Q-18-6-27-12 M-4 2 Q-18 1-30 0 M-6 4 Q-19 11-28 13', orange, 2.1, .86),
    dorsal: fill('M-22-7 C-13-16-18-27-9-34 Q6-29 12-14 L17-7Z M-45-4 Q-33-23-23-12 L-15-5Z', blue, .89) +
      line('M-13-26 Q-5-27 2-20 M-35-13 Q-29-17-24-13', aqua, 2.2, .88),
    body: grad('skin', 5, 20, [[0, orange], [.53, copper], [1, shade]]) +
      fill('M-52-5 C-31-7-20-15-1-16 C19-21 30-14 36-8 Q45-6 46-2 Q45 2 40 3 Q38 12 25 14 L0 16 C-27 17-33 9-52 6Z', paint('skin')) +
      curls.map((d) => line(d, shade, 5) + line(d, aqua, 2.65)).join('') +
      dot(24, -10, 1.5, aqua) + dot(-8, 12, 1.55, aqua) +
      line('M27 0 Q29 5 24 8', light, 1.2, .68) + eye(34, -5, orange, light, 4),
    pectoral: grad('wing', -29, 15, [[0, blue], [.66, aqua, .68], [1, aqua, .26]]) +
      fill('M5-1 Q-7-7-31 2 Q-42 10-30 19 Q-8 18 5-1Z', paint('wing')) +
      line('M-3 0 Q-19 1-34 7 M-3 3 Q-20 10-33 14 M-9 7 Q-18 14-27 17', light, 1.25, .65),
  };
}

function angelfish(dark) {
  const [blue, deep, belly, gold, glint] = dark
    ? ['#678EB1', '#354F81', '#23344F', '#D3AE7A', '#B4C9CE']
    : ['#6EA7CB', '#305685', '#273E64', '#F2CA76', '#D2E7DC'];
  const stripes = [
    'M-34-21 Q-15-31 8-30', 'M-40-15 Q-12-27 15-25', 'M-44-9 Q-13-20 17-20',
    'M-47-3 Q-10-14 19-15', 'M-47 3 Q-14-7 20-9', 'M-45 9 Q-12 0 21-3',
    'M-40 14 Q-12 7 21 3', 'M-35 19 Q-10 14 22 9', 'M-27 24 Q-7 22 24 15',
    'M-13 28 Q8 25 26 21',
  ];
  return {
    tailJoint: [-49, 0], pectoralJoint: [14, 9],
    tail: grad('gold', -32, 15, [[0, glint], [.6, gold], [1, '#A16E4D']]) +
      fill('M4-5 C-8-4-18-16-34-19 Q-40-3-36 17 C-23 22-10 8 4 6Z', paint('gold')) +
      line('M-5-1 Q-21-10-34-14 M-5 1 Q-20 0-36 1 M-6 3 Q-20 10-35 15', glint, 1.1, .56),
    dorsal: grad('dorsal', -29, 8, [[0, blue], [1, deep]]) +
      fill('M-50-3 C-49-20-42-34-28-38 Q-2-50 20-35 Q27-27 24-17 L10-11Z M-51 4 C-45 18-26 40-11 40 Q10 39 28 17 L8 12Z', paint('dorsal')) +
      line('M-47-11 C-43-27-36-35-22-38 Q1-44 15-37 M-46 17 Q-26 41-11 38 Q5 36 20 23', gold, 2, .8),
    body: grad('skin', 12, 34, [[0, blue], [.53, deep], [1, belly]]) +
      fill('M-52-5 C-42-23-25-35-5-35 C16-38 32-27 37-13 Q40-8 48-3 L51 1 Q51 5 43 8 C33 22 21 32 1 33 C-23 33-37 22-52 6Z', paint('skin')) +
      stripes.map((d, i) => line(d, gold, i < 2 ? 2.15 : 2.5, .98)).join('') +
      fill('M22-28 C20-17 24-6 23 3 Q21 11 24 21 L32 16 Q30 9 35 2 Q40-7 35-16Z', belly, .96) +
      line('M22-29 Q16-12 22 1 Q20 13 24 21 M34-19 Q40-10 36-3 Q35 4 39 7', glint, 2.3, .85) +
      line('M42 4 L49 3 M30 3 Q30 9 26 14', belly, 1.6) + eye(30, -10, gold, glint, 4.3),
    pectoral: fill('M4-2 Q-11-5-25 7 Q-29 14-17 17 Q-3 12 4-2Z', blue, .76) +
      line('M-3 1 Q-14 8-23 11 M-3 3 Q-12 12-19 15', glint, 1, .55),
  };
}

function betta(dark) {
  const [blue, violet, indigo, rose, pearl] = dark
    ? ['#79AACB', '#826CB6', '#413663', '#C89BB9', '#D5CDD6']
    : ['#5BACBD', '#7967B6', '#45386D', '#D27BA8', '#F1C9D3'];
  const silk = [[-70, -42], [-94, -32], [-101, -14], [-101, 10], [-89, 30], [-75, 43], [-59, 49]];
  return {
    tailJoint: [-44, 0], pectoralJoint: [11, 6],
    tail: grad('silk', -100, 24, [[0, indigo], [.42, violet, .98], [.78, rose, .83], [1, rose, .46]]) +
      fill('M4-6 C-15-15-21-42-40-38 Q-52-44-70-42 Q-83-39-94-32 Q-105-24-101-14 Q-108-3-101 10 Q-104 22-89 30 Q-86 38-75 43 Q-67 50-59 49 C-33 47-17 12 4 6Z', paint('silk')) +
      silk.map(([x, y], i) => line('M-2 0 C-20 ' + (y * .18 + 6) + ' ' + (x * .56) + ' ' + (y + 10 - i) + ' ' + x + ' ' + y, pearl, 1.55, .57)).join('') +
      line('M-45-39 Q-72-51-97-29 M-101 11 Q-102 26-89 30 Q-84 40-74 43 Q-66 50-59 49', pearl, 1.45, .74),
    dorsal: grad('fin', -43, 57, [[0, violet, .91], [.6, blue, .8], [1, rose, .54]]) +
      fill('M-42-6 C-49-17-58-21-63-24 Q-48-22-42-29 Q-20-32-4-15 L4-8Z M-46 5 C-54 18-61 23-72 28 Q-57 29-53 35 Q-38 39-30 42 Q-9 37 9 13Z', paint('fin')) +
      line('M-17-13 Q-28-25-47-25 M-6 14 Q-16 26-43 37 M-16 13 Q-40 24-57 29 M-24 14 Q-47 19-65 27', pearl, 1.4, .66),
    body: grad('skin', 7, 25, [[0, blue], [.48, violet], [1, indigo]]) +
      fill('M-47-6 C-32-11-20-16-3-17 C16-19 28-12 34-6 Q43-7 44-1 L39 3 Q41 6 34 7 C19 17-6 19-26 12 Q-37 7-47 5Z', paint('skin')) +
      [[-35, -4], [-23, -8], [-9, -10], [5, -11], [-26, 1], [-13, -1], [0, -3], [13, -3], [-18, 7], [-5, 6], [8, 4]].map(([x, y]) =>
        line('M' + x + ' ' + y + ' q4 2 7 0', blue, 1.75, .7)).join('') +
      line('M21-9 Q31 1 22 10 M33 2 Q37 4 41 2', indigo, 1.7, .85) +
      eye(32, -6, blue, pearl, 4.2),
    pectoral: fill('M5-2 Q-6-3-15 8 Q-14 15-8 14 Q1 11 5-2Z', pearl, .56) +
      line('M4 2 Q-3 12-5 18 Q-5 24-13 28 M7 3 Q6 17-1 23', rose, 2, .78),
  };
}

const artists = { lionfish, mandarin, angelfish, betta };
export function reefFishArtwork(species, dark) {
  const artist = artists[species];
  if (!artist) throw new Error('Unknown ornamental fish: ' + species);
  return artist(dark);
}

export function schoolFishArtwork(dark) {
  const [back, silver, belly, edge] = dark
    ? ['#467E93', '#A4D3D6', '#4F8194', '#ACD9DB']
    : ['#2A677D', '#9AC9CB', '#428298', '#CCE4DC'];
  const body = grad('silver', 3, 8, [[0, back], [.42, silver], [1, belly]]) +
    fill('M-17-2 C-10-7 2-10 10-5 Q16-4 19 0 Q14 5 8 6 C-2 8-11 5-17 2Z', paint('silver')) +
    fill('M-6-6 Q-2-12 3-9 L8-6Z', back, .7) +
    line('M-12 1 Q0 3 12 0', edge, 1.2, .67) +
    dot(13, -1, 1.35, '#173B4A');
  const tail = fill('M2 0 C-2-1-8-5-12-6 L-9 0 L-12 6 C-7 5-3 2 2 0Z', back, .85) +
    line('M0 0 L-9-4 M0 0 L-9 4', edge, .95, .52);
  return { body, tail };
}
