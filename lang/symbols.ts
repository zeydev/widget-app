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
};

export const KNOWN_SYMBOL_NAMES: string[] = Object.keys(SYMBOLS).sort();

export function symbolSvg(name: unknown): string | null {
  if (typeof name !== "string") return null;
  return Object.prototype.hasOwnProperty.call(SYMBOLS, name) ? SYMBOLS[name] : null;
}
