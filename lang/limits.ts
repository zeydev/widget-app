// Limits for the Sill widget language.
//
// Every limit here is enforced by the checker in A2 and by the Swift
// checker in A4. Keep the values here and the values in the schema in
// step. The schema carries the same numbers so a design can be rejected
// by schema validation alone.

/** Largest number of nodes in one design, counted across all layouts. */
export const MAX_NODES = 120;

/** Deepest nesting of nodes. The layout root is depth 1. */
export const MAX_DEPTH = 12;

/** Smallest allowed text size in points. Smaller text is unreadable on a Home Screen. */
export const MIN_TEXT_SIZE = 9;

/**
 * Smallest text in a Lock Screen layout. Apple asks for 11 pt or more, and the
 * smallest iPhone draws the 72 pt canvas at 68 pt, so 12 stays above 11 there.
 */
export const LOCK_MIN_TEXT_SIZE = 12;

/** Smallest a Lock Screen text may shrink to with minimumScaleFactor. */
export const LOCK_MIN_SCALED_TEXT = 11;

/** Thinnest line in a Lock Screen layout. */
export const LOCK_MIN_STROKE = 2;

/** Thinnest ring in a Lock Screen layout. */
export const LOCK_MIN_RING = 4;

/** Smallest mark, such as a dot, and narrowest bar in a Lock Screen layout. */
export const LOCK_MIN_MARK = 3;

/** Largest number of nodes in one Lock Screen layout, counted apart from the Home Screen ones. */
export const LOCK_MAX_NODES = 24;

/** Largest allowed text size in points. */
export const MAX_TEXT_SIZE = 96;

/** Most items a foreach loop may render. Keeps a timeline entry cheap. */
export const MAX_LIST_ITEMS = 20;

/** Longest string value anywhere in a design, in characters. */
export const MAX_STRING = 400;

/** Longest expression source, in characters. */
export const MAX_EXPR_LENGTH = 200;

/** Most steps one expression evaluation may take. */
export const MAX_EXPR_STEPS = 100;

/** Largest number of palette entries. */
export const MAX_PALETTE_COLORS = 16;

/** Largest number of gradient stops. */
export const MAX_GRADIENT_STOPS = 6;

/** Largest number of commands in one path node. A designer is told 32. Real logos, drawn by ai/logo.ts, need more. */
export const MAX_PATH_COMMANDS = 400;

/** Largest pre-rendered image reference size in bytes. The widget extension has about 30MB total. */
export const MAX_IMAGE_BYTES = 2 * 1024 * 1024;

/** Largest width or height of a pre-rendered image in pixels. */
export const MAX_IMAGE_DIMENSION = 1600;

/** Largest blur radius in points. Large blur is costly on the widget extension. */
export const MAX_BLUR = 24;

/** Largest padding value in points on one side. */
export const MAX_PADDING = 64;

/** Largest corner radius in points. */
export const MAX_CORNER_RADIUS = 60;

/** Lowest allowed opacity. */
export const MIN_OPACITY = 0;

/** Highest allowed opacity. */
export const MAX_OPACITY = 1;

/** Smallest allowed tracking value in em. */
export const MIN_TRACKING = -0.1;

/** Largest allowed tracking value in em. */
export const MAX_TRACKING = 0.5;

/** Most children in one stack. */
export const MAX_CHILDREN = 24;

/** Most keys in the design data object at one level. */
export const MAX_DATA_KEYS = 32;

/** Most entries in one array inside the design data. */
export const MAX_DATA_ITEMS = 50;

/** Number of days in a countdown target lookahead the timeline plans for. */
export const TIMELINE_DAYS = 7;

/** Smallest allowed web binding refresh interval in minutes. */
export const WEB_MIN_REFRESH_MINUTES = 15;

/** Largest number of aliases in one web binding's mappings. */
export const MAX_WEB_MAPPINGS = 16;

/** Longest allowed web binding URL in characters. */
export const MAX_WEB_URL_LENGTH = 400;

/** Longest allowed JSON path in one web mapping, in characters. */
export const MAX_WEB_PATH_LENGTH = 200;

/** Most dot-separated segments in one web mapping JSON path. */
export const MAX_WEB_PATH_SEGMENTS = 8;

/** Largest number of aliases in one feed binding's mappings. */
export const MAX_FEED_MAPPINGS = 16;

/** Longest allowed feed mapping JSON path in characters. */
export const MAX_FEED_PATH_LENGTH = 200;

/** Most dot-separated segments in one feed mapping JSON path. */
export const MAX_FEED_PATH_SEGMENTS = 8;
