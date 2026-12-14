// Monochrome fallback glyphs for SF Symbols.
//
// The web has no SF Symbols, so the HTML renderer draws these shapes with
// currentColor. Each value is the inner markup of a 24 by 24 SVG. The Swift
// renderer draws the real symbol; this map only exists so the studio and the
// gallery look close to the app. Unknown names render a small rounded square.
//
// Keep this file free of Node APIs: the browser gallery and Deno import it.

export const SYMBOLS: Record<string, string> = {
  // Marks and checks.
  checkmark:
    '<path d="M5 12.5l4.5 4.5L19 7" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
  "checkmark.circle.fill":
    '<path fill-rule="evenodd" clip-rule="evenodd" d="M12 2.6a9.4 9.4 0 1 0 0 18.8 9.4 9.4 0 0 0 0-18.8ZM6.9 12.1l1.6-1.6 2.3 2.3 4.7-4.7 1.6 1.6-6.3 6.3-3.9-3.9Z" fill="currentColor"/>',
  "checkmark.circle":
    '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M8 12.4l2.7 2.7 5.6-5.6" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>',
  xmark:
    '<path d="M6 6l12 12M18 6 6 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
  "xmark.circle.fill":
    '<path fill-rule="evenodd" clip-rule="evenodd" d="M12 2.6a9.4 9.4 0 1 0 0 18.8 9.4 9.4 0 0 0 0-18.8ZM8.5 7.1 12 10.6l3.5-3.5 1.4 1.4-3.5 3.5 3.5 3.5-1.4 1.4-3.5-3.5-3.5 3.5-1.4-1.4 3.5-3.5-3.5-3.5 1.4-1.4Z" fill="currentColor"/>',
  plus:
    '<path d="M12 5v14M5 12h14" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
  minus:
    '<path d="M5 12h14" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
  ellipsis:
    '<circle cx="5" cy="12" r="1.7" fill="currentColor"/><circle cx="12" cy="12" r="1.7" fill="currentColor"/><circle cx="19" cy="12" r="1.7" fill="currentColor"/>',
  circle:
    '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="1.8"/>',

  // Weather and sky.
  "sun.max.fill":
    '<circle cx="12" cy="12" r="5" fill="currentColor"/><path d="M12 1.8v2.4M12 19.8v2.4M1.8 12h2.4M19.8 12h2.4M4.8 4.8l1.7 1.7M17.5 17.5l1.7 1.7M19.2 4.8l-1.7 1.7M6.5 17.5l-1.7 1.7" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
  "cloud.fill":
    '<path d="M7 18.5h10a3.5 3.5 0 0 0 .3-7 5.3 5.3 0 0 0-10.1-1.7A4.4 4.4 0 0 0 7 18.5Z" fill="currentColor"/>',
  "cloud.sun.fill":
    '<circle cx="15.8" cy="7.4" r="3.1" fill="currentColor"/><path d="M15.8 1.9v1.5M15.8 11.4v1.5M10.6 7.4H9.1M22.5 7.4h-1.5M12.1 3.7l1.1 1.1M19.5 11.1l1.1 1.1M19.5 3.7l-1.1 1.1" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round"/><path d="M5.4 19h8.2a3.1 3.1 0 0 0 .2-6.2 4.7 4.7 0 0 0-8.9-1.3A3.8 3.8 0 0 0 5.4 19Z" fill="currentColor"/>',
  "cloud.rain.fill":
    '<path d="M7 15.6h10a3.4 3.4 0 0 0 .3-6.8 5.2 5.2 0 0 0-9.9-1.6A4.3 4.3 0 0 0 7 15.6Z" fill="currentColor"/><path d="M8 18l-.8 2.4M12 18l-.8 2.4M16 18l-.8 2.4" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
  "cloud.heavyrain.fill":
    '<path d="M7 14.6h10a3.4 3.4 0 0 0 .3-6.8 5.2 5.2 0 0 0-9.9-1.6A4.3 4.3 0 0 0 7 14.6Z" fill="currentColor"/><path d="M7.5 17.2 6.2 21M11.5 17.2 10.2 21M15.5 17.2 14.2 21M19 17.2 17.7 21" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>',
  "cloud.snow.fill":
    '<path d="M7 14.8h10a3.4 3.4 0 0 0 .3-6.8 5.2 5.2 0 0 0-9.9-1.6A4.3 4.3 0 0 0 7 14.8Z" fill="currentColor"/><circle cx="8" cy="19" r="1.1" fill="currentColor"/><circle cx="12" cy="20.4" r="1.1" fill="currentColor"/><circle cx="16" cy="19" r="1.1" fill="currentColor"/>',
  snowflake:
    '<g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><path d="M12 2.5v19M3.8 7.2l16.4 9.6M20.2 7.2 3.8 16.8M8.4 4.1 12 7.7l3.6-3.6M8.4 19.9 12 16.3l3.6 3.6"/></g>',
  wind:
    '<g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M3 9h9.2a2.6 2.6 0 1 0-2.6-2.6M3 12.2h13a2.6 2.6 0 1 1-2.6 2.6M3 15.4h6a2.2 2.2 0 1 1-2.2 2.2"/></g>',
  "thermometer.sun.fill":
    '<path d="M10 4.6a2 2 0 0 1 4 0v9.1a4.2 4.2 0 1 1-4 0V4.6Z" fill="currentColor"/><path d="M19.5 4.5v1.4M19.5 12.3v1.4M15.6 8.4h-1.4M23.4 8.4h-1.4" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>',
  "thermometer.snowflake":
    '<path d="M10 4.6a2 2 0 0 1 4 0v9.1a4.2 4.2 0 1 1-4 0V4.6Z" fill="currentColor"/><path d="M18.6 6.7v3.4M17.1 7.55l3 1.7M20.1 7.55l-3 1.7" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>',
  "sunset.fill":
    '<path d="M12 4.6v2.2M6.2 6.8l1.6 1.6M17.8 6.8l-1.6 1.6" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/><path d="M7.8 14a4.2 4.2 0 0 1 8.4 0Z" fill="currentColor"/><rect x="3" y="15.2" width="18" height="1.9" rx="0.95" fill="currentColor"/>',
  "moon.fill":
    '<path d="M20 14.6A8.6 8.6 0 0 1 9.4 4a8.6 8.6 0 1 0 10.6 10.6Z" fill="currentColor"/>',
  "moon.stars.fill":
    '<path d="M19.6 14.4A8.2 8.2 0 0 1 9.6 4.4a8.2 8.2 0 1 0 10 10Z" fill="currentColor"/><path d="m18.4 3.2.9 1.9 2 .3-1.5 1.4.4 2-1.8-1-1.8 1 .4-2-1.5-1.4 2-.3.9-1.9Z" fill="currentColor"/>',
  "moonphase.new.moon":
    '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="1.8"/>',
  "moonphase.first.quarter":
    '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M12 3.5a8.5 8.5 0 0 0 0 17Z" fill="currentColor"/>',
  "moonphase.full.moon":
    '<circle cx="12" cy="12" r="8.5" fill="currentColor"/>',
  "moonphase.last.quarter":
    '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M12 3.5a8.5 8.5 0 0 1 0 17Z" fill="currentColor"/>',
  sparkles:
    '<path d="m9.5 3 .9 2.6L13 6.5l-2.6.9-.9 2.6-.9-2.6L6 6.5l2.6-.9L9.5 3ZM17.5 12l1.2 3.3L22 16.5l-3.3 1.2L17.5 21l-1.2-3.3L13 16.5l3.3-1.2L17.5 12ZM7 15l.7 1.8 1.8.7-1.8.7L7 20l-.7-1.8-1.8-.7 1.8-.7L7 15Z" fill="currentColor"/>',

  // Time.
  clock:
    '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="1.9"/><path d="M12 6.8v5.6l3.6 2.1" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
  "clock.fill":
    '<circle cx="12" cy="12" r="8.7" fill="none" stroke="currentColor" stroke-width="2.4"/><path d="M12 6.6v5.8l3.6 2.1" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
  "alarm.fill":
    '<circle cx="12" cy="13" r="7.2" fill="none" stroke="currentColor" stroke-width="2.2"/><path d="M12 8.8v4.6l2.9 1.7M4.6 4.6 7.4 2M19.4 4.6 16.6 2" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
  timer:
    '<circle cx="12" cy="13.5" r="7.5" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M12 9.8v3.7l2.4 1.4M9.5 3h5" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
  hourglass:
    '<path d="M6 3h12M6 21h12M7.5 3c0 4 4.5 6.3 4.5 9s-4.5 5-4.5 9M16.5 3c0 4-4.5 6.3-4.5 9s4.5 5 4.5 9" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>',

  // Health and nature.
  "heart.fill":
    '<path d="M12 20.6S3.4 15.5 3.4 9.6A4.7 4.7 0 0 1 12 6.6a4.7 4.7 0 0 1 8.6 3c0 5.9-8.6 11-8.6 11Z" fill="currentColor"/>',
  heart:
    '<path d="M12 20.6S3.4 15.5 3.4 9.6A4.7 4.7 0 0 1 12 6.6a4.7 4.7 0 0 1 8.6 3c0 5.9-8.6 11-8.6 11Z" fill="none" stroke="currentColor" stroke-width="1.8"/>',
  "drop.fill":
    '<path d="M12 2.4S5.4 9.7 5.4 14.3a6.6 6.6 0 0 0 13.2 0C18.6 9.7 12 2.4 12 2.4Z" fill="currentColor"/>',
  "flame.fill":
    '<path d="M12 2.5c.5 3.2 2.4 4.5 3.6 6.3A7.2 7.2 0 0 1 17.2 13a5.2 5.2 0 0 1-10.4 0c0-2.3 1-4 2.3-5.4.4 1.6 1.1 2.5 2 3.2.2-3.1.5-5.8 1.9-8.3Z" fill="currentColor"/>',
  "leaf.fill":
    '<path d="M20.5 3.5C11 3.5 4 7.6 4 14.1a6 6 0 0 0 6 6c6.5 0 10.5-7.1 10.5-16.6Z" fill="currentColor"/>',
  "umbrella.fill":
    '<path d="M12 2.6C6.8 2.6 2.6 6.5 2.1 11.5h19.8C21.4 6.5 17.2 2.6 12 2.6Z" fill="currentColor"/><path d="M12 11.5v6.2a2.5 2.5 0 0 0 5 0" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
  umbrella:
    '<path d="M12 2.6C6.8 2.6 2.6 6.5 2.1 11.5h19.8C21.4 6.5 17.2 2.6 12 2.6Z" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M12 11.5v6.2a2.5 2.5 0 0 0 5 0" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
  "figure.walk":
    '<circle cx="13.2" cy="4.6" r="2" fill="currentColor"/><path d="m10.6 21 1.7-5.4-2.6-2.8.9-4.4 3.1 1.4 2.5 2.6 2.2.8M8.4 12.3l2.2-4.5 3.2-1.6" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>',
  "lungs.fill":
    '<path d="M11 3v7.2c0 1.5-1.2 2.4-2.6 2.8L5 14.3c-1 .3-1.7 1.3-1.5 2.4l.7 3c.2 1 1.2 1.7 2.2 1.6l3.2-.3c1.2-.1 2.1-1.2 2.1-2.4V3H11Zm2 0v7.2c0 1.5 1.2 2.4 2.6 2.8l3.4 1.3c1 .3 1.7 1.3 1.5 2.4l-.7 3c-.2 1-1.2 1.7-2.2 1.6l-3.2-.3c-1.2-.1-2.1-1.2-2.1-2.4V3H13Z" fill="currentColor"/>',
  "cross.case.fill":
    '<rect x="3.2" y="7" width="17.6" height="13" rx="2.2" fill="currentColor"/><path d="M9 4.2h6a1 1 0 0 1 1 1V7H8V5.2a1 1 0 0 1 1-1Z" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="M12 10v7M8.5 13.5h7" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
  "pill.fill":
    '<rect x="3.6" y="8.4" width="16.8" height="7.2" rx="3.6" fill="currentColor" transform="rotate(-35 12 12)"/><path d="m8.4 8.9 6.7 6.2" fill="none" stroke="currentColor" stroke-width="1.4" opacity=".35"/>',

  // Music.
  "play.fill": '<path d="M8 5.2v13.6L18.6 12 8 5.2Z" fill="currentColor"/>',
  "pause.fill":
    '<rect x="6.4" y="5" width="3.6" height="14" rx="1.2" fill="currentColor"/><rect x="14" y="5" width="3.6" height="14" rx="1.2" fill="currentColor"/>',
  "music.note":
    '<path d="M9 18.2V5.4l9-2v12.2" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><circle cx="6.6" cy="18.2" r="2.6" fill="currentColor"/><circle cx="15.6" cy="15.6" r="2.6" fill="currentColor"/>',
  "musicalnote.fill":
    '<path d="M10 18.2V5.6l8-1.8v11" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><circle cx="7" cy="18.2" r="3" fill="currentColor"/><circle cx="15" cy="14.8" r="3" fill="currentColor"/>',
  waveform:
    '<g fill="currentColor"><rect x="2.5" y="9" width="2.2" height="6" rx="1.1"/><rect x="6.4" y="6" width="2.2" height="12" rx="1.1"/><rect x="10.3" y="3.5" width="2.2" height="17" rx="1.1"/><rect x="14.2" y="7" width="2.2" height="10" rx="1.1"/><rect x="18.1" y="9.5" width="2.2" height="5" rx="1.1"/></g>',

  // Travel.
  airplane:
    '<path d="M21.5 12 14 9.2V4.6a1.4 1.4 0 0 0-2.8 0v4.6L3.5 12v2l7.7-1.5v4.6l-2 1.5V20l3.4-1 3.4 1v-1.4l-2-1.5v-4.6l7.5 1.5V12Z" fill="currentColor"/>',
  "mappin.and.ellipse":
    '<path fill-rule="evenodd" clip-rule="evenodd" d="M12 2.7a6.2 6.2 0 0 0-6.2 6.2c0 4.4 6.2 11.5 6.2 11.5s6.2-7.1 6.2-11.5A6.2 6.2 0 0 0 12 2.7Zm0 3.4a2.8 2.8 0 1 0 0 5.6 2.8 2.8 0 0 0 0-5.6Z" fill="currentColor"/><ellipse cx="12" cy="21.2" rx="6.2" ry="1.3" fill="currentColor" opacity=".3"/>',
  "location.fill":
    '<path d="M21 3 3 10.8l7.2 3 3 7.2L21 3Z" fill="currentColor"/>',
  "map.fill":
    '<path d="M3 6.4 8.8 4l6.4 2.4L21 4v13.6L15.2 20l-6.4-2.4L3 20V6.4Z" fill="currentColor"/><path d="M8.8 4v13.6M15.2 6.4V20" fill="none" stroke="currentColor" stroke-width="1" opacity=".3"/>',
  "car.fill":
    '<path d="M4.4 15.4h15.2v3.2h-2.1v-1.6H6.5v1.6H4.4v-3.2Zm.7-5.3 1.6-3.8a2 2 0 0 1 1.9-1.3h6.8a2 2 0 0 1 1.9 1.3l1.6 3.8.6 4.3H4.5l.6-4.3Z" fill="currentColor"/>',
  "bus.fill":
    '<rect x="4" y="3.4" width="16" height="15" rx="2.4" fill="currentColor"/><path d="M6.4 6.2h4.6v4H6.4v-4Zm6.6 0h4.6v4h-4.6v-4ZM7 20.6v-2.2M17 20.6v-2.2" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>',

  // Stars, bursts, and marks.
  "star.fill":
    '<path d="m12 2.5 2.9 5.9 6.5.9-4.7 4.6 1.1 6.4L12 17.3l-5.8 3 1.1-6.4L2.6 9.3l6.5-.9L12 2.5Z" fill="currentColor"/>',
  star:
    '<path d="m12 2.5 2.9 5.9 6.5.9-4.7 4.6 1.1 6.4L12 17.3l-5.8 3 1.1-6.4L2.6 9.3l6.5-.9L12 2.5Z" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>',
  "bolt.fill":
    '<path d="M13.3 2 4.8 13.4h5.8L10.7 22l8.5-11.4h-5.8L13.3 2Z" fill="currentColor"/>',
  "book.fill":
    '<path d="M4 4.2A2.2 2.2 0 0 1 6.2 2H20v18H6.2A2.2 2.2 0 0 0 4 22.2V4.2Z" fill="currentColor"/><path d="M4 18.4A2.2 2.2 0 0 1 6.2 16H20" fill="none" stroke="currentColor" stroke-width="1.6"/>',
  "text.quote":
    '<path d="M4 17.5V13c0-3.4 1.8-5.8 4.8-7l.9 2c-1.8.9-2.8 2.2-2.9 4H9v5.5H4Zm9.3 0V13c0-3.4 1.8-5.8 4.8-7l.9 2c-1.8.9-2.8 2.2-2.9 4h2.2v5.5h-5Z" fill="currentColor"/>',
  gift:
    '<rect x="4" y="9.4" width="16" height="11.2" rx="1.6" fill="currentColor"/><rect x="3" y="5.8" width="18" height="4.2" rx="1.2" fill="currentColor"/><path d="M12 5.8C10.4 2.7 5.8 2.4 5.8 5.6c0 1.7 2.5 2.1 6.2.2Zm0 0c1.6-3.1 6.2-3.4 6.2-.2 0 1.7-2.5 2.1-6.2.2Z" fill="none" stroke="currentColor" stroke-width="1.5"/>',

  // Calendar and files.
  calendar:
    '<rect x="3.4" y="5.2" width="17.2" height="15.4" rx="2.2" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M3.4 9.4h17.2M8 3v4M16 3v4" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
  "calendar.circle.fill":
    '<circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M8.2 7.4v2M15.8 7.4v2M7.2 10.8h9.6v6.4H7.2v-6.4Z" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>',
  "folder.fill":
    '<path d="M3 6.4c0-1 .8-1.8 1.8-1.8h4.4l2 2.2h7.9c1 0 1.8.8 1.8 1.8v9.2c0 1-.8 1.8-1.8 1.8H4.8c-1 0-1.8-.8-1.8-1.8V6.4Z" fill="currentColor"/>',
  "photo.fill":
    '<rect x="3.2" y="4.4" width="17.6" height="15.2" rx="2.4" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="m6 16.8 4.2-4.8 3 3.2 2.6-2.6 3.2 4.2H6Z" fill="currentColor"/><circle cx="8.2" cy="9" r="1.6" fill="currentColor"/>',
  "camera.fill":
    '<path d="M4 7.4h3.2l1.3-1.8h7l1.3 1.8H20c1 0 1.8.8 1.8 1.8v8.4c0 1-.8 1.8-1.8 1.8H4c-1 0-1.8-.8-1.8-1.8V9.2c0-1 .8-1.8 1.8-1.8Z" fill="none" stroke="currentColor" stroke-width="1.8"/><circle cx="12" cy="12.9" r="3.2" fill="none" stroke="currentColor" stroke-width="1.6"/>',
  "trash.fill":
    '<path d="M6 7h12l-.9 13.1a1.8 1.8 0 0 1-1.8 1.7H8.7a1.8 1.8 0 0 1-1.8-1.7L6 7Zm3-3h6l.9 2H8.1l.9-2Z" fill="currentColor"/>',

  // Interface.
  "gearshape.fill":
    '<path d="m12 2.4 1.4 2.5 2.8-.5 1 2.7 2.6 1.3-.9 2.7 1.6 2.4-2 2 .2 2.8-2.8.6-1.4 2.5-2.5-1.3-2.5 1.3-1.4-2.5-2.8-.6.2-2.8-2-2 1.6-2.4-.9-2.7L4.8 7l1-2.7 2.8.5L10 2.4h2Zm0 6.6a3 3 0 1 0 0 6 3 3 0 0 0 0-6Z" fill="currentColor" fill-rule="evenodd"/>',
  "person.fill":
    '<circle cx="12" cy="7.6" r="3.8" fill="currentColor"/><path d="M4.2 21c0-4.4 3.5-7.6 7.8-7.6s7.8 3.2 7.8 7.6H4.2Z" fill="currentColor"/>',
  "person.crop.circle.fill":
    '<path fill-rule="evenodd" d="M12 2.4a9.6 9.6 0 1 0 0 19.2 9.6 9.6 0 0 0 0-19.2Zm0 4.2a3.1 3.1 0 1 0 0 6.2 3.1 3.1 0 0 0 0-6.2Zm0 7.6c-2.8 0-5.2 1.4-6.6 3.5a7.8 7.8 0 0 0 13.2 0c-1.4-2.1-3.8-3.5-6.6-3.5Z" fill="currentColor"/>',
  "house.fill":
    '<path d="M12 2.6 2.8 10.2h2.6V21h5.4v-5.4h2.4V21h5.4V10.2h2.6L12 2.6Z" fill="currentColor"/>',
  "lock.fill":
    '<path d="M7.6 11V8a4.4 4.4 0 0 1 8.8 0v3" fill="none" stroke="currentColor" stroke-width="2.4"/><path fill-rule="evenodd" clip-rule="evenodd" d="M7 11h10a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2ZM12 13.2c.95 0 1.7.75 1.7 1.7 0 .62-.33 1.17-.83 1.47l.63 2.73a.4.4 0 0 1-.39.5H10.9a.4.4 0 0 1-.39-.5l.63-2.73a1.69 1.69 0 0 1-.84-1.47c0-.95.75-1.7 1.7-1.7Z" fill="currentColor"/>',
  "envelope.fill":
    '<rect x="3.2" y="5" width="17.6" height="14" rx="2" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="m4.2 6.2 7.8 5.8 7.8-5.8" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>',
  "phone.fill":
    '<path d="M7.4 2.8 4.7 4.5c-1.2.8-1.7 2.3-1.2 3.6 2.1 6.1 6.2 10.2 12.3 12.3 1.3.5 2.8 0 3.6-1.2l1.7-2.7-5.3-2.7-1.3 1.6c-3.6-1.7-5.6-3.7-7.3-7.3l1.6-1.3-2.7-5.3Z" fill="currentColor"/>',
  "bell.fill":
    '<path d="M12 2.6a6.2 6.2 0 0 0-6.2 6.2v4.4L4 16.2v1.4h16v-1.4l-1.8-3v-4.4A6.2 6.2 0 0 0 12 2.6Zm0 18.8a2.4 2.4 0 0 0 2.4-2.4H9.6a2.4 2.4 0 0 0 2.4 2.4Z" fill="currentColor"/>',
  "cart.fill":
    '<path d="M2.4 3.4h3l3.2 10.2h9.8l2.2-7.4H7.2M9 18.2a1.6 1.6 0 1 0 0 3.2 1.6 1.6 0 0 0 0-3.2Zm8.4 0a1.6 1.6 0 1 0 0 3.2 1.6 1.6 0 0 0 0-3.2Z" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
  "bag.fill":
    '<path d="M5.2 8h13.6l1 12.2a1.6 1.6 0 0 1-1.6 1.8H5.8a1.6 1.6 0 0 1-1.6-1.8L5.2 8Zm3.2 0V6a3.6 3.6 0 0 1 7.2 0v2" fill="currentColor"/><path d="M8.4 8V6a3.6 3.6 0 0 1 7.2 0v2" fill="none" stroke="currentColor" stroke-width="1.6"/>',
  "creditcard.fill":
    '<rect x="2.6" y="5" width="18.8" height="14" rx="2.4" fill="currentColor"/><path d="M2.6 9h18.8" stroke="currentColor" stroke-width="2.6" opacity=".3"/>',
  "dollarsign.circle.fill":
    '<circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" stroke-width="2"/><path d="M12 5.8v12.4M14.8 8.6c-.6-.9-1.6-1.4-2.8-1.4-1.7 0-3 1-3 2.4 0 1.4 1.1 2.1 3 2.5 1.9.4 3 1.1 3 2.5 0 1.4-1.3 2.4-3 2.4-1.3 0-2.3-.5-2.9-1.4" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>',
  "chart.bar.fill":
    '<g fill="currentColor"><rect x="3.6" y="12" width="3.4" height="8.4" rx="1"/><rect x="10.3" y="7" width="3.4" height="13.4" rx="1"/><rect x="17" y="3.6" width="3.4" height="16.8" rx="1"/></g>',
  "chart.line.uptrend.xyaxis":
    '<path d="M4 3.6v16.8h16M6.6 15.4l4-4.2 3 2.6 5-6.2M15.4 7.6h3.2v3.2" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
  "chevron.left":
    '<path d="M15 4.5 7.5 12 15 19.5" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
  "chevron.right":
    '<path d="M9 4.5 16.5 12 9 19.5" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
  "chevron.up":
    '<path d="M4.5 15 12 7.5 19.5 15" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
  "chevron.down":
    '<path d="M4.5 9 12 16.5 19.5 9" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
  "arrow.right":
    '<path d="M4 12h15M13 5.5 19.5 12 13 18.5" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  "arrow.up.right":
    '<path d="M6.5 17.5 17.5 6.5M8.5 6.5h9v9" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  "arrow.down.right":
    '<path d="M6.5 6.5 17.5 17.5M17.5 8.5v9h-9" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  "arrow.down":
    '<path d="M12 4v15M5.5 13 12 19.5 18.5 13" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  // Motif objects. Outline glyphs vendored from Lucide (ISC License,
  // https://lucide.dev/license), drawn on the same 24 grid at 2px stroke.
  // Names are SF Symbols names verified against the SF Symbols catalog, so
  // the app renders the native filled/outline symbol and this map only
  // approximates it for web preview.
  "tent.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 21 14 3" /> <path d="M20.5 21 10 3" /> <path d="M15.5 21 12 15l-3.5 6" /> <path d="M2 21h20" /></g>',
  "sailboat.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 2v15" /> <path d="M7 22a4 4 0 0 1-4-4 1 1 0 0 1 1-1h16a1 1 0 0 1 1 1 4 4 0 0 1-4 4z" /> <path d="M9.159 2.46a1 1 0 0 1 1.521-.193l9.977 8.98A1 1 0 0 1 20 13H4a1 1 0 0 1-.824-1.567z" /></g>',
  "ferry.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2v2" /> <path d="M12 9.189V13" /> <path d="M19 12V6a2 2 0 0 0-2-2H7a2 2 0 0 0-2 2v6" /> <path d="M19.38 19A11.6 11.6 0 0 0 21 13l-8.188-3.639a2 2 0 0 0-1.624 0L3 13.001a11.6 11.6 0 0 0 2.81 7.76" /> <path d="M2 20c.6.5 1.2 1 2.5 1 2.5 0 2.5-2 5-2 1.3 0 1.9.5 2.5 1s1.2 1 2.5 1c2.5 0 2.5-2 5-2 1.3 0 1.9.5 2.5 1" /></g>',
  "bicycle":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 17.5v-2.672a2 2 0 0 0-.586-1.414l-2.006-2.006a.5.5 0 0 1 .053-.754l3.116-2.337a.5.5 0 0 1 .716.123l1.113 1.67a2 2 0 0 0 1.664.89H17" /> <circle cx="16" cy="5" r="1" fill="currentColor" /> <circle cx="18.5" cy="17.5" r="3.5" /> <circle cx="5.5" cy="17.5" r="3.5" /></g>',
  "bird.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M16 7h.01" /> <path d="M3.4 18H12a8 8 0 0 0 8-8V7a4 4 0 0 0-7.28-2.3L2 20" /> <path d="m20 7 2 .5-2 .5" /> <path d="M10 18v3" /> <path d="M14 17.75V21" /> <path d="M7 18a6 6 0 0 0 3.84-10.61" /></g>',
  "fish.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6.5 12c.94-3.46 4.94-6 8.5-6s6.06 2.54 7 6c-.94 3.47-3.44 6-7 6s-7.56-2.53-8.5-6" /> <path d="M18 12v.5" /> <path d="M16 17.93a9.77 9.77 0 0 1 0-11.86" /> <path d="M7 10.67C7 8 5.58 5.97 2.73 5.5c-1 1.5-1 5 .23 6.5-1.24 1.5-1.24 5-.23 6.5C5.58 18.03 7 16 7 13.33" /> <path d="M10.46 7.26C10.2 5.88 9.17 4.24 8 3h5.8a2 2 0 0 1 1.98 1.67l.23 1.4" /> <path d="m16.01 17.93-.23 1.4A2 2 0 0 1 13.8 21H9.5a5.96 5.96 0 0 0 1.49-3.98" /></g>',
  "gift.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 7v14" /> <path d="M20 11v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-8" /> <path d="M7.5 7a1 1 0 0 1 0-5A4.8 8 0 0 1 12 7a4.8 8 0 0 1 4.5-5 1 1 0 0 1 0 5" /> <rect x="3" y="7" width="18" height="4" rx="1" /></g>',
  "crown.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11.562 3.266a.5.5 0 0 1 .876 0L15.39 8.87a1 1 0 0 0 1.516.294L21.183 5.5a.5.5 0 0 1 .798.519l-2.834 10.246a1 1 0 0 1-.956.734H5.81a1 1 0 0 1-.957-.734L2.02 6.02a.5.5 0 0 1 .798-.519l4.276 3.664a1 1 0 0 0 1.516-.294z" /> <path d="M5 21h14" /></g>',
  "basket.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m15 11-1 9" /> <path d="m19 11-4-7" /> <path d="M2 11h20" /> <path d="m3.5 11 1.6 7.4a2 2 0 0 0 2 1.6h9.8a2 2 0 0 0 2-1.6l1.7-7.4" /> <path d="M4.5 15.5h15" /> <path d="m5 11 4-7" /> <path d="m9 11 1 9" /></g>',
  "trophy.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 14.66V17a1 1 0 0 1-1 1 2 2 0 0 0-2 2v2" /> <path d="M14 14.66V17a1 1 0 0 0 1 1 2 2 0 0 1 2 2v2" /> <path d="M17.916 10H19.5A2.5 2.5 0 0 0 22 7.5V5a1 1 0 0 0-1-1h-3" /> <path d="M4 22h16" /> <path d="M6 9a6 6 0 0 0 12 0V3a1 1 0 0 0-1-1H7a1 1 0 0 0-1 1z" /> <path d="M6.084 10H4.5A2.5 2.5 0 0 1 2 7.5V5a1 1 0 0 1 1-1h3" /></g>',
  "pawprint.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="4" r="2" /> <circle cx="18" cy="8" r="2" /> <circle cx="20" cy="16" r="2" /> <path d="M9 10a5 5 0 0 1 5 5v3.5a3.5 3.5 0 0 1-6.84 1.045q-.64-2.065-2.7-2.705A3.5 3.5 0 0 1 5.5 10Z" /></g>',
  "balloon.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 16v1a2 2 0 0 0 2 2h1a2 2 0 0 1 2 2v1" /> <path d="M12 6a2 2 0 0 1 2 2" /> <path d="M18 8c0 4-3.5 8-6 8s-6-4-6-8a6 6 0 0 1 12 0" /></g>',
  "ticket.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 9a3 3 0 0 1 0 6v2a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-2a3 3 0 0 1 0-6V7a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2Z" /> <path d="M13 5v2" /> <path d="M13 17v2" /> <path d="M13 11v2" /></g>',
  "backpack.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 10a4 4 0 0 1 4-4h8a4 4 0 0 1 4 4v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z" /> <path d="M8 10h8" /> <path d="M8 18h8" /> <path d="M8 22v-6a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v6" /> <path d="M9 6V4a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v2" /></g>',
  "storefront.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 21v-5a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v5" /> <path d="M17.774 10.31a1.12 1.12 0 0 0-1.549 0 2.5 2.5 0 0 1-3.451 0 1.12 1.12 0 0 0-1.548 0 2.5 2.5 0 0 1-3.452 0 1.12 1.12 0 0 0-1.549 0 2.5 2.5 0 0 1-3.77-3.248l2.889-4.184A2 2 0 0 1 7 2h10a2 2 0 0 1 1.653.873l2.895 4.192a2.5 2.5 0 0 1-3.774 3.244" /> <path d="M4 10.95V19a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8.05" /></g>',
  "paintpalette.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22a1 1 0 0 1 0-20 10 9 0 0 1 10 9 5 5 0 0 1-5 5h-2.25a1.75 1.75 0 0 0-1.4 2.8l.3.4a1.75 1.75 0 0 1-1.4 2.8z" /> <circle cx="13.5" cy="6.5" r=".5" fill="currentColor" /> <circle cx="17.5" cy="10.5" r=".5" fill="currentColor" /> <circle cx="6.5" cy="12.5" r=".5" fill="currentColor" /> <circle cx="8.5" cy="7.5" r=".5" fill="currentColor" /></g>',
  "hammer.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m15 12-9.373 9.373a1 1 0 0 1-3.001-3L12 9" /> <path d="m18 15 4-4" /> <path d="m21.5 11.5-1.914-1.914A2 2 0 0 1 19 8.172v-.344a2 2 0 0 0-.586-1.414l-1.657-1.657A6 6 0 0 0 12.516 3H9l1.243 1.243A6 6 0 0 1 12 8.485V10l2 2h1.172a2 2 0 0 1 1.414.586L18.5 14.5" /></g>',
  "scissors":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="6" r="3" /> <path d="M8.12 8.12 12 12" /> <path d="M20 4 8.12 15.88" /> <circle cx="6" cy="18" r="3" /> <path d="M14.8 14.8 20 20" /></g>',
  "tshirt.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20.38 3.46 16 2a4 4 0 0 1-8 0L3.62 3.46a2 2 0 0 0-1.34 2.23l.58 3.47a1 1 0 0 0 .99.84H6v10c0 1.1.9 2 2 2h8a2 2 0 0 0 2-2V10h2.15a1 1 0 0 0 .99-.84l.58-3.47a2 2 0 0 0-1.34-2.23" /></g>',
  "tree.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m17 14 3 3.3a1 1 0 0 1-.7 1.7H4.7a1 1 0 0 1-.7-1.7L7 14h-.3a1 1 0 0 1-.7-1.7L9 9h-.2A1 1 0 0 1 8 7.3L12 3l4 4.3a1 1 0 0 1-.8 1.7H15l3 3.3a1 1 0 0 1-.7 1.7z" /> <path d="M12 22v-3" /></g>',
  "mountain.2.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9.895 2.553a1 1 0 0 0-1.777-.021l-.061.135-6 17A1 1 0 0 0 3 21h18a1 1 0 0 0 .942-1.336l-5-14a1 1 0 0 0-1.717-.296l-1.208 1.993a1 1 0 0 1-1.752-.067z" /></g>',
  "lamp.desk":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.293 2.293a1 1 0 0 1 1.414 0l2.5 2.5 5.994 1.227a1 1 0 0 1 .506 1.687l-7 7a1 1 0 0 1-1.687-.506l-1.227-5.994-2.5-2.5a1 1 0 0 1 0-1.414z" /> <path d="m14.207 4.793-3.414 3.414" /> <path d="M3 20a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v1a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z" /> <path d="m9.086 6.5-4.793 4.793a1 1 0 0 0-.18 1.17L7 18" /></g>',
  "carrot.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 16a1 1 0 0 0-7-7q-4 4-5.987 12.385a.5.5 0 0 0 .602.602Q11 20 15 16l-3-3" /> <path d="M15 9q4 4 7 0-3-4-7 0 4-4 0-7-4 3 0 7" /> <path d="m8 15-2.58-2.58" /></g>',
  "fork.knife":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 2v7c0 1.1.9 2 2 2h4a2 2 0 0 0 2-2V2" /> <path d="M7 2v20" /> <path d="M21 15V2a5 5 0 0 0-5 5v6c0 1.1.9 2 2 2zm0 0v7" /></g>',
  "mug.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 2v2" /> <path d="M14 2v2" /> <path d="M16 8a1 1 0 0 1 1 1v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1h14a4 4 0 1 1 0 8h-1" /> <path d="M6 2v2" /></g>',
  "key.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.586 17.414A2 2 0 0 0 2 18.828V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.172a2 2 0 0 0 1.414-.586l.814-.814a6.5 6.5 0 1 0-4-4z" /> <circle cx="16.5" cy="7.5" r=".5" fill="currentColor" /></g>',
  "cat.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 5c.67 0 1.35.09 2 .26 1.78-2 5.03-2.84 6.42-2.26 1.4.58-.42 7-.42 7 .57 1.07 1 2.24 1 3.44C21 17.9 16.97 21 12 21s-9-3-9-7.56c0-1.25.5-2.4 1-3.44 0 0-1.89-6.42-.5-7s4.72.23 6.5 2.23A9 9 0 0 1 12 5" /> <path d="M8 14v.5" /> <path d="M16 14v.5" /> <path d="M11.25 16.25h1.5L12 17z" /></g>',
  "dog.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11.25 16.25h1.5L12 17z" /> <path d="M16 14v.5" /> <path d="M4.42 11.247A13.2 13.2 0 0 0 4 14.556C4 18.728 7.582 21 12 21s8-2.272 8-6.444a11.7 11.7 0 0 0-.493-3.309" /> <path d="M8 14v.5" /> <path d="M8.5 8.5c-.384 1.05-1.083 2.028-2.344 2.5-1.931.722-3.576-.297-3.656-1-.113-.994 1.177-6.53 4-7 1.923-.321 3.651.845 3.651 2.235A7.5 7.5 0 0 1 14 5.277c0-1.39 1.844-2.598 3.767-2.277 2.823.47 4.113 6.006 4 7-.08.703-1.725 1.722-3.656 1-1.261-.472-1.855-1.45-2.239-2.5" /></g>',
  "wrench.and.screwdriver.fill":
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.106-3.105c.32-.322.863-.22.983.218a6 6 0 0 1-8.259 7.057l-7.91 7.91a1 1 0 0 1-2.999-3l7.91-7.91a6 6 0 0 1 7.057-8.259c.438.12.54.662.219.984z" /></g>',
  // Custom name, not in the SF Symbols catalog (parity cycle 4): the Swift
  // app needs a custom symbol asset to match, as with the scene grammar block.
  "tomato.fill":
    '<path d="M6.4 8.6c1.2 1.5 3 2.4 5.6 2.4s4.4-.9 5.6-2.4c.7 1.5 1.1 3.2 1 4.9-.2 4.3-3 7.5-6.6 7.5s-6.4-3.2-6.6-7.5c-.1-1.7.3-3.4 1-4.9Z" fill="currentColor"/><path d="M11.6 9.4 7.8 7.2c.7 1.9 2 3.1 3.8 3.4ZM12.4 9.4l3.8-2.2c-.7 1.9-2 3.1-3.8 3.4Z" fill="currentColor"/><path d="M12 8.8c.1-1.8 1-3.3 2.6-4.3" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>',
  // Scene grammar v2 additions (cycle 49). Lucide outline glyphs (ISC),
  // Tabler building-cottage (MIT), and one custom lantern. These names are
  // NOT in the SF Symbols catalog; the web renderer draws them from this
  // map, and the Swift app would need custom symbol assets to match
  // (flagged in docs/ai-qa/vector-research.md).
  lighthouse:
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3V2" /> <path d="M16.066 16.865 7 22l2-11V6a3 3 0 0 1 6 0v5l2 11" /> <path d="m19.792 4.5.866-.5" /> <path d="m19.797 13.5.866.5" /> <path d="M21 9h1" /> <path d="M3 9H2" /> <path d="m4.203 13.5-.866.5" /> <path d="M4.208 4.5 3.342 4" /> <path d="M5.5 22h13" /> <path d="m7.932 16.875 7.377-4.178" /> <path d="M8 11h8" /> <path d="M8 7h8" /></g>',
  anchor:
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 6v16" /> <path d="m19 13 2-1a9 9 0 0 1-18 0l2 1" /> <path d="M9 11h6" /> <circle cx="12" cy="4" r="2" /></g>',
  wheat:
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 22 16 8" /> <path d="M3.47 12.53 5 11l1.53 1.53a3.5 3.5 0 0 1 0 4.94L5 19l-1.53-1.53a3.5 3.5 0 0 1 0-4.94" /> <path d="M7.47 8.53 9 7l1.53 1.53a3.5 3.5 0 0 1 0 4.94L9 15l-1.53-1.53a3.5 3.5 0 0 1 0-4.94" /> <path d="M11.47 4.53 13 3l1.53 1.53a3.5 3.5 0 0 1 0 4.94L13 11l-1.53-1.53a3.5 3.5 0 0 1 0-4.94" /> <path d="M20 2h2v2a4 4 0 0 1-4 4h-2V6a4 4 0 0 1 4-4" /> <path d="M11.47 17.47 13 19l-1.53 1.53a3.5 3.5 0 0 1-4.94 0L5 19l1.53-1.53a3.5 3.5 0 0 1 4.94 0" /> <path d="M15.47 13.47 17 15l-1.53 1.53a3.5 3.5 0 0 1-4.94 0L9 15l1.53-1.53a3.5 3.5 0 0 1 4.94 0" /> <path d="M19.47 9.47 21 11l-1.53 1.53a3.5 3.5 0 0 1-4.94 0L13 11l1.53-1.53a3.5 3.5 0 0 1 4.94 0" /></g>',
  drum:
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m2 2 8 8" /> <path d="m22 2-8 8" /> <ellipse cx="12" cy="9" rx="10" ry="5" /> <path d="M7 13.4v7.9" /> <path d="M12 14v8" /> <path d="M17 13.4v7.9" /> <path d="M2 9v8a10 5 0 0 0 20 0V9" /></g>',
  flower:
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 5a3 3 0 1 1 3 3m-3-3a3 3 0 1 0-3 3m3-3v1M9 8a3 3 0 1 0 3 3M9 8h1m5 0a3 3 0 1 1-3 3m3-3h-1m-2 3v-1" /> <circle cx="12" cy="8" r="2" /> <path d="M12 10v12" /> <path d="M12 22c4.2 0 7-1.667 7-5-4.2 0-7 1.667-7 5" /> <path d="M12 22c-4.2 0-7-1.667-7-5 4.2 0 7 1.667 7 5" /></g>',
  waves:
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 12q2.5 2 5 0t5 0 5 0 5 0" /> <path d="M2 19q2.5 2 5 0t5 0 5 0 5 0" /> <path d="M2 5q2.5 2 5 0t5 0 5 0 5 0" /></g>',
  cottage:
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 21l18 0" /> <path d="M4 21v-11l2.5-4.5L12 3l5.5 2.5L20 10v11" /> <path d="M10 9a2 2 0 1 0 4 0a2 2 0 1 0-4 0" /> <path d="M9 21v-5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v5" /></g>',
  lantern:
    '<g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2v2" /> <path d="M9.5 6 11 4h2l1.5 2" /> <rect x="8" y="6" width="8" height="11" rx="2" /> <path d="M12 9.6c1.1 1.3 1.7 2.2 1.7 3.1a1.7 1.7 0 1 1-3.4 0c0-.9.6-1.8 1.7-3.1Z" /> <path d="M9.5 17v3M14.5 17v3M7 20h10" /></g>',
};

export const KNOWN_SYMBOL_NAMES: string[] = Object.keys(SYMBOLS).sort();

export function symbolSvg(name: unknown): string | null {
  if (typeof name !== "string") return null;
  return Object.prototype.hasOwnProperty.call(SYMBOLS, name) ? SYMBOLS[name] : null;
}
