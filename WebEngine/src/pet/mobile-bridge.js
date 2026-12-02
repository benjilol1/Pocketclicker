"use strict";
(function () {
  const params = new URLSearchParams(location.search);
  const myId = params.get("id") || "chaz";
  const parentHost = window.parent && window.parent.__pocketHost;

  const listeners = {
    data: [], lift: [], area: [], react: [], rest: [], bg: [],
    repaint: [], remind: [], capture: [], menuClose: []
  };

  function on(key, fn) {
    if (typeof fn === "function") listeners[key].push(fn);
  }

  window.__emitFromHost = function (key, payload) {
    (listeners[key] || []).forEach(fn => {
      try { fn(payload); } catch (e) { console.error("[mobile-bridge]", key, e); }
    });
  };

  // Expose helper to unlock Web Audio on iOS during real user touch
  window.__unlockAudio = function () {
    try {
      if (typeof audio === "function") {
        const ctx = audio();
        if (ctx && ctx.state === "suspended") ctx.resume().catch(() => {});
      }
      if (window.LineSound && typeof window.LineSound.play === "function") {
        // LineSound creates its own AudioContext on first play; resume any existing one
      }
    } catch (e) {}
  };

  window.bridge = {
    lang: "en",
    ready: (id) => parentHost ? parentHost.ready(id || myId) : Promise.resolve(null),
    onData: (fn) => on("data", fn),
    onLift: (fn) => on("lift", fn),
    onArea: (fn) => on("area", fn),
    onReact: (fn) => on("react", fn),
    onRest: (fn) => on("rest", fn),
    onBg: (fn) => on("bg", fn),
    onRepaint: (fn) => on("repaint", fn),
    onRemind: (fn) => on("remind", fn),
    onCapture: (fn) => on("capture", fn),
    onMenuClose: (fn) => on("menuClose", fn),

    sendMask: (id, mask) => parentHost && parentHost.sendMask(id || myId, mask),
    vis: (id, v) => parentHost && parentHost.vis(id || myId, v),
    loaded: (id) => parentHost && parentHost.loaded(id || myId),
    dragStart: (id) => parentHost ? parentHost.dragStart(id || myId) : Promise.resolve(false),
    dragMove: (id) => parentHost && parentHost.dragMove(id || myId),
    dragEnd: (id) => parentHost && parentHost.dragEnd(id || myId),
    clicked: () => parentHost && parentHost.clicked(myId),
    pressed: (id) => parentHost && parentHost.pressed(id || myId),
    quiet: () => {},
    penAway: () => {},
    hot: () => {},
    contextMenu: () => {},
    menuOpen: () => Promise.resolve(null),
    menuAct: () => Promise.resolve(null),
    menuClosed: () => {},
    capToggle: () => {},
    remindDone: () => {},
    updatePet: () => Promise.resolve(null),
    avoid: (id) => parentHost ? parentHost.avoid(id || myId) : Promise.resolve(null),
    bubbleShown: (id, rect, ms) => {
      const txtEl = document.querySelector("#bubble .bt");
      const lineText = txtEl ? txtEl.textContent : "";
      parentHost && parentHost.bubbleShown(id || myId, rect, ms, lineText);
    },
    bubbleHidden: (id) => parentHost && parentHost.bubbleHidden(id || myId),
    clickSoundUrl: (charId, file) => parentHost ? parentHost.soundDataUrl(charId, file) : Promise.resolve(""),
    lineSoundUrl: (charId, file) => parentHost ? parentHost.soundDataUrl(charId, file) : Promise.resolve("")
  };
})();
