import { setFrameLimit } from './frame-clock.js';
import { background, BACKGROUND_IDS, KIT_STYLES, loadBackground, parseBackgroundConfig } from 'asciify-engine/kit';

const host = document.querySelector('#wallpaper');
const initialPixelRatio = window.devicePixelRatio;
const pixelBudgets = { economy: 250_000, efficient: 1_200_000 };
let resolution = 'efficient';
let screenScale = initialPixelRatio;
Object.defineProperty(window, 'devicePixelRatio', {
  configurable: true,
  get: () => {
    if (resolution === 'retina') return screenScale;
    if (resolution === 'standard') return 1;
    return Math.min(1, Math.sqrt(pixelBudgets[resolution] / Math.max(1, innerWidth * innerHeight)));
  },
});

let handle;
let currentKey;
let revision = 0;
let active = false;
let motionless = false;
let interactive = false;

function setActive(value) {
  active = value;
  if (active && !motionless) handle?.play();
  else handle?.pause();
}

function settingsFor(state) {
  const input = state.customJSON
    ? JSON.parse(state.customJSON)
    : {
        preset: state.preset,
        finish: state.finish,
        palette: state.palette ?? state.ink,
        charset: state.charset,
        look: state.renderStyle ? KIT_STYLES[state.renderStyle] : undefined,
        speed: state.speed,
        cellSize: state.cellSize,
        opacity: state.opacity,
      };
  // Keep document-dependent options out. The app controls whether pointer
  // events, motion and fallback are enabled on each display.
  const supplied = Object.fromEntries(Object.entries(input).filter(([, value]) => value != null));
  const { config, issues } = parseBackgroundConfig(supplied);
  if (!config || !BACKGROUND_IDS.includes(config.preset)) {
    throw new Error('Choose a preset from the Asciify catalog.');
  }
  const { clear, clearShape, font, fontWeight, ...options } = config;
  if (font || fontWeight) options.look = { ...options.look, font, fontWeight };
  if (!options.palette && state.ink && !state.customJSON) options.palette = state.ink;
  return { options, issues };
}

async function apply(state, backingScale = initialPixelRatio) {
  const request = ++revision;
  setFrameLimit(state.fps);
  const { options, issues } = settingsFor(state);
  const { preset: id } = options;
  const preset = await loadBackground(id);
  if (request !== revision) return null;

  const nextResolution = state.renderResolution ?? 'efficient';
  const still = state.reducedMotion || options.speed === 0;
  const nextInteractive = Boolean(state.pointerResponse) && !still;
  const key = JSON.stringify([options, still, nextResolution, backingScale, state.cpuFallback, nextInteractive]);
  if (key === currentKey && host.querySelector('canvas')) {
    setActive(active);
    return { rendered: true, motionless: still, issues };
  }

  handle?.destroy();
  resolution = nextResolution;
  screenScale = backingScale;
  motionless = still;
  interactive = nextInteractive;
  handle = background(host, {
    ...options,
    preset,
    cursor: interactive ? (options.cursor ?? true) : false,
    tap: interactive ? options.tap : false,
    clear: false,
    audio: false,
    lazy: false,
    cpuFallback: state.cpuFallback,
    reducedMotion: still,
    look: { ...options.look, context: 'own', worker: false },
  });
  setActive(active);
  currentKey = key;
  return { rendered: Boolean(host.querySelector('canvas')), motionless: still, issues };
}

function move(x, y) {
  if (!active || !interactive) return;
  if (x == null || y == null) {
    host.dispatchEvent(new PointerEvent('pointerleave', { bubbles: true, pointerType: 'mouse' }));
    return;
  }
  host.dispatchEvent(new PointerEvent('pointermove', {
    bubbles: true, clientX: x, clientY: y, pointerId: 1, pointerType: 'mouse', isPrimary: true,
  }));
}

function pulse() {
  if (!active || motionless) return;
  const x = innerWidth / 2;
  const y = innerHeight / 2;
  if (interactive) {
    host.dispatchEvent(new PointerEvent('pointerdown', {
      bubbles: true, clientX: x, clientY: y, pointerId: 1, pointerType: 'mouse', isPrimary: true,
    }));
  } else {
    handle?.field?.pulse({ x, y });
  }
}

window.wallpaper = { apply, setActive, move, pulse };
