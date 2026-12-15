const gradient = (name, x1, y1, x2, y2, stops) =>
  '<defs><linearGradient id="' + name + '" gradientUnits="userSpaceOnUse" x1="' + x1 +
  '" y1="' + y1 + '" x2="' + x2 + '" y2="' + y2 + '">' + stops
    .map(([offset, color, opacity = 1]) => '<stop offset="' + offset + '" stop-color="' +
      color + '" stop-opacity="' + opacity + '"/>').join('') + '</linearGradient></defs>';
const fill = (d, color) => '<path d="' + d + '" fill="' + color + '"/>';
const line = (d, color, width, opacity) => '<path d="' + d + '" fill="none" stroke="' +
  color + '" stroke-width="' + width + '" stroke-opacity="' + opacity + '" stroke-linecap="round"/>';

export function blueWhaleArtwork() {
  const fluke = gradient('fluke', -24, -43, 34, 18, [
    [0, '#376479'], [.55, '#285068'], [1, '#1B3D52'],
  ]) + fill('M0 0 C-11 12-23 22-46 21 C-78 21-90 0-125-28 C-95-18-73-25-55-17 C-33-12-13-7 0-7 C13-7 33-12 55-17 C73-25 95-18 125-28 C90 0 78 21 46 21 C23 22 11 12 0 0Z', 'url(#fluke)') +
    line('M-118-25 C-82-15-75-21-57-15 Q-23-8-12-7 M14-7 Q41-9 57-15 C75-21 82-15 118-25', '#638D9B', 1.2, .48);
  const rear = gradient('rear', -75, 17, 65, 171, [
    [0, '#335F76'], [.42, '#30586F'], [.72, '#26485D'], [1, '#214155'],
  ]) + fill('M-89 24 C-86 67-72 102-56 126 C-44 144-36 152-26 165 Q-15 182-13 203 Q0 210 13 203 Q15 182 26 165 C36 152 44 144 56 126 C72 102 86 67 89 24Z', 'url(#rear)') +
    line('M-63 95 Q-47 136-27 158 M54 109 Q43 135 29 152', '#608392', 1.7, .2);
  const flipper = gradient('flipper', -6, -2, 117, 87, [
    [0, '#426E82'], [.31, '#3C6578'], [.73, '#294E63'], [1, '#23455A'],
  ]) + fill('M-12 3 C4-16 16-8 37 8 C75 34 109 70 126 90 C131 98 128 104 120 102 C95 98 65 80 44 62 C20 47-2 28-12 18Z', 'url(#flipper)') +
    line('M4 2 C45 17 81 54 118 93', '#84A4AE', 1.5, .42) +
    line('M2 17 Q43 62 91 83', '#A1BBC0', 1, .14);
  const throat = gradient('throat', -42, 9, 25, 108, [
    [0, '#6790A0'], [.37, '#4B778A'], [.73, '#345A6F'], [1, '#294F64'],
  ]) + fill('M-106 12 C-88-12-36-19 4-18 C49-18 94-12 106 12 C108 44 85 67 60 84 C44 95 17 107 0 105 C-17 107-44 95-60 84 C-85 67-108 44-106 12Z', 'url(#throat)') +
    Array.from({ length: 15 }, (_, index) => {
      const x = (index - 7) * 12.8;
      const edge = Math.abs(x) / 95;
      const y = 29 - edge * 8;
      const end = 94 - edge * 26;
      const groove = 'M' + x + ' ' + y + ' C' + (x * 1.06) + ' ' + (y + 21) + ' ' +
        (x * .80) + ' ' + (end - 9) + ' ' + (x * .52) + ' ' + end;
      return line(groove, '#17384D', 1.8, .48);
    }).join('');
  const crown = gradient('crown', -46, -40, 27, 34, [
    [0, '#6593A5'], [.23, '#568499'], [.53, '#3A677F'], [.81, '#2C536A'], [1, '#223F53'],
  ]);
  const glimmer = gradient('glimmer', -81, -25, 83, -18, [
    [0, '#8FBBC8', 0], [.28, '#9AC1CC', .35], [.58, '#78A6B5', .21], [1, '#7DA2AE', 0],
  ]);
  const mottles = Array.from({ length: 29 }, (_, index) => {
    const x = -75 + (index * 28.7 % 150);
    const y = -14 + Math.sin(index * 7.2) * (13 - Math.abs(x) * .104);
    const r = 1.2 + (index * .72 % 4.2);
    const color = index % 3 ? '#91AFB8' : '#1D4056';
    return '<ellipse cx="' + x.toFixed(1) + '" cy="' + y.toFixed(1) + '" rx="' +
      r.toFixed(1) + '" ry="' + (r * .39).toFixed(1) + '" fill="' + color + '" fill-opacity=".13"/>';
  }).join('');
  const head = crown + glimmer +
    fill('M-108 17 C-112 1-100-14-81-22 C-58-31-25-40 0-39 C22-40 58-34 78-25 C101-15 112 2 108 17 C101 27 81 30 58 32 C35 34 18 40 0 41 C-18 40-35 34-58 32 C-81 30-101 27-108 17Z', 'url(#crown)') +
    fill('M-91-17 C-73-29-42-33-8-36 C18-36 41-31 61-27 C28-31 1-23-27-25 C-60-24-75-24-91-17Z', 'url(#glimmer)') +
    fill('M-25-30 C-17-37-4-40 0-39 Q24-40 30-35 C16-38 11-26 0-26 C-11-27-15-32-25-30Z', '#507C92') +
    mottles +
    line('M-104 19 C-83 24-66 24-44 27 C-28 30-12 36 0 36 C12 36 28 30 44 27 C66 24 83 24 104 19', '#122D40', 2.7, .75) +
    line('M-92 22 Q-72 27-59 27 M57 27 Q81 26 93 22', '#7894A0', .95, .55);
  const eye = '<ellipse rx="6.0" ry="3.9" fill="#183244"/>' +
    '<ellipse cx=".3" cy="-.2" rx="3.5" ry="2.8" fill="#527C8C"/>' +
    '<ellipse cx=".65" cy="-.28" rx="2.25" ry="2.35" fill="#102638"/>' +
    '<circle cx=".2" cy="-1.15" r="1.1" fill="#9EC7D0"/>';
  const reflection = '<ellipse cy="-1.2" rx="2.6" ry="1.25" fill="#ABCED5" fill-opacity=".74"/>';
  return { fluke, rear, flipper, throat, head, eye, reflection };
}
