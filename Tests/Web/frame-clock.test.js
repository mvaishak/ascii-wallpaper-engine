import assert from 'node:assert/strict';
import { test } from 'node:test';

let testInstance = 0;

async function browserAt(t, refreshRate) {
  const window = globalThis.window;
  const performance = globalThis.performance;
  const setTimeout = globalThis.setTimeout;
  const clearTimeout = globalThis.clearTimeout;
  let currentTime = 0;
  let index = 0;
  let refresh = 0;
  const callbacks = new Map();
  const timers = new Map();

  globalThis.window = {
    requestAnimationFrame(callback) {
      const id = ++index;
      callbacks.set(id, callback);
      return id;
    },
    cancelAnimationFrame(id) { callbacks.delete(id); },
  };
  globalThis.performance = { now: () => currentTime };
  globalThis.setTimeout = (callback, delay) => {
    const id = ++index;
    timers.set(id, { callback, time: currentTime + delay });
    return id;
  };
  globalThis.clearTimeout = (id) => { timers.delete(id); };
  t.after(() => {
    if (window === undefined) delete globalThis.window;
    else globalThis.window = window;
    Object.assign(globalThis, { performance, setTimeout, clearTimeout });
  });

  function runUntil(end) {
    for (;;) {
      const nextFrame = (refresh + 1) * 1000 / refreshRate;
      const nextTimer = [...timers].sort((a, b) => a[1].time - b[1].time)[0];
      if (nextTimer && nextTimer[1].time < nextFrame && nextTimer[1].time <= end) {
        const [id, timer] = nextTimer;
        currentTime = timer.time;
        timers.delete(id);
        timer.callback();
      } else if (nextFrame <= end) {
        refresh++;
        currentTime = nextFrame;
        const pending = [...callbacks];
        callbacks.clear();
        for (const [, callback] of pending) callback(currentTime);
      } else {
        currentTime = end;
        return;
      }
    }
  }

  const { setFrameLimit } = await import(`../../Web/frame-clock.js?instance=${++testInstance}`);
  return { runUntil, setFrameLimit, window: globalThis.window, callbacks, timers };
}

test('60 FPS stays capped on a 120 Hz screen', async (t) => {
  const browser = await browserAt(t, 120);
  browser.setFrameLimit(60);
  let frames = 0;
  function tick() {
    frames++;
    browser.window.requestAnimationFrame(tick);
  }
  browser.window.requestAnimationFrame(tick);
  browser.runUntil(2000);
  assert.ok(Math.abs(frames - 120) <= 1, `got ${frames} frames in two seconds`);
});

test('changing frame limits takes effect without losing a pending frame', async (t) => {
  const browser = await browserAt(t, 60);
  let frames = 0;
  function tick() {
    frames++;
    browser.window.requestAnimationFrame(tick);
  }
  browser.window.requestAnimationFrame(tick);
  browser.runUntil(2000);
  assert.ok(Math.abs(frames - 24) <= 1, `got ${frames} frames at 12 FPS`);
  const slowFrames = frames;
  browser.setFrameLimit(30);
  browser.runUntil(4000);
  assert.ok(Math.abs(frames - slowFrames - 60) <= 1, `got ${frames - slowFrames} frames at 30 FPS`);
});

test('canceling the last callback clears the pending wakeup', async (t) => {
  const browser = await browserAt(t, 60);
  browser.window.requestAnimationFrame(() => {});
  browser.runUntil(1000 / 60);
  const pending = browser.window.requestAnimationFrame(() => assert.fail('canceled callback ran'));
  assert.equal(browser.timers.size, 1);
  browser.window.cancelAnimationFrame(pending);
  assert.equal(browser.callbacks.size, 0);
  assert.equal(browser.timers.size, 0);
  browser.runUntil(900);
});
