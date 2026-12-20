// 18 x 18 pt template icons (black + alpha). Optical size 16 x 13 inside 18.
const MB={
 // idle: outlined label, homing bar
 idle:`<rect x="1.75" y="3.25" width="14.5" height="11.5" rx="3" fill="none" stroke="#000" stroke-width="1.5"/><path d="M4.6 7.6C5.1 8.8 7 8.8 7.5 7.6M10.5 7.6C11 8.8 12.9 8.8 13.4 7.6" fill="none" stroke="#000" stroke-width="1.3" stroke-linecap="round"/><rect x="6.5" y="11" width="5" height="1.5" rx=".75"/>`,
 // hints showing: filled, eyes open
 active:`<path fill-rule="evenodd" d="M4.5 2.5h9A3.5 3.5 0 0 1 17 6v6a3.5 3.5 0 0 1-3.5 3.5h-9A3.5 3.5 0 0 1 1 12V6a3.5 3.5 0 0 1 3.5-3.5ZM6 6.1a1.35 1.35 0 1 0 0 2.7 1.35 1.35 0 0 0 0-2.7ZM12 6.1a1.35 1.35 0 1 0 0 2.7 1.35 1.35 0 0 0 0-2.7ZM7.25 11a.75.75 0 0 0 0 1.5h3.5a.75.75 0 0 0 0-1.5Z"/>`,
 // needs permission or paused: idle with a slash and a clear gap
 off:`<mask id="mk"><rect width="18" height="18" fill="#fff"/><path d="M2.6 16.6L15.6 1.6" stroke="#000" stroke-width="4"/></mask><g mask="url(#mk)"><rect x="1.75" y="3.25" width="14.5" height="11.5" rx="3" fill="none" stroke="#000" stroke-width="1.5"/><path d="M4.6 7.6C5.1 8.8 7 8.8 7.5 7.6M10.5 7.6C11 8.8 12.9 8.8 13.4 7.6" fill="none" stroke="#000" stroke-width="1.3" stroke-linecap="round"/><rect x="6.5" y="11" width="5" height="1.5" rx=".75"/></g><path d="M2.9 16.3L15.3 2" stroke="#000" stroke-width="1.5" stroke-linecap="round"/>`,
 // alternative: plain mouse silhouette
 mouse:`<path d="M9 2.2c3.2 0 4.6 2.3 4.6 5.3v3.2c0 3-1.7 5-4.6 5s-4.6-2-4.6-5V7.5c0-3 1.400-5.300 4.600-5.300Z" fill="none" stroke="#000" stroke-width="1.5"/><path d="M9 4.500v2.600" stroke="#000" stroke-width="1.5" stroke-linecap="round"/>`};
const mbSVG=(k,px=18)=>`<svg xmlns="http://www.w3.org/2000/svg" width="${px}" height="${px}" viewBox="0 0 18 18">${MB[k]}</svg>`;
