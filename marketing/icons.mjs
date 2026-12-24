// Single-weight outline icons. The parent link or control supplies the label.
const paths = {
  download: '<path d="M12 3v12m-5-5 5 5 5-5M3.5 15v3.5a2 2 0 0 0 2 2h13a2 2 0 0 0 2-2V15"/>',
  eye: '<path d="M2 12s3.4-7 10-7 10 7 10 7-3.4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>',
  hidden: '<path d="m3 3 18 18M9.5 5.3A10 10 0 0 1 12 5c6.6 0 10 7 10 7s-1 2.1-3.2 4.2M6.1 6.9C3.4 9.1 2 12 2 12s3.4 7 10 7a10 10 0 0 0 5-1.3M10 10a3 3 0 0 0 4 4"/>',
  restart: '<path d="M3 11a9 9 0 1 1 2 7M3 4v7h7"/>',
  launch: '<path d="M5 19 19 5M6 5h13v13"/>',
  arrow: '<path d="M3 12h18m-7-7 7 7-7 7"/>',
  down: '<path d="M12 3v18m-7-7 7 7 7-7"/>',
  up: '<path d="M12 21V3m-7 7 7-7 7 7"/>',
  plus: '<path d="M4 12h16M12 4v16"/>',
  chevron: '<path d="m9 5 7 7-7 7"/>',
  back: '<path d="m15 5-7 7 7 7"/>',
  close: '<path d="m5 5 14 14M5 19 19 5"/>',
  menu: '<path d="M3 8h18M3 16h18"/>',
  globe: '<circle cx="12" cy="12" r="9.5"/><ellipse cx="12" cy="12" rx="4" ry="9.5"/><path d="M2.5 12h19"/>',
  play: '<path fill="currentColor" stroke-width="2.4" d="M6.5 4.5 19 12 6.5 19.5z"/>',
  screen: '<rect x="2" y="3.5" width="20" height="14" rx="1.8"/><path d="M12 18v2.5m-4 0h8"/>',
  stage: '<path d="M5.5 4h13a1.7 1.7 0 0 1 1.65 1.3l2 9A1.4 1.4 0 0 1 20.8 16H3.2a1.4 1.4 0 0 1-1.35-1.7l2-9A1.7 1.7 0 0 1 5.5 4ZM6 20h12M8 8.5h8M9 12h6"/>',
  camera: '<rect x="2" y="5" width="13.5" height="14" rx="2"/><path d="m15.5 10 5.25-3.35a.8.8 0 0 1 1.25.7v9.3a.8.8 0 0 1-1.25.7L15.5 14z"/>',
  chip: '<rect x="4" y="4" width="16" height="16" rx="3"/><rect x="8" y="8" width="8" height="8" rx="1.4"/><path d="M8 1v3m4-3v3m4-3v3M8 20v3m4-3v3m4-3v3M1 8h3m-3 4h3m-3 4h3M20 8h3m-3 4h3m-3 4h3"/>',
  gpu: '<rect x="2.5" y="4.5" width="20" height="14" rx="2.2"/><circle cx="14.7" cy="11.5" r="4.15"/><path d="M5 18.5V21h10v-2.5M2.5 8H1m1.5 7H1m5-6h.8M6 12h.8m7.9-4.6 1.1 3.6 2.5 2.2m-7.7-1.4 4.4-.5-2.6 3.4"/>',
  layers: '<path d="M12 2 1.5 7 12 12 22.5 7 12 2ZM2 12l10 5 10-5M2 17l10 5 10-5"/>',
  broadcast: '<circle cx="12" cy="12" r="2.2" fill="currentColor"/><path d="M7.4 7.4a6.5 6.5 0 0 0 0 9.2m9.2-9.2a6.5 6.5 0 0 1 0 9.2M4.5 4.5a10.6 10.6 0 0 0 0 15m15-15a10.6 10.6 0 0 1 0 15"/>',
  laptop: '<path d="M4 17V6.5a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2V17M1 17h22l-1.5 2a2 2 0 0 1-1.6.8H4.1a2 2 0 0 1-1.6-.8Z"/>',
  pulse: '<path d="M1 12h5l3.5-9 5 18 3.5-9h5"/>',
  library: '<path d="M4 4v16m4-16v16m4-16v16m4-15 5 14"/>',
  sliders: '<path d="M3 7h2m6 0h10M3 17h10m6 0h2"/><circle cx="8" cy="7" r="3"/><circle cx="16" cy="17" r="3"/>',
  music: '<path d="M9 17V5l12-2v12M9 9l12-2"/><ellipse cx="5.6" cy="18" rx="3.4" ry="2.8"/><ellipse cx="17.6" cy="16" rx="3.4" ry="2.8"/>',
  slides: '<rect x="3" y="3" width="18" height="14" rx="2"/><path d="m6 14 4-4 3 3 2-2 3 3M7 21h10"/><circle cx="15.5" cy="7.2" r="1.2"/>',
  cut: '<path d="M7 2v20m10-20v20M3 5h18M3 19h18M11 10l3 2-3 2z"/>',
  type: '<path d="M3 7V4h14v3M10 4v16m-4 0h8m0-7v-2h8v2m-4-2v9m-2 0h4"/>',
  check: '<path d="m4 12 5 5L20 6"/>',
  copy: '<rect x="8" y="8" width="13" height="13" rx="3"/><path d="M15 5a3 3 0 0 0-3-3H5a3 3 0 0 0-3 3v7a3 3 0 0 0 3 3"/>',
  clock: '<circle cx="12" cy="12" r="9.5"/><path d="M12 6.5V12l4 2.5"/>',
  list: '<path d="M9 5h12M9 12h12M9 19h9"/><path d="m2 4 1 1 2-2m-3 9 1 1 2-2m-3 8 1 1 2-2"/>',
  search: '<circle cx="10.5" cy="10.5" r="7.25"/><path d="m16 16 5 5"/>',
  zoom: '<circle cx="10.5" cy="10.5" r="7.25"/><path d="m16 16 5 5M7 10.5h7m-3.5-3.5v7"/>'
};

export function icon(name) {
  if (!paths[name]) throw Error(`Unknown icon ${name}`);
  return `<svg aria-hidden="true" class="icon ${name}" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">${paths[name]}</svg>`;
}
