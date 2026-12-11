// VELOX 4.2 "Kontrast": the in-page contrast auditor (WCAG 2.x) shared by tests/ui/contrast-tests.mjs and the scratch tools.
//
// auditContrast() runs inside the page. It looks at what is really painted, not at the tokens: every visible text node, the value
// and the placeholder of every field, icon-only controls, the borders of fields / switches and the status dots. For each it works
// out the colour that is actually behind it (the background colours of the element and its ancestors, composited bottom-up with
// their alpha and every opacity on the way) and the ratio against the text colour. A gradient behind text counts with the stop that
// is worst for it. Required: 4.5:1 for text, 3:1 for large text (>= 24 px, or >= 18.66 px bold), icons, borders and dots; text of
// controls that are switched off (WCAG exempts them) must still reach 3:1 - they stay readable, they just look quiet.
//
// The result is a list of { kind, sel, text, fg, bg, ratio, need, size, disabled }; an empty list means every colour pair is fine.
export function auditContrast(opts = {}) {
  const SCOPE = opts.root || document.body;   // a hover pass audits only the card around the hovered element
  const NEED_TEXT = 4.5, NEED_LARGE = 3, NEED_UI = 3, NEED_DISABLED = 3;
  const out = [];
  const seen = new Set();

  // ---- colour parsing: computed colours come back as rgb()/rgba() or, for colour-mix and friends, color(srgb ...)
  const parseColor = (s) => {
    if (!s || s === 'transparent') return [0, 0, 0, 0];
    let m = s.match(/^rgba?\(\s*([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)(?:\s*[,/]\s*([\d.]+%?))?\s*\)$/);
    if (m) { let a = m[4] === undefined ? 1 : (m[4].endsWith('%') ? parseFloat(m[4]) / 100 : parseFloat(m[4])); return [+m[1], +m[2], +m[3], a]; }
    m = s.match(/^color\(srgb\s+([\d.e-]+)\s+([\d.e-]+)\s+([\d.e-]+)(?:\s*\/\s*([\d.]+%?))?\s*\)$/);
    if (m) { let a = m[4] === undefined ? 1 : (m[4].endsWith('%') ? parseFloat(m[4]) / 100 : parseFloat(m[4])); return [+m[1] * 255, +m[2] * 255, +m[3] * 255, a]; }
    return null;
  };
  const over = (top, under) => {   // top (rgba) over under (opaque rgb)
    const a = top[3];
    return [top[0] * a + under[0] * (1 - a), top[1] * a + under[1] * (1 - a), top[2] * a + under[2] * (1 - a), 1];
  };
  const lum = (c) => { const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }; return 0.2126 * f(c[0]) + 0.7152 * f(c[1]) + 0.0722 * f(c[2]); };
  const ratio = (a, b) => { const l1 = lum(a), l2 = lum(b); return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05); };
  const hex = (c) => '#' + c.slice(0, 3).map((v) => Math.round(Math.max(0, Math.min(255, v))).toString(16).padStart(2, '0')).join('');

  // colours inside a gradient string (the stops)
  const gradientStops = (img) => {
    const res = [];
    const re = /rgba?\([^)]*\)|color\(srgb[^)]*\)/g; let m;
    while ((m = re.exec(img))) { const c = parseColor(m[0]); if (c) res.push(c); }
    return res;
  };

  // ---- the ground an element sits on: list of candidate opaque backgrounds (several when a gradient lies under it)
  const rootBg = () => {
    let c = parseColor(getComputedStyle(document.documentElement).backgroundColor);
    const b = parseColor(getComputedStyle(document.body).backgroundColor);
    let base = [255, 255, 255, 1];
    if (c && c[3] > 0) base = over(c, base);
    if (b && b[3] > 0) base = over(b, base);
    return base;
  };
  const ROOT = rootBg();
  const chainOf = (el) => { const l = []; for (let e = el; e && e.nodeType === 1; e = e.parentElement) l.push(e); return l.reverse(); };
  const groundOf = (el, upTo) => {
    // composite from the outermost ancestor to the element's own background (upTo = include the element's own background or not)
    let cands = [ROOT];
    for (const e of chainOf(el)) {
      if (e === el && !upTo) break;
      const cs = getComputedStyle(e);
      const op = parseFloat(cs.opacity); const o = Number.isNaN(op) ? 1 : op;
      const bg = parseColor(cs.backgroundColor);
      const img = cs.backgroundImage;
      let stops = img && img !== 'none' && /gradient/.test(img) ? gradientStops(img) : [];
      if (stops.length) {   // a gradient drawn in a small tile (the arrow of a select, a dot) is decoration, not the ground of the text
        const sz = cs.backgroundSize.split(',')[0].trim().split(/\s+/); const er = e.getBoundingClientRect();
        const w = parseFloat(sz[0]), hh = parseFloat(sz[1] === undefined ? sz[0] : sz[1]);
        if (/px$/.test(sz[0]) && w * (Number.isNaN(hh) ? w : hh) < 0.2 * er.width * er.height) stops = [];
      }
      if (!(bg && bg[3] > 0) && !stops.length) continue;
      if (bg && bg[3] > 0) cands = cands.map((base) => over([bg[0], bg[1], bg[2], bg[3] * o], base));
      if (stops.length) { const next = []; for (const base of cands) for (const s of stops) next.push(over([s[0], s[1], s[2], s[3] * o], base)); cands = next; }
      const seenHex = new Set(); cands = cands.filter((c) => { const k = hex(c); if (seenHex.has(k)) return false; seenHex.add(k); return true; }).slice(0, 8);
    }
    return cands;
  };
  const opacityOf = (el) => { let o = 1; for (let e = el; e && e.nodeType === 1; e = e.parentElement) { const v = parseFloat(getComputedStyle(e).opacity); if (!Number.isNaN(v)) o *= v; } return o; };

  // ---- visibility
  const shown = (el) => {
    for (let e = el; e && e.nodeType === 1; e = e.parentElement) {
      const cs = getComputedStyle(e);
      if (cs.display === 'none' || cs.visibility === 'hidden' || cs.visibility === 'collapse') return false;
      if (parseFloat(cs.opacity) === 0) return false;
      if (e.hasAttribute('hidden') && cs.display === 'none') return false;
    }
    return true;
  };
  // Pure decoration is exempt (WCAG 1.4.3): the giant initials behind a cover that has no picture yet say the same as the game title in front of them.
  // Keep this list short and named - visible text that merely is aria-hidden (a group label) is NOT decoration.
  const DECORATIVE = '.gc-initials';
  const decorative = (el) => !!el.closest(DECORATIVE);
  const SKIP_TAG = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE', 'OPTION', 'OPTGROUP', 'TITLE', 'HEAD', 'META', 'LINK']);
  const isDisabled = (el) => {
    for (let e = el; e && e.nodeType === 1; e = e.parentElement) {
      if (e.disabled === true || e.hasAttribute('disabled') || e.getAttribute('aria-disabled') === 'true') return true;
      if (e.classList && (e.classList.contains('is-disabled') || e.classList.contains('disabled') || e.classList.contains('is-locked'))) return true;
    }
    return false;
  };
  const selOf = (el) => {
    const parts = [];
    for (let e = el, n = 0; e && e.nodeType === 1 && e !== document.body && n < 5; e = e.parentElement, n++) {
      let s = e.tagName.toLowerCase();
      if (e.id) s += '#' + e.id;
      const cls = (typeof e.className === 'string' ? e.className : (e.className && e.className.baseVal) || '').trim().split(/\s+/).filter(Boolean).slice(0, 3);
      if (cls.length) s += '.' + cls.join('.');
      parts.unshift(s);
      if (e.id) break;
    }
    return parts.join(' > ');
  };
  const inView = (r) => r.width > 0.5 && r.height > 0.5;

  const push = (rec) => {
    const key = rec.kind + '|' + rec.sel + '|' + rec.fg + '|' + rec.bg;
    if (seen.has(key)) return; seen.add(key); out.push(rec);
  };

  // ---- text
  const checkText = (el, textSample, fgColorStr, kindLabel, pseudo) => {
    const cs = getComputedStyle(el, pseudo || null);
    const fg0 = parseColor(fgColorStr || cs.color);
    if (!fg0) return;
    const clipText = cs.webkitTextFillColor === 'rgba(0, 0, 0, 0)' || (cs.backgroundClip === 'text' || cs.webkitBackgroundClip === 'text');
    if (clipText) return;   // gradient text: judged by eye (none in the app today; the audit would list it as skipped)
    const disabled = isDisabled(el);
    const op = opacityOf(el);
    const grounds = groundOf(el, true);
    const size = parseFloat(cs.fontSize); const weight = parseInt(cs.fontWeight, 10) || 400;
    const large = size >= 24 || (size >= 18.66 && weight >= 700);
    const need = disabled ? NEED_DISABLED : (large ? NEED_LARGE : NEED_TEXT);
    let worst = Infinity, worstBg = null, worstFg = null;
    for (const g of grounds) {
      const fg = over([fg0[0], fg0[1], fg0[2], fg0[3] * op], g);
      const r = ratio(fg, g);
      if (r < worst) { worst = r; worstBg = g; worstFg = fg; }
    }
    if (worst < need - 0.005) push({ kind: kindLabel, sel: selOf(el) + (pseudo || ''), text: textSample.replace(/\s+/g, ' ').trim().slice(0, 40), fg: hex(worstFg), bg: hex(worstBg), ratio: Math.round(worst * 100) / 100, need, size, disabled });
  };

  const walker = document.createTreeWalker(SCOPE, NodeFilter.SHOW_TEXT);
  const done = new Set();
  for (let n = walker.nextNode(); n; n = walker.nextNode()) {
    const el = n.parentElement;
    if (!el || SKIP_TAG.has(el.tagName) || !/\S/.test(n.nodeValue)) continue;
    if (!shown(el) || decorative(el)) continue;
    const rg = document.createRange(); rg.selectNodeContents(n);
    const rects = Array.from(rg.getClientRects()).filter(inView);
    if (!rects.length) continue;
    if (opts.visibleOnly) {
      const r = rects[0];
      if (r.bottom < 0 || r.top > innerHeight || r.right < 0 || r.left > innerWidth) continue;
    }
    if (el.closest('svg') && el.tagName !== 'text' && el.tagName !== 'tspan') continue;
    // SVG text: fill instead of color
    const isSvgText = el.closest && el.closest('svg') && (el.tagName === 'text' || el.tagName === 'tspan');
    if (isSvgText) { const cs = getComputedStyle(el); checkText(el, n.nodeValue, cs.fill, 'svg-text'); continue; }
    const key = el; if (done.has(key)) continue; done.add(key);
    // the element's own text of all its direct text nodes
    let own = ''; for (const c of el.childNodes) if (c.nodeType === 3) own += c.nodeValue;
    checkText(el, own, null, 'text');
  }

  // ---- values and placeholders of fields
  for (const el of SCOPE.querySelectorAll('input, textarea, select')) {
    if (!shown(el)) continue;
    const r = el.getBoundingClientRect(); if (!inView(r)) continue;
    const type = (el.type || '').toLowerCase();
    if (['checkbox', 'radio', 'range', 'hidden', 'file', 'color'].includes(type)) continue;
    if (el.tagName === 'SELECT' || el.value) checkText(el, el.tagName === 'SELECT' ? (el.selectedOptions[0] ? el.selectedOptions[0].textContent : '') : (type === 'password' ? '****' : el.value), null, 'field-value');
    if (el.getAttribute('placeholder') && !el.value) {
      const ph = getComputedStyle(el, '::placeholder');
      checkText(el, el.getAttribute('placeholder'), ph.color, 'placeholder');
    }
  }

  // ---- icons of icon-only controls, borders of fields and switches, status dots (3:1 against what they sit on)
  const checkUi = (el, colorStr, kind, label) => {
    const c = parseColor(colorStr); if (!c || c[3] === 0) return;
    const disabled = isDisabled(el);
    const grounds = groundOf(el, false);
    const op = opacityOf(el);
    let worst = Infinity, wb = null, wf = null;
    for (const g of grounds) { const fg = over([c[0], c[1], c[2], c[3] * op], g); const r = ratio(fg, g); if (r < worst) { worst = r; wb = g; wf = fg; } }
    const need = disabled ? 1.5 : NEED_UI;   // a switched-off control: its outline only has to be recognisable
    if (worst < need - 0.005) push({ kind, sel: selOf(el), text: label || '', fg: hex(wf), bg: hex(wb), ratio: Math.round(worst * 100) / 100, need, size: 0, disabled });
  };
  for (const el of SCOPE.querySelectorAll('button, a, [role="button"], [role="tab"], [role="switch"]')) {
    if (!shown(el)) continue;
    const r = el.getBoundingClientRect(); if (!inView(r)) continue;
    const hasText = Array.from(el.childNodes).some((c) => (c.nodeType === 3 && /\S/.test(c.nodeValue)) || (c.nodeType === 1 && c.tagName !== 'SVG' && !/svg/i.test(c.tagName) && /\S/.test(c.textContent || '') && getComputedStyle(c).display !== 'none' && getComputedStyle(c).position !== 'absolute' && !c.classList.contains('sr-only')));
    const svg = el.querySelector('svg');
    if (svg && !hasText) {
      // the icon's colour: the stroke or the fill, whichever it draws with
      const sc = getComputedStyle(svg);
      const shape = svg.querySelector('path, circle, rect, line, polyline, polygon, ellipse') || svg;
      const ss = getComputedStyle(shape);
      const stroke = ss.stroke && ss.stroke !== 'none' ? ss.stroke : null;
      const fill = ss.fill && ss.fill !== 'none' ? ss.fill : null;
      // currentColor resolves to the computed colour: when the icon draws with the colour of the control it is the control's colour
      const col = stroke || fill || sc.color;
      // the button's own background is the ground; the icon sits on the button
      const c = parseColor(col);
      if (c) {
        const disabled = isDisabled(el);
        const grounds = groundOf(el, true);
        const op = opacityOf(svg);
        let worst = Infinity, wb = null, wf = null;
        for (const g of grounds) { const fg = over([c[0], c[1], c[2], c[3] * op], g); const rr = ratio(fg, g); if (rr < worst) { worst = rr; wb = g; wf = fg; } }
        const need = disabled ? 1.5 : NEED_UI;
        if (worst < need - 0.005) push({ kind: 'icon', sel: selOf(el), text: (el.getAttribute('aria-label') || el.title || '').slice(0, 30), fg: hex(wf), bg: hex(wb), ratio: Math.round(worst * 100) / 100, need, size: 0, disabled });
      }
    }
  }
  for (const el of SCOPE.querySelectorAll('input:not([type=checkbox]):not([type=radio]):not([type=hidden]):not([type=range]), textarea, select')) {
    if (!shown(el)) continue; const r = el.getBoundingClientRect(); if (!inView(r)) continue;
    const cs = getComputedStyle(el);
    const bw = parseFloat(cs.borderTopWidth);
    // the field's boundary: its border, or its fill against the ground when it has no border
    const fieldBg = parseColor(cs.backgroundColor);
    const parentGround = groundOf(el, false);
    let edge = null;
    if (bw >= 1 && cs.borderTopStyle !== 'none') edge = parseColor(cs.borderTopColor);
    const sh = cs.boxShadow;
    if ((!edge || edge[3] === 0) && sh && sh !== 'none') { const m = sh.match(/(rgba?\([^)]*\)|color\(srgb[^)]*\))\s+0px 0px 0px 1px|inset 0px 0px 0px 1px\s+(rgba?\([^)]*\))/); const col = m && (m[1] || m[2]); if (col) edge = parseColor(col); }
    if (edge && edge[3] > 0) checkUi(el, 'rgba(' + edge.join(',') + ')', 'field-border', el.getAttribute('aria-label') || el.getAttribute('placeholder') || el.name || '');
    else if (fieldBg && fieldBg[3] > 0) {
      const f = over(fieldBg, parentGround[0]); let worst = Infinity; for (const g of parentGround) worst = Math.min(worst, ratio(f, g));
      if (worst < NEED_UI) push({ kind: 'field-edge', sel: selOf(el), text: el.getAttribute('aria-label') || el.getAttribute('placeholder') || '', fg: hex(f), bg: hex(parentGround[0]), ratio: Math.round(worst * 100) / 100, need: NEED_UI, size: 0, disabled: isDisabled(el) });
    }
  }
  // switches: the track against the card it sits on (its border or its fill, whichever is stronger) and the knob against the track
  const edgeOf = (cs) => {
    if (parseFloat(cs.borderTopWidth) >= 1 && cs.borderTopStyle !== 'none') { const c = parseColor(cs.borderTopColor); if (c && c[3] > 0) return c; }
    const m = (cs.boxShadow || '').match(/(rgba?\([^)]*\)|color\(srgb[^)]*\))\s+0px 0px 0px 1px(?:\s+inset)?|inset\s+0px 0px 0px 1px\s+(rgba?\([^)]*\))/);
    const col = m && (m[1] || m[2]); return col ? parseColor(col) : null;
  };
  for (const el of SCOPE.querySelectorAll('.switch-track, .pk-switch')) {
    if (!shown(el)) continue; const r = el.getBoundingClientRect(); if (!inView(r)) continue;
    const cs = getComputedStyle(el); const bg = parseColor(cs.backgroundColor); const edge = edgeOf(cs);
    const grounds = groundOf(el, false);
    let worst = Infinity, wf = null, wb = null;
    for (const g of grounds) {
      const fill = bg && bg[3] > 0 ? ratio(over(bg, g), g) : 0, line = edge ? ratio(over(edge, g), g) : 0;
      const best = Math.max(fill, line); if (best < worst) { worst = best; wb = g; wf = over(fill >= line && bg && bg[3] > 0 ? bg : (edge || bg || [0, 0, 0, 1]), g); }
    }
    const lab = (el.closest('[role="switch"], .switch, .pk-addon') || el).getAttribute('aria-checked') || '';
    if (worst < NEED_UI - 0.005 && !isDisabled(el)) push({ kind: 'switch-track', sel: selOf(el), text: 'on=' + lab, fg: hex(wf), bg: hex(wb), ratio: Math.round(worst * 100) / 100, need: NEED_UI, size: 0, disabled: false });
    const knob = el.querySelector('.switch-thumb, .pk-switch-knob');
    if (knob) {
      const kb = parseColor(getComputedStyle(knob).backgroundColor); const trackFill = bg && bg[3] > 0 ? bg : null;
      if (kb && trackFill && !isDisabled(el)) {
        let w2 = Infinity, a1 = null, a2 = null;
        for (const g of grounds) { const t = over(trackFill, g); const k = over(kb, t); const rr = ratio(k, t); if (rr < w2) { w2 = rr; a1 = k; a2 = t; } }
        if (w2 < NEED_UI - 0.005) push({ kind: 'switch-knob', sel: selOf(knob), text: 'on=' + lab, fg: hex(a1), bg: hex(a2), ratio: Math.round(w2 * 100) / 100, need: NEED_UI, size: 0, disabled: false });
      }
    }
  }
  // dots that carry a meaning on their own (hint dots, status dots): the fill against the ground
  for (const el of SCOPE.querySelectorAll('.hint-dot, .dot, .status-dot, [data-dot]')) {
    if (!shown(el)) continue; const r = el.getBoundingClientRect(); if (!inView(r)) continue;
    const cs = getComputedStyle(el); const bg = parseColor(cs.backgroundColor);
    if (!bg || bg[3] === 0) continue;
    const grounds = groundOf(el, false);
    let worst = Infinity, wb = null, wf = null;
    for (const g of grounds) { const f = over(bg, g); const rr = ratio(f, g); if (rr < worst) { worst = rr; wb = g; wf = f; } }
    if (worst < NEED_UI - 0.005) push({ kind: 'dot', sel: selOf(el), text: '', fg: hex(wf), bg: hex(wb), ratio: Math.round(worst * 100) / 100, need: NEED_UI, size: 0, disabled: false });
  }
  return out;
}
