// TypeScript types for the Sill widget language.
//
// These types match lang/schema.json exactly. One type per node kind.
// Node kinds form a discriminated union on the `type` field.
// Expression fields are strings. The walker never stores a parsed tree.

/** Every Home Screen size, smallest first. */
export const WIDGET_SIZES = ["small", "medium", "large"] as const;
/** The Lock Screen shapes. They live in layouts beside the Home Screen sizes. */
export const LOCK_SCREEN_SIZES = ["rectangular", "circular"] as const;
/** Every key a design may have in layouts. */
export const LAYOUT_SIZES = [...WIDGET_SIZES, ...LOCK_SCREEN_SIZES] as const;
export type HomeSize = (typeof WIDGET_SIZES)[number];
export type LockScreenSize = (typeof LOCK_SCREEN_SIZES)[number];
export type WidgetSize = HomeSize | LockScreenSize;

export function isWidgetSize(value: unknown): value is HomeSize {
  return (WIDGET_SIZES as readonly unknown[]).includes(value);
}

export function isLockScreenSize(value: unknown): value is LockScreenSize {
  return (LOCK_SCREEN_SIZES as readonly unknown[]).includes(value);
}

/**
 * The reference canvas of each size, in points. Mirrors WidgetSize in
 * WidgetCore. The Lock Screen ones are the 390 and 393 pt wide iPhones. Other
 * iPhones scale them by 0.94 to 1.06, see LOCK_MIN_TEXT_SIZE in limits.ts.
 */
export const CANVAS: Record<WidgetSize, { w: number; h: number }> = {
  small: { w: 170, h: 170 },
  medium: { w: 364, h: 170 },
  large: { w: 364, h: 382 },
  rectangular: { w: 160, h: 72 },
  circular: { w: 72, h: 72 },
};

/**
 * The only colours in a Lock Screen layout. iOS turns everything there into
 * one tint over the wallpaper and keeps only brightness, so a design picks one
 * of three strengths. `gray` is what the iPhone draws, `alpha` is how strong
 * white looks in a preview.
 */
export const LOCK_SCREEN_COLORS: Record<string, { gray: string; alpha: number }> = {
  primary: { gray: "#FFFFFF", alpha: 1 },
  secondary: { gray: "#B3B3B3", alpha: 0.7 },
  faint: { gray: "#595959", alpha: 0.32 },
};
/** The root background that asks for the system's own Lock Screen backdrop. */
export const LOCK_SCREEN_BACKDROP = "backdrop";

export type ColorValue = string;

export type GradientStop = {
  color: ColorValue;
  at?: number;
};

export type GradientFill =
  | {
      kind: "linear";
      stops: GradientStop[];
      angle?: number;
    }
  | {
      kind: "radial";
      stops: GradientStop[];
      center?: { x: number; y: number };
      radius?: number;
    };

export type Fill = ColorValue | GradientFill;

export type PaddingValue =
  | number
  | {
      top?: number;
      leading?: number;
      bottom?: number;
      trailing?: number;
      horizontal?: number;
      vertical?: number;
    };

export type Alignment =
  | "leading"
  | "center"
  | "trailing"
  | "top"
  | "bottom"
  | "topLeading"
  | "topTrailing"
  | "bottomLeading"
  | "bottomTrailing";

export type FrameValue = {
  width?: number;
  height?: number;
  minWidth?: number;
  maxWidth?: number | "infinity";
  minHeight?: number;
  maxHeight?: number | "infinity";
  alignment?: Alignment;
};

export type OffsetValue = {
  x?: number;
  y?: number;
};

export type CommonModifiers = {
  padding?: PaddingValue;
  frame?: FrameValue;
  offset?: OffsetValue;
  /** Degrees, or an expression such as `date.minute * 6` for a clock hand. */
  rotation?: number | string;
  opacity?: number;
  blur?: number;
  cornerRadius?: number;
  clip?: boolean;
  background?: Fill;
  overlay?: Node;
  if?: string;
};

export type Node =
  | VStackNode
  | HStackNode
  | ZStackNode
  | ForeachNode
  | TextNode
  | ImageNode
  | SymbolNode
  | ShapeNode
  | PathNode
  | ArcNode
  | GradientNode
  | SpacerNode
  | RingNode
  | BarsNode
  | DividerNode
  | ButtonNode
  | SceneNode;

export type ScenePoint = [number, number];

export type SceneRidge = {
  color: Fill;
  points: ScenePoint[];
};

export type SceneSun = {
  x: number;
  y: number;
  r: number;
  color: ColorValue;
};

export type SceneWater = {
  y: number;
  color: Fill;
  reflectSun?: boolean;
};

export type SceneSubject =
  | {
      kind: "boat";
      x: number;
      baseY: number;
      height: number;
      hull: ColorValue;
      sail?: ColorValue;
    }
  | {
      kind: "plant";
      x: number;
      baseY: number;
      height: number;
      fruit?: number;
      fruitColor?: ColorValue;
      leafColor?: ColorValue;
      stemColor?: ColorValue;
    }
  | {
      kind: "tree";
      x: number;
      baseY: number;
      height: number;
      canopy: ColorValue;
      trunk?: ColorValue;
      fruit?: number;
      fruitColor?: ColorValue;
    }
  | {
      kind: "mound";
      x: number;
      baseY: number;
      height: number;
      color: ColorValue;
      shade?: ColorValue;
    }
  | {
      kind: "lantern";
      x: number;
      baseY: number;
      height: number;
      color?: ColorValue;
      post?: ColorValue;
    }
  | {
      kind: "bush";
      x: number;
      baseY: number;
      height: number;
      canopy: ColorValue;
      shade?: ColorValue;
      fruit?: number;
      fruitColor?: ColorValue;
    }
  | {
      kind: "vine";
      x: number;
      baseY: number;
      height: number;
      fruit?: number;
      fruitColor?: ColorValue;
      leafColor?: ColorValue;
      stemColor?: ColorValue;
      trellis?: ColorValue;
    };

export type SceneNode = CommonModifiers & {
  type: "scene";
  sky?: Fill;
  sun?: SceneSun;
  ridges?: SceneRidge[];
  water?: SceneWater;
  subjects?: SceneSubject[];
};

export type VStackNode = CommonModifiers & {
  type: "vstack";
  spacing?: number;
  alignment?: "leading" | "center" | "trailing";
  children: Node[];
};

export type HStackNode = CommonModifiers & {
  type: "hstack";
  spacing?: number;
  alignment?: "top" | "center" | "bottom";
  children: Node[];
};

export type ZStackNode = CommonModifiers & {
  type: "zstack";
  alignment?: Alignment;
  children: Node[];
};

export type ForeachNode = CommonModifiers & {
  type: "foreach";
  items: string;
  child: Node;
};

export type FontValue = {
  size: number;
  weight?:
    | "ultraLight"
    | "thin"
    | "light"
    | "regular"
    | "medium"
    | "semibold"
    | "bold"
    | "heavy"
    | "black";
  /** A name from FONTS in fonts.ts. */
  design?: string;
};

export type TextNode = CommonModifiers & {
  type: "text";
  value: string;
  font: FontValue;
  color?: ColorValue;
  tracking?: number;
  lineLimit?: number;
  align?: "leading" | "center" | "trailing";
  uppercase?: boolean;
  minimumScaleFactor?: number;
  monospacedDigits?: boolean;
};

export type ImageNode = CommonModifiers & {
  type: "image";
  asset?: string;
  ref?: string;
  contentMode?: "fit" | "fill";
};

export type SymbolNode = CommonModifiers & {
  type: "symbol";
  name: string;
  color?: ColorValue;
  fontSize?: number;
};

export type ShapeNode = CommonModifiers & {
  type: "shape";
  shape: "rect" | "roundedRect" | "capsule" | "circle";
  fill?: Fill;
  stroke?: Fill;
  strokeWidth?: number;
  radius?: number;
};

export type PathCommand =
  | { move: [number, number] }
  | { line: [number, number] }
  | { quad: [number, number, number, number] }
  | { curve: [number, number, number, number, number, number] }
  | { close: true };

export type PathNode = CommonModifiers & {
  type: "path";
  commands: PathCommand[];
  fill?: Fill;
  stroke?: Fill;
  strokeWidth?: number;
};

// An elliptical arc in frame fractions. The marker sits on the curve by
// construction: its fraction along the arc (a number 0 to 1 or an expression
// such as "sun.progress") is evaluated by the renderer, so position encodes
// progress with no hand-placed offsets.
export type ArcMarker = {
  at: string | number;
  size?: number;
  fill?: ColorValue;
  halo?: number;
  haloColor?: ColorValue;
  rays?: boolean;
  lift?: number;
};

export type ArcNode = CommonModifiers & {
  type: "arc";
  center: { x: number; y: number };
  radius: number;
  start?: number;
  end?: number;
  stroke?: Fill;
  strokeWidth?: number;
  marker?: ArcMarker;
};

export type GradientNode = CommonModifiers & {
  type: "gradient";
  gradient: GradientFill;
};

export type SpacerNode = CommonModifiers & {
  type: "spacer";
  minLength?: number;
};

export type RingNode = CommonModifiers & {
  type: "ring";
  progress: string;
  lineWidth?: number;
  color?: ColorValue;
  track?: ColorValue;
};

export type BarsNode = CommonModifiers & {
  type: "bars";
  values: string;
  color?: ColorValue;
  /** bars start at zero. line runs from the lowest value to the highest. */
  style?: "bars" | "line";
  highlightIndex?: number | string;
  gap?: number;
  radius?: number;
};

export type DividerNode = CommonModifiers & {
  type: "divider";
  color?: ColorValue;
};

export type ButtonActionKind = "increment" | "decrement" | "toggle" | "set";

export type ButtonValue = number | boolean | string;

export type ButtonNode = CommonModifiers & {
  type: "button";
  label?: string;
  symbol?: string;
  action: ButtonActionKind;
  stateKey: string;
  amount?: number;
  value?: ButtonValue;
};

export type WidgetStateInput = {
  values: { [key: string]: ButtonValue };
  changedAt?: { [key: string]: Date };
};

export type Palette = {
  [name: string]: ColorValue;
};

export type CountdownBinding = {
  target: string;
};

export type WeatherUnits = "metric" | "imperial";

export type WeatherBinding = {
  place: string;
  latitude: number;
  longitude: number;
  units: WeatherUnits;
  followsLocation?: boolean;
};

export type CalendarBinding = {
  calendarID: string;
  lookaheadDays: number;
};

export type RemindersBinding = Record<string, never>;

export type HealthMetric =
  | "steps"
  | "distance"
  | "sleep"
  | "heartRate"
  | "restingHeartRate"
  | "hrv"
  | "spo2"
  | "respiratoryRate"
  | "vo2Max"
  | "activeEnergy"
  | "basalEnergy"
  | "exerciseMinutes"
  | "standHours"
  | "weight"
  | "height"
  | "flightsClimbed"
  | "walkingSpeed"
  | "stepLength"
  | "bodyMassIndex"
  | "workouts"
  | "water"
  | "mindful"
  | "rings";

export type HealthBinding = {
  metrics: HealthMetric[];
};

export type WebBinding = {
  url: string;
  mappings: { [alias: string]: string };
  refreshMinutes: number;
};

export type SunBinding = {
  lat: number;
  lon: number;
};

export type LocationBinding = Record<string, never>;

export type ContactsBinding = {
  contactIDs: string[];
  limit: number;
};

export type PhotosMode = "random" | "recent" | "onThisDay" | "favourite";

export type PhotosBinding = {
  mode: PhotosMode;
};

export type MotionBinding = Record<string, never>;

export type FocusBinding = Record<string, never>;

export type MusicMode = "recent" | "heavyRotation";

export type MusicBinding = {
  mode: MusicMode;
};

export type HomeBinding = Record<string, never>;

export type FeedBinding = {
  mappings: { [alias: string]: string };
};

export type Bindings = {
  countdown?: CountdownBinding;
  weather?: WeatherBinding;
  calendar?: CalendarBinding;
  reminders?: RemindersBinding;
  health?: HealthBinding;
  web?: WebBinding;
  sun?: SunBinding;
  location?: LocationBinding;
  contacts?: ContactsBinding;
  photos?: PhotosBinding;
  motion?: MotionBinding;
  focus?: FocusBinding;
  music?: MusicBinding;
  home?: HomeBinding;
  feed?: FeedBinding;
};

export type Layouts = { [size in WidgetSize]?: Node };

export const LOCK_SCREEN_FOCUS = [
  "value", "icon", "valueAndIcon", "gauge", "temperature", "temperatureAndIcon", "weatherIcon",
] as const;
export type LockScreenFocus = typeof LOCK_SCREEN_FOCUS[number];

export type DesignDocument = {
  lockScreen?: Partial<Record<LockScreenSize, LockScreenFocus>>;
  version: 1;
  name: string;
  data?: { [key: string]: unknown };
  bindings?: Bindings;
  palette?: Palette;
  paletteDark?: Palette;
  layouts: Layouts;
  /** The picture drawn behind each size, as the SVG subset in lang/art.ts. */
  art?: { small?: string; medium?: string; large?: string };
};
