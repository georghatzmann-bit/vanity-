// Plan-Motor, UI side (VELOX 4, docs/V4-ARCHITECTURE.md section 4). The ONE way the UI switches catalog tweaks on or off,
// runs a package's one-shot actions and takes a run back. Every entry point - the Start button, a package, the
// Vormerken-Leiste, a KI suggestion, the Einrichtungs-Assistent, removing apps - builds a plan object and hands it to
// ctx.plan.run(); nobody else starts the jobs 'plan-preview', 'plan-apply', 'plan-undo' (or the older 'apply' /
// 'revert' / 'restore'). tests/ui/register-test.mjs fails when a page does.
//
//   plan = { v:1, source, label, ref?, items:[ { kind:'tweak', id, op:'on'|'off' } | { kind:'action', id } ], options }
//   ctx.plan.make({ source, label, ref, on:[ids], off:[ids], actions:[ids], extras:[{ kind, id, ... }], options })  -> plan
//   ctx.plan.preview(plan)        -> what it does on this PC right now (job 'plan-preview', read-only)
//   ctx.plan.run(plan, opts)      -> { ok, job, result }  (job 'plan-apply': restore point -> apply -> verify -> report)
//   ctx.plan.undo({ runId } | { backupIds }, opts) -> { ok, restored, failed }  (job 'plan-undo', ONE job)
//   ctx.plan.review(plan, opts)   the ONE preview (drawer) -> { plan, choices } | null          (ui/js/planview.js)
//   ctx.plan.go(plan, opts)       preview -> confirm -> run -> the ONE report (with "Alles rückgängig" by runId)
//   ctx.plan.report(run, opts)    the report card as an element

/** The entry points that may build a plan (core/Plan.ps1 Get-VxPlanSources). */
import { reviewPlan, goPlan, planReport } from './planview.js';

export const PLAN_SOURCES = ['auto', 'package', 'maximum', 'setup', 'manual', 'ai', 'assistant', 'profile', 'apps', 'network', 'game', 'maintenance', 'doctor'];

const uniq = (a) => Array.from(new Set((a || []).filter(Boolean).map(String)));

/** Builds a plan object. on / off = tweak ids, actions = ids of one-shot actions (kind "action"). */
export function makePlan({ source = 'manual', label = '', ref = '', on = [], off = [], actions = [], extras = [], options = {} } = {}) {
  if (!PLAN_SOURCES.includes(source)) throw new Error('Unbekannte Plan-Quelle: ' + source);
  const items = [];
  for (const id of uniq(on)) items.push({ kind: 'tweak', id, op: 'on' });
  for (const id of uniq(off)) items.push({ kind: 'tweak', id, op: 'off' });
  for (const id of uniq(actions)) items.push({ kind: 'action', id });
  for (const x of extras || []) if (x && x.kind && x.id) items.push(Object.assign({}, x));   // startup, netcfg, gameboost, gamecfg, maintask (core/PlanKinds.ps1)
  return { v: 1, source, label: String(label || ''), ref: String(ref || ''), items, options: Object.assign({ allowRisky: false, restorePoint: 'policy', confirmOptIn: false, measure: false, autopilot: false }, options) };
}

/** A plan split by the catalog (kind "action" ids land in actions whatever list they came in). */
export function planFromIds(ctx, { ids = [], off = [], ...rest }) {
  const isAction = (id) => (ctx.byId.get(id) || {}).kind === 'action';
  return makePlan(Object.assign({}, rest, { on: ids.filter(id => !isAction(id)), off, actions: ids.filter(isAction) }));
}

export function installPlan(ctx) {
  async function preview(plan) {
    const job = await ctx.runJob('plan-preview', { plan }, { overlay: false, quiet: true, quietBusy: true });
    return job && job.status === 'done' ? job.result : null;
  }

  /**
   * Runs the plan. opts: title (overlay), quiet (no result toast - the caller shows its own report), overlay, onUpdate,
   * noCelebrate, summary. Resolves { ok, job, result }; ok = the job finished (single items may still have failed).
   */
  async function run(plan, opts = {}) {
    if (!plan || !Array.isArray(plan.items) || !plan.items.length) return { ok: false, job: null, result: null, empty: true };
    const onlyOff = plan.items.every(i => i.kind === 'tweak' && i.op === 'off');
    const job = await ctx.runJob('plan-apply', { plan }, Object.assign({ title: onlyOff ? (ctx.isSimple() ? 'Anpassungen werden zurückgenommen' : 'Tweaks werden zurückgesetzt') : null }, opts));
    const ok = !!job && job.status === 'done';
    return { ok, job, result: ok ? (job.result || {}) : null };
  }

  /** Takes a run (or the given journals, newest first) back in ONE job. */
  async function undo(what, opts = {}) {
    const params = what && what.runId ? { runId: what.runId } : { backupIds: uniq(what && what.backupIds) };
    if (!params.runId && !params.backupIds.length) return { ok: false, restored: 0, failed: 0 };
    const job = await ctx.runJob('plan-undo', params, Object.assign({ title: 'Wird rückgängig gemacht', quiet: true }, opts));
    if (!job || job.status !== 'done') return { ok: false, restored: 0, failed: 0 };
    const r = job.result || {};
    return { ok: true, restored: r.restored || 0, failed: r.failed || 0, errors: r.errors || [] };
  }

  ctx.plan = { make: makePlan, fromIds: (o) => planFromIds(ctx, o), preview, run, undo };
  ctx.plan.review = (plan, o) => reviewPlan(ctx, plan, o);
  ctx.plan.go = (plan, o) => goPlan(ctx, plan, o);
  ctx.plan.report = (run, o) => planReport(ctx, run, o);
  return ctx.plan;
}

/** Numbers of a run report in the shape the pages used with the old apply job. */
export function runCounts(result) {
  const c = (result && result.counts) || {};
  const acts = (result && result.actions && result.actions.results) || [];
  return { ok: c.ok || 0, extras: c.extras || 0, failed: c.failed || 0, on: c.on || 0, off: c.off || 0, actions: acts.filter(x => x.ok !== false).length };
}
