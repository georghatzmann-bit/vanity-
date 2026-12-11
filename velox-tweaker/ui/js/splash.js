// In-app splash: the brand start sequence (brand/intro.js, a byte-identical copy of the kit).
//
//   Started by VELOX.exe (?from=host, or bootstrap.mode.hosted): the host has already played the
//   intro with its sound. Here only its end pose: `still` + `handedOver` (no sound, no second
//   intro), faded out when the first data is in.
//   Started by Start.bat (Edge app window): settings.introMode decides, on every launch -
//   'long' (default) the long intro, 'short' the short one, 'off' the still frame (no motion, no
//   sound). Sound only when settings.startSound allows it; M / the sound button write that same
//   setting. When Edge blocks autoplay the intro says "Ton: klicken" and the first click replays
//   it with sound (the kit does that).
//
// Colours (VELOX 3): app.js applies settings.theme before configure() mounts the intro; the intro takes the
// theme's tokens directly (brand/themes.css: the V and the line in the mark colour, the letters in the text colour).
// Smoothness: the intro is CSS / Web Animations on the compositor (brand/intro.js); on top of that app.js waits
// for splash.whenCalm() before it renders the first page, so no layout or paint work of the app competes with
// the 1.5 s of motion (the hand-over waits for the motion anyway, so this costs no time).
//
// settings.introSeen (1.2.x: the VERSION whose full intro last played here) is no longer read or
// written by the splash (since 1.3.0); the backend still keeps the key. Contract: ARCHITECTURE.md §7 / §11.
import { VeloxIntro } from '../brand/intro.js';

const INTRO_MODES = { long: 'long', short: 'short', off: 'still' };   // settings.introMode -> kit variant
/** settings.introMode -> 'long' | 'short' | 'off'; anything else is 'long' (the default). */
export function introModeOf(settings) {
  const m = settings && settings.introMode;
  return typeof m === 'string' && Object.prototype.hasOwnProperty.call(INTRO_MODES, m) ? m : 'long';
}
const HOSTED_KEY = 'velox.hosted';
const INTRO_KEY = 'velox.introPlayed';   // this window profile has played the long intro once (localStorage of VELOX's own Edge profile)
function introPlayedBefore() { try { return localStorage.getItem(INTRO_KEY) === '1'; } catch { return false; } }
function rememberIntroPlayed() { try { localStorage.setItem(INTRO_KEY, '1'); } catch { /* storage blocked: the long intro plays again */ } }
const FALLBACK_MS = 700;      // no bootstrap by then: start a silent short intro anyway
const FADE_MS = 220;

// ---- URL hints from VELOX.exe, read once and removed from the address bar (t stays for api.js)
const params = new URLSearchParams(location.search);
let hostedHint = params.get('from') === 'host';
const soundHint = params.get('sound') === 'on' ? true : params.get('sound') === 'off' ? false : null;
try {
  if (hostedHint) sessionStorage.setItem(HOSTED_KEY, '1');
  else hostedHint = sessionStorage.getItem(HOSTED_KEY) === '1';   // a reload inside VELOX.exe
} catch { /* storage blocked */ }
if (params.has('from') || params.has('sound')) {
  params.delete('from'); params.delete('sound');
  const q = params.toString();
  try { history.replaceState(history.state, '', location.pathname + (q ? '?' + q : '') + location.hash); } catch { /* ignore */ }
}

const el = () => document.getElementById('splash');
/** Where the wordmark lands: the sidebar's word (null when the sidebar is collapsed, hidden or not laid out). */
function sidebarWord() {
  const w = document.querySelector('#sidebar .brand-word');
  if (!w) return null;
  const cs = getComputedStyle(w);
  if (cs.opacity === '0' || cs.visibility === 'hidden' || cs.display === 'none') return null;
  const r = w.getBoundingClientRect();
  return r.width > 8 && r.height > 4 && r.left >= 0 && r.top >= 0 ? r : null;
}
const motionOn = () => { const m = document.documentElement.dataset.motion; return m !== 'off' && m !== 'reduced'; };
const stage = () => document.getElementById('splash-stage');

let intro = null;
let info = { hosted: false, variant: null, sound: false, mode: null };
let fallbackTimer = 0;
let fallbackIntro = false;    // the mounted intro is the silent stand-in started before the settings were known
let finishing = null;
let disposed = false;
let scan = null;              // the app's own progress lines in the intro's slot (hosted only)
let saveFn = null;
const preview = { busy: false, intro: null };   // Einstellungen → replay

function mount(opts) {
  if (intro || disposed || !stage()) return;
  intro = VeloxIntro.mount(stage(), Object.assign({ place: 'hero' }, opts));
  info.variant = intro.variant;
  el().dataset.variant = intro.variant;
  el().dataset.hosted = String(info.hosted);
}

export const splash = {
  get intro() { return intro; },
  get info() { return Object.assign({ mounted: !!intro, muted: intro ? intro.muted : null, preview: !!preview.intro }, info); },
  get previewIntro() { return preview.intro; },

  /** Page start (before /api/bootstrap): VELOX.exe's hand-over pose at once, else wait briefly. */
  early() {
    if (hostedHint) {
      info.hosted = true;
      mount({ variant: 'still', handedOver: true, sound: false });
      return;
    }
    fallbackTimer = setTimeout(() => {
      // the backend is slow to answer: a modest, silent short intro (the settings are not known yet)
      if (!intro) { mount({ variant: 'short', sound: false, statusText: 'Daten werden geladen' }); fallbackIntro = !!intro; }
    }, FALLBACK_MS);
  },

  /**
   * After the first /api/bootstrap: picks the variant and the sound from the real settings.
   * save(partial) persists settings (POST /api/settings) without a toast.
   */
  configure(data, save) {
    clearTimeout(fallbackTimer);
    saveFn = save;
    const settings = (data && data.settings) || {};
    const version = String((data && data.app && data.app.version) || '');
    const mode = (data && data.mode) || {};
    // VELOX.exe passes the start screen's last mute choice once (&sound=on|off): keep it
    let startSound = settings.startSound !== false;
    if (soundHint !== null && soundHint !== startSound) { startSound = soundHint; save({ startSound }); }
    // The stand-in short intro starts when the backend needs longer than FALLBACK_MS - which a real PC (PowerShell bootstrap) always does.
    // It must not decide for the user: the first start plays the long intro, "Aus" shows the still word, and the sound setting counts.
    if (intro && fallbackIntro && !info.hosted && !hostedHint && !mode.hosted) {
      try { intro.destroy(); } catch { /* ignore */ }
      intro = null; fallbackIntro = false;
    }
    if (intro) return;                                     // already showing (hosted hint)
    const labels = version ? 'Version ' + version : null;
    if (hostedHint || mode.hosted) {
      info.hosted = true;
      mount({ variant: 'still', handedOver: true, sound: false, labels });
      return;
    }
    // Tempo (VELOX 4): the long intro is for the very first start; after that "Lang" plays the short one, so nobody waits for the
    // brand sequence at every launch. Einstellungen -> Abspielen still shows the long one whenever the user asks for it.
    let chosen = introModeOf(settings);
    if (chosen === 'long' && introPlayedBefore()) chosen = 'short';
    const variant = INTRO_MODES[chosen];
    info.mode = chosen;
    if (variant === 'still') {
      // 'Aus': the settled word at once - no motion, no sound, no sound button, no keys
      info.sound = false;
      mount({ variant, labels, sound: false, statusText: 'Bereit' });
      return;
    }
    info.sound = startSound;
    if (chosen === 'long') rememberIntroPlayed();
    mount({
      variant, labels,
      sound: true, muted: !startSound,                     // muted: the button says "Ton aus", M turns it on
      reducedMotion: settings.motion === 'reduced' || settings.motion === 'off' ? true : 'auto',
      statusText: 'Bereit',
      onMuteChange: (muted) => { info.sound = !muted; if (saveFn) saveFn({ startSound: !muted }); },
    });
  },

  /**
   * Resolves when the intro's motion is over (settled). Resolves at once when there is no moving intro (introMode Aus,
   * hosted pose, nothing mounted). app.js awaits it before the first page is rendered.
   */
  whenCalm() {
    if (!intro || info.hosted || info.mode === 'off') return Promise.resolve();
    // never longer than the intro itself needs (+ a margin for its boot and, with the rendered video, its buffering)
    return Promise.race([intro.settled, new Promise((r) => setTimeout(r, intro.timeline().settled + 1600))]);
  },

  /** First-run scan: show what is happening under the word. */
  scanStart() {
    if (!intro) mount({ variant: 'short', sound: false });
    if (!intro) return;
    if (info.hosted) {
      // the intro's own loader is already handed over: the app's lines go into its slot
      if (!scan) {
        // no line, no bar: a dot, the step in words, the percentage (the same readout as the intro's own loader)
        const dot = document.createElement('span'); dot.className = 'splash-scan-dot'; dot.setAttribute('aria-hidden', 'true');
        const status = document.createElement('span'); status.className = 'splash-scan-status'; status.textContent = 'Hardware wird erkannt …'; status.setAttribute('aria-live', 'polite');
        const pct = document.createElement('span'); pct.className = 'splash-scan-pct';
        const row = document.createElement('div'); row.className = 'splash-scan-row'; row.append(dot, status, pct);
        const hint = document.createElement('p'); hint.className = 'splash-hint';
        hint.textContent = 'Beim ersten Start dauert das ein paar Sekunden. Es wird nichts verändert.';
        const box = document.createElement('div'); box.className = 'splash-scan'; box.setAttribute('role', 'progressbar');
        box.setAttribute('aria-valuemin', '0'); box.setAttribute('aria-valuemax', '100'); box.setAttribute('aria-label', 'Systemanalyse'); box.setAttribute('aria-valuenow', '0');
        box.append(row, hint);
        intro.slot.appendChild(box);
        scan = { status, pct, box };
      }
    } else {
      intro.status('Hardware wird erkannt …');
    }
  },

  /** Job progress of the first-run scan. */
  update(job) {
    if (!intro || !job) return;
    const p = Math.max(0, Math.min(1, Number(job.progress) || 0));
    if (scan) {
      if (job.step) scan.status.textContent = job.step;
      scan.pct.textContent = Math.round(p * 100) + ' %';
      scan.box.setAttribute('aria-valuenow', String(Math.round(p * 100)));
    } else {
      if (job.step) intro.status(job.step);
      intro.progress(p);
    }
  },

  /**
   * The app is ready: the intro's hand-over (it waits until the intro has settled - never cut
   * short), then a short fade, then destroy(). Resolves when #splash is hidden.
   */
  finish(onRelease) {
    if (finishing) return finishing;
    clearTimeout(fallbackTimer);
    const root = el();
    finishing = (async () => {
      if (!intro) mount({ variant: 'still', handedOver: true, sound: false });
      let landed = false;
      if (intro) {
        intro.progress(null);
        try { await intro.done(); } catch { /* fade anyway */ }
        // VELOX 4.1: the wordmark flies to its place in the sidebar (the app behind is already there and usable: the
        // overlay lets every click through while it lands); without a visible sidebar word it is the plain fade
        const target = sidebarWord();
        if (target && root && !root.hidden && motionOn()) {
          root.classList.add('landing');
          if (typeof onRelease === 'function') onRelease();
          try { landed = await intro.landOn(target); } catch { /* fade anyway */ }
        }
      }
      if (typeof onRelease === 'function') onRelease();
      if (root && !root.hidden) {
        root.classList.add('gone');
        await new Promise((r) => setTimeout(r, landed ? 160 : FADE_MS));
        root.hidden = true;
      }
      splash.dispose();
    })();
    return finishing;
  },

  /** Error / ended screens: no intro, no timers, no key listener, no audio context left behind. */
  dispose() {
    disposed = true;
    clearTimeout(fallbackTimer);
    if (intro) { try { intro.destroy(); } catch { /* ignore */ } intro = null; }
    scan = null;
  },

  /**
   * Einstellungen → Startanimation "Abspielen": the long intro over the app, whatever
   * settings.introMode says, with the sound if settings.startSound allows it (the click is the
   * gesture, so autoplay is allowed).
   * Esc / Überspringen jump to the end; then the usual hand-over and fade.
   */
  async preview(settings) {
    const root = el();
    if (!root || !stage() || preview.busy) return;
    preview.busy = true;
    const app = document.getElementById('app');
    const active = document.activeElement;
    app.setAttribute('inert', '');
    root.hidden = false;
    root.classList.remove('gone');
    root.dataset.preview = 'true';
    const s = settings || {};
    const p = VeloxIntro.mount(stage(), {
      variant: 'long', place: 'hero', sound: true, muted: s.startSound === false, statusText: 'Bereit',
      reducedMotion: s.motion === 'reduced' || s.motion === 'off' ? true : 'auto',
      onMuteChange: (muted) => { if (saveFn) saveFn({ startSound: !muted }); },
    });
    preview.intro = p;
    try { await p.done(); } catch { /* fade anyway */ }
    root.classList.add('gone');
    await new Promise((r) => setTimeout(r, FADE_MS));
    p.destroy();
    preview.intro = null;
    root.hidden = true;
    delete root.dataset.preview;
    if (!document.querySelector('.layer')) app.removeAttribute('inert');
    if (active && active.focus) active.focus({ preventScroll: true });
    preview.busy = false;
  },

  hide() {
    splash.dispose();
    const root = el();
    if (root) root.hidden = true;
  }
};
