/* DoodleBug — camera tracing for the web (iOS Safari friendly) */
(() => {
  'use strict';

  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));
  const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
  const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
  const angle = (a, b) => Math.atan2(b.y - a.y, b.x - a.x);
  const mid = (a, b) => ({ x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 });

  const els = {
    body: document.body,
    video: $('#camera'),
    overlay: $('#overlay'),
    home: $('#home'),
    openPaint: $('#openPaint'),
    openAR: $('#openAR'),
    paint: $('#paint'),
    paintBack: $('#paintBackBtn'),
    arBack: $('#arBackBtn'),
    setup: $('#setup'),
    setupError: $('#setupError'),
    file: $('#fileInput'),
    sample: $('#sampleBtn'),
    hud: $('#hud'),
    panel: $('#panel'),
    hint: $('#hint'),
    close: $('#closeBtn'),
    torch: $('#torchBtn'),
    modeBtns: $$('.mode-picker button'),
    opacity: $('#opacityRange'),
    opacityOut: $('#opacityOut'),
    detailRow: $('#detailRow'),
    detailLabel: $('#detailLabel'),
    detail: $('#detailRange'),
    detailOut: $('#detailOut'),
    reset: $('#resetBtn'),
    flip: $('#flipBtn'),
    lock: $('#lockBtn'),
    lockState: $('#lockState'),
    collapse: $('#collapseBtn'),
    reveal: $('#revealBtn'),
    toast: $('#toast'),
  };

  const ctx = els.overlay.getContext('2d', { alpha: true });
  const WORK_MAX = 1400; // longest side of the working image
  const INK = [23, 24, 28];

  const state = {
    screen: 'home',        // 'home' | 'ar' | 'trace' | 'paint'
    returnScreen: 'ar',    // where the AR back arrow should land
    source: null,          // HTMLCanvasElement at working size
    processed: null,       // HTMLCanvasElement used for drawing
    processedKey: '',
    mode: 'outline',
    detail: 55,
    opacity: 0.85,
    locked: false,
    uiHidden: false,
    frameVisibleUntil: 0,
    transform: { x: 0, y: 0, scale: 1, rotation: 0, flip: 1 },
    stream: null,
    track: null,
    torchSupported: false,
    torchOn: false,
    dpr: Math.min(window.devicePixelRatio || 1, 2.5),
    toastTimer: 0,
    detailTimer: 0,
    wakeLock: null,
  };

  /* ─────────────────────────── Utilities ─────────────────────────── */

  function toast(message, ms = 2000) {
    clearTimeout(state.toastTimer);
    els.toast.textContent = message;
    els.toast.hidden = false;
    requestAnimationFrame(() => els.toast.classList.add('show'));
    state.toastTimer = setTimeout(() => {
      els.toast.classList.remove('show');
      setTimeout(() => { els.toast.hidden = true; }, 260);
    }, ms);
  }

  function showScreen(screen) {
    state.screen = screen;
    els.home.classList.toggle('hidden', screen !== 'home');
    els.setup.classList.toggle('hidden', screen !== 'ar');
    els.paint.classList.toggle('hidden', screen !== 'paint');
    els.hud.hidden = screen !== 'trace';

    if (screen !== 'trace') {
      stopCamera();
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.clearRect(0, 0, els.overlay.width, els.overlay.height);
      window.scrollTo(0, 0);
    }
  }

  function showError(html) {
    showScreen('ar');
    els.setupError.innerHTML = html;
    els.setupError.hidden = false;
  }

  function hideError() {
    els.setupError.hidden = true;
    els.setupError.textContent = '';
  }

  function isIOS() {
    return /iP(hone|ad|od)/.test(navigator.userAgent) ||
      (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  }

  function isStandalone() {
    return window.navigator.standalone === true ||
      window.matchMedia('(display-mode: standalone)').matches;
  }

  /* ─────────────────────────── Image loading ─────────────────────────── */

  async function decodeFile(file) {
    if ('createImageBitmap' in window) {
      try {
        return await createImageBitmap(file, { imageOrientation: 'from-image' });
      } catch (_) { /* fall through to <img> (handles HEIC etc.) */ }
    }
    const url = URL.createObjectURL(file);
    try {
      return await loadImage(url);
    } finally {
      URL.revokeObjectURL(url);
    }
  }

  function loadImage(src) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      img.decoding = 'async';
      img.onload = () => resolve(img);
      img.onerror = () => reject(new Error('Could not read that image.'));
      img.src = src;
    });
  }

  function makeSource(bitmap) {
    const iw = bitmap.width || bitmap.naturalWidth;
    const ih = bitmap.height || bitmap.naturalHeight;
    if (!iw || !ih) throw new Error('That image looks empty.');

    const scale = Math.min(1, WORK_MAX / Math.max(iw, ih));
    const w = Math.max(1, Math.round(iw * scale));
    const h = Math.max(1, Math.round(ih * scale));

    const canvas = document.createElement('canvas');
    canvas.width = w;
    canvas.height = h;
    const c = canvas.getContext('2d');
    c.imageSmoothingQuality = 'high';
    c.drawImage(bitmap, 0, 0, w, h);
    return canvas;
  }

  /* ─────────────────────────── Camera ─────────────────────────── */

  async function startCamera() {
    if (!window.isSecureContext) {
      throw new Error(
        'Camera access needs a secure page. Open this app over <strong>https://</strong> ' +
        '(or localhost on this computer) — a plain http:// address will not work on a phone.'
      );
    }
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      throw new Error('This browser does not expose camera access. Try Safari on iOS 14.3 or newer.');
    }

    stopCamera();

    const stream = await navigator.mediaDevices.getUserMedia({
      audio: false,
      video: {
        facingMode: { ideal: 'environment' },
        width: { ideal: 1920 },
        height: { ideal: 1080 },
        frameRate: { ideal: 30, max: 60 },
      },
    });

    state.stream = stream;
    state.track = stream.getVideoTracks()[0] || null;
    els.video.srcObject = stream;
    els.video.setAttribute('playsinline', '');
    try { await els.video.play(); } catch (_) { /* autoplay attribute will retry */ }

    setupTorch();
    requestWakeLock();
  }

  function stopCamera() {
    if (state.track) {
      try {
        const p = state.track.applyConstraints({ advanced: [{ torch: false }] });
        if (p && typeof p.catch === 'function') p.catch(() => {});
      } catch (_) {}
    }
    if (state.stream) {
      state.stream.getTracks().forEach((t) => t.stop());
    }
    state.stream = null;
    state.track = null;
    state.torchOn = false;
    state.torchSupported = false;
    els.torch.hidden = true;
    els.torch.setAttribute('aria-pressed', 'false');
    els.video.srcObject = null;
    releaseWakeLock();
  }

  function setupTorch() {
    const track = state.track;
    let caps = {};
    try { caps = track && typeof track.getCapabilities === 'function' ? track.getCapabilities() : {}; } catch (_) {}
    state.torchSupported = !!(caps && caps.torch);
    els.torch.hidden = !state.torchSupported;
    els.torch.setAttribute('aria-pressed', String(state.torchOn));
  }

  async function toggleTorch() {
    if (!state.track || !state.torchSupported) return;
    const next = !state.torchOn;
    try {
      await state.track.applyConstraints({ advanced: [{ torch: next }] });
      state.torchOn = next;
      els.torch.setAttribute('aria-pressed', String(next));
    } catch (_) {
      toast('Flashlight is not available on this camera.');
    }
  }

  /* ─────────────────────────── Wake lock ─────────────────────────── */

  async function requestWakeLock() {
    if (!('wakeLock' in navigator) || state.wakeLock) return;
    try {
      state.wakeLock = await navigator.wakeLock.request('screen');
      state.wakeLock.addEventListener('release', () => { state.wakeLock = null; });
    } catch (_) { /* not supported / denied — harmless */ }
  }

  function releaseWakeLock() {
    if (state.wakeLock) {
      try { state.wakeLock.release(); } catch (_) {}
      state.wakeLock = null;
    }
  }

  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible' && state.stream) requestWakeLock();
  });

  /* ─────────────────────────── Image processing ─────────────────────────── */

  function getSourcePixels(canvas) {
    return canvas.getContext('2d', { willReadFrequently: true })
      .getImageData(0, 0, canvas.width, canvas.height);
  }

  function grayscale(canvas) {
    const { width: w, height: h } = canvas;
    const data = getSourcePixels(canvas).data;
    const gray = new Float32Array(w * h);
    for (let i = 0, p = 0; i < gray.length; i++, p += 4) {
      gray[i] = 0.299 * data[p] + 0.587 * data[p + 1] + 0.114 * data[p + 2];
    }
    return gray;
  }

  // two passes of a 3x3 box blur to calm camera noise before edge detection
  function blur(gray, w, h, passes = 1) {
    let src = gray;
    const tmp = new Float32Array(gray.length);
    for (let pass = 0; pass < passes; pass++) {
      // horizontal
      for (let y = 0; y < h; y++) {
        const row = y * w;
        for (let x = 0; x < w; x++) {
          const l = x > 0 ? src[row + x - 1] : src[row + x];
          const r = x < w - 1 ? src[row + x + 1] : src[row + x];
          tmp[row + x] = (l + src[row + x] + r) / 3;
        }
      }
      // vertical
      for (let y = 0; y < h; y++) {
        const row = y * w;
        for (let x = 0; x < w; x++) {
          const u = y > 0 ? tmp[row - w + x] : tmp[row + x];
          const d = y < h - 1 ? tmp[row + w + x] : tmp[row + x];
          src[row + x] = (u + tmp[row + x] + d) / 3;
        }
      }
    }
    return src;
  }

  /**
   * Sobel edge detection → transparent PNG-style canvas with dark ink lines.
   * `detail` 0..100 lowers the edge threshold as it rises.
   */
  function makeOutline(sourceCanvas, detail) {
    const w = sourceCanvas.width;
    const h = sourceCanvas.height;
    const gray = blur(grayscale(sourceCanvas), w, h, 2);

    const out = document.createElement('canvas');
    out.width = w;
    out.height = h;
    const octx = out.getContext('2d');
    const image = octx.createImageData(w, h);
    const d = image.data;

    const threshold = 12 + (1 - detail / 100) * 96;
    const span = 46;
    const [ir, ig, ib] = INK;

    for (let y = 1; y < h - 1; y++) {
      const row = y * w;
      for (let x = 1; x < w - 1; x++) {
        const i = row + x;
        const tl = gray[i - w - 1], tc = gray[i - w], tr = gray[i - w + 1];
        const ml = gray[i - 1], mr = gray[i + 1];
        const bl = gray[i + w - 1], bc = gray[i + w], br = gray[i + w + 1];

        const gx = (tr + 2 * mr + br) - (tl + 2 * ml + bl);
        const gy = (bl + 2 * bc + br) - (tl + 2 * tc + tr);
        const mag = Math.hypot(gx, gy) / 4; // ~0..360 for hard edges

        let a = clamp((mag - threshold) / span, 0, 1);
        if (a > 0) a = Math.pow(a, 0.85);

        const p = i * 4;
        d[p] = ir;
        d[p + 1] = ig;
        d[p + 2] = ib;
        d[p + 3] = Math.round(a * 255);
      }
    }

    octx.putImageData(image, 0, 0);
    return out;
  }

  /** Desaturated photo with an adjustable contrast curve. */
  function makeGrayscale(sourceCanvas, contrast) {
    const { width: w, height: h } = sourceCanvas;
    const src = getSourcePixels(sourceCanvas).data;

    const out = document.createElement('canvas');
    out.width = w;
    out.height = h;
    const octx = out.getContext('2d');
    const image = octx.createImageData(w, h);
    const d = image.data;

    const c = 0.85 + (contrast / 100) * 0.95;

    for (let p = 0; p < src.length; p += 4) {
      const lum = 0.299 * src[p] + 0.587 * src[p + 1] + 0.114 * src[p + 2];
      const value = clamp((lum - 128) * c + 128, 0, 255);
      d[p] = value;
      d[p + 1] = value;
      d[p + 2] = value;
      d[p + 3] = 255;
    }

    octx.putImageData(image, 0, 0);
    return out;
  }

  function buildProcessed(force = false) {
    if (!state.source) return;
    const key = state.mode === 'color' ? 'color' : `${state.mode}:${state.detail}`;
    if (!force && key === state.processedKey) return;

    if (state.mode === 'color') {
      state.processed = state.source;
    } else if (state.mode === 'grayscale') {
      state.processed = makeGrayscale(state.source, state.detail);
    } else {
      state.processed = makeOutline(state.source, state.detail);
    }
    state.processedKey = key;
    render();
  }

  /* ─────────────────────────── Rendering ─────────────────────────── */

  function viewport() {
    return { w: window.innerWidth, h: window.innerHeight };
  }

  function fitScale() {
    if (!state.processed) return 1;
    const { w: vw, h: vh } = viewport();
    const p = state.processed;
    return Math.min((vw * 0.86) / p.width, (vh * 0.55) / p.height);
  }

  function resizeCanvas() {
    const { w, h } = viewport();
    const cw = Math.round(w * state.dpr);
    const ch = Math.round(h * state.dpr);
    if (els.overlay.width !== cw || els.overlay.height !== ch) {
      els.overlay.width = cw;
      els.overlay.height = ch;
    }
  }

  function render() {
    resizeCanvas();
    const { w: vw, h: vh } = viewport();
    ctx.setTransform(state.dpr, 0, 0, state.dpr, 0, 0);
    ctx.clearRect(0, 0, vw, vh);

    const p = state.processed;
    if (!p) return;

    const t = state.transform;
    const s = fitScale() * t.scale;
    const w = p.width * s;
    const h = p.height * s;
    const cx = vw / 2 + t.x;
    const cy = vh * 0.46 + t.y;

    ctx.save();
    ctx.globalAlpha = state.opacity;
    ctx.translate(cx, cy);
    ctx.rotate(t.rotation);
    ctx.scale(t.flip, 1);
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(p, -w / 2, -h / 2, w, h);

    if (!state.locked && performance.now() < state.frameVisibleUntil) {
      ctx.globalAlpha = 0.55;
      ctx.strokeStyle = '#f5b64e';
      ctx.lineWidth = 1.25 / Math.max(0.4, t.scale);
      ctx.setLineDash([9 / Math.max(0.4, t.scale), 7 / Math.max(0.4, t.scale)]);
      ctx.strokeRect(-w / 2, -h / 2, w, h);
    }
    ctx.restore();
  }

  function showFrameBriefly() {
    state.frameVisibleUntil = performance.now() + 1100;
    render();
    setTimeout(() => render(), 1150);
  }

  function resetTransform(announce = false) {
    state.transform = { x: 0, y: 0, scale: 1, rotation: 0, flip: 1 };
    render();
    if (announce) toast('Reset to centre');
  }

  /* ─────────────────────────── Gestures ─────────────────────────── */

  const pointers = new Map();
  let gesture = null;

  function beginGesture() {
    const pts = Array.from(pointers.values());
    const t = state.transform;
    if (pts.length === 0) {
      gesture = null;
    } else if (pts.length === 1) {
      gesture = {
        type: 'pan',
        start: { x: pts[0].x, y: pts[0].y },
        tx: t.x,
        ty: t.y,
      };
    } else {
      const a = pts[0];
      const b = pts[1];
      gesture = {
        type: 'pinch',
        startDist: Math.max(1, dist(a, b)),
        startAngle: angle(a, b),
        startMid: mid(a, b),
        scale: t.scale,
        rotation: t.rotation,
        tx: t.x,
        ty: t.y,
      };
    }
  }

  function applyGesture() {
    const t = state.transform;
    const pts = Array.from(pointers.values());
    if (!gesture || pts.length === 0) return;

    if (gesture.type === 'pan' && pts.length === 1) {
      t.x = gesture.tx + (pts[0].x - gesture.start.x);
      t.y = gesture.ty + (pts[0].y - gesture.start.y);
    } else if (pts.length >= 2) {
      if (gesture.type !== 'pinch') beginGesture();
      const a = pts[0];
      const b = pts[1];
      const d = Math.max(1, dist(a, b));
      const m = mid(a, b);
      t.scale = clamp(gesture.scale * (d / gesture.startDist), 0.12, 10);
      t.rotation = gesture.rotation + (angle(a, b) - gesture.startAngle);
      t.x = gesture.tx + (m.x - gesture.startMid.x);
      t.y = gesture.ty + (m.y - gesture.startMid.y);
    }
    state.frameVisibleUntil = performance.now() + 900;
    render();
  }

  function onPointerDown(e) {
    if (state.locked) return;
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    e.preventDefault();
    els.overlay.setPointerCapture(e.pointerId);
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    beginGesture();
    state.frameVisibleUntil = performance.now() + 900;
    render();
  }

  function onPointerMove(e) {
    if (!pointers.has(e.pointerId)) return;
    e.preventDefault();
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    applyGesture();
  }

  function onPointerUp(e) {
    if (!pointers.has(e.pointerId)) return;
    pointers.delete(e.pointerId);
    try { els.overlay.releasePointerCapture(e.pointerId); } catch (_) {}
    if (pointers.size > 0) beginGesture();
    else { gesture = null; render(); }
  }

  els.overlay.addEventListener('pointerdown', onPointerDown);
  els.overlay.addEventListener('pointermove', onPointerMove);
  els.overlay.addEventListener('pointerup', onPointerUp);
  els.overlay.addEventListener('pointercancel', onPointerUp);
  els.overlay.addEventListener('contextmenu', (e) => e.preventDefault());

  // Desktop wheel zoom
  els.overlay.addEventListener('wheel', (e) => {
    if (state.locked) return;
    e.preventDefault();
    const factor = Math.exp(-e.deltaY * 0.0016);
    state.transform.scale = clamp(state.transform.scale * factor, 0.12, 10);
    state.frameVisibleUntil = performance.now() + 900;
    render();
  }, { passive: false });

  // Keyboard nudges for desktop
  window.addEventListener('keydown', (e) => {
    if (els.hud.hidden) return;
    const t = state.transform;
    const step = e.shiftKey ? 20 : 4;
    const map = {
      ArrowLeft: () => { t.x -= step; },
      ArrowRight: () => { t.x += step; },
      ArrowUp: () => { t.y -= step; },
      ArrowDown: () => { t.y += step; },
      '=': () => { t.scale = clamp(t.scale * 1.06, 0.12, 10); },
      '-': () => { t.scale = clamp(t.scale / 1.06, 0.12, 10); },
    };
    if (map[e.key]) {
      e.preventDefault();
      map[e.key]();
      state.frameVisibleUntil = performance.now() + 900;
      render();
    } else if (e.key.toLowerCase() === 'r') {
      t.rotation += Math.PI / 2;
      render();
    } else if (e.key.toLowerCase() === 'f') {
      t.flip *= -1;
      render();
    } else if (e.key.toLowerCase() === 'l') {
      setLocked(!state.locked);
    }
  });

  /* ─────────────────────────── Mode / controls ─────────────────────────── */

  function setMode(mode) {
    state.mode = mode;
    els.modeBtns.forEach((b) => {
      const active = b.dataset.mode === mode;
      b.classList.toggle('active', active);
      b.setAttribute('aria-checked', String(active));
    });
    const showsDetail = mode !== 'color';
    els.detailRow.hidden = !showsDetail;
    els.detailLabel.textContent = mode === 'grayscale' ? 'Contrast' : 'Detail';
    els.detail.setAttribute('aria-label', els.detailLabel.textContent);
    buildProcessed();
    showFrameBriefly();
  }

  function setLocked(locked) {
    state.locked = locked;
    els.lock.setAttribute('aria-pressed', String(locked));
    $('span', els.lock).textContent = locked ? 'Unlock' : 'Lock';
    els.lockState.hidden = !locked;
    if (locked) {
      pointers.clear();
      gesture = null;
      toast('Image locked — slide your paper underneath', 2000);
    } else {
      toast('Image unlocked — drag to align', 1800);
    }
    render();
  }

  function setUiHidden(hidden) {
    state.uiHidden = hidden;
    els.body.classList.toggle('ui-hidden', hidden);
    els.reveal.hidden = !hidden;
    if (!hidden) {
      els.hint.classList.add('fade');
      render();
    }
  }

  els.modeBtns.forEach((btn) => {
    btn.addEventListener('click', () => setMode(btn.dataset.mode));
  });

  els.opacity.addEventListener('input', () => {
    state.opacity = Number(els.opacity.value) / 100;
    els.opacityOut.textContent = `${els.opacity.value}%`;
    render();
  });

  els.detail.addEventListener('input', () => {
    state.detail = Number(els.detail.value);
    els.detailOut.textContent = String(state.detail);
    clearTimeout(state.detailTimer);
    state.detailTimer = setTimeout(() => buildProcessed(), 130);
    state.frameVisibleUntil = performance.now() + 900;
    render();
  });

  els.reset.addEventListener('click', () => resetTransform(true));
  els.flip.addEventListener('click', () => {
    state.transform.flip *= -1;
    showFrameBriefly();
  });
  els.lock.addEventListener('click', () => setLocked(!state.locked));
  els.collapse.addEventListener('click', () => setUiHidden(true));
  els.reveal.addEventListener('click', () => setUiHidden(false));
  els.torch.addEventListener('click', toggleTorch);
  els.close.addEventListener('click', () => closeImage());

  els.openPaint.addEventListener('click', () => showScreen('paint'));
  els.openAR.addEventListener('click', () => showScreen('ar'));
  els.paintBack.addEventListener('click', () => showScreen('home'));
  els.arBack.addEventListener('click', () => closeImage('home'));

  /* ─────────────────────────── Session flow ─────────────────────────── */

  async function openImage(bitmap, origin = 'ar') {
    state.returnScreen = origin === 'paint' ? 'paint' : 'ar';
    hideError();
    try {
      state.source = makeSource(bitmap);
    } catch (err) {
      showError(err.message || 'Could not read that image.');
      return;
    }

    resetTransform();
    state.processedKey = '';
    buildProcessed(true);

    try {
      await startCamera();
    } catch (err) {
      stopCamera();
      // Keep the decoded source so “Try camera again” can resume without re-picking.
      showError(cameraHelp(err));
      return;
    }

    showScreen('trace');
    els.body.classList.remove('booting');
    setUiHidden(false);
    requestAnimationFrame(() => { render(); });

    els.hint.classList.remove('fade');
    setTimeout(() => els.hint.classList.add('fade'), 4200);
    if (isIOS() && !isStandalone()) {
      setTimeout(() => toast('Tip: Share → Add to Home Screen for a full-screen tracing view', 3600), 2600);
    }
  }

  function cameraHelp(err) {
    const name = err && err.name ? err.name : '';
    let text = (err && err.message) || 'The camera could not be started.';
    if (name === 'NotAllowedError' || name === 'SecurityError') {
      text = isIOS()
        ? 'Camera permission was blocked. Open <strong>Settings → Safari → Camera</strong> and allow access, then reload this page.'
        : 'Camera permission was blocked. Allow camera access in your browser’s site settings, then reload.';
    } else if (name === 'NotFoundError' || name === 'OverconstrainedError') {
      text = 'No usable camera was found on this device.';
    } else if (name === 'NotReadableError') {
      text = 'The camera is busy in another app. Close other camera apps and try again.';
    }
    return text +
      '<br><button class="btn ghost" style="margin-top:10px;height:42px" id="retryCamera" type="button">Try camera again</button>';
  }

  function closeImage(destination) {
    const target = destination || state.returnScreen || 'ar';
    stopCamera();
    pointers.clear();
    gesture = null;
    state.source = null;
    state.processed = null;
    state.processedKey = '';
    state.locked = false;
    els.lock.setAttribute('aria-pressed', 'false');
    els.lockState.hidden = true;
    $('span', els.lock).textContent = 'Lock';
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, els.overlay.width, els.overlay.height);
    state.returnScreen = 'ar';
    showScreen(target);
    els.body.classList.remove('booting');
    setUiHidden(false);
    els.file.value = '';
    resetTransform();
    hideError();
    window.scrollTo(0, 0);
  }

  async function handleFile(file) {
    if (!file) return;
    els.body.classList.add('booting');
    hideError();
    let bitmap;
    try {
      bitmap = await decodeFile(file);
    } catch (err) {
      els.body.classList.remove('booting');
      showError('That file could not be opened. Try a JPG, PNG or HEIC photo.');
      return;
    }
    await openImage(bitmap);
  }

  els.file.addEventListener('change', (e) => handleFile(e.target.files && e.target.files[0]));

  els.sample.addEventListener('click', async () => {
    els.sample.disabled = true;
    try {
      const bitmap = await loadImage(sampleSvgDataUrl());
      await openImage(bitmap);
    } catch (_) {
      showError('Could not load the sample. Try choosing a photo instead.');
    } finally {
      els.sample.disabled = false;
    }
  });

  // Retry button inside the error message
  els.setupError.addEventListener('click', async (e) => {
    if (e.target && e.target.id === 'retryCamera') {
      if (!state.source) {
        // source was cleared on failure — ask for the photo again
        hideError();
        els.file.click();
        return;
      }
      hideError();
      try {
        await startCamera();
        showScreen('trace');
        render();
      } catch (err) {
        showError(cameraHelp(err));
      }
    }
  });

  /* ─────────────────────────── Sample artwork ─────────────────────────── */

  function sampleSvgDataUrl() {
    const svg = `
<svg xmlns="http://www.w3.org/2000/svg" width="900" height="1000" viewBox="0 0 900 1000">
  <rect width="900" height="1000" fill="#ffffff"/>
  <g fill="none" stroke="#1b1b1b" stroke-width="5" stroke-linecap="round" stroke-linejoin="round">
    <path d="M450 880V470"/>
    <path d="M450 640c-95-8-158-70-168-158 92-4 160 54 168 148"/>
    <path d="M450 760c86-8 143-63 152-143-83-4-145 49-152 134"/>
    <path d="M450 560c-70-6-116-52-124-116 68-3 118 40 124 109"/>
    <g transform="translate(450 385)">
      <ellipse cx="0" cy="-118" rx="52" ry="96"/>
      <ellipse cx="112" cy="-37" rx="52" ry="96" transform="rotate(72 112 -37)"/>
      <ellipse cx="69" cy="95" rx="52" ry="96" transform="rotate(144 69 95)"/>
      <ellipse cx="-69" cy="95" rx="52" ry="96" transform="rotate(216 -69 95)"/>
      <ellipse cx="-112" cy="-37" rx="52" ry="96" transform="rotate(288 -112 -37)"/>
      <circle cx="0" cy="0" r="44"/>
    </g>
  </g>
  <g fill="#f7d98f" stroke="#1b1b1b" stroke-width="3.5">
    <circle cx="450" cy="385" r="30"/>
  </g>
</svg>`;
    return 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
  }

  /* ─────────────────────────── Boot ─────────────────────────── */

  function init() {
    els.body.classList.remove('booting');
    showScreen('home');

    if (window.DoodlePaint) {
      window.DoodlePaint.setup({ onUseInAR: (canvas, origin) => openImage(canvas, origin) });
    }

    if (!window.isSecureContext) {
      showError(
        'This page is not running in a secure context, so the camera is unavailable. ' +
        'Open it over <strong>https://</strong> (or on localhost from this computer).'
      );
    }

    window.addEventListener('resize', () => { state.dpr = Math.min(window.devicePixelRatio || 1, 2.5); render(); });
    window.addEventListener('orientationchange', () => setTimeout(render, 250));
    if (window.ResizeObserver) {
      new ResizeObserver(() => render()).observe(document.documentElement);
    }

    // Keep pinch gestures inside the canvas on iOS.
    document.addEventListener('gesturestart', (e) => e.preventDefault());

    if ('serviceWorker' in navigator) {
      window.addEventListener('load', () => {
        navigator.serviceWorker.register('./sw.js').catch(() => {});
      });
    }
  }

  // Expose a tiny debug handle (useful for smoke tests, harmless in prod)
  window.__traceLayer = { state, buildProcessed, render, setMode };

  init();
})();
