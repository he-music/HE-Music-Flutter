const gradient = (id, x1, y1, x2, y2, stops) =>
  `<defs><linearGradient id="${id}" gradientUnits="userSpaceOnUse" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}">${stops.map(([offset, color, opacity]) =>
    `<stop offset="${offset}" stop-color="${color}" stop-opacity="${opacity}"/>`).join('')}</linearGradient></defs>`;

export function moonJellyArtwork() {
  const bell = gradient('bell', -13, -39, 8, 10, [
    [0, '#BFE9E7', .82], [.32, '#7ABFCB', .46], [.64, '#397989', .14],
    [1, '#8CCFD0', .66],
  ]) + gradient('rim', -29, 1, 32, 6, [
    [0, '#95CFD7', .15], [.30, '#C2E8E6', .72], [.57, '#A0D9DC', .65],
    [1, '#A0D9DC', .13],
  ]) + `
    <path d="M-36 1 C-34-14-26-28-13-35 C-4-39 7-40 17-34 C28-28 37-13 36 0 C35 6 23 10 9 11 C-11 13-31 9-36 1Z" fill="url(#bell)"/>
    <path d="M-36 1 C-24-8 15-11 34-2 C41 3 30 10 9 11 C-11 13-31 9-36 1Z" fill="#317387" fill-opacity=".39"/>
    <path d="M-36 1 C-23-7 12-11 34-2 C40 2 30 8 9 10 C-11 12-30 8-36 1Z" fill="none" stroke="#B7E0DF" stroke-opacity=".25" stroke-width=".95"/>
    <path d="M-36 1 C-27 6-9 8 8 7 C23 6 32 3 36 0 C35 6 23 10 9 11 C-11 13-31 9-36 1Z" fill="url(#rim)"/>
    <path d="M-31-10 C-28-20-18-32-5-34 C0-35 4-35 8-34 C-9-32-23-22-31-10Z" fill="#D5F1ED" fill-opacity=".32"/>
    <path d="M-23-4 C-20-15-10-24-4-28 M-12-6 Q-13-21-4-28 M8-7 Q9-20 0-29 M25-5 Q18-22 0-29" fill="none" stroke="#B3DBDF" stroke-opacity=".23" stroke-width=".76"/>
    <path d="M-6-19 C-17-21-17-11-9-11 C-4-11-2-16-6-19Z M3-19 C2-23 15-24 15-18 C14-13 7-13 3-19Z M0-15 C-7-14-5-6 0-7 C4-7 5-13 0-15Z M10-13 C7-10 12-7 17-9 C22-13 16-16 10-13Z" fill="#B5A6C7" fill-opacity=".55"/>
  `;
  const oralArms = [
    'M-2 0 C-14 8-2 17-9 26 C-15 35-9 45-13 58 C-6 54-4 46-7 39 C-10 31-2 27-4 20 C-6 11 4 6 2 0Z',
    'M-2 0 C5 9-4 15 2 22 C10 31 3 35 8 44 C11 51 10 59 5 66 C14 60 15 51 12 43 C9 33 14 28 8 21 C2 15 10 7 3 0Z',
  ].map((path) => gradient('arm', 0, 0, 0, 66, [
    [0, '#B8DEE1', .58], [.32, '#AFC4D9', .43], [.76, '#A5C7D4', .24],
    [1, '#A5C7D4', .03],
  ]) + `<path d="${path}" fill="url(#arm)"/>`);
  return { bell, oralArms };
}

// [root x, root y, length, curvature]. Far strands are shorter and dimmer.
export const jellyFilaments = [
  [-24, 1, 38, -.7], [15, 0, 54, .9], [-9, 2, 66, -.35],
  [25, 2, 45, .95], [-17, 3, 61, -.92], [3, 3, 76, .42], [18, 3, 69, .64],
];
