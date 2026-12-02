import React, { useEffect, useMemo, useState } from 'react';
import { CheckCircle2, ChevronDown, ChevronRight, Filter, Loader2, Search, X } from 'lucide-react';
import type { Answer, PriceStep, QuoteLineRow, QuoteView as View, SiteFilter } from '@/api/harness';
import { WORKING } from '@/api/harness';
import { btn } from './ui';
import Workflows from './Workflows';
import type { WorkflowRow } from '@/api/harness';

/**
 * The quote itself, always live: the header with the one main button for the quote's stage, the changes waiting for the person (each
 * once), and the quote's offers, sites, discounts and orders with their actions on the rows. What the quote does not allow is not
 * offered; each section says why once. Every change prepared here goes to Changes waiting, where it is applied.
 */
type Props = {
  /** the change just prepared: shown open, framed, with what to do next */
  fresh?: string;
  /** ESM is still making the sub-orders (after Create orders): said in Orders until they are all there */
  ordersArriving?: boolean;
  view: View | null;
  busy: boolean;
  money: (n?: number) => string;
  onAdd: (memberIds?: string[]) => void;
  onAddFromDocument: () => void;
  onEditLine: (row: QuoteLineRow) => void;
  onPrepare: (capability: string, inputs: Record<string, unknown>, label: string) => void;
  onForm: (capability: string, initial: Record<string, string>, labels?: Record<string, string>) => void;
  onManageDiscounts: () => void;
  onSiteSearch: (text: string) => void;
  siteFilter?: SiteFilter; onSiteFilter?: (f: SiteFilter) => void; siteBusy?: boolean;
  onProcess?: () => void;
  onWorkflowPrepare?: (w: WorkflowRow) => void; onReload?: () => void;
  /** the full card of a waiting change, with all its buttons (Apply, Change, Open in working cart, Prepare again, Discard, answers) */
  renderCard: (a: Answer) => React.ReactNode;
  onApply: (a: Answer) => void;
  onDiscard: (a: Answer) => void;
  onPrepareAgain: (a: Answer) => void;
  onUndo: (a: Answer) => void;
  onDiscardAll: (list: Answer[]) => void;
  /** a change shown elsewhere on the screen (the document plan's current step): not repeated here */
  hideRun?: string;
  /** a document plan is guiding the person: its next step is the main one, so the header has none */
  guided?: boolean;
  /** steps the document plan still has (the quote is not complete until they are done or skipped) */
  planLeft?: number;
  /** two or three offers priced side by side for some sites */
  onCompare?: () => void;
  /** the Simple view: products left, settings as buttons, totals right */
  onSimple?: () => void;
};

/** the first few settings of a line; the rest one click away */
const shortSettings = (s: string | undefined, all: boolean) => { if (!s) return ''; const p = s.split(' · '); return ' · ' + (all || p.length <= 4 ? p : p.slice(0, 4)).join(' · ') + (!all && p.length > 4 ? ' …' : ''); };
/** Brings a section of the quote into view inside the middle panel (an anchor link would be read as another page and leave the quote). */
const jump = (id: string) => {
  const el = document.getElementById(id); if (!el) return;
  const box = el.closest('section[data-full]') as HTMLElement | null;
  if (box && box.scrollHeight > box.clientHeight) box.scrollTo({ top: box.scrollTop + el.getBoundingClientRect().top - box.getBoundingClientRect().top - 16, behavior: 'smooth' });
  else el.scrollIntoView({ behavior: 'smooth', block: 'start' });
};
const sitesOf = (r: QuoteLineRow) => (r.groupId ? [r.groupId] : r.memberIds ?? []).join(', ');

export default function QuoteView({ view, busy, money, onAdd, onAddFromDocument, onEditLine, onPrepare, onForm, onManageDiscounts, onSiteSearch, siteFilter = {}, onSiteFilter = () => undefined, siteBusy = false, onProcess, onWorkflowPrepare, onReload, renderCard, onApply, onDiscard, onPrepareAgain, onUndo, onCompare, onSimple, onDiscardAll, hideRun, guided, planLeft, ordersArriving, fresh }: Props) {
  const [open, setOpen] = useState<Record<string, boolean>>({});
  const [qty, setQty] = useState<{ lineId: string; value: string } | null>(null);
  const [picked, setPicked] = useState<Record<string, string>>({});   // site id -> name
  const [search, setSearch] = useState('');
  const [allSet, setAllSet] = useState<Record<string, boolean>>({});
  const [breakdown, setBreakdown] = useState<'monthly' | 'oneTime' | null>(null);
  const [openLine, setOpenLine] = useState<string | null>(null);
  useEffect(() => { const t = setTimeout(() => onSiteSearch(search.trim()), 350); return () => clearTimeout(t); }, [search]);
  const can = view?.can ?? {};
  const ok = (k: string) => can[k]?.ok === true;
  const why = (k: string) => can[k]?.why ?? '';
  const pickedIds = Object.keys(picked);
  // ticking sites only where something can be done with them
  const siteActs = ['Add_Products', 'Create_Group', 'Remove_Sites'].some((k) => can[k]?.ok === true);
  const waiting = (view?.waiting ?? []).filter((a) => a.result.runId !== hideRun);
  const isDone = (a: Answer) => a.result.status === 'Verified' || a.result.status === 'Mismatch';
  const done = waiting.filter(isDone).length, toDo = waiting.length - done;
  // changes that can no longer be applied or prepared again: one click clears them all
  const dead = waiting.filter((a) => a.result.stale && !a.result.canPrepareAgain && (a.result.status === 'Previewed' || a.result.status === 'Question'));
  // a question or a change being prepared is shown in full; the others as one row each, opened on Review
  const isOpen = (a: Answer) => open[a.result.runId ?? ''] ?? ((a.result.status === 'Question' && !a.result.stale) || WORKING.has(a.result.status ?? ''));
  const createOrders = can['Create_Orders'];
  const lockedNote = view?.stage === 'ordered' ? why('Change_Quantity') : '';
  const groupsById = useMemo(() => Object.fromEntries((view?.groups ?? []).map((g) => [g.id, g.name])), [view?.groups]);

  if (!view) return <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Reading the quote…</p>;
  const next = !guided && view.next && ok(view.next.capability) ? view.next : null;

  return (
    <div className="grid min-w-0 grid-cols-[minmax(0,1fr)] gap-5">
      {/* header: the quote, its totals, where it stands and the one main step */}
      <header className="grid gap-2">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div className="min-w-0">
            <h1 className="break-words text-2xl font-bold">{view.quote.name}</h1>
            <p className="text-sm text-gray-600">{[view.quote.account, view.quote.status].filter(Boolean).join(' · ')}</p>
          </div>
          {next && (
            <button disabled={busy} className={btn.brand + ' shrink-0'} onClick={() => (next.capability === 'Add_Products' ? onAdd() : onPrepare(next.capability, next.inputs ?? {}, next.label))}>{next.label}</button>
          )}
        </div>
        <div className="flex flex-wrap gap-x-6 gap-y-1 text-sm">
          <button type="button" aria-expanded={breakdown === 'monthly'} onClick={() => setBreakdown((b) => (b === 'monthly' ? null : 'monthly'))} className="hover:underline"><span className="text-gray-500">Monthly</span> <span className="font-semibold tabular-nums">{money(view.totals.monthly)}</span></button>
          <button type="button" aria-expanded={breakdown === 'oneTime'} onClick={() => setBreakdown((b) => (b === 'oneTime' ? null : 'oneTime'))} className="hover:underline"><span className="text-gray-500">One-time</span> <span className="font-semibold tabular-nums">{money(view.totals.oneTime)}</span></button>
          <button type="button" onClick={() => jump('q-sites')} className="hover:underline"><span className="text-gray-500">Sites</span> <span className="font-semibold">{view.totals.sites ?? 0}</span></button>
          <button type="button" onClick={() => jump('q-offers')} className="hover:underline"><span className="text-gray-500">Offers</span> <span className="font-semibold">{view.lines.length}</span></button>
          <button type="button" onClick={() => jump('q-discounts')} className="hover:underline"><span className="text-gray-500">Discounts</span> <span className="font-semibold">{view.totals.discounts ?? 0}</span></button>
          {view.orders && <button type="button" onClick={() => jump('q-orders')} className="hover:underline"><span className="text-gray-500">Order</span> <span className="font-semibold">{view.orders.number}</span></button>}
        </div>
        {breakdown && (() => {
          const monthly = breakdown === 'monthly';
          const total = (monthly ? view.totals.monthly : view.totals.oneTime) ?? 0;
          const KIND: Record<string, string> = { list: 'List price', promotion: 'Promotions', discount: 'Discounts', adjustment: 'Manual price adjustments' };
          const kindOf = (st: PriceStep) => (st.kind && KIND[st.kind] ? st.kind : /promot/i.test(st.label) ? 'promotion' : /discount/i.test(st.label) ? 'discount' : /adjust/i.test(st.label) ? 'adjustment' : /list/i.test(st.label) ? 'list' : 'other');
          const lines = view.lines.map((r) => {
            const steps = ((monthly ? r.monthlySteps : r.oneTimeSteps) ?? []) as PriceStep[];
            const n = r.sites ?? 1, value = Number((monthly ? r.monthly : r.oneTime) ?? 0);
            return { r, steps, n, value };
          }).filter((x) => x.value !== 0 || x.steps.length > 0);
          // the whole quote: each kind of step, for every site its line covers
          const byKind: Record<string, number> = {};
          let built = 0;
          lines.forEach(({ steps, n }) => steps.forEach((st) => { const k = kindOf(st); byKind[k] = (byKind[k] ?? 0) + Number(st.amount ?? 0) * n; built += Number(st.amount ?? 0) * n; }));
          const rest = Math.round((total - built) * 100) / 100;
          const order = ['list', 'promotion', 'discount', 'adjustment', 'other'];
          return (
            <div className="grid gap-2 rounded-lg border border-gray-200 bg-white p-3 text-sm">
              <p className="flex items-center justify-between text-xs font-semibold uppercase tracking-wide text-gray-500"><span>How the {monthly ? 'monthly' : 'one-time'} total is built</span><button className="font-normal normal-case text-gray-500 hover:underline" onClick={() => setBreakdown(null)}>Close</button></p>
              {lines.length === 0 ? <p className="text-gray-600">Nothing on the quote is charged {monthly ? 'monthly' : 'one-time'}.</p> : <>
                <div className="grid gap-0.5">
                  {order.filter((k) => byKind[k]).map((k) => (
                    <p key={k} className="flex justify-between gap-3 px-1"><span className={k === 'list' ? '' : 'text-gray-700'}>{KIND[k] ?? 'Other'}</span><span className={`tabular-nums ${byKind[k] < 0 ? 'text-green-800' : ''}`}>{money(byKind[k])}</span></p>
                  ))}
                  {Math.abs(rest) > 0.009 && <p className="flex justify-between gap-3 px-1 text-gray-700"><span>Components and other charges</span><span className="tabular-nums">{money(rest)}</span></p>}
                  <p className="flex justify-between gap-3 border-t border-gray-100 px-1 pt-1 font-semibold"><span>Total {monthly ? 'a month' : 'one-time'}</span><span className="tabular-nums">{money(total)}</span></p>
                </div>
                <p className="pt-1 text-xs font-semibold uppercase tracking-wide text-gray-500">By offer</p>
                {lines.map(({ r, steps, n, value }) => {
                  const openRow = openLine === r.lineId + breakdown;
                  return (
                    <div key={r.lineId} className="rounded border border-gray-100">
                      <button type="button" onClick={() => setOpenLine(openRow ? null : r.lineId + breakdown)} className="flex w-full items-baseline justify-between gap-3 px-2 py-1 text-left hover:bg-gray-50">
                        <span className="min-w-0"><span className="font-medium">{r.offer}</span> <span className="text-xs text-gray-500">{r.appliesTo}{n > 1 ? ` · ${n} sites` : ''}</span></span>
                        <span className="shrink-0 tabular-nums">{money(value)}</span>
                      </button>
                      {openRow && (
                        <div className="grid gap-0.5 border-t border-gray-100 px-2 py-1 text-xs">
                          {steps.length === 0 ? <p className="text-gray-500">ESM gives no price steps for this line.</p> : steps.map((st, k) => (
                            <p key={k} className="flex justify-between gap-3"><span className="text-gray-700">{st.label}{st.how && st.kind !== 'list' ? <span className="text-gray-400"> · {st.how}</span> : null}</span><span className={`tabular-nums ${Number(st.amount) < 0 ? 'text-green-800' : ''}`}>{money(st.amount)}</span></p>
                          ))}
                          {steps.length > 0 && <p className="flex justify-between gap-3 border-t border-gray-100 pt-0.5 font-medium"><span>Per site</span><span className="tabular-nums">{money(steps[steps.length - 1].running ?? steps.reduce((t, x) => t + Number(x.amount ?? 0), 0))}</span></p>}
                          {n > 1 && <p className="flex justify-between gap-3 font-medium"><span>× {n} sites</span><span className="tabular-nums">{money(value)}</span></p>}
                        </div>
                      )}
                    </div>
                  );
                })}
              </>}
            </div>
          );
        })()}
        {view.stage === 'build' && view.lines.length > 0 && createOrders && !createOrders.ok && createOrders.why && (
          <p className="text-xs text-gray-600"><span className="font-semibold">Ready to order?</span> {createOrders.why}</p>
        )}
        {view.stage === 'ready' && (planLeft ?? 0) > 0 && <p className="text-xs text-gray-700"><span className="font-semibold">Not yet:</span> the plan from the document has {planLeft} step{planLeft === 1 ? '' : 's'} left; do or skip {planLeft === 1 ? 'it' : 'them'} first.</p>}
        {view.stage === 'ready' && !((planLeft ?? 0) > 0) && <p className="text-xs text-green-800">Everything is in place: create the orders when the customer has agreed.</p>}
        {(view.process ?? []).length > 0 && (
          <div className="flex flex-wrap items-start gap-x-2 gap-y-1 rounded-md border border-amber-200 bg-amber-50 px-3 py-1.5 text-xs text-amber-900" aria-label="How this quote is moving">
            <span className="font-semibold">How this quote is moving:</span>
            <span className="min-w-0 flex-1">{view.process!.map((f) => `${f.title}${f.details?.[0] ? ` (${f.details[0]}${(f.details.length ?? 0) > 1 ? ` and ${f.details.length - 1} more` : ''})` : ''}`).join(' · ')}</span>
            {onProcess && <button className="shrink-0 font-medium text-brand hover:underline" onClick={onProcess}>Details</button>}
          </div>
        )}
      </header>

      {/* changes waiting: each once, with the same choices every time */}
      {waiting.length > 0 && (
        <section id="q-waiting" className="grid scroll-mt-4 gap-2" aria-label="Changes waiting">
          {toDo > 0 && <div className="flex flex-wrap items-center justify-between gap-2"><h2 className="text-xs font-semibold uppercase tracking-wide text-gray-500">{`Changes waiting for you (${toDo})`}</h2>
            {dead.length > 1 && <button className={btn.neutral} disabled={busy} onClick={() => onDiscardAll(dead)}>Discard all {dead.length}</button>}</div>}
          {/* applied changes: a quiet line each (newest first, two at most), so blue stays for what needs you; the rest is in Activity */}
          {waiting.filter((a) => isDone(a) && !isOpen(a)).slice(0, 2).map((a) => (
            <p key={a.result.runId} className="flex flex-wrap items-center gap-x-2 gap-y-0.5 text-xs text-gray-600">
              <CheckCircle2 className="size-3.5 shrink-0 text-gray-400" />
              <span className="min-w-0">Applied: <span className="text-gray-800">{a.card.title}</span>{a.card.hasDelta ? ` · ${a.card.deltaLabel}` : ''}{a.result.status === 'Mismatch' ? ' · ESM\'s result differed' : ''}</span>
              <button className="text-brand hover:underline" onClick={() => setOpen((o) => ({ ...o, [a.result.runId ?? '']: true }))}>Review</button>
              <button className="text-brand hover:underline" disabled={busy} onClick={() => onUndo(a)}>Undo</button>
            </p>
          ))}
          {waiting.filter((a) => !isDone(a) || isOpen(a)).map((a) => {
            const id = a.result.runId ?? '';
            const st = a.result.status ?? '';
            if (id && id === fresh && ['Previewed', 'Question', 'Preparing'].includes(st)) return (
              <div key={id} id="q-fresh" className="grid scroll-mt-4 gap-2 rounded-xl border-2 border-brand bg-blue-50/60 p-3 shadow-lg">
                <div className="flex flex-wrap items-start gap-2 text-sm">
                  <span className="inline-flex shrink-0 items-center gap-1 rounded-full bg-brand px-2 py-0.5 text-xs font-semibold text-white">Just prepared</span>
                  <span className="min-w-0 flex-1 text-gray-800">{st === 'Question' ? <><b>What to do next:</b> answer the question below; then the change is priced.</>
                    : WORKING.has(st) ? <><b>ESM is pricing it.</b> Apply appears here when it is ready; nothing changes on the quote until you apply.</>
                    : <><b>What to do next:</b> check the price before and after, then click <b>Apply</b> to add it to the quote. To fill in details first (for example the Installation contact and appointment), click <b>Change</b>: the working cart opens. <b>Discard</b> if you do not want it.</>}</span>
                </div>
                {renderCard(a)}
              </div>
            );
            if (isOpen(a)) return (
              <div key={id} className="grid gap-1">
                {renderCard(a)}
                {st !== 'Question' && !WORKING.has(st) && <button className="justify-self-end text-xs text-gray-500 hover:underline" onClick={() => setOpen((o) => ({ ...o, [id]: false }))}>Show less</button>}
              </div>
            );
            return (
              <div key={id} className={`flex flex-wrap items-center gap-x-3 gap-y-1 rounded-lg border px-3 py-2 ${isDone(a) ? 'border-green-200 bg-green-50/60' : 'border-blue-200 bg-blue-50/60'}`}>
                <span className="min-w-0 flex-1 basis-60">
                  <span className="block font-medium break-words">{a.card.title}</span>
                  <span className="text-xs text-gray-600">{isDone(a) ? [a.card.badgeLabel, a.card.hasDelta ? a.card.deltaLabel : ''].filter(Boolean).join(' · ') : a.result.stale ? a.result.stale : a.card.hasDelta ? a.card.deltaLabel : a.card.badgeLabel}</span>
                </span>
                <span className="flex shrink-0 flex-wrap gap-2">
                  <button className={btn.neutral} disabled={busy} onClick={() => setOpen((o) => ({ ...o, [id]: true }))}>Review</button>
                  {st === 'Verified' || st === 'Mismatch' ? <button className={btn.neutral} disabled={busy} onClick={() => onUndo(a)}>Undo</button> : <>
                  <button className={btn.neutral} disabled={busy} onClick={() => onDiscard(a)}>Discard</button>
                  {a.result.stale
                    ? a.result.canPrepareAgain && <button className={btn.brand} disabled={busy} onClick={() => onPrepareAgain(a)}>Prepare again</button>
                    : <button className={btn.brand} disabled={busy} onClick={() => onApply(a)}>Apply</button>}</>}
                </span>
              </div>
            );
          })}
        </section>
      )}

      {/* offers: every line with its own actions */}
      <section id="q-offers" className="grid scroll-mt-4 gap-2" aria-label="Offers">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h2 className="text-base font-bold">Offers <span className="font-normal text-gray-500">({view.lines.length})</span></h2>
          {ok('Add_Products') && <span className="flex gap-3 text-xs"><button className="text-brand hover:underline" onClick={() => onAdd()}>+ Add products</button><button className="text-brand hover:underline" onClick={onAddFromDocument}>From a document or list</button>{onCompare && <button className="text-brand hover:underline" onClick={onCompare}>Compare offers</button>}{onSimple && <button className="text-brand hover:underline" onClick={onSimple}>Simple view</button>}</span>}
        </div>
        {lockedNote && <p className="text-xs text-gray-600">{lockedNote}</p>}
        {view.lines.length === 0 ? <p className="rounded-lg border border-dashed border-gray-300 p-4 text-sm text-gray-600">No offers yet. {ok('Add_Products') ? 'Use + Add products to choose the locations and offers.' : ''}</p> : (
          <ul className="divide-y divide-gray-100 rounded-lg border border-gray-200 bg-white">
            {view.lines.map((r) => (
              <li key={r.lineId} className="grid gap-1 px-3 py-2">
                <div className="flex flex-wrap items-start justify-between gap-x-4 gap-y-1">
                  <div className="min-w-0 flex-1 basis-56">
                    <p className="font-medium break-words">{r.offer}</p>
                    <p className="text-xs text-gray-500 break-words"><button className="text-brand hover:underline" title="Show the sites this offer is on" onClick={() => { onSiteFilter({ line: r.lineId, lineLabel: `${r.offer} at ${r.appliesTo}` }); jump('q-sites'); }}>{r.appliesTo}{(r.sites ?? 1) > 1 ? ` · ${r.sites} sites` : ''}</button>{shortSettings(r.settings, !!allSet[r.lineId])}
                      {(r.settings ?? '').split(' · ').length > 4 && <button className="ml-1 text-brand hover:underline" onClick={() => setAllSet((m) => ({ ...m, [r.lineId]: !m[r.lineId] }))}>{allSet[r.lineId] ? 'fewer' : `all ${(r.settings ?? '').split(' · ').length} settings`}</button>}</p>
                  </div>
                  <p className="shrink-0 text-right text-sm tabular-nums">{r.price}</p>
                </div>
                {qty?.lineId === r.lineId ? (
                  <form className="flex flex-wrap items-center gap-2" onSubmit={(e) => { e.preventDefault(); const n = Number(qty.value); if (n > 0) { onPrepare('Change_Quantity', { item: r.offer, quantity: n, sites: sitesOf(r) }, `Quantity ${n} for ${r.offer} at ${r.appliesTo}`); setQty(null); } }}>
                    <label className="text-xs text-gray-600">New quantity <input autoFocus inputMode="numeric" value={qty.value} onChange={(e) => setQty({ lineId: r.lineId, value: e.target.value.replace(/[^0-9]/g, '') })} className="ml-1 w-20 rounded border border-gray-300 px-2 py-1 text-sm" /></label>
                    <button type="submit" className={btn.brand} disabled={!Number(qty.value)}>Prepare</button>
                    <button type="button" className={btn.neutral} onClick={() => setQty(null)}>Cancel</button>
                  </form>
                ) : !lockedNote && (
                  <div className="flex flex-wrap gap-x-4 gap-y-1 text-xs">
                    {ok('Edit_Line') && <button className="text-brand hover:underline" disabled={busy} onClick={() => onEditLine(r)}>Edit in working cart</button>}
                    {ok('Change_Quantity') && !r.groupId && <button className="text-brand hover:underline" disabled={busy} onClick={() => setQty({ lineId: r.lineId, value: String(r.quantity ?? 1) })}>Quantity{r.quantity ? ` (${r.quantity})` : ''}</button>}
                    {ok('Adjust_Price') && <button className="text-brand hover:underline" disabled={busy} onClick={() => onForm('Adjust_Price', { offer: r.offer, sites: sitesOf(r) }, { sites: r.appliesTo ?? '' })}>Adjust price</button>}
                    {ok('Remove_Lines') && <button className="text-red-700 hover:underline" disabled={busy} onClick={() => onPrepare('Remove_Lines', { offer: r.offer, sites: sitesOf(r) }, `Remove ${r.offer} at ${r.appliesTo}`)}>Remove</button>}
                  </div>
                )}
              </li>
            ))}
          </ul>
        )}
      </section>

      {/* sites: tick them, then act on them */}
      <section id="q-sites" className="grid scroll-mt-4 gap-2" aria-label="Sites">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h2 className="text-base font-bold">Sites <span className="font-normal text-gray-500">({Object.values(siteFilter).some(Boolean) || search ? `${view.sitesTotal ?? view.sites.length} of ${view.totals.sites ?? '—'}` : view.sitesTotal ?? view.sites.length})</span>{siteBusy && <span className="ml-2 inline-flex items-center gap-1 text-xs font-normal text-gray-500"><Loader2 className="size-3 animate-spin" />Updating…</span>}</h2>
          <label className="relative"><Search className="pointer-events-none absolute left-2 top-2 size-4 text-gray-400" />
            <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Find a site: name, street, town, postcode" className="w-72 max-w-full rounded border border-gray-300 py-1.5 pl-8 pr-2 text-sm" /></label>
        </div>
        {(() => {
          const sf = view.siteFilters;
          const FIELDS: { key: 'group' | 'town' | 'access' | 'offer'; label: string }[] = [{ key: 'group', label: 'Group' }, { key: 'offer', label: 'Offer' }, { key: 'town', label: 'Town' }, { key: 'access', label: 'Access' }];
          const active = Object.entries(siteFilter).filter(([k, v]) => v && k !== 'lineLabel');
          return (
            <div className="flex flex-wrap items-center gap-2 text-xs" aria-label="Filter the sites">
              <span className="inline-flex items-center gap-1 text-gray-500"><Filter className="size-3.5" />Show</span>
              {FIELDS.filter((f) => (sf?.[f.key]?.length ?? 0) > 0).map((f) => (
                <select key={f.key} aria-label={`${f.label} filter`} value={siteFilter[f.key] ?? ''} onChange={(e) => onSiteFilter({ ...siteFilter, line: undefined, lineLabel: undefined, [f.key]: e.target.value || undefined })}
                  className={'max-w-56 rounded border px-2 py-1 ' + (siteFilter[f.key] ? 'border-brand bg-blue-50 font-medium' : 'border-gray-300 bg-white')}>
                  <option value="">{`Any ${f.label.toLowerCase()}`}</option>
                  {sf![f.key].map((c) => <option key={c.value} value={c.value}>{`${c.value} (${c.count})`}</option>)}
                </select>
              ))}
              {siteFilter.line && <span className="inline-flex items-center gap-1 rounded-full border border-brand bg-blue-50 px-2 py-0.5 font-medium">Sites of {siteFilter.lineLabel}<button aria-label="Show all sites" onClick={() => onSiteFilter({})}><X className="size-3" /></button></span>}
              {active.length > 0 && <button className="text-brand hover:underline" onClick={() => { onSiteFilter({}); setSearch(''); }}>Show all sites</button>}
            </div>
          );
        })()}
        {pickedIds.length > 0 && (
          <div className="flex flex-wrap items-center gap-2 rounded-md border border-blue-200 bg-blue-50 px-3 py-2 text-sm">
            <span className="font-medium">{pickedIds.length} selected</span>
            {ok('Add_Products') && <button className={btn.brand} disabled={busy} onClick={() => onAdd(pickedIds)}>Add products</button>}
            {ok('Create_Group') && <button className={btn.neutral} disabled={busy} onClick={() => onForm('Create_Group', { sites: pickedIds.join(', ') }, { sites: Object.values(picked).join(', ') })}>Create a quote group</button>}
            {ok('Remove_Sites') && <button className={btn.neutral + ' text-red-700'} disabled={busy} onClick={() => { onPrepare('Remove_Sites', { sites: pickedIds.join(', ') }, `Remove ${pickedIds.length} site${pickedIds.length === 1 ? '' : 's'}`); setPicked({}); }}>Remove</button>}
            <button className="ml-auto inline-flex items-center gap-1 text-xs text-gray-600 hover:underline" onClick={() => setPicked({})}><X className="size-3" />Clear</button>
          </div>
        )}
        {view.sites.length === 0 ? <p className="rounded-lg border border-dashed border-gray-300 p-4 text-sm text-gray-600">{search || Object.values(siteFilter).some(Boolean) ? 'No site matches.' : 'No sites yet.'} {ok('Add_Sites') && !search && <button className="text-brand hover:underline" onClick={onAddFromDocument}>Add sites from a document or list</button>}</p> : (
          <div className={'overflow-x-auto rounded-lg border border-gray-200 bg-white transition-opacity ' + (siteBusy ? 'opacity-50' : '')}>
            <table className="w-full text-sm">
              <thead className="bg-gray-50 text-left text-xs text-gray-500"><tr>
                {siteActs && <th className="w-8 px-3 py-2"><input type="checkbox" aria-label="Select all shown" checked={view.sites.every((s) => picked[s.id])} onChange={(e) => setPicked(e.target.checked ? { ...picked, ...Object.fromEntries(view.sites.map((s) => [s.id, s.site])) } : {})} /></th>}
                <th className="px-2 py-2">Site</th><th className="px-2 py-2">Street</th><th className="px-2 py-2">Town</th><th className="px-2 py-2">Group</th><th className="px-2 py-2">Offers</th><th className="px-2 py-2">Access</th></tr></thead>
              <tbody className="divide-y divide-gray-100">
                {view.sites.map((s) => (
                  <tr key={s.id} className={picked[s.id] ? 'bg-blue-50/50' : ''}>
                    {siteActs && <td className="px-3 py-1.5"><input type="checkbox" aria-label={`Select ${s.site}`} checked={!!picked[s.id]} onChange={(e) => setPicked((p) => { const n = { ...p }; if (e.target.checked) n[s.id] = s.site; else delete n[s.id]; return n; })} /></td>}
                    <td className="px-2 py-1.5 font-medium">{s.site}</td><td className="px-2 py-1.5 text-gray-600">{s.street}</td><td className="px-2 py-1.5 text-gray-600">{s.city}</td>
                    <td className="px-2 py-1.5 text-gray-600">{s.group ? <button className="hover:text-brand hover:underline" title={`Show the sites in ${s.group}`} onClick={() => onSiteFilter({ group: s.group! })}>{s.group}</button> : '—'}</td>
                    <td className="px-2 py-1.5 text-gray-600">{(s.offers ?? []).length ? s.offers!.join(', ') : <span className="text-amber-700">No offer yet</span>}</td>
                    <td className="px-2 py-1.5 text-gray-600">{s.access}</td>
                  </tr>
                ))}
              </tbody>
            </table>
            {(view.sitesTotal ?? 0) > view.sites.length && <p className="border-t border-gray-100 px-3 py-2 text-xs text-gray-500">Showing {view.sites.length} of {view.sitesTotal}. Pick a group, offer, town or access above, or find a site, to narrow the list.</p>}
          </div>
        )}
        {Object.keys(groupsById).length > 0 && <p className="text-xs text-gray-500">Quote groups: {(view.groups ?? []).map((g) => `${g.name} (${g.sites ?? 0})`).join(' · ')}</p>}
      </section>

      {/* discounts: each with the one action its state allows */}
      <section id="q-discounts" className="grid scroll-mt-4 gap-2" aria-label="Discounts">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h2 className="text-base font-bold">Discounts <span className="font-normal text-gray-500">({view.discounts.length})</span></h2>
          <span className="flex gap-3 text-xs">
            {ok('Draft_Discount') && <button className="text-brand hover:underline" onClick={() => onForm('Draft_Discount', {})}>+ New discount</button>}
            {view.stage !== 'ordered' && <button className="text-brand hover:underline" onClick={onManageDiscounts}>Manage</button>}
          </span>
        </div>
        {view.discounts.length === 0 ? <p className="text-sm text-gray-600">No discounts on this quote.</p> : (
          <ul className="divide-y divide-gray-100 rounded-lg border border-gray-200 bg-white">
            {view.discounts.map((d) => (
              <li key={d.id} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 px-3 py-2">
                <span className="min-w-0 flex-1 basis-56"><span className="block font-medium break-words">{d.name}</span><span className="text-xs text-gray-500">{[d.amount, d.appliesTo, d.status].filter(Boolean).join(' · ')}</span></span>
                <span className="flex shrink-0 flex-wrap gap-x-3 text-xs">
                  {d.status === 'Waiting for approval' && ((d as any).mine ?? ok('Decide_Discount')) && <>
                    <button className="text-brand hover:underline" disabled={busy} onClick={() => onPrepare('Decide_Discount', { discount: d.name, decision: 'Approve' }, `Approve ${d.name}`)}>Approve</button>
                    <button className="text-red-700 hover:underline" disabled={busy} onClick={() => onForm('Decide_Discount', { discount: d.name, decision: 'Reject' })}>Reject</button></>}
                  {d.status === 'Waiting for approval' && !((d as any).mine ?? ok('Decide_Discount')) && <span className="text-gray-500">Waiting for {d.approver ?? 'approval'}</span>}
                  {d.status === 'Rejected' && ok('Resubmit_Discount') && <button className="text-brand hover:underline" disabled={busy} onClick={() => onForm('Resubmit_Discount', { discount: d.name })}>Resubmit</button>}
                  {d.status === 'Approved, not applied yet' && ok('Apply_Approved_Discount') && <button className="text-brand hover:underline" disabled={busy} onClick={() => onPrepare('Apply_Approved_Discount', { discount: d.name }, `Apply ${d.name}`)}>Apply to the price</button>}
                  {ok('Remove_Discount') && <button className="text-red-700 hover:underline" disabled={busy} onClick={() => onPrepare('Remove_Discount', { discount: d.name }, `Remove ${d.name}`)}>Remove</button>}
                </span>
              </li>
            ))}
          </ul>
        )}
      </section>

      {/* workflows around the quote (Agentforce Operations, or the stand-in until it is connected) */}
      {view.workflows && <Workflows view={view} busy={busy} onStart={() => onForm('Start_Workflow', {})}
        onCancel={(w) => onPrepare('Cancel_Workflow', { workflow: w.name }, `Cancel ${w.title}`)}
        onPrepareResult={(w) => onWorkflowPrepare?.(w)} onChanged={() => onReload?.()} />}

      {/* orders, once created: the master order and each sub-order with its site, offers, prices and where it stands */}
      {view.orders && (() => {
        const subs = view.orders!.subs ?? [];
        const sumM = subs.reduce((t, o) => t + (o.monthly ?? 0), 0), sumO = subs.reduce((t, o) => t + (o.oneTime ?? 0), 0);
        const off = subs.length > 0 && (Math.abs(sumM - (view.totals.monthly ?? 0)) > 0.01 || Math.abs(sumO - (view.totals.oneTime ?? 0)) > 0.01);
        return (
          <section id="q-orders" className="grid scroll-mt-4 gap-2" aria-label="Orders">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <h2 className="text-base font-bold">Orders</h2>
              {ok('Submit_Orders') && next?.capability !== 'Submit_Orders' && <button className={btn.brand} disabled={busy} onClick={() => onPrepare('Submit_Orders', {}, 'Submit orders')}>Submit orders</button>}
            </div>
            <p className="text-sm">Order <span className="font-semibold">{view.orders!.number}</span> · {view.orders!.status}{subs.length ? ` · ${subs.length} sub-order${subs.length === 1 ? '' : 's'}, ${money(sumM)} a month and ${money(sumO)} one-time` : ` · ${view.orders!.subOrders ?? 0} sub-orders`}</p>
            {ordersArriving && <p className="flex items-center gap-2 rounded-md border border-blue-200 bg-blue-50 px-3 py-2 text-sm text-blue-900"><Loader2 className="size-4 animate-spin" />ESM is still creating the sub-orders, one per site; they appear here as they are made.</p>}
            {off && <p className="rounded-md border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-900"><span className="font-semibold">The quote has changed since the orders were made:</span> it shows {money(view.totals.monthly)} a month and {money(view.totals.oneTime)} one-time, the orders {money(sumM)} and {money(sumO)}. The orders are what will be submitted.</p>}
            {subs.length > 0 && (
              <div className="overflow-x-auto rounded-lg border border-gray-200 bg-white">
                <table className="w-full text-sm">
                  <thead className="bg-gray-50 text-left text-xs text-gray-500"><tr><th className="px-3 py-2">Sub-order</th><th className="px-2 py-2">Site</th><th className="px-2 py-2">Offers</th><th className="px-2 py-2 text-right">Monthly</th><th className="px-2 py-2 text-right">One-time</th><th className="px-2 py-2">Status</th></tr></thead>
                  <tbody className="divide-y divide-gray-100">
                    {subs.map((o) => (
                      <tr key={o.id}>
                        <td className="px-3 py-1.5 font-medium tabular-nums">{o.number}</td>
                        <td className="px-2 py-1.5">{o.site ?? '—'}{o.group ? <span className="block text-xs text-gray-500">{o.group}</span> : null}</td>
                        <td className="px-2 py-1.5 text-gray-700">{o.offers || '—'}</td>
                        <td className="px-2 py-1.5 text-right tabular-nums">{money(o.monthly)}</td>
                        <td className="px-2 py-1.5 text-right tabular-nums">{money(o.oneTime)}</td>
                        <td className="px-2 py-1.5 text-gray-700">{o.status}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </section>
        );
      })()}
    </div>
  );
}

export function Collapsible({ title, children, initial = false }: { title: string; children: React.ReactNode; initial?: boolean }) {
  const [o, setO] = useState(initial);
  return (
    <div>
      <button className="inline-flex items-center gap-1 text-xs text-brand hover:underline" onClick={() => setO(!o)}>{o ? <ChevronDown className="size-3.5" /> : <ChevronRight className="size-3.5" />}{title}</button>
      {o && children}
    </div>
  );
}
