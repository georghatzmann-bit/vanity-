// UI end-to-end tests of VELOX 3 step D: the Netzwerk-Optimierer (Einfach: test -> verdict -> optimise -> honest before/after;
// Profi: adapters, DNS, TCP/IP, MTU, live latency, DSCP rule, Verlauf, Zurücksetzen) and the BIOS-Check (Einfach) / BIOS Profi.
// Registered from run-ui-tests.mjs (registerNet); runs against the mock AND the real backend (Velox.ps1 -Simulate).
export function registerNet(H) {
  const { test, assert, openApp, goPage, toastText, shot, overflow, api } = H;
  const E = { einfach: true };
  const netState = async (t) => (await api(t.server, 'GET', '/api/net/state')).json;
  const statuses = async (t) => (await api(t.server, 'GET', '/api/state')).json.statuses;
  async function settled(page, timeout = 90000) {
    await page.waitForFunction(() => window.__velox && !window.__velox.busy && !window.__velox.settling && !document.querySelector('.layer .job[data-job="running"]'), null, { timeout });
    if (await page.$('.layer:not(.closing) .job .job-close:not([hidden])')) await page.click('.layer:not(.closing) .job .job-close');
    await page.waitForFunction(() => !document.querySelector('.layer .job'), null, { timeout: 8000 });
  }
  async function clearToasts(page) { await page.evaluate(() => { for (const t of document.querySelectorAll('#toasts .toast')) t.remove(); }); }
  async function toastUndo(page) {
    await page.waitForFunction(() => [...document.querySelectorAll('#toasts .toast')].some(t => /Rückgängig/.test(t.textContent) && t.querySelector('button:not([aria-label*="chließen"])')), null, { timeout: 30000 });
    const handle = await page.evaluateHandle(() => [...document.querySelectorAll('#toasts .toast')].filter(t => /Rückgängig/.test(t.textContent)).pop().querySelector('.toast-action, button:not([aria-label*="chließen"])'));
    await handle.asElement().click();
    await page.waitForFunction(() => /Rückgängig gemacht/.test(document.getElementById('toasts').textContent), null, { timeout: 60000 });
    await settled(page);
    await clearToasts(page);
  }
  async function resetNet(t) {
    // earlier tests of the shared server must not leave network tweaks on: the plan would skip them
    const boot = (await api(t.server, 'GET', '/api/bootstrap')).json;
    const st = await statuses(t);
    const ids = (boot.tweaks || []).filter(x => /^network\./.test(x.id) && (x.kind || 'toggle') === 'toggle' && st[x.id] === 'applied').map(x => x.id);
    if (ids.length) {
      const r = await api(t.server, 'POST', '/api/jobs', { type: 'revert', params: { ids, label: 'test reset' } });
      for (let i = 0; i < 120; i++) { const j = await api(t.server, 'GET', '/api/jobs/' + r.json.jobId); if (j.json && j.json.status && j.json.status !== 'running' && j.json.status !== 'queued') break; await new Promise(x => setTimeout(x, 500)); }
    }
  }

  test('Netzwerk (Einfach): testen, Urteil in einfachen Worten, Plan ansehen, optimieren, ehrliches Vorher/Nachher, alles rückgängig', async (t) => {
    await resetNet(t);
    const page = await openApp(t, 'network');
    await page.waitForSelector('[data-testid="net-hero"]');
    assert(/Netzwerk testen/.test(await page.textContent('[data-testid="net-test"]')), 'the big button');
    assert((await page.$$('[data-testid="net-test"]')).length === 1, 'one big button');
    const before = await statuses(t);
    await page.click('[data-testid="net-test"]');
    await page.waitForSelector('[data-testid="net-verdict"]', { timeout: 120000 });
    await settled(page);
    const v = await page.$eval('[data-testid="net-verdict"]', e => ({ title: e.querySelector('.nw-verdict-title').textContent, tiles: [...e.querySelectorAll('.nw-tile')].map(x => x.dataset.tile + '=' + x.querySelector('.nw-tile-v').textContent) }));
    assert(/^Dein (Netz|Ping)|Zu viel|Pakete|Keine Verbindung/.test(v.title), 'plain verdict: ' + v.title);
    assert(v.tiles.length === 5 && v.tiles.every(x => /\d|[A-F]/.test(x.split('=')[1])), 'five tiles with numbers: ' + v.tiles);
    assert(!!(await page.$('[data-testid="net-findings"] li')), 'findings in words');
    assert(/Router/.test(await page.textContent('.nw-fine')) || /Router/.test(await page.textContent('[data-testid="net-findings"]')), 'says what VELOX cannot do (router)');
    await shot(page, 'v3-net-einfach-result-1360');
    // the preview: real count, every item with a reason, cancelling changes nothing
    await page.click('[data-testid="net-optimize"]');
    await page.waitForSelector('[data-testid="net-preview"]');
    const n = Number(await page.textContent('[data-testid="net-plan-count"]'));
    assert(n >= 3, 'preview count ' + n);
    assert((await page.$$('[data-testid="net-plan"] .nw-plan-item')).length >= 3, 'every item listed');
    assert(/Alles wird gesichert/.test(await page.textContent('[data-testid="net-preview"]')), 'says it is saved');
    await shot(page, 'v3-net-einfach-preview-1360');
    await page.click('[data-testid="net-cancel"]');
    await page.waitForFunction(() => !document.querySelector('[data-testid="net-preview"]'), null, { timeout: 5000 });
    const afterCancel = await statuses(t);
    assert(Object.keys(afterCancel).filter(k => /^network\./.test(k) && afterCancel[k] === 'applied').length === Object.keys(before).filter(k => /^network\./.test(k) && before[k] === 'applied').length, 'cancel changes nothing');
    const backups0 = (await api(t.server, 'GET', '/api/backups')).json.backups.length;
    await page.click('[data-testid="net-optimize"]');
    await page.waitForSelector('[data-testid="net-confirm"]');
    await page.click('[data-testid="net-confirm"]');
    await page.waitForSelector('[data-testid="net-compare"]', { timeout: 240000 });
    await settled(page);
    const cmp = await page.$eval('[data-testid="net-compare"]', e => ({ head: e.querySelector('[data-testid="net-compare-headline"]').textContent, rows: [...e.querySelectorAll('.nw-cmp-row')].map(r => r.dataset.key + ':' + r.dataset.verdict + ':' + r.querySelector('.nw-chip').textContent) }));
    assert(cmp.rows.length >= 4, 'before/after rows: ' + cmp.rows);
    const ping = cmp.rows.find(r => r.startsWith('ping:'));
    assert(/same:gleich \(Messschwankung\)/.test(ping), 'a ping difference inside the noise is said to be noise: ' + ping);
    assert(/Messschwankung|besser/.test(cmp.head), 'honest headline: ' + cmp.head);
    assert(!/schneller|Boost|FPS/i.test(cmp.head), 'no promises: ' + cmp.head);
    const after = await statuses(t);
    assert(after['network.do-bg-limit'] === 'applied', 'the safe tweak is on');
    assert((await api(t.server, 'GET', '/api/backups')).json.backups.length > backups0, 'one journal written');
    assert((await netState(t)).tcp.autoTuning === 'normal' || (await netState(t)).tcp.autoTuning, 'auto-tuning read');
    await shot(page, 'v3-net-einfach-compare-1360');
    await clearToasts(page);
    await page.click('[data-testid="net-undo"]');
    await page.waitForFunction(() => /Rückgängig gemacht/.test(document.getElementById('toasts').textContent), null, { timeout: 90000 });
    await settled(page);
    const back = await statuses(t);
    assert(back['network.do-bg-limit'] !== 'applied', 'Alles rückgängig brings the tweaks back');
    assert((await netState(t)).tcp.autoTuning === 'restricted', 'auto-tuning back to what it was');
    assert((await page.textContent('[data-testid="net-compare"]')).includes('Zurückgenommen'), 'says it is undone');
  }, E);

  test('Netzwerk (Profi): Adapter, DNS vergleichen und eigene Liste je Adapter, TCP/IP mit Auto-Tuning, MTU-Test und Setzen, alles mit Rückgängig', async (t) => {
    await resetNet(t);
    const page = await openApp(t, 'network');
    await page.waitForSelector('[data-tab="adapters"]');
    assert((await page.$$('.nw-tabs [role="tab"]')).length === 8, 'eight tabs');
    // adapters
    await page.click('[data-tab="adapters"]');
    await page.waitForSelector('[data-testid="net-adapters"] .nw-adapter');
    assert((await page.$$('[data-testid="net-adapters"] .nw-adapter')).length === 2, 'virtual adapters are hidden by default');
    const a = await page.$eval('[data-testid="net-adapters"] .nw-adapter[data-kind="ethernet"]', e => e.textContent);
    assert(/192\.168\.178\.23/.test(a) && /1500/.test(a) && /Realtek/.test(a), 'IP, MTU, driver: ' + a.slice(0, 160));
    await page.click('text=Virtuelle Adapter zeigen');
    assert((await page.$$('[data-testid="net-adapters"] .nw-adapter')).length === 3, 'virtual adapters on request');
    await shot(page, 'v3-net-profi-adapters-1360');
    // DNS: benchmark with an own server, then set an own list on the adapter, then back to automatic
    await page.click('[data-tab="dns"]');
    await page.waitForSelector('[data-testid="net-dns-extra"]');
    await page.fill('[data-testid="net-dns-extra"]', '9.9.9.10');
    await page.click('[data-testid="net-dns-bench"]');
    await page.waitForSelector('[data-testid="net-dns-table"] .nw-trow[data-id]', { timeout: 120000 });
    await settled(page);
    const rows = await page.$$eval('[data-testid="net-dns-table"] .nw-trow[data-id]', r => r.map(x => x.dataset.id));
    assert(rows.length >= 4 && rows.includes('cloudflare'), 'benchmark rows: ' + rows);
    assert(rows.some(x => /^extra/.test(x)), 'the own server is part of the benchmark: ' + rows);
    assert(!!(await page.$('[data-testid="net-dns-table"] .nw-trow.is-fast')), 'the fastest is marked');
    await shot(page, 'v3-net-profi-dns-1360');
    await page.fill('[data-testid="net-dns-extra"]', '9.9.9.9 149.112.112.112');
    await clearToasts(page);
    await page.click('[data-testid="net-dns-own-set"]');
    await page.waitForFunction(() => /DNS gesetzt/.test(document.getElementById('toasts').textContent), null, { timeout: 60000 });
    await settled(page);
    let eth = (await netState(t)).adapters.find(x => x.kind === 'ethernet' && !x.virtual);
    assert(eth.dnsStatic.join(',') === '9.9.9.9,149.112.112.112', 'static DNS set on the adapter: ' + eth.dnsStatic);
    await toastUndo(page);
    eth = (await netState(t)).adapters.find(x => x.kind === 'ethernet' && !x.virtual);
    assert(eth.dnsStatic.length === 0, 'Rückgängig = automatic again');
    await clearToasts(page);
    await page.fill('[data-testid="net-dns-extra"]', '9.9.9.9 nonsense');
    await page.click('[data-testid="net-dns-own-set"]');
    assert(/Bitte ein bis vier IP-Adressen/.test(await toastText(page)), 'a wrong address is refused in words');
    // TCP/IP: explanations, auto-tuning fix with undo
    await page.click('[data-tab="tcp"]');
    // VELOX 4: the TCP/IP switches are catalog tweaks - they exist once (Optimieren > Anpassungen); here a count and the link
    await page.waitForSelector('[data-testid="net-tcp-link"]');
    assert(!(await page.$('.page[data-page="network"] .trow')), 'no catalog switches on the Netzwerk page');
    assert(/\d+ von \d+ TCP\/IP-Schaltern/.test(await page.textContent('[data-testid="net-tcp-count"]')), 'says how many are on: ' + await page.textContent('[data-testid="net-tcp-count"]'));
    await page.waitForSelector('[data-testid="net-at-fix"]');
    assert((await page.getAttribute('[data-testid="net-autotuning"]', 'data-level')) === 'restricted', 'auto-tuning level shown');
    await clearToasts(page);
    await page.click('[data-testid="net-at-fix"]');
    await page.waitForFunction(() => /Auf „normal“ gestellt/.test(document.getElementById('toasts').textContent), null, { timeout: 60000 });
    await settled(page);
    assert((await netState(t)).tcp.autoTuning === 'normal', 'auto-tuning normal');
    await toastUndo(page);
    assert((await netState(t)).tcp.autoTuning === 'restricted', 'Rückgängig = as before');
    // MTU: measure, set, undo
    await page.click('[data-tab="mtu"]');
    await page.click('[data-testid="net-mtu-test"]');
    await page.waitForSelector('[data-testid="net-mtu-result"]', { timeout: 120000 });
    await settled(page);
    assert((await page.getAttribute('[data-testid="net-mtu-result"]', 'data-rec')) === 'lower', 'the path takes less than the adapter');
    await clearToasts(page);
    await page.click('[data-testid="net-mtu-apply"]');
    await page.waitForFunction(() => /MTU ist 1492/.test(document.getElementById('toasts').textContent), null, { timeout: 60000 });
    await settled(page);
    assert((await netState(t)).adapters.find(x => x.kind === 'ethernet' && !x.virtual).mtu === 1492, 'MTU set');
    await toastUndo(page);
    assert((await netState(t)).adapters.find(x => x.kind === 'ethernet' && !x.virtual).mtu === 1500, 'MTU back');
    await clearToasts(page);
    await page.fill('[data-testid="net-mtu-manual"]', '100');
    await page.click('[data-testid="net-mtu-set"]');
    assert(/Ungültige MTU/.test(await toastText(page)), 'a silly MTU is refused');
    await shot(page, 'v3-net-profi-mtu-1360');
  });

  test('Netzwerk (Profi): Latenz live, DSCP-Regel anlegen und entfernen, was VELOX nicht kann, Verlauf, Zurücksetzen mit Warnung und Rückgängig für hosts', async (t) => {
    const page = await openApp(t, 'network');
    await page.waitForSelector('[data-tab="game"]');
    // two tests first so the Verlauf has something and "Vorher" exists
    await page.click('[data-testid="net-test"]');
    await page.waitForSelector('[data-testid="net-verdict"]', { timeout: 120000 });
    await settled(page);
    // live graph
    await page.click('[data-tab="game"]');
    await page.waitForSelector('[data-testid="net-live-toggle"]');
    await page.click('[data-testid="net-live-toggle"]');
    await page.waitForFunction(() => { const s = document.querySelector('[data-testid="net-live-stats"]'); return s && /Jetzt\s*\d+/.test(s.textContent); }, null, { timeout: 20000 });
    await page.waitForTimeout(2200);
    const px = await page.$eval('[data-testid="net-graph"]', c => { const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i] > 0) n++; return n; });
    assert(px > 200, 'the graph is drawn: ' + px);
    await shot(page, 'v3-net-profi-live-1360');
    await page.click('[data-testid="net-live-toggle"]');
    assert(/Starten/.test(await page.textContent('[data-testid="net-live-toggle"]')), 'stopped');
    // DSCP rule
    await clearToasts(page);
    await page.fill('[data-testid="net-qos-exe"]', 'bad;name');
    await page.click('[data-testid="net-qos-add"]');
    assert(/Programmname fehlt/.test(await toastText(page)), 'a wrong name is refused');
    await page.fill('[data-testid="net-qos-exe"]', 'GTA5.exe');
    await page.click('[data-testid="net-qos-add"]');
    await page.waitForSelector('[data-testid="net-qos-rules"] .nw-rule[data-name="VELOX-GTA5"]', { timeout: 60000 });
    assert((await netState(t)).qos.policies.some(p => p.exe === 'GTA5.exe' && p.dscp === 46), 'the policy exists, DSCP 46');
    assert(/ignorieren|nichts/.test(await page.textContent('[data-testid="net-qos"]')), 'the caveat is on the card');
    await page.click('[data-testid="net-qos-remove"]');
    await page.waitForFunction(() => !document.querySelector('.nw-rule[data-name="VELOX-GTA5"]'), null, { timeout: 60000 });
    assert((await netState(t)).qos.policies.length === 0, 'the policy is gone');
    // what VELOX cannot do
    const cannot = await page.$$eval('[data-testid="net-cannot"] li', l => l.map(x => x.textContent));
    assert(cannot.length >= 3 && cannot.some(x => /Weg zum Spieleserver/.test(x)) && cannot.some(x => /Router/.test(x)), 'honest list: ' + cannot.length);
    // Verlauf
    await page.click('[data-tab="history"]');
    await page.waitForSelector('[data-testid="net-history"] .nw-trow[data-id]');
    assert((await page.$$('[data-testid="net-history"] .nw-trow[data-id]')).length >= 1, 'the test is in the Verlauf');
    await shot(page, 'v3-net-profi-history-1360');
    // Zurücksetzen: warning, a checkbox for the risky ones, hosts comes back with Rückgängig
    await page.click('[data-tab="reset"]');
    await page.waitForSelector('[data-testid="net-reset-list"]');
    assert((await page.$$('[data-testid="net-reset-list"] .nw-reset-item')).length === 4, 'four items');
    assert(/Nichts davon ist nötig/.test(await page.textContent('[data-testid="net-reset-card"]')), 'says it is rarely needed');
    const h0 = (await netState(t)).hosts.customLines;
    await page.click('[data-testid="net-reset-list"] [data-id="hosts"] label, [data-testid="net-reset-list"] [data-id="hosts"] .checkbox');
    await page.click('[data-testid="net-reset-go"]');
    await page.waitForSelector('.layer .dialog');
    assert(/nicht alles zurückholbar|nicht einzeln zurückgenommen|hosts-Datei/.test(await page.textContent('.layer .dialog')), 'the dialog warns');
    const confirm = await page.$('.layer .dialog [data-action="confirm"]');
    assert(await confirm.isDisabled(), 'confirm is locked until the box is ticked');
    await page.click('.layer .dialog .confirm-check');
    await page.click('.layer .dialog [data-action="confirm"]');
    await page.waitForSelector('[data-testid="net-reset-done"]', { timeout: 90000 });
    await settled(page);
    assert((await netState(t)).hosts.customLines === 0, 'hosts reset to the Windows default');
    await shot(page, 'v3-net-profi-reset-1360');
    await clearToasts(page);
    await page.click('[data-testid="net-reset-undo"]');
    await page.waitForFunction(() => /Rückgängig gemacht/.test(document.getElementById('toasts').textContent), null, { timeout: 60000 });
    await settled(page);
    assert((await netState(t)).hosts.customLines === h0, 'Rückgängig brought the hosts file back');
    // clear the Verlauf
    await page.click('[data-tab="history"]');
    await page.waitForSelector('[data-testid="net-history-clear"]');
    await page.click('[data-testid="net-history-clear"]');
    await page.click('.layer .dialog [data-action="confirm"]');
    await page.waitForFunction(() => !document.querySelector('[data-testid="net-history"] .nw-trow[data-id]'), null, { timeout: 15000 });
    assert((await api(t.server, 'GET', '/api/net/history')).json.items.length === 0, 'Verlauf cleared');
  });

  test('Netzwerk: Einfach und Profi in Nacht und Tag bei 900x600 und 1360x880 ohne Überlauf (Test, Ergebnis, alle Tabs)', async (t) => {
    for (const theme of ['zitrus', 'tag']) {
      await api(t.server, 'POST', '/api/settings', { theme, advanced: 'all' });
      for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
        const page = await openApp(t, 'network', { viewport: vp });
        await page.waitForSelector('[data-tab="test"]');
        await page.click('[data-testid="net-test"]');
        await page.waitForSelector('[data-testid="net-verdict"]', { timeout: 120000 });
        await settled(page);
        for (const tab of ['test', 'adapters', 'dns', 'tcp', 'mtu', 'game', 'history', 'reset']) {
          await page.click('[data-tab="' + tab + '"]');
          await page.waitForTimeout(700);
          const o = await overflow(page);
          assert(o.doc <= 0 && o.main <= 0 && !o.offenders.length, 'profi ' + tab + ' ' + theme + ' ' + vp.width + ': overflow ' + JSON.stringify(o));
        }
        await page.click('[data-tab="test"]'); await page.waitForTimeout(500);
        await shot(page, 'v3-net-profi-' + theme + '-' + vp.width);
      }
      await api(t.server, 'POST', '/api/settings', { advanced: 'none' });
      for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
        const page = await openApp(t, 'network', { viewport: vp });
        await page.waitForSelector('[data-testid="net-test"]');
        let o = await overflow(page);
        assert(o.doc <= 0 && o.main <= 0 && !o.offenders.length, 'einfach idle ' + theme + ' ' + vp.width + ': overflow ' + JSON.stringify(o));
        await shot(page, 'v3-net-einfach-idle-' + theme + '-' + vp.width);
        await page.click('[data-testid="net-test"]');
        await page.waitForSelector('[data-testid="net-verdict"]', { timeout: 120000 });
        await settled(page);
        await page.waitForTimeout(600);
        o = await overflow(page);
        assert(o.doc <= 0 && o.main <= 0 && !o.offenders.length, 'einfach result ' + theme + ' ' + vp.width + ': overflow ' + JSON.stringify(o));
        const reach = await page.$eval('[data-testid="net-test"]', e => { const b = e.getBoundingClientRect(); return b.width > 0; });
        assert(reach, 'the big button is there');
        await shot(page, 'v3-net-einfach-result-' + theme + '-' + vp.width);
      }
    }
    await api(t.server, 'POST', '/api/settings', { theme: 'zitrus', advanced: 'all' });
  }, E);

  // ------------------------------------------------------------------ BIOS
  test('BIOS-Check (Einfach): höchstens sieben Punkte mit Zeichen und Warum, Schritte für den Hersteller, unbekannte Pfade ehrlich, ein eigener Bereich „BIOS“', async (t) => {
    // VELOX 4.2.3: the BIOS has its own area (BIOS-Check + BIOS-Update) between Netzwerk and Gesundheit (the door cards on Spiele and Gesundheit are gone)
    const page = await openApp(t, 'doctor');
    assert(!(await page.$('[data-testid="bios-door"]')), 'no door card');
    await goPage(page, 'bios');
    assert(!(await page.$('[data-testid="profi-note"]')), 'no "Profi page" screen');
    assert((await page.textContent('#topbar-title')) === 'BIOS', 'title');
    assert(!(await page.$('#hubtabs .hub-tab[data-page="doctor"]')), 'not a tab of Gesundheit any more');
    // VELOX 4.2.3: on a board with a BIOS plan (ASUS here) the plan IS the simple list - the open goals with the menu path; what fits already
    // and the hints are folded into ONE row ("Alles andere"). No second list of the same goals.
    await page.waitForSelector('[data-testid="bios-plan-list"] .bp-item', { timeout: 60000 });
    await page.waitForSelector('[data-testid="bios-rest-summary"]', { timeout: 30000 });
    assert(!(await page.$('[data-testid="bios-easy"] .bs-item')), 'no second list next to the plan');
    const rows = await page.$$eval('[data-testid="bios-plan-list"] .bp-item', r => r.map(x => ({ id: x.dataset.id, st: x.dataset.status, mark: !!x.querySelector('.bp-meta .badge'), why: (x.querySelector('.cb-desc') || x.querySelector('.bp-tip .muted') || {}).textContent || '' })));
    const okRows = await page.$$eval('[data-testid="bios-rest"] .bs-rest-item.is-ok', r => r.map(x => x.dataset.id));
    const all = rows.map(r => r.id).concat(okRows);
    assert(rows.length >= 1 && all.length >= 4 && all.length <= 7, 'between 4 and 7 items in all (open: ' + rows.length + ', fits: ' + okRows.length + ')');
    assert(rows.every(r => r.mark && r.why.length > 10), 'every open row has its mark and a plain Warum');
    assert(rows.every(r => r.st !== 'ok'), 'the plan lists what is open; what fits is folded away');
    assert(rows.some(r => r.id === 'ram-profile') && !all.some(id => id === 'amd-pbo' || id === 'c-states'), 'the high-impact items, not the fine-tuning');
    const cnt = await page.textContent('.bs-count-line');
    assert(/von \d/.test(cnt) && cnt.startsWith(String(okRows.length) + ' '), 'count line matches the folded row: ' + cnt + ' / ' + okRows.length);
    assert(/Entf|F2|F10/.test(await page.textContent('[data-testid="bios-plan-keys"]')), 'how to open the BIOS');
    // steps for this vendor, from the data (folded under the row)
    await page.click('[data-testid="bios-plan-list"] .bp-item[data-id="ram-profile"] .bp-path summary');
    const steps = await page.$$eval('[data-testid="bios-plan-list"] .bp-item[data-id="ram-profile"] .bp-steps li', l => l.map(x => x.textContent));
    assert(steps.length >= 2, 'steps: ' + steps.length);
    assert(/So geht’s bei ASUS/.test(await page.textContent('[data-testid="bios-plan-list"] .bp-item[data-id="ram-profile"] .bp-path summary')), 'steps for the board vendor');
    // an item without a vendor-specific path says so instead of inventing one
    const gen = await page.$$eval('[data-testid="bios-plan-list"] .bp-path .bp-note', l => l.map(x => x.textContent));
    assert(gen.every(x => /anders benannt/.test(x)), 'unknown path is marked, not invented');
    await shot(page, 'v3-bios-einfach-1360');
    // the phone link keeps the v=1 format and carries the new codes
    await page.click('[data-testid="bios-qr"]');
    const link = await page.textContent('[data-testid="bios-link"]');
    assert(/#v=1&p=asus&c=amd&s=/.test(link) && link.length <= 300, 'link format v=1: ' + link);
    assert(/\.ft[tou]\b|\.ft[tou]\./.test(link) || /ft[tou]/.test(link), 'the new code is in the list');
    await page.click('.layer .dialog .dialog-foot .btn-primary');
    await page.waitForFunction(() => !document.querySelector('.layer .dialog'), null, { timeout: 5000 });
    // more control = Profi
    await page.click('.bs-more [data-testid="more-control"]');
    await page.waitForFunction(() => document.documentElement.dataset.view === 'advanced', null, { timeout: 10000 });
    await page.waitForSelector('[data-testid="bios-list"] .bs-item', { timeout: 30000 });
  }, E);

  test('BIOS (Profi): Feintuning mit „Für Erfahrene“ und Risiko, Stabilität testen, Warnungen; Einfach und Profi in Nacht und Tag ohne Überlauf', async (t) => {
    const page = await openApp(t, 'bios');
    await page.waitForSelector('[data-testid="bios-optional"] .bs-item', { timeout: 60000 });
    assert((await page.$$('[data-testid="bios-optional"] .bs-item[data-advanced="true"]')).length >= 4, 'advanced items are flagged');
    assert(!!(await page.$('[data-testid="bios-optional"] .bs-item[data-id="power-limits"]')) && !!(await page.$('[data-testid="bios-optional"] .bs-item[data-id="mem-timings"]')), 'power limits and memory timings are there');
    await page.waitForSelector('[data-testid="bios-stability"]:not([hidden])');
    assert(/So testest du/.test(await page.textContent('[data-testid="bios-stability"]')) && /Load Optimized Defaults/.test(await page.textContent('[data-testid="bios-stability"]')), 'stability guidance, no promises');
    await page.click('[data-testid="bios-optional"] .bs-item[data-id="x3d-locked"] .bs-head');
    assert(/Stabilität testen/.test(await page.textContent('[data-testid="bios-optional"] .bs-item[data-id="x3d-locked"] .bs-detail')), 'per item stability lines');
    assert(!/FPS-Gewinn|garantiert/i.test(await page.textContent('[data-testid="bios-stability"]')), 'no overclocking promises');
    for (const theme of ['zitrus', 'tag']) {
      await api(t.server, 'POST', '/api/settings', { theme, advanced: 'all' });
      for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
        const p = await openApp(t, 'bios', { viewport: vp });
        await p.waitForSelector('[data-testid="bios-list"] .bs-item', { timeout: 60000 });
        await p.waitForTimeout(700);
        const o = await overflow(p);
        assert(o.doc <= 0 && o.main <= 0 && !o.offenders.length, 'bios profi ' + theme + ' ' + vp.width + ': overflow ' + JSON.stringify(o));
        await shot(p, 'v3-bios-profi-' + theme + '-' + vp.width);
      }
      await api(t.server, 'POST', '/api/settings', { advanced: 'none' });
      for (const vp of [{ width: 1360, height: 880 }, { width: 900, height: 600 }]) {
        const p = await openApp(t, 'bios', { viewport: vp });
        await p.waitForSelector('[data-testid="bios-plan-list"] .bp-item', { timeout: 60000 });   // 4.2.3: on a board with a plan, the plan is the simple list
        await p.waitForTimeout(700);
        const o = await overflow(p);
        assert(o.doc <= 0 && o.main <= 0 && !o.offenders.length, 'bios einfach ' + theme + ' ' + vp.width + ': overflow ' + JSON.stringify(o));
        await shot(p, 'v3-bios-einfach-' + theme + '-' + vp.width);
      }
    }
    await api(t.server, 'POST', '/api/settings', { theme: 'zitrus', advanced: 'all' });
  });
}
