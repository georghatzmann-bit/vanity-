// UI end-to-end tests of VELOX 4.2 (Helfer D): the PC-Doktor repairs - "Alles beheben" (ONE plan of the Plan-Motor, source doctor), the ONE preview
// with a card per repair, the result before / after, the single "Beheben" of a finding, "Alles rückgängig", and the switch "Doktor behebt Sicheres
// automatisch". Registered from run-ui-tests.mjs (registerDoctorFix); runs against the mock AND the real backend (both answer with the backend's own
// fixture PC "sick": the mock from tests/ui/doctor-sample.json, written by `pwsh tests/Run-Tests.ps1 -Only doctor`).
//   - the hero has "Alles beheben (n)" and says how many problems VELOX can repair and how many need the user
//   - the preview: a card per repair with the reason, risk, duration, restart yes/no, "Nicht rückgängig" where it is so; only safe cards ticked, the long
//     ones (Systemdateien, Laufwerk prüfen), the restart ones (Windows Update zurücksetzen) and the preference ones are not; "Das kannst nur du" says the
//     exact next step (drivers = vendor link only); the facts follow what is ticked (files deleted, restart)
//   - running it: ONE confirmation -> repairs -> the Doktor looks again -> "x von y Problemen behoben, z brauchen dich" with before / after
//   - a finding's own "Beheben" opens the same preview with that one repair; "Alles rückgängig" takes the reversible part back in one job
//   - the automatic switch is OFF, says what it does and never does, and turns the autofix flag of the Doktor's Wartungsaufgabe
export function registerDoctorFix(H) {
  const { test, assert, openApp, shot, overflow, api, MODE, toastText } = H;
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const OUT = process.env.VELOX_V42_SHOTS || '';   // set: also write the screenshots of the deliverable there
  const snap = async (page, name) => {
    await page.evaluate(() => { const t = document.getElementById('toasts'); if (t) t.querySelectorAll('.toast').forEach(x => x.remove()); const c = document.querySelector('[data-testid="pvg-cards"]'); for (let e = c; e; e = e.parentElement) if (e.scrollTop) e.scrollTop = 0; });
    await page.waitForTimeout(150);
    await shot(page, name); if (OUT) { const fs = await import('node:fs'); fs.mkdirSync(OUT, { recursive: true }); await page.screenshot({ path: OUT + '/' + name + '.png' }); } };
  const ready = async (page) => {
    await page.waitForSelector('.page-doctor [data-testid="doctor-top"]', { timeout: 60000 });
    await page.waitForSelector('[data-testid="doctor-fix-all"]:not([hidden])', { timeout: 60000 });
    await page.waitForFunction(() => !document.querySelector('[data-testid="doctor-progress"]:not([hidden])'), null, { timeout: 60000 });
  };
  // the repairs change the (fixture) PC for good - every test that repairs, schedules or heals runs on a backend of its own
  async function own(t, fn) {
    const s = await H.startServer();
    await api(s, 'POST', '/api/settings', { introMode: 'off', setup: { done: true }, advanced: 'all' });
    await api(s, 'POST', '/api/roadmap', { action: 'hide' });
    try { await fn(Object.assign({}, t, { server: s })); } finally { H.stopServer(s); }
  }
  const diag = (page) => { const m = []; page.on('console', (x) => { if (x.type() === 'error') m.push('console: ' + x.text()); }); page.on('pageerror', (e) => m.push('pageerror: ' + e.message)); return m; };
  const cards = (page) => page.$$eval('[data-testid="pvg-card"]', els => els.map(e => ({ id: e.dataset.fix, text: e.textContent, ticked: e.querySelector('input[type="checkbox"]').checked, badges: Array.from(e.querySelectorAll('.badge')).map(b => b.textContent) })));

  test('PC-Doktor Reparaturen: „Alles beheben“ im Hero, die EINE Vorschau mit einer Karte je Reparatur – Begründung, Risiko, Dauer, Neustart, „Nicht rückgängig“; nur Sicheres vorausgewählt', async (t) => {
    const page = await openApp(t, 'doctor');
    await ready(page);
    const n = Number(await page.textContent('[data-testid="doctor-fix-count"]'));
    assert(n >= 6, 'the button counts the repairs: ' + n);
    const sum = await page.textContent('[data-testid="doctor-fix-sum"]');
    assert(/kann VELOX für dich beheben/.test(sum) && /brauchen dich/.test(sum), 'the hero says what VELOX can do and what needs the user: ' + sum);
    assert(/Untersuchen ändert nichts/.test(await page.textContent('.page-doctor .dr-readonly')), 'the read-only line is honest about repairs now');
    assert(await page.$('[data-testid="doctor-fixcard"]'), 'the overview lists what VELOX can repair');
    await snap(page, 'state-doctor-fixall-hero');
    await page.$eval('[data-testid="doctor-fixcard"]', (e) => e.scrollIntoView({ block: 'center' }));
    await snap(page, 'state-doctor-fixcard');
    await page.evaluate(() => window.scrollTo(0, 0)); await page.$eval('.page-doctor', (e) => e.scrollIntoView({ block: 'start' }));
    await page.click('[data-testid="doctor-fix-all"]');
    await page.waitForSelector('[data-testid="pvg-cards"]', { timeout: 30000 });
    const cs = await cards(page);
    const by = Object.fromEntries(cs.map(c => [c.id, c]));
    for (const id of ['free-space', 'trim', 'defender-signatures', 'firewall-on', 'fivem-cache', 'time-sync', 'power-balanced', 'update-repair', 'system-files', 'fast-startup-off', 'disk-check', 'disk-check-boot']) assert(by[id], 'card ' + id + ' (have ' + cs.map(c => c.id).join(',') + ')');
    assert(cs.map(c => c.ticked).join() === cs.map(c => c.ticked).sort((a, b) => b - a).join(), 'the ticked (safe) cards come first, the ones the user adds come last: ' + cs.map(c => c.id + (c.ticked ? '+' : '-')).join(' '));
    for (const id of ['free-space', 'trim', 'defender-signatures', 'firewall-on', 'fivem-cache', 'time-sync', 'power-balanced']) assert(by[id].ticked, id + ' is ticked (safe)');
    for (const id of ['update-repair', 'system-files', 'disk-check', 'disk-check-boot', 'fast-startup-off']) assert(!by[id].ticked, id + ' is NOT ticked (long / restart / a preference)');
    assert(by['free-space'].badges.some(b => /Nicht rückgängig/.test(b)) && by['free-space'].badges.some(b => /Löscht Dateien/.test(b)), 'free-space: says it deletes and cannot be undone: ' + by['free-space'].badges.join('|'));
    assert(by['free-space'].badges.some(b => /Min\./.test(b)) && by['free-space'].badges.some(b => /Sicher/.test(b)) && by['free-space'].badges.some(b => /Kein Neustart/.test(b)), 'free-space: duration, risk, restart: ' + by['free-space'].badges.join('|'));
    assert(by['update-repair'].badges.some(b => /Neustart nötig/.test(b)) && by['update-repair'].badges.some(b => /Mittel/.test(b)), 'update-repair: restart + risk Mittel');
    assert(by['fast-startup-off'].badges.some(b => /Rückgängig möglich/.test(b)), 'the reversible one says so');
    assert(by['system-files'].badges.some(b => /Dauert länger/.test(b)), 'the long one says so');
    assert(/Wegen|Löscht nur|Schaltet/.test(by['free-space'].text) && /Behebt:/.test(by['free-space'].text), 'every card says why and for which finding');
    // what only the user can do - with the exact next step; never a driver install
    const man = await page.$$eval('[data-testid="pvg-manual-item"]', els => els.map(e => e.textContent));
    assert(man.length >= 4, 'braucht dich: ' + man.length);
    assert(man.some(x => /Dateien jetzt sichern/.test(x)), 'failing SSD: back up first');
    assert(man.some(x => /installiert nie Treiber/.test(x)), 'drivers: VELOX never installs them');
    assert(man.some(x => /BIOS/.test(x)), 'BIOS findings point to the BIOS area');
    // the facts follow what is ticked
    const facts = async () => page.$$eval('.pvw-facts li', els => els.map(e => e.textContent).join(' | '));
    let f = await facts();
    assert(/Gelöschte Dateien kommen nicht zurück/.test(f) && /Ein Neustart ist nicht nötig/.test(f) && /mittleres Risiko|Nichts Riskantes/.test(f), 'facts: ' + f);
    const confirm0 = await page.textContent('[data-testid="pvw-confirm"]');
    const base = Number((/\((\d+)\)/.exec(confirm0) || [])[1]);
    assert(base === cs.filter(c => c.ticked).length, 'the button counts the ticked cards: ' + confirm0);
    await page.click('[data-testid="pvg-tick-update-repair"]');
    f = await facts();
    assert(/Neustart empfohlen/.test(f) && /mittleres Risiko/.test(f), 'ticking Windows Update zurücksetzen: restart + risk Mittel: ' + f);
    assert(Number((/\((\d+)\)/.exec(await page.textContent('[data-testid="pvw-confirm"]')) || [])[1]) === base + 1, 'count +1');
    await page.click('[data-testid="pvg-tick-update-repair"]');
    await page.click('[data-testid="pvg-tick-free-space"]');
    f = await facts();
    assert(!/Platz schaffen/.test(f.split(' | ').filter(x => /Gelöschte Dateien/.test(x)).join('')), 'unticking free-space: it is no longer named among the deleted files: ' + f);
    await page.click('[data-testid="pvg-tick-free-space"]');
    await page.setViewportSize({ width: 1360, height: 1180 });
    await page.waitForTimeout(300);
    await snap(page, 'state-doctor-fixall-preview');
    await page.setViewportSize({ width: 1360, height: 880 });
    assert((await overflow(page)).doc <= 1, 'no horizontal overflow');
    await page.setViewportSize({ width: 900, height: 600 });
    await page.waitForTimeout(300);
    assert((await overflow(page)).doc <= 1 && (await page.$eval('[data-testid="pvw-confirm"]', e => { const r = e.getBoundingClientRect(); return r.right <= innerWidth && r.bottom <= innerHeight; })), 'at 900x600 the preview still fits and the button is reachable');
    await page.setViewportSize({ width: 1360, height: 880 });
    // cancel: nothing happened
    const before = (await api(t.server, 'GET', '/api/plan/runs')).json.runs.length;
    await page.click('[data-testid="pvw-cancel"]');
    await sleep(400);
    assert((await api(t.server, 'GET', '/api/plan/runs')).json.runs.length === before, 'cancel changes nothing');
    // the check rows of "Windows & Sicherheit" carry the repair of their finding; UAC, SmartScreen, Secure Boot and the Windows version have none
    await page.click('.dr-tab[data-area="security"]');
    await page.waitForSelector('[data-testid="doctor-checks"]');
    const chkFix = await page.$$eval('[data-check="firewall"] [data-fix="repair"]', els => els.map(e => e.dataset.fixid));
    assert(chkFix.join() === 'firewall-on', 'the firewall row in the Schutz list has its own "Beheben": ' + chkFix.join());
    assert(!(await page.$('[data-check="uac"] [data-fix="repair"]')) && !(await page.$('[data-check="secureboot"] [data-fix="repair"]')), 'UAC and Secure Boot: no repair (the user\'s own switch / the BIOS)');
  });

  test('PC-Doktor Reparaturen: eine Bestätigung, dann Beheben, automatisch erneut untersuchen, vorher/nachher mit „braucht dich“ und der genauen nächsten Aktion; Alles rückgängig', async (t0) => { await own(t0, async (t) => {
    const page = await openApp(t, 'doctor');
    const dg = diag(page);
    await ready(page);
    const topBefore = await page.$$eval('[data-testid="doctor-top"] .dr-top-item', els => els.map(e => e.dataset.finding));
    await page.click('[data-testid="doctor-fix-all"]');
    await page.waitForSelector('[data-testid="pvg-cards"]', { timeout: 30000 });
    await page.click('[data-testid="pvg-tick-fast-startup-off"]');   // a reversible one, so "Alles rückgängig" has something to take back
    if (MODE === 'real') await page.click('[data-testid="pvg-tick-update-repair"]');   // tried and not enough: the finding stays, with the next step
    await page.click('[data-testid="pvw-confirm"]');
    try { await page.waitForSelector('[data-testid="doctor-result"]', { timeout: 120000 }); } catch (e) { throw new Error('no result card: ' + (await toastText(page)) + ' | ' + dg.join(' ; ') + ' | ' + (await page.textContent('.page-doctor')).replace(/\s+/g, ' ').slice(0, 300)); }
    await page.waitForFunction(() => !document.querySelector('.layer .job') || !!document.querySelector('.layer:not(.closing) .job .job-close:not([hidden])'), null, { timeout: 30000 });
    if (await page.$('.layer:not(.closing) .job .job-close:not([hidden])')) await page.click('.layer:not(.closing) .job .job-close');
    const head = await page.textContent('[data-testid="doctor-result-headline"]');
    assert(/^\d+ von \d+ Problemen behoben/.test(head) && /\d+ brauchen dich/.test(head), 'headline "x von y Problemen behoben, z brauchen dich": ' + head);
    assert(/Als Nächstes: /.test(await page.textContent('[data-testid="doctor-result-sub"]')), 'and what comes next is named under it');
    const ba = async (sel) => (await page.textContent(sel)).replace(/\s+/g, ' ');
    assert(/[1-9]\d* kritisch/.test(await ba('[data-testid="doctor-before"]')), 'before: the critical areas are counted: ' + await ba('[data-testid="doctor-before"]'));
    assert(/\d+ zum Prüfen/.test(await ba('[data-testid="doctor-after"]')), 'after is counted too');
    const m = /^(\d+) von (\d+) Problemen behoben/.exec(head);
    assert(Number(m[1]) >= 4 && Number(m[2]) > Number(m[1]), 'at least four fixed, some left: ' + head);
    assert(await page.$('[data-testid="doctor-before"]') && await page.$('[data-testid="doctor-after"]'), 'before and after');
    const sc = await page.textContent('[data-testid="doctor-result-score"]');
    const sm = /PC-Score: (\d+) → (\d+)/.exec(sc);
    assert(sm && Number(sm[2]) >= Number(sm[1]) && /keine FPS/.test(sc), 'the PC-Score before / after, honest about what it counts: ' + sc);
    const fixedIds = await page.$$eval('[data-testid="doctor-result-fixed"] [data-finding]', els => els.map(e => e.dataset.finding));
    for (const id of ['disk-full-c', 'trim-off', 'sec-signatures', 'sec-firewall', 'power-saver', 'time-stale']) assert(fixedIds.includes(id), id + ' is fixed: ' + fixedIds.join(','));
    assert(await page.$('[data-testid="doctor-result-done"] [data-finding="crash-app-fivem"]'), 'the FiveM cache is done, but honestly "Wirkung zeigt sich später"');
    const open = await page.$$eval('[data-testid="doctor-result-open"] [data-finding]', els => els.map(e => ({ id: e.dataset.finding, state: e.dataset.state, text: e.textContent })));
    const up = open.find(o => o.id === 'updates-old');
    assert(up && (MODE === 'real' ? up.state === 'notFixed' : ['notFixed', 'needsYou'].includes(up.state)) && /Windows Update/.test(up.text), 'updates stay open (a reset installs no updates), with the next action: ' + (up && up.state + ' ' + up.text));
    if (MODE === 'real') assert(/versucht/.test(up.text), 'it says VELOX tried: ' + up.text);
    const dk = open.find(o => o.id === 'disk-failing');
    assert(dk && dk.state === 'needsYou' && /Dateien jetzt sichern/.test(dk.text), 'hardware needs the user: ' + (dk && dk.text));
    assert(/Hersteller|Treiber/.test(open.find(o => o.id === 'gpu-driver-old').text) && await page.$('[data-testid="doctor-result-open"] [data-finding="gpu-driver-old"] a[href^="https://"]'), 'the driver: only a link to the vendor');
    assert(await page.$('[data-testid="doctor-result-open"] [data-finding="sec-secureboot"] [data-fix="page"][data-page="bios"]'), 'BIOS: a button to the BIOS area');
    // the Doktor looked again: what is repaired is gone from the top and the button counts less
    const topAfter = await page.$$eval('[data-testid="doctor-top"] .dr-top-item', els => els.map(e => e.dataset.finding));
    assert(!topAfter.includes('trim-off'), 'the repaired finding is gone');
    const left = Number(await page.textContent('[data-testid="doctor-fix-count"]'));
    assert(left < 9, 'fewer repairs left: ' + left);
    await snap(page, 'state-doctor-fixall-result');
    assert((await overflow(page)).doc <= 1, 'no horizontal overflow');
    // Alles rückgängig: the reversible part (Schnellstart) is back, in ONE job
    assert(await page.$('[data-testid="doctor-result-undo"]'), 'undo offered');
    const runsBefore = (await api(t.server, 'GET', '/api/plan/runs')).json.runs;
    assert(runsBefore[0].source === 'doctor' && runsBefore[0].undoable, 'the run is a plan run of the source doctor');
    await page.click('[data-testid="doctor-result-undo"]');
    await page.waitForFunction(() => document.querySelector('[data-testid="doctor-result"]').dataset.state === 'undone', null, { timeout: 60000 });
    assert(/zurückgenommen/i.test(await page.textContent('[data-testid="doctor-result-headline"]')), 'says it is taken back');
    const st = (await api(t.server, 'GET', '/api/state')).json.statuses;
    assert(st['power.fast-startup-off'] !== 'applied', 'Schnellstart is back to default');
    assert((await api(t.server, 'GET', '/api/plan/runs')).json.runs[0].undone === true, 'the run is marked undone');
  }); });

  test('PC-Doktor Reparaturen: „Beheben“ an einem Befund öffnet dieselbe Vorschau mit genau dieser Reparatur', async (t0) => { await own(t0, async (t) => {
    const page = await openApp(t, 'doctor');
    await ready(page);
    await page.click('.dr-tab[data-area="disks"]');
    await page.waitForSelector('[data-finding="trim-off"]');
    assert(await page.$('[data-finding="trim-off"] [data-fix="repair"][data-fixid="trim"]'), 'TRIM finding has its own "Beheben"');
    assert(!(await page.$('[data-finding="disk-failing"] [data-fix="repair"]')), 'a failing drive has no repair - never pretend');
    await page.click('[data-finding="trim-off"] [data-fix="repair"][data-fixid="trim"]');
    await page.waitForSelector('[data-testid="pvg-cards"]', { timeout: 30000 });
    const cs = await cards(page);
    assert(cs.length === 1 && cs[0].id === 'trim' && cs[0].ticked, 'exactly the one repair, ticked: ' + cs.map(c => c.id));
    assert(!(await page.$('[data-testid="pvg-manual-item"]')), 'no "braucht dich" list for a single repair');
    assert(/Beheben \(1\)/.test(await page.textContent('[data-testid="pvw-confirm"]')), 'button says Beheben (1)');
    await page.click('[data-testid="pvw-confirm"]');
    await page.waitForSelector('[data-testid="doctor-result"]', { timeout: 120000 });
    assert(await page.$('[data-testid="doctor-result-fixed"] [data-finding="trim-off"]'), 'TRIM is fixed');
    const runs = (await api(t.server, 'GET', '/api/plan/runs')).json.runs;
    assert(runs[0].source === 'doctor' && /TRIM/.test(runs[0].label), 'run label: ' + runs[0].label);
    // the second link in a finding: a finding with two repairs shows the name of each
    await page.click('[data-testid="doctor-result-close"]');
    await page.click('.dr-tab[data-area="security"]');
    await page.waitForSelector('[data-finding="updates-old"]');
    const lbls = await page.$$eval('[data-finding="updates-old"] [data-fix="repair"]', els => els.map(e => e.textContent));
    assert(lbls.length === 2 && lbls.every(l => /^Beheben: /.test(l.trim())), 'two repairs are told apart: ' + lbls.join('|'));
  }); });

  test('PC-Doktor Reparaturen: „Doktor behebt Sicheres automatisch“ – standardmäßig AUS, sagt was es tut und nie tut, schaltet nur den Schalter der Wartungsaufgabe', async (t0) => { await own(t0, async (t) => {
    const page = await openApp(t, 'doctor');
    await ready(page);
    const card = '[data-testid="doctor-auto"]';
    await page.waitForSelector(card + ' [data-testid="doctor-auto-switch"]');
    await page.waitForFunction(() => { const s = document.querySelector('[data-testid="doctor-auto-switch"]'); return s && !s.disabled; }, null, { timeout: 15000 });
    assert(await page.getAttribute('[data-testid="doctor-auto-switch"]', 'aria-checked') === 'false', 'OFF by default');
    const txt = await page.textContent(card);
    assert(/Standardmäßig aus/.test(txt) && /Macht nie: Dateien löschen, Treiber installieren, neu starten/.test(txt) && /Administratorrechte/.test(txt), 'says what it does and never does: ' + txt.slice(0, 200));
    let d = (await api(t.server, 'GET', '/api/maintenance')).json.items.find(i => i.id === 'doctor');
    assert(d.schedule.autofix === false && d.schedule.enabled === false, 'the schedule starts off, autofix false');
    assert(!('autofix' in (await api(t.server, 'GET', '/api/maintenance')).json.items.find(i => i.id === 'clean').schedule), 'only the Doktor item has the field');
    await page.$eval(card, (e) => e.scrollIntoView({ block: 'center' }));
    await snap(page, 'state-doctor-auto-off');
    await page.click('[data-testid="doctor-auto-switch"]');
    await page.waitForFunction(() => document.querySelector('[data-testid="doctor-auto-switch"]').getAttribute('aria-checked') === 'true', null, { timeout: 30000 });
    await page.waitForFunction(() => /^An/.test(document.querySelector('[data-testid="doctor-auto-status"]').textContent), null, { timeout: 15000 });
    d = (await api(t.server, 'GET', '/api/maintenance')).json.items.find(i => i.id === 'doctor');
    assert(d.schedule.enabled === true && d.schedule.autofix === true && d.schedule.freq === 'weekly', 'weekly, autofix on: ' + JSON.stringify(d.schedule));
    // it is a journalled schedule change: the Verlauf can take it back
    const b = (await api(t.server, 'GET', '/api/timeline')).json;
    assert(JSON.stringify(b).includes('Wartung'), 'in the Verlauf');
    // "Jetzt einmal ausführen": the Wartung's own run of the Doktor item, started from the card
    await page.waitForSelector('[data-testid="doctor-auto-run"]:not([hidden])', { timeout: 10000 });
    await page.click('[data-testid="doctor-auto-run"]');
    await page.waitForFunction(() => /Doktor-Lauf fertig/.test(document.getElementById('toasts').textContent), null, { timeout: 90000 });
    assert(/kritisch|behoben|Nichts Sicheres/.test(await toastText(page)), 'the toast says what the run did: ' + await toastText(page));
    await page.waitForFunction(() => !document.querySelector('.layer .job'), null, { timeout: 30000 });
    if (MODE === 'real') {
      // the run did what the Wartung would: only the safe, small things - and the maintenance log says what was repaired
      const last = (await api(t.server, 'GET', '/api/maintenance')).json.items.find(i => i.id === 'doctor').last;
      assert(last && /\d+ von \d+ Problemen behoben/.test(last.summary), 'the log says what was repaired: ' + (last && last.summary));
      const st = (await api(t.server, 'GET', '/api/state')).json.statuses;
      assert(st['power.fast-startup-off'] !== 'applied', 'the automatic run never touched a preference (Schnellstart)');
      const runs = (await api(t.server, 'GET', '/api/plan/runs')).json.runs;
      assert(runs[0].source === 'doctor' && /Sicheres automatisch beheben/.test(runs[0].label), 'it ran as a plan of the source doctor: ' + runs[0].label);
    }
    await page.click('[data-testid="doctor-auto-switch"]');
    await page.waitForFunction(() => /^Aus/.test(document.querySelector('[data-testid="doctor-auto-status"]').textContent) && !document.querySelector('[data-testid="doctor-auto-switch"]').disabled, null, { timeout: 40000 });
    assert(await page.getAttribute('[data-testid="doctor-auto-switch"]', 'aria-checked') === 'false', 'the switch shows OFF');
    d = (await api(t.server, 'GET', '/api/maintenance')).json.items.find(i => i.id === 'doctor');
    assert(d.schedule.autofix === false && d.schedule.enabled === false, 'off again: ' + JSON.stringify(d.schedule) + ' | ' + await toastText(page));
  }); });

  test('PC-Doktor Reparaturen: auch in der einfachen Ansicht (ohne „Erweitert“) – Knopf, Vorschau, Automatik-Karte; 900x600 ohne Überlauf', async (t) => {
    const page = await openApp(t, 'doctor', { einfach: true, viewport: { width: 900, height: 600 } });
    await ready(page);
    assert(await page.$('[data-testid="doctor-fix-all"]:not([hidden])') && await page.$('[data-testid="doctor-auto"]'), 'button and automatic card are part of the simple view');
    assert((await overflow(page)).doc <= 1, 'the page fits at 900x600: ' + JSON.stringify(await overflow(page)));
    await page.click('[data-testid="doctor-fix-all"]');
    await page.waitForSelector('[data-testid="pvg-cards"]', { timeout: 30000 });
    await page.waitForTimeout(700);   // the drawer has slid in
    assert((await overflow(page)).doc <= 1, 'the preview fits at 900x600');
    assert(await page.$eval('[data-testid="pvw-confirm"]', e => { const r = e.getBoundingClientRect(); return r.right <= innerWidth && r.bottom <= innerHeight && !e.disabled; }), 'the confirm button is reachable');
    await page.click('[data-testid="pvw-cancel"]');
  }, { einfach: true });

  test('PC-Doktor Reparaturen: ein gesunder PC hat keinen „Alles beheben“-Knopf', async (t) => {
    await api(t.server, 'POST', '/__mock/doctor', { fixture: 'healthy' });
    try {
    const page = await openApp(t, 'doctor');
    await page.waitForSelector('.page-doctor [data-testid="doctor-top"]', { timeout: 60000 });
    await page.waitForFunction(() => !document.querySelector('[data-testid="doctor-progress"]:not([hidden])'), null, { timeout: 60000 });
    await page.waitForTimeout(500);
    assert(await page.$eval('[data-testid="doctor-fix-all"]', e => e.hidden), 'no repair button when there is nothing to repair');
    assert(!(await page.$('[data-testid="doctor-fixcard"]')), 'no repair card');
    assert(await page.$('[data-testid="doctor-auto"]'), 'the automatic switch is there anyway (it only ever acts on findings)');
    } finally { await api(t.server, 'POST', '/__mock/doctor', { fixture: 'sick' }); }
  }, { mockOnly: true });   // the real backend's fixture PC is chosen by the machine (sick off Windows); the mock can switch
}
