// Deliver animation callbacks in batches at the selected rate. Between batches,
// a one-shot timer avoids waking JavaScript on every display refresh.
const requestFrame = window.requestAnimationFrame.bind(window);
const cancelFrame = window.cancelAnimationFrame.bind(window);
const recordingClock = window.wallpaperRecordingClock;
let limit = 12;
let lastFrame = -Infinity;
let deadline = -Infinity;
let timer;
let displayFrame;
let sequence = 0;
const callbacks = new Map();

function cancelScheduledFrame() {
  clearTimeout(timer);
  if (displayFrame !== undefined) cancelFrame(displayFrame);
  timer = displayFrame = undefined;
}

function schedule() {
  if (!callbacks.size || timer !== undefined || displayFrame !== undefined) return;
  const delay = recordingClock || limit === 60 ? 0 : deadline - performance.now() - 2;
  if (delay > 0) {
    timer = setTimeout(() => {
      timer = undefined;
      displayFrame = requestFrame(deliver);
    }, delay);
  } else {
    displayFrame = requestFrame(deliver);
  }
}

function deliver(timestamp) {
  displayFrame = undefined;
  const interval = 1000 / limit;
  // Align to the target cadence instead of rounding every interval up to a
  // refresh. Rebase after long gaps without trying to render missed frames.
  if (!recordingClock && timestamp + 8 < deadline) {
    schedule();
    return;
  }
  deadline = Math.max(deadline + interval, timestamp + interval / 2);
  lastFrame = timestamp;
  for (const id of [...callbacks.keys()]) {
    const callback = callbacks.get(id);
    callbacks.delete(id);
    if (callback) {
      try {
        callback(timestamp);
      } catch (error) {
        reportError(error);
      }
    }
  }
  schedule();
}

window.requestAnimationFrame = (callback) => {
  const id = ++sequence;
  callbacks.set(id, callback);
  schedule();
  return id;
};
window.cancelAnimationFrame = (id) => {
  callbacks.delete(id);
  if (!callbacks.size) cancelScheduledFrame();
};

export function setFrameLimit(fps) {
  if (fps === limit) return;
  limit = fps;
  deadline = lastFrame + 1000 / limit;
  cancelScheduledFrame();
  schedule();
}
