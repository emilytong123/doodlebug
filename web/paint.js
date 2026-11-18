/* DoodleBug — on-device paint-by-numbers mapping for the web (no build step). */
(() => {
  'use strict';

  const $ = (sel, root = document) => root.querySelector(sel);
  const WORK_MAX = 320;
  const DPI = 150;
  const MAX_SIDE = 6000;
  const INK = [23, 24, 28];
  const GOLD = 'rgba(245, 182, 78, 0.62)';

  const state = {
    source: null,
    result: null,
    timer: 0,
    onUseInAR: null,
    page: 0,
  };

  let els = {};

  /* ─────────────────────────── Setup ─────────────────────────── */

  function setup(handlers) {
    state.onUseInAR = handlers.onUseInAR;
    els = {
      file: $('#paintFile'),
      preview: $('#paintPreview'),
      status: $('#paintStatus'),
      palette: $('#paintPalette'),
      error: $('#paintError'),
      width: $('#paintWidth'),
      height: $('#paintHeight'),
      unit: $('#paintUnit'),
      style: $('#paintStyle'),
      colors: $('#paintColors'),
      columns: $('#paintColumns'),
      rows: $('#paintRows'),
      smoothing: $('#paintSmoothing'),
      ignoreBg: $('#paintIgnoreBg'),
      gridLines: $('#paintGridLines'),
      fills: $('#paintFills'),
      numbers: $('#paintNumbers'),
      gridRow: $('#paintGridRow'),
      pageGrid: $('#paintPageGrid'),
      pagePalette: $('#paintPagePalette'),
      pageLabel: $('#paintPageLabel'),
      prevPage: $('#paintPrevPage'),
      nextPage: $('#paintNextPage'),
      fullscreen: $('#paintFullscreenBtn'),
      fullscreenPanel: $('#paintFullscreen'),
      fullscreenCanvas: $('#paintFullscreenCanvas'),
      fullscreenClose: $('#paintFullscreenClose'),
      help: $('#paintHelpBtn'),
      helpPanel: $('#paintHelp'),
      helpClose: $('#paintHelpClose'),
      useAr: $('#paintUseArBtn'),
      save: $('#paintSaveBtn'),
      saveAr: $('#paintSaveArBtn'),
    };

    els.file.addEventListener('change', (e) => {
      const file = e.target.files && e.target.files[0];
      if (file) loadFile(file);
    });
    const controls = [
      els.width, els.height, els.unit, els.style, els.colors,
      els.columns, els.rows, els.smoothing, els.ignoreBg,
      els.gridLines, els.fills, els.numbers,
    ];
    controls.forEach((control) => {
      control.addEventListener('input', schedule);
      control.addEventListener('change', schedule);
    });
    els.style.addEventListener('change', () => {
      els.gridRow.hidden = els.style.value !== 'grid';
    });

    // Number fields should never keep a mobile keyboard open unless the field
    // itself was tapped.
    const numberInputs = [els.width, els.height, els.columns, els.rows];
    numberInputs.forEach((input) => {
      input.addEventListener('keydown', (e) => {
        if (e.key === 'Enter') input.blur();
      });
    });
    document.addEventListener('pointerdown', (e) => {
      if (e.target.closest('.paint-row input[type="number"]')) return;
      numberInputs.forEach((input) => input.blur());
    });

    els.prevPage.addEventListener('click', () => setPage(0));
    els.nextPage.addEventListener('click', () => setPage(1));
    els.fullscreen.addEventListener('click', showFullscreen);
    els.fullscreenClose.addEventListener('click', hideFullscreen);
    els.help.addEventListener('click', () => els.helpPanel.classList.remove('hidden'));
    els.helpClose.addEventListener('click', () => els.helpPanel.classList.add('hidden'));
    els.helpPanel.addEventListener('click', (e) => {
      if (e.target === els.helpPanel) els.helpPanel.classList.add('hidden');
    });

    els.save.addEventListener('click', () => download(state.result && state.result.worksheet, 'doodlebug-paint-by-numbers.png'));
    els.saveAr.addEventListener('click', () => download(state.result && state.result.arOverlay, 'doodlebug-ar-overlay.png'));
    els.useAr.addEventListener('click', () => {
      if (state.result && state.onUseInAR) state.onUseInAR(state.result.arOverlay, 'paint');
    });

    window.addEventListener('resize', () => {
      drawPreview();
      drawFullscreen();
    });
    setPage(0);
  }

  /* ─────────────────────────── Pages & demo ─────────────────────────── */

  function setPage(next) {
    state.page = next === 1 ? 1 : 0;
    els.pageGrid.classList.toggle('hidden', state.page !== 0);
    els.pagePalette.classList.toggle('hidden', state.page !== 1);
    els.pageLabel.textContent = state.page === 0 ? 'Palette' : 'Canvas map';
    els.prevPage.disabled = state.page === 0;
    els.nextPage.disabled = state.page === 1;
    if (state.page === 0) requestAnimationFrame(drawPreview);
  }

  function showFullscreen() {
    if (!state.result) return;
    els.fullscreenPanel.classList.remove('hidden');
    requestAnimationFrame(drawFullscreen);
  }

  function hideFullscreen() {
    els.fullscreenPanel.classList.add('hidden');
  }

  function drawFullscreen() {
    if (!state.result || els.fullscreenPanel.classList.contains('hidden')) return;
    const canvas = els.fullscreenCanvas;
    const rect = canvas.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.max(1, Math.round(rect.width * dpr));
    canvas.height = Math.max(1, Math.round(rect.height * dpr));
    const ctx = canvas.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.fillStyle = '#fff';
    ctx.fillRect(0, 0, rect.width, rect.height);
    const sheet = state.result.worksheet;
    const scale = Math.min((rect.width - 20) / sheet.width, (rect.height - 20) / sheet.height);
    const width = sheet.width * scale, height = sheet.height * scale;
    ctx.drawImage(sheet, (rect.width - width) / 2, (rect.height - height) / 2, width, height);
  }

  /* ─────────────────────────── Image loading ─────────────────────────── */

  async function decodeImage(file) {
    if ('createImageBitmap' in window) {
      try {
        return await createImageBitmap(file, { imageOrientation: 'from-image' });
      } catch (_) { /* fall through */ }
    }
    const url = URL.createObjectURL(file);
    try {
      return await new Promise((resolve, reject) => {
        const img = new Image();
        img.onload = () => resolve(img);
        img.onerror = () => reject(new Error('Could not read that image.'));
        img.src = url;
      });
    } finally {
      URL.revokeObjectURL(url);
    }
  }

  function sourceFromBitmap(bitmap) {
    const iw = bitmap.width || bitmap.naturalWidth;
    const ih = bitmap.height || bitmap.naturalHeight;
    const scale = Math.min(1, WORK_MAX / Math.max(iw, ih));
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(iw * scale));
    canvas.height = Math.max(1, Math.round(ih * scale));
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#fff';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    return canvas;
  }

  async function loadFile(file) {
    hideError();
    try {
      const bitmap = await decodeImage(file);
      state.source = sourceFromBitmap(bitmap);
      schedule();
    } catch (_) {
      showError('That file could not be opened. Try a JPG, PNG or HEIC image.');
    }
  }

  function readOptions() {
    const number = (input, fallback) => {
      const value = Number(input.value);
      return Number.isFinite(value) ? value : fallback;
    };
    return {
      width: Math.max(1, number(els.width, 30)),
      height: Math.max(1, number(els.height, 40)),
      unit: els.unit.value,
      style: els.style.value,
      colorCount: Math.min(16, Math.max(2, Math.round(number(els.colors, 8)))),
      columns: Math.max(0, Math.round(number(els.columns, 25))),
      rows: Math.max(0, Math.round(number(els.rows, 25))),
      smoothing: Math.min(3, Math.max(0, Math.round(number(els.smoothing, 1)))),
      ignoreBg: els.ignoreBg.checked,
      gridLines: els.gridLines.checked,
      fills: els.fills.checked,
      numbers: els.numbers.checked,
      legend: true,
    };
  }

  function schedule() {
    if (!state.source) return;
    clearTimeout(state.timer);
    state.timer = setTimeout(() => {
      try {
        state.result = build(state.source, readOptions());
        hideError();
        renderPalette(state.result.palette);
        const { grid, canvas } = state.result;
        els.status.textContent =
          `${grid.columns} × ${grid.rows} grid · ${state.result.palette.length} colors · ` +
          `${Math.round(canvas.width)} × ${Math.round(canvas.height)} px`;
        [els.save, els.saveAr, els.useAr, els.fullscreen].forEach((button) => { if (button) button.disabled = false; });
        drawPreview();
        drawFullscreen();
      } catch (err) {
        showError(err.message || 'We could not build a map from that image.');
      }
    }, 220);
  }

  /* ─────────────────────────── Colour science ─────────────────────────── */

  function linear(value) {
    const v = value / 255;
    return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
  }

  function rgbToLab(r, g, b) {
    const rr = linear(r), gg = linear(g), bb = linear(b);
    const fx = (0.4124 * rr + 0.3576 * gg + 0.1805 * bb) / 0.95047;
    const fy = 0.2126 * rr + 0.7152 * gg + 0.0722 * bb;
    const fz = (0.0193 * rr + 0.1192 * gg + 0.9505 * bb) / 1.08883;
    const f = (t) => (t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116);
    const x = f(fx), y = f(fy), z = f(fz);
    return [116 * y - 16, 500 * (x - y), 200 * (y - z)];
  }

  function delta(a, b) {
    return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
  }

  function nearest(lab, centres) {
    let best = 0;
    let bestDistance = Infinity;
    for (let i = 0; i < centres.length; i++) {
      const d = delta(lab, centres[i]);
      if (d < bestDistance) { bestDistance = d; best = i; }
    }
    return best;
  }

  function seedCentres(samples, count) {
    if (!samples.length) return [];
    const centres = [samples[0]];
    while (centres.length < Math.min(count, samples.length)) {
      let best = centres[0];
      let bestDistance = -1;
      for (const sample of samples) {
        let distance = Infinity;
        for (const centre of centres) distance = Math.min(distance, delta(sample, centre));
        if (distance > bestDistance) { bestDistance = distance; best = sample; }
      }
      centres.push(best);
    }
    return centres;
  }

  function isNearWhite(r, g, b) {
    const min = Math.min(r, g, b);
    const max = Math.max(r, g, b);
    return min > 236 && max - min < 20;
  }

  function hexOf(r, g, b) {
    return '#' + [r, g, b].map((v) => Math.round(v).toString(16).padStart(2, '0')).join('').toUpperCase();
  }

  function contrastFor(colour) {
    const lum = (0.299 * colour.red + 0.587 * colour.green + 0.114 * colour.blue) / 255;
    return lum > 0.58 ? '#17181c' : '#fff';
  }

  /* ─────────────────────────── Analysis ─────────────────────────── */

  function extractPalette(source, options) {
    const w = source.width, h = source.height;
    const data = source.getContext('2d', { willReadFrequently: true })
      .getImageData(0, 0, w, h).data;
    const n = w * h;
    const labs = new Float64Array(n * 3);
    const samples = [];
    const stride = Math.max(1, Math.floor(n / 6000));

    for (let i = 0; i < n; i++) {
      const p = i * 4;
      const lab = rgbToLab(data[p], data[p + 1], data[p + 2]);
      labs[i * 3] = lab[0];
      labs[i * 3 + 1] = lab[1];
      labs[i * 3 + 2] = lab[2];
      if (i % stride === 0) samples.push(lab);
    }

    let centres = seedCentres(samples, options.colorCount);
    const assignment = new Int32Array(n);
    const avg = (cluster) => [
      cluster.sl / cluster.count,
      cluster.sa / cluster.count,
      cluster.sb / cluster.count,
    ];

    for (let iter = 0; iter < 12; iter++) {
      const clusters = centres.map(() => ({ count: 0, sl: 0, sa: 0, sb: 0 }));
      for (let i = 0; i < n; i++) {
        const lab = [labs[i * 3], labs[i * 3 + 1], labs[i * 3 + 2]];
        const index = nearest(lab, centres);
        assignment[i] = index;
        const c = clusters[index];
        c.count++; c.sl += lab[0]; c.sa += lab[1]; c.sb += lab[2];
      }
      centres = clusters.map((c, i) => (c.count ? avg(c) : centres[i]));
    }

    const final = centres.map(() => ({ count: 0, sl: 0, sa: 0, sb: 0, sr: 0, sg: 0, sbv: 0 }));
    for (let i = 0; i < n; i++) {
      const lab = [labs[i * 3], labs[i * 3 + 1], labs[i * 3 + 2]];
      const index = nearest(lab, centres);
      const c = final[index];
      const p = i * 4;
      c.count++; c.sl += lab[0]; c.sa += lab[1]; c.sb += lab[2];
      c.sr += data[p]; c.sg += data[p + 1]; c.sbv += data[p + 2];
    }

    const merged = [];
    for (const c of final) {
      if (c.count < Math.max(1, Math.floor(n / 400))) continue;
      const lab = avg(c);
      const existing = merged.find((m) => delta(m.lab, lab) < 9);
      if (existing) {
        const total = existing.count + c.count;
        existing.lab = existing.lab.map((v, i) => (v * existing.count + lab[i] * c.count) / total);
        existing.red = (existing.red * existing.count + c.sr) / total;
        existing.green = (existing.green * existing.count + c.sg) / total;
        existing.blue = (existing.blue * existing.count + c.sbv) / total;
        existing.count = total;
      } else {
        merged.push({
          lab,
          count: c.count,
          red: c.sr / c.count,
          green: c.sg / c.count,
          blue: c.sbv / c.count,
        });
      }
    }

    const order = merged.map((_, i) => i).sort((a, b) => merged[b].count - merged[a].count);
    const mapping = new Map();
    const palette = order.map((oldIndex, newIndex) => {
      mapping.set(oldIndex, newIndex);
      const c = merged[oldIndex];
      const red = Math.round(c.red), green = Math.round(c.green), blue = Math.round(c.blue);
      return {
        number: newIndex + 1,
        red, green, blue,
        hex: hexOf(red, green, blue),
        rgb: `${red}, ${green}, ${blue}`,
        coverage: c.count / n,
      };
    });

    if (!palette.length) throw new Error('We could not find enough distinct colors in that image.');

    const mergedCentres = merged.map((c) => c.lab);
    const labels = new Int16Array(n);
    for (let i = 0; i < n; i++) {
      const p = i * 4;
      if (options.ignoreBg && isNearWhite(data[p], data[p + 1], data[p + 2])) {
        labels[i] = -1;
      } else {
        const lab = [labs[i * 3], labs[i * 3 + 1], labs[i * 3 + 2]];
        labels[i] = mapping.get(nearest(lab, mergedCentres)) ?? -1;
      }
    }

    return { palette, labels: smoothLabels(labels, w, h, options.smoothing) };
  }

  function smoothLabels(labels, w, h, passes) {
    let current = labels;
    for (let pass = 0; pass < passes; pass++) {
      const next = new Int16Array(current);
      for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
          const counts = new Int32Array(18);
          for (let dy = -1; dy <= 1; dy++) {
            for (let dx = -1; dx <= 1; dx++) {
              const nx = x + dx, ny = y + dy;
              if (nx < 0 || nx >= w || ny < 0 || ny >= h) continue;
              const value = current[ny * w + nx];
              counts[value + 1] += (dx === 0 && dy === 0) ? 2 : 1;
            }
          }
          let best = current[y * w + x], bestCount = -1;
          for (let i = 0; i < counts.length; i++) {
            if (counts[i] > bestCount) { bestCount = counts[i]; best = i - 1; }
          }
          next[y * w + x] = best;
        }
      }
      current = next;
    }
    return current;
  }

  function boundaryCentres(labels, w, h, vertical) {
    const length = vertical ? w : h;
    const other = vertical ? h : w;
    const scores = new Float64Array(length);
    for (let b = 0; b < other; b++) {
      for (let a = 1; a < length; a++) {
        const first = vertical ? b * w + a : a * w + b;
        const second = vertical ? b * w + a - 1 : (a - 1) * w + b;
        if (labels[first] !== labels[second]) scores[a]++;
      }
    }
    const peak = Math.max(...scores);
    if (!peak) return [];
    const threshold = Math.max(2, peak * 0.18);
    const centres = [];
    let run = [];
    const flush = () => {
      if (!run.length) return;
      const total = run.reduce((sum, item) => sum + item.weight, 0);
      const centre = Math.round(run.reduce((sum, item) => sum + item.index * item.weight, 0) / total);
      if (centre > 2 && centre < length - 2 && (!centres.length || centre - centres[centres.length - 1] > 3)) {
        centres.push(centre);
      }
      run = [];
    };
    for (let i = 1; i < length; i++) {
      if (scores[i] >= threshold) run.push({ index: i, weight: scores[i] });
      else flush();
    }
    flush();
    return centres;
  }

  function evenlySpaced(limit, count) {
    const result = [];
    for (let i = 0; i <= count; i++) result.push(Math.round(limit * i / count));
    return result;
  }

  function uniqued(values) {
    return Array.from(new Set(values)).sort((a, b) => a - b);
  }

  function makeGrid(labels, w, h, options) {
    let xEdges, yEdges;
    if (options.style === 'grid') {
      const vertical = boundaryCentres(labels, w, h, true);
      const horizontal = boundaryCentres(labels, w, h, false);
      const columns = options.columns > 0 ? options.columns : (vertical.length >= 2 ? vertical.length + 1 : 12);
      const rows = options.rows > 0 ? options.rows : (horizontal.length >= 2 ? horizontal.length + 1 : 12);
      xEdges = options.columns > 0 ? evenlySpaced(w, columns) : uniqued([0, ...vertical, w]);
      yEdges = options.rows > 0 ? evenlySpaced(h, rows) : uniqued([0, ...horizontal, h]);
    } else {
      xEdges = evenlySpaced(w, Math.max(1, Math.floor(w / 16)));
      yEdges = evenlySpaced(h, Math.max(1, Math.floor(h / 16)));
    }
    return { columns: Math.max(1, xEdges.length - 1), rows: Math.max(1, yEdges.length - 1), xEdges, yEdges };
  }

  function cellLabels(labels, w, h, grid) {
    const cells = [];
    for (let cy = 0; cy < grid.yEdges.length - 1; cy++) {
      const row = [];
      for (let cx = 0; cx < grid.xEdges.length - 1; cx++) {
        const counts = new Int32Array(18);
        for (let y = grid.yEdges[cy]; y < grid.yEdges[cy + 1]; y++) {
          for (let x = grid.xEdges[cx]; x < grid.xEdges[cx + 1]; x++) {
            if (x < 0 || x >= w || y < 0 || y >= h) continue;
            counts[labels[y * w + x] + 1]++;
          }
        }
        let best = -1, bestCount = -1;
        for (let i = 0; i < counts.length; i++) {
          if (counts[i] > bestCount) { bestCount = counts[i]; best = i - 1; }
        }
        row.push(best);
      }
      cells.push(row);
    }
    return cells;
  }

  /* ─────────────────────────── Rendering ─────────────────────────── */

  function build(source, options) {
    const paletteData = extractPalette(source, options);
    const labels = paletteData.labels;
    const w = source.width, h = source.height;
    const grid = makeGrid(labels, w, h, options);
    const canvas = outputSize(options);
    const destination = fittedRect(w, h, canvas);
    const outline = options.style === 'freeform' ? sourceOutline(source) : null;
    const worksheet = renderWorksheet(canvas, destination, labels, w, h, grid, paletteData.palette, outline, options);
    const arOverlay = renderOverlay(canvas, destination, labels, w, h, grid, paletteData.palette, outline, options);
    return { worksheet, arOverlay, palette: paletteData.palette, grid, canvas };
  }

  function outputSize(options) {
    const perUnit = options.unit === 'cm' ? 72 / 2.54 : 72;
    let width = options.width * perUnit * DPI / 72;
    let height = options.height * perUnit * DPI / 72;
    const longest = Math.max(width, height);
    if (longest > MAX_SIDE) {
      const scale = MAX_SIDE / longest;
      width *= scale; height *= scale;
    }
    return { width: Math.max(1, Math.round(width)), height: Math.max(1, Math.round(height)) };
  }

  function fittedRect(sw, sh, canvas) {
    const scale = Math.min(canvas.width / sw, canvas.height / sh);
    const width = sw * scale, height = sh * scale;
    return { x: (canvas.width - width) / 2, y: (canvas.height - height) / 2, width, height };
  }

  function newCanvas(width, height, opaque) {
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(width));
    canvas.height = Math.max(1, Math.round(height));
    const ctx = canvas.getContext('2d', { alpha: !opaque });
    if (opaque) {
      ctx.fillStyle = '#fff';
      ctx.fillRect(0, 0, canvas.width, canvas.height);
    }
    return canvas;
  }

  function renderWorksheet(canvasSize, destination, labels, w, h, grid, palette, outline, options) {
    const margin = 46;
    const legendHeight = options.legend ? legendAreaHeight(palette.length) : 0;
    const sheet = newCanvas(canvasSize.width + margin * 2, canvasSize.height + margin * 2 + legendHeight, true);
    const ctx = sheet.getContext('2d');
    const rect = {
      x: margin + destination.x, y: margin + destination.y,
      width: destination.width, height: destination.height,
    };

    ctx.fillStyle = '#17181c';
    ctx.font = 'bold 15px -apple-system, BlinkMacSystemFont, sans-serif';
    ctx.fillText('DoodleBug · Paint by Numbers', margin, 27);
    ctx.font = '11px -apple-system, BlinkMacSystemFont, sans-serif';
    ctx.fillStyle = '#555';
    ctx.fillText(`${formatNumber(options.width)} ${options.unit} × ${formatNumber(options.height)} ${options.unit}`, margin, 43);

    ctx.fillStyle = '#fff';
    ctx.fillRect(rect.x, rect.y, rect.width, rect.height);
    ctx.strokeStyle = '#ddd';
    ctx.lineWidth = 1;
    ctx.strokeRect(rect.x + 0.5, rect.y + 0.5, rect.width - 1, rect.height - 1);

    drawMap(ctx, rect, labels, w, h, grid, palette, outline, options, options.fills, options.gridLines, options.numbers);

    if (options.legend) {
      drawLegend(ctx, palette, {
        x: margin,
        y: rect.y + rect.height + 30,
        width: canvasSize.width,
        height: legendHeight - 18,
      });
    }
    return sheet;
  }

  function renderOverlay(canvasSize, destination, labels, w, h, grid, palette, outline, options) {
    const canvas = newCanvas(canvasSize.width, canvasSize.height, false);
    const ctx = canvas.getContext('2d');
    drawMap(ctx, destination, labels, w, h, grid, palette, outline, options, false, options.gridLines, options.numbers);
    return canvas;
  }

  function drawMap(ctx, dest, labels, w, h, grid, palette, outline, options, includeFills, includeGrid, includeNumbers) {
    const xAt = (x) => dest.x + x / w * dest.width;
    const yAt = (y) => dest.y + y / h * dest.height;
    const cellRect = (x0, x1, y0, y1) => ({
      x: xAt(x0), y: yAt(y0), width: xAt(x1) - xAt(x0), height: yAt(y1) - yAt(y0),
    });

    if (options.style === 'grid') {
      const cells = cellLabels(labels, w, h, grid);
      if (includeFills) {
        ctx.globalAlpha = 0.55;
        for (let cy = 0; cy < cells.length; cy++) {
          for (let cx = 0; cx < cells[cy].length; cx++) {
            const label = cells[cy][cx];
            if (label < 0 || label >= palette.length) continue;
            const rect = cellRect(grid.xEdges[cx], grid.xEdges[cx + 1], grid.yEdges[cy], grid.yEdges[cy + 1]);
            ctx.fillStyle = palette[label].hex;
            ctx.fillRect(rect.x, rect.y, rect.width, rect.height);
          }
        }
        ctx.globalAlpha = 1;
      }

      if (includeGrid) {
        ctx.strokeStyle = GOLD;
        ctx.lineWidth = 1;
        ctx.beginPath();
        for (const x of grid.xEdges) { ctx.moveTo(xAt(x), dest.y); ctx.lineTo(xAt(x), dest.y + dest.height); }
        for (const y of grid.yEdges) { ctx.moveTo(dest.x, yAt(y)); ctx.lineTo(dest.x + dest.width, yAt(y)); }
        ctx.stroke();
      }

      ctx.strokeStyle = `rgb(${INK.join(',')})`;
      ctx.lineWidth = 2;
      ctx.beginPath();
      for (let cy = 0; cy < cells.length; cy++) {
        for (let cx = 0; cx < cells[cy].length; cx++) {
          const value = cells[cy][cx];
          if (value === -1) continue;
          const rect = cellRect(grid.xEdges[cx], grid.xEdges[cx + 1], grid.yEdges[cy], grid.yEdges[cy + 1]);
          if (cx === 0 || cells[cy][cx - 1] !== value) {
            ctx.moveTo(rect.x, rect.y); ctx.lineTo(rect.x, rect.y + rect.height);
          }
          if (cx === cells[cy].length - 1 || cells[cy][cx + 1] !== value) {
            ctx.moveTo(rect.x + rect.width, rect.y); ctx.lineTo(rect.x + rect.width, rect.y + rect.height);
          }
          if (cy === 0 || cells[cy - 1][cx] !== value) {
            ctx.moveTo(rect.x, rect.y); ctx.lineTo(rect.x + rect.width, rect.y);
          }
          if (cy === cells.length - 1 || cells[cy + 1][cx] !== value) {
            ctx.moveTo(rect.x, rect.y + rect.height); ctx.lineTo(rect.x + rect.width, rect.y + rect.height);
          }
        }
      }
      ctx.stroke();

      if (includeNumbers) {
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        for (let cy = 0; cy < cells.length; cy++) {
          for (let cx = 0; cx < cells[cy].length; cx++) {
            const label = cells[cy][cx];
            if (label < 0 || label >= palette.length) continue;
            const rect = cellRect(grid.xEdges[cx], grid.xEdges[cx + 1], grid.yEdges[cy], grid.yEdges[cy + 1]);
            drawNumber(ctx, palette[label].number, rect.x + rect.width / 2, rect.y + rect.height / 2,
              Math.min(17, Math.max(9, Math.min(rect.width, rect.height) * 0.42)),
              includeFills ? contrastFor(palette[label]) : `rgb(${INK.join(',')})`);
          }
        }
      }
    } else {
      if (includeFills) {
        ctx.globalAlpha = 0.55;
        ctx.imageSmoothingEnabled = true;
        ctx.imageSmoothingQuality = 'low';
        ctx.drawImage(labelImage(labels, w, h, palette), dest.x, dest.y, dest.width, dest.height);
        ctx.globalAlpha = 1;
      }
      ctx.imageSmoothingEnabled = false;
      ctx.globalAlpha = 0.22;
      ctx.drawImage(outlineImage(labels, w, h), dest.x, dest.y, dest.width, dest.height);
      ctx.globalAlpha = 1;
      // Gradient-only source detail stays thin so dark source areas do not
      // cover the color fills or their numbers.
      if (outline) {
        ctx.imageSmoothingEnabled = true;
        ctx.imageSmoothingQuality = 'high';
        ctx.globalAlpha = 0.42;
        ctx.drawImage(outline, dest.x, dest.y, dest.width, dest.height);
        ctx.globalAlpha = 1;
      }
      if (includeGrid) {
        ctx.strokeStyle = GOLD;
        ctx.lineWidth = 1;
        ctx.strokeRect(dest.x + 0.5, dest.y + 0.5, dest.width - 1, dest.height - 1);
      }
      if (includeNumbers) {
        for (const region of regions(labels, w, h)) {
          const colour = region.label >= 0 && region.label < palette.length
            ? contrastFor(palette[region.label])
            : '#17181c';
          const halo = colour === '#fff' ? '#17181c' : '#fff';
          drawNumber(ctx, region.label + 1,
            dest.x + region.cx / w * dest.width,
            dest.y + region.cy / h * dest.height,
            13, colour, halo);
        }
      }
    }

    // Ruler ticks just outside the mapped canvas.
    ctx.strokeStyle = GOLD;
    ctx.lineWidth = 1;
    ctx.beginPath();
    for (const x of grid.xEdges) {
      const px = xAt(x);
      ctx.moveTo(px, dest.y - 6); ctx.lineTo(px, dest.y);
    }
    for (const y of grid.yEdges) {
      const py = yAt(y);
      ctx.moveTo(dest.x - 6, py); ctx.lineTo(dest.x, py);
    }
    ctx.stroke();
  }

  function drawNumber(ctx, value, x, y, size, colour, halo = null) {
    ctx.fillStyle = colour;
    ctx.font = `bold ${size}px -apple-system, BlinkMacSystemFont, sans-serif`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    const text = String(value);
    if (halo) {
      ctx.lineWidth = 2.5;
      ctx.lineJoin = 'round';
      ctx.strokeStyle = halo;
      ctx.strokeText(text, x, y);
    }
    ctx.fillText(text, x, y);
  }

  /** Gradient-only source detail: thin lines, never solid dark source areas. */
  function sourceOutline(source) {
    const w = source.width, h = source.height;
    const src = source.getContext('2d').getImageData(0, 0, w, h).data;
    const gray = new Float32Array(w * h);
    for (let i = 0, p = 0; i < gray.length; i++, p += 4) {
      gray[i] = 0.299 * src[p] + 0.587 * src[p + 1] + 0.114 * src[p + 2];
    }

    let values = gray;
    const tmp = new Float32Array(gray.length);
    for (let pass = 0; pass < 2; pass++) {
      for (let y = 0; y < h; y++) {
        const row = y * w;
        for (let x = 0; x < w; x++) {
          const l = x > 0 ? values[row + x - 1] : values[row + x];
          const r = x < w - 1 ? values[row + x + 1] : values[row + x];
          tmp[row + x] = (l + values[row + x] + r) / 3;
        }
      }
      for (let y = 0; y < h; y++) {
        const row = y * w;
        for (let x = 0; x < w; x++) {
          const u = y > 0 ? tmp[row - w + x] : tmp[row + x];
          const d = y < h - 1 ? tmp[row + w + x] : tmp[row + x];
          values[row + x] = (u + tmp[row + x] + d) / 3;
        }
      }
    }

    const out = document.createElement('canvas');
    out.width = w;
    out.height = h;
    const octx = out.getContext('2d');
    const image = octx.createImageData(w, h);
    const threshold = 55;
    const span = 46;
    for (let y = 1; y < h - 1; y++) {
      const row = y * w;
      for (let x = 1; x < w - 1; x++) {
        const i = row + x;
        const tl = values[i - w - 1], tc = values[i - w], tr = values[i - w + 1];
        const ml = values[i - 1], mr = values[i + 1];
        const bl = values[i + w - 1], bc = values[i + w], br = values[i + w + 1];
        const gx = (tr + 2 * mr + br) - (tl + 2 * ml + bl);
        const gy = (bl + 2 * bc + br) - (tl + 2 * tc + tr);
        const mag = Math.hypot(gx, gy) / 4;
        const a = Math.pow(Math.max(0, Math.min(1, (mag - threshold) / span)), 0.85);
        if (a <= 0) continue;
        const p = i * 4;
        image.data[p] = INK[0];
        image.data[p + 1] = INK[1];
        image.data[p + 2] = INK[2];
        image.data[p + 3] = Math.round(a * 255);
      }
    }
    octx.putImageData(image, 0, 0);
    return out;
  }

  function labelImage(labels, w, h, palette) {
    const canvas = newCanvas(w, h, false);
    const ctx = canvas.getContext('2d');
    const image = ctx.createImageData(w, h);
    for (let i = 0; i < labels.length; i++) {
      const label = labels[i];
      if (label < 0 || label >= palette.length) continue;
      const colour = palette[label];
      const p = i * 4;
      image.data[p] = colour.red;
      image.data[p + 1] = colour.green;
      image.data[p + 2] = colour.blue;
      image.data[p + 3] = 255;
    }
    ctx.putImageData(image, 0, 0);
    return canvas;
  }

  function outlineImage(labels, w, h) {
    const canvas = newCanvas(w, h, false);
    const ctx = canvas.getContext('2d');
    const image = ctx.createImageData(w, h);
    const ink = (x, y) => {
      if (x < 0 || x >= w || y < 0 || y >= h) return;
      const p = (y * w + x) * 4;
      image.data[p] = INK[0];
      image.data[p + 1] = INK[1];
      image.data[p + 2] = INK[2];
      image.data[p + 3] = 255;
    };
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const i = y * w + x;
        const value = labels[i];
        const right = x + 1 < w ? labels[i + 1] : -2;
        const down = y + 1 < h ? labels[i + w] : -2;
        if ((value === right && value === down) || (value === -1 && right === -1 && down === -1)) continue;
        ink(x, y);
        ink(x + 1, y);
        ink(x, y + 1);
      }
    }
    ctx.putImageData(image, 0, 0);
    return canvas;
  }

  function regions(labels, w, h) {
    const visited = new Uint8Array(labels.length);
    const minimum = Math.max(6, Math.floor(labels.length / 1600));
    const result = [];
    for (let start = 0; start < labels.length; start++) {
      const label = labels[start];
      if (visited[start] || label < 0) continue;
      const stack = [start];
      visited[start] = 1;
      let area = 0, sumX = 0, sumY = 0;
      while (stack.length) {
        const index = stack.pop();
        const x = index % w, y = Math.floor(index / w);
        area++; sumX += x; sumY += y;
        const neighbours = [];
        if (x > 0) neighbours.push(index - 1);
        if (x + 1 < w) neighbours.push(index + 1);
        if (y > 0) neighbours.push(index - w);
        if (y + 1 < h) neighbours.push(index + w);
        for (const next of neighbours) {
          if (!visited[next] && labels[next] === label) {
            visited[next] = 1;
            stack.push(next);
          }
        }
      }
      if (area >= minimum) {
        result.push({ label, cx: sumX / area, cy: sumY / area, area });
      }
    }
    return result.sort((a, b) => b.area - a.area).slice(0, 600);
  }

  function legendAreaHeight(count) {
    return 78 + Math.max(1, Math.ceil(count / 3)) * 34;
  }

  function drawLegend(ctx, palette, rect) {
    ctx.strokeStyle = `rgb(${INK.join(',')})`;
    ctx.lineWidth = 1;
    ctx.strokeRect(rect.x + 0.5, rect.y + 0.5, rect.width - 1, 25);
    ctx.fillStyle = `rgb(${INK.join(',')})`;
    ctx.font = 'bold 10px -apple-system, BlinkMacSystemFont, sans-serif';
    ctx.textAlign = 'left';
    ctx.textBaseline = 'alphabetic';
    ctx.fillText('PALETTE', rect.x + 10, rect.y + 17);
    ctx.fillStyle = '#555';
    ctx.fillText('hex / rgb', rect.x + rect.width - 62, rect.y + 17);

    const columnWidth = rect.width / 3;
    palette.forEach((colour, index) => {
      const column = index % 3;
      const row = Math.floor(index / 3);
      const x = rect.x + column * columnWidth + 8;
      const y = rect.y + 34 + row * 34;
      ctx.fillStyle = colour.hex;
      ctx.fillRect(x, y, 22, 22);
      ctx.strokeRect(x + 0.5, y + 0.5, 21, 21);
      ctx.fillStyle = contrastFor(colour);
      ctx.font = 'bold 12px -apple-system, BlinkMacSystemFont, sans-serif';
      ctx.fillText(String(colour.number), x + 7, y + 16);
      ctx.fillStyle = `rgb(${INK.join(',')})`;
      ctx.font = 'bold 11px -apple-system, BlinkMacSystemFont, sans-serif';
      ctx.fillText(colour.hex, x + 30, y + 12);
      ctx.fillStyle = '#555';
      ctx.font = '9px -apple-system, BlinkMacSystemFont, sans-serif';
      ctx.fillText(colour.rgb, x + 30, y + 24);
    });
  }

  /* ─────────────────────────── Preview / export ─────────────────────────── */

  function drawPreview() {
    if (!els.preview || !state.result) return;
    const rect = els.preview.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    els.preview.width = Math.max(1, Math.round(rect.width * dpr));
    els.preview.height = Math.max(1, Math.round(rect.height * dpr));
    const ctx = els.preview.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.fillStyle = '#fff';
    ctx.fillRect(0, 0, rect.width, rect.height);
    const sheet = state.result.worksheet;
    const scale = Math.min((rect.width - 16) / sheet.width, (rect.height - 16) / sheet.height);
    const width = sheet.width * scale, height = sheet.height * scale;
    ctx.drawImage(sheet, (rect.width - width) / 2, (rect.height - height) / 2, width, height);
  }

  function renderPalette(palette) {
    els.palette.innerHTML = palette.map((colour) => `
      <div class="paint-swatch">
        <i style="background:${colour.hex};color:${contrastFor(colour)}">${colour.number}</i>
        <span><b>${colour.hex}</b><small>rgb(${colour.rgb}) · ${Math.round(colour.coverage * 100)}%</small></span>
      </div>
    `).join('');
  }

  function download(canvas, name) {
    if (!canvas) return;
    canvas.toBlob((blob) => {
      if (!blob) return;
      const url = URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = url;
      link.download = name;
      document.body.appendChild(link);
      link.click();
      link.remove();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    }, 'image/png');
  }

  function showError(message) {
    els.error.textContent = message;
    els.error.hidden = false;
  }

  function hideError() {
    els.error.hidden = true;
    els.error.textContent = '';
  }

  function formatNumber(value) {
    return Number.isInteger(value) ? String(value) : value.toFixed(1);
  }

  /* ─────────────────────────── Exports ─────────────────────────── */

  window.DoodlePaint = { setup };
})();
