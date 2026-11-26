import { useCallback, useEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router';
import { AlertTriangle, ArrowLeft, Building2, LayoutGrid, Loader2 } from 'lucide-react';
import HarnessCard from './HarnessCard';
import CapabilityForm from './CapabilityForm';
import MyDay, { type Open } from './MyDay';
import SavedViews from './SavedViews';
import ShareDialog from './ShareDialog';
import OptionsBoard from './OptionsBoard';
import DesignCanvas, { type Design } from './DesignCanvas';
import AddProducts from '@/cart/AddProducts';
import DiscountsPanel from '@/cart/DiscountsPanel';
import EditLine from '@/cart/EditLine';
import type { ScopeParams } from '@/cart/esmCart';
import type { AddPrefill } from '@/api/harness';
import { PlanFromDocument, PlanSteps, loadPlan, type SavedPlan } from './DocumentPlan';
import AskBox from './AskBox';
import AssistantPanel, { type ThreadEntry } from './AssistantPanel';
import { RailPanel, ThreePanels, TopBar } from './Shell';
import ArtifactsPanel from './ArtifactsPanel';
import SitePicker from './SitePicker';
import { Card, btn } from './ui';
import type { Answer, Briefing, Capability, Job, Option, RunRow, SavedView } from '@/api/harness';
import { harness, selection, WORKING } from '@/api/harness';
import { MapPin, X } from 'lucide-react';

/**
 * ESM Agentic Workspace: the layout of the Revenue IDE (left panel, canvas, assistant) in the look of ESM New Experience. The canvas leads
 * with the answer and keeps every answer on the page; the assistant panel keeps a short thread. Every action goes through the harness:
 * questions instead of guesses, a preview with the money before and after, the person applies, and every change can be undone.
 */
export default function Workspace() {
  const [params, setParams] = useSearchParams();
  const quoteId = params.get('quoteId') ?? params.get('c__quoteId') ?? '';
  const open = (o: Open) => setParams(Object.fromEntries(Object.entries({ quoteId: o.quoteId, run: o.runId, ask: o.ask, view: o.viewId, design: o.design || o.widget ? '1' : '', widget: o.widget, job: o.job, compare: o.compare ? '1' : '', form: o.form, values: o.values ? JSON.stringify(o.values) : '', from: o.design || o.widget || o.viewId ? 'myday' : '' }).filter(([, v]) => !!v)) as Record<string, string>);
  return (
    <div className="flex min-h-screen flex-col bg-gray-50 text-sm text-gray-900 lg:h-screen lg:overflow-hidden">
      <TopBar onAssistant={quoteId ? () => window.dispatchEvent(new Event('esm-design')) : undefined} onPickQuote={quoteId ? undefined : (id) => setParams({ quoteId: id, design: '1', from: 'myday' })} />
      {quoteId
        ? <QuoteWorkspace key={quoteId} quoteId={quoteId} fromMyDay={params.get('from') === 'myday'} initialOptions={params.get('options') ?? undefined} initialRun={params.get('run') ?? undefined} initialAsk={params.get('ask') ?? undefined} initialDesign={params.get('design') === '1'} initialWidget={params.get('widget') ?? undefined} initialJob={params.get('job') ?? undefined} initialCompare={params.get('compare') === '1'} initialForm={params.get('form') ?? undefined} initialValues={params.get('values') ? JSON.parse(params.get('values')!) : undefined} initialView={params.get('view') ?? undefined} onHome={() => setParams({})} />
        : <MyDay onOpen={open} />}
    </div>
  );
}

const CHIP_VIEW: Record<string, [string, Record<string, unknown>, string]> = {
  Orders: ['Order_Readiness', {}, 'Show the orders and what stands before submitting them'],
  Sites: ['Site_Breakdown', { by: 'city' }, 'Show the sites by city'],
  Groups: ['Site_Breakdown', { by: 'group' }, 'Show the sites by quote group'],
  Monthly: ['Quote_Lines', {}, 'Which offers are on the quote, and what they cost'],
  'One time': ['Quote_Lines', {}, 'Which offers are on the quote, and what they cost'],
  Discounts: ['Quote_Discounts', {}, 'Show the discounts and their approvals'],
};

const SUGGESTIONS = ['What needs attention?', 'Give me an overview of the quote', 'Which sites are on copper?', 'Which cart templates can I use?'];

/** One line for the thread: the full answer stays on the canvas. */
function oneLine(a: Answer): string {
  if (a.reply && !a.card) return a.reply;
  const c = a.card;
  if (!c) return a.reply ?? 'Done.';
  if (a.result?.status === 'Question') return a.result?.questions?.[0]?.prompt ?? 'One question first.';
  const money = c.hasComparison ? ` ${c.nowRecurring} → ${c.afterRecurring}.` : '';
  return `${c.title}${c.hasBadge ? ` (${(c.badgeLabel ?? '').charAt(0).toLowerCase() + (c.badgeLabel ?? '').slice(1)})` : ''}.${money}`;
}

function QuoteWorkspace({ fromMyDay, quoteId, initialOptions, initialRun, initialAsk, initialView, initialDesign, initialWidget, initialJob, initialCompare, initialForm, initialValues, onHome }: { fromMyDay?: boolean; quoteId: string; initialForm?: string; initialValues?: Record<string, string>; initialDesign?: boolean; initialWidget?: string; initialJob?: string; initialCompare?: boolean; initialOptions?: string; initialRun?: string; initialAsk?: string; initialView?: string; onHome: () => void }) {
  const [briefing, setBriefing] = useState<Briefing | null>(null);
  const [catalog, setCatalog] = useState<Capability[]>([]);
  const [answers, setAnswers] = useState<Answer[]>([]);
  const [runs, setRuns] = useState<RunRow[]>([]);
  const [thread, setThread] = useState<ThreadEntry[]>([]);
  const [busy, setBusy] = useState(false);
  // the sites the person ticked: sent with every request until cleared, and cleared when the quote closes
  const [picked, setPicked] = useState<{ ids: string[]; label: string }>({ ids: [], label: '' });
  const pick = (ids: string[], label: string) => { selection.set(ids); setPicked({ ids, label }); };
  useEffect(() => { selection.set([]); return () => selection.set([]); }, [quoteId]);
  const [error, setError] = useState('');
  // working carts the person left on this quote are not brought back (the quote may have changed since): they are removed, and said so
  const [leftover, setLeftover] = useState<{ offers: string; started: string }[]>([]);
  const [form, setForm] = useState<Capability | null>(null);
  const [formInitial, setFormInitial] = useState<Record<string, string> | undefined>(undefined);
  // the working cart card: an offer being configured and priced before it goes onto the sites
  // Add products (locations, products, configure and price), open in the middle of the quote
  // the quote's Discounts panel (the same as in Add products), opened from the discounts card
  const [discOpen, setDiscOpen] = useState(false);
  // a line already on the quote, opened in the working cart
  const [editing, setEditing] = useState<{ lineId: string; offer?: string; appliesTo?: string } | null>(null);
  const [adding, setAdding] = useState<{ scope?: ScopeParams; prefill?: AddPrefill } | null>(null);
  // a prepared change whose request is being changed in its form: submitting prepares it again with the new values
  const [changing, setChanging] = useState<string | null>(null);
  const [formLabels, setFormLabels] = useState<Record<string, string> | undefined>(undefined);
  const [saved, setSaved] = useState<{ mine: SavedView[]; shared: SavedView[] }>({ mine: [], shared: [] });
  const [plan, setPlan] = useState<SavedPlan | null>(() => loadPlan(quoteId));
  const [fromDoc, setFromDoc] = useState(false);
  const [sharing, setSharing] = useState<SavedView | null>(null);
  const [optionGroup, setOptionGroup] = useState<string | null>(initialOptions ?? null);
  const [compareForm, setCompareForm] = useState(false);
  const [jobRest, setJobRest] = useState<Job['steps'] | null>(null);
  // the design canvas (opened from the assistant chip, or New artifact): widgets and jobs go onto it while it is open
  const [design, setDesign] = useState<Design | null>(null);
  useEffect(() => {
    const open = () => setDesign((d) => d ?? { name: 'Untitled artifact', widgets: [], mode: 'design' });
    window.addEventListener('esm-design', open);
    if (initialDesign) open();
    return () => window.removeEventListener('esm-design', open);
  }, []);
  const toCanvas = async (fn: () => Promise<Answer>, label: string) => {
    if (!design) return run(fn, label);
    setBusy(true); setError('');
    try { const a = await fn(); if (a.card) setDesign((d) => (d ? { ...d, widgets: [...d.widgets, a] } : d)); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  /** A saved artifact opens on the canvas, every widget read again; a single saved view opens as an answer. */
  const openSaved = async (v: SavedView) => {
    setBusy(true); setError('');
    try {
      const r = await harness.openArtifact(quoteId, v.id);
      if (r.kind === 'artifact' && r.widgets) setDesign({ id: v.owner ? undefined : v.id, name: v.name, widgets: r.widgets.filter((w) => w.card), mode: 'preview', shared: v.shared });
      else show(r as Answer);
    } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  // the answers on the page read the quote again whenever it changes, so none shows lines or prices that are gone
  const answersRef = useRef<Answer[]>([]);
  const refreshReads = () => {
    answersRef.current.forEach((a) => {
      const cap = a.result?.capability;
      if (a.kind !== 'read' || !cap || a.result?.runId || a.result?.status === 'Question') return;
      harness.read(quoteId, cap, (a.result?.inputs ?? {}) as Record<string, string>)
        .then((n) => { if (n?.card) setAnswers((prev) => prev.map((p) => (p === a ? { ...n, understood: a.understood } : p))); })
        .catch(() => undefined);
    });
  };
  const refreshBriefing = () => { refreshReads(); return harness.briefing(quoteId).then((b) => { setBriefing(b); setRuns(b.runs); }).catch(() => undefined); };
  useEffect(() => {
    // back to this tab (the quote may have changed in ESM or in another window): read it again
    const back = () => { if (document.visibilityState === 'visible') refreshBriefing(); };
    document.addEventListener('visibilitychange', back);
    return () => document.removeEventListener('visibilitychange', back);
  }, [quoteId]);

  const refreshViews = () => harness.views(quoteId).then(setSaved).catch(() => undefined);
  /* one prepared change, the same three ways forward: Apply; Change (the same request, other values, prepared again); Open in working cart */
  const prepareAgain = (a: Answer, changes?: Record<string, unknown>) => a.result?.runId && run(() => harness.prepareAgain(quoteId, a.result!.runId!, changes), a.card?.title ? `Prepare again: ${a.card.title}` : undefined);
  const changeRequest = (a: Answer) => {
    const c = catalog.find((x) => x.name === a.result?.capability);
    if (!c || !a.result?.runId) return;
    const init = Object.fromEntries(Object.entries(a.result.inputs ?? {}).filter(([, v]) => typeof v === 'string' || typeof v === 'number').map(([k, v]) => [k, String(v)]));
    // the sites as they were resolved, by name (the record keeps them exactly; unchanged, they are used as they are)
    const s = (a.result.summary ?? {}) as Record<string, unknown>;
    setFormLabels(s.sitesLabel ? { sites: `${String(s.sitesLabel)} (as prepared)` } : undefined);
    setChanging(a.result.runId); setFormInitial(init); setForm(c);
  };
  /* the prepared change's own working cart opens in Configure & price; the change is set aside meanwhile (see AddProducts) */
  const openInCart = async (a: Answer) => {
    const s = (a.result?.summary ?? {}) as Record<string, unknown>;
    const runId = a.result?.runId; if (!runId || !s.cartId) return;
    setBusy(true); setError('');
    try {
      await harness.handOver(quoteId, runId);
      setAnswers((prev) => prev.filter((p) => p.result?.runId !== runId));
      refreshRuns();   // it no longer waits: it is being changed in the working cart
      const ids = (x: unknown) => (Array.isArray(x) ? x.map(String) : []);
      setAdding({ scope: { groupIds: ids(s.groupIds), memberIds: ids(s.memberIds) },
        prefill: { productIds: s.productId ? [String(s.productId)] : [], templates: [], promotionIds: [], memberIds: ids(s.memberIds), groupIds: ids(s.groupIds), existing: { runId, cartId: String(s.cartId), title: a.card?.title ?? '' } } });
    } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  const refreshRuns = useCallback(() => harness.runs(quoteId).then(setRuns).catch(() => undefined), [quoteId]);
  useEffect(() => {
    harness.briefing(quoteId).then((b) => { setBriefing(b); setRuns(b.runs); }).catch((e) => setError(String(e.message ?? e)));
    harness.catalog().then(setCatalog).catch(() => undefined);
    refreshViews();
    harness.tidyCarts(quoteId).then((r) => setLeftover(r.removed ?? [])).catch(() => undefined);
    // opened from My day: go straight to the change, the saved view, or the question behind the check
    if (initialRun) run(() => harness.run(initialRun));
    else if (initialView) {
      // a link to a saved artifact opens it on the canvas (every widget read again); a single saved view opens as an answer
      setBusy(true);
      harness.openArtifact(quoteId, initialView).then((r) => {
        if (r.kind === 'artifact' && r.widgets) setDesign({ id: (r.view as any)?.owner ? undefined : initialView, name: r.view?.name ?? 'Artifact', widgets: r.widgets.filter((w) => w.card), mode: 'preview', shared: (r.view as any)?.shared ?? !!(r.view as any)?.owner });
        else if ((r as Answer).result) show(r as Answer);
      }).catch((e) => setError(String(e.message ?? e))).finally(() => setBusy(false));
    }
    else if (initialAsk) run(() => harness.ask(quoteId, initialAsk), initialAsk);
  }, [quoteId]);

  /** A new answer goes to the top of the canvas, and the canvas scrolls to it so the person sees it without scrolling. */
  const [focusTick, setFocusTick] = useState(0);
  useEffect(() => { if (focusTick) document.getElementById('newest')?.scrollIntoView({ behavior: 'smooth', block: 'start' }); }, [focusTick]);
  useEffect(() => { if (adding || editing) window.scrollTo({ top: 0 }); }, [adding, editing]);
  const show = (a: Answer) => {
    if (!a?.result) return;
    setFocusTick((t) => t + 1);
    // an answered question is replaced by the change it led to, so the canvas shows one card per piece of work
    const replaced = (a as Answer & { replaced?: string }).replaced;
    setAnswers((prev) => [a, ...prev.filter((p) => !(replaced && p.result?.runId === replaced)).filter((p) => !(a.result?.runId && p.result?.runId === a.result?.runId) && !(p.result?.status === 'Question' && p.result?.capability === a.result?.capability && a.kind === 'change'))].slice(0, 4));
    if (a.result?.runId) refreshRuns();
    // the thread line for this change follows it: being prepared, ready to review, applied, undone
    if (a.result?.runId) setThread((t) => t.map((x) => (x.runId === a.result?.runId ? { ...x, a: oneLine(a) } : x)));
  };
  const run = async (fn: () => Promise<Answer>, question?: string) => {
    setBusy(true); setError('');
    try {
      const a = await fn();
      // the same question again replaces its earlier answer instead of repeating it
      if (question) setThread((t) => [...t.filter((x) => x.q.trim().toLowerCase() !== question.trim().toLowerCase()), { q: question, a: oneLine(a), at: Date.now(), runId: a?.result?.runId }]);
      // asking to add products or a template: Add products opens with what was understood already selected
      if (a?.kind === 'addProducts' && a.prefill) setAdding({ scope: { groupIds: a.prefill.groupIds, memberIds: a.prefill.memberIds }, prefill: a.prefill });
      else if (a?.result && !(a.reply && !a.card)) show(a);
    } catch (e: any) {
      setError(String(e.message ?? e));
      if (question) setThread((t) => [...t, { q: question, a: 'Not done: ' + String(e.message ?? e), at: Date.now() }]);
    } finally { setBusy(false); }
  };

  useEffect(() => { answersRef.current = answers; }, [answers]);
  // follow ESM's background work (preparing, applying, undoing)
  useEffect(() => {
    const pending = answers.filter((a) => a.result?.runId && WORKING.has(a.result?.status ?? ''));
    if (!pending.length) return;
    const t = setTimeout(() => pending.forEach((a) => harness.run(a.result?.runId!).then((n) => { show({ ...n, understood: a.understood }); if (!WORKING.has(n.result?.status ?? '') && (a.result?.status === 'Applying' || a.result?.status === 'Undoing')) refreshBriefing(); }).catch(() => undefined)), 3000);
    return () => clearTimeout(t);
  }, [answers]);

  const ask = (q: string) => run(() => harness.ask(quoteId, q), q);
  const answerQuestion = (a: Answer, input: string, o: Option, remember: boolean) => {
    const q = a.result?.questions?.[0];
    const rem = remember && q?.learn ? [{ kind: q.learn.kind, phrase: q.learn.phrase, context: q.learn.context, means: o.value, label: o.label }] : undefined;
    run(() => (a.kind === 'read'
      ? harness.read(quoteId, a.result?.capability!, { ...(a.result?.inputs ?? {}), [input]: o.value })
      : harness.prepare(quoteId, a.result?.capability!, (a.result?.inputs ?? {}) as Record<string, unknown>, { [input]: o.value }, rem, a.result?.runId)), o.label);
  };
  // Apply the working cart is used by Add products only (it needs a cart built there), so it is not offered on its own
  const changes = catalog.filter((c) => c.kind !== 'Read' && (c.kind as string) !== 'Start' && c.name !== 'Apply_Working_Cart' && c.name !== 'Save_Edited_Lines');
  const views = catalog.filter((c) => c.kind === 'Read');
  // options prepared together wait as one row
  const waitingAll = runs.filter((r) => r.status === 'Previewed' || r.status === 'Question');
  const optionSets = [...new Set(waitingAll.filter((r) => r.optionGroup).map((r) => r.optionGroup!))];
  const waiting = waitingAll.filter((r) => !r.optionGroup).slice(0, 3);
  const totals = briefing?.overview?.data as Record<string, any> | undefined;
  const money = (n?: number) => (n == null ? '—' : new Intl.NumberFormat(undefined, { style: 'currency', currency: briefing?.currency || 'EUR' }).format(Number(n)));
  const ready = answers.find((a) => a.result?.status === 'Previewed');
  const status = busy ? 'Working on it…' : WORKING.has(answers[0]?.result?.status ?? '') ? 'ESM is working in the background…' : ready ? 'A change is ready for you to review' : briefing ? `Keeping ${briefing.quote.name} in view` : 'Reading the quote…';

  const chips: [string, string][] = totals ? [['Sites', Number(totals.sites ?? 0).toLocaleString()], ['Groups', String((totals.groups ?? []).length)], ['Monthly', money(totals.recurringTotal)], ['One time', money(totals.oneTimeTotal)], ['Discounts', String(totals.discounts ?? 0)], ...(totals.masterOrder ? [['Orders', String(totals.masterOrder)] as [string, string]] : [])] : [];

  /** A widget from the catalog: read it now (or ask for its inputs first) and show it on the canvas. */
  const addWidget = (c: Capability) => { if ((c.inputs ?? []).some((d) => d.required)) setForm(c); else toCanvas(() => harness.read(quoteId, c.name, {}), c.label); };
  /** A job: its steps in order, each an ordinary read, or the document or options flow. */
  const startJob = (j: Job) => runSteps(j.steps);
  // chosen on My day before the quote was open: carry it out here once, when the catalog is loaded
  const carried = useRef(false);
  useEffect(() => {
    if (carried.current || catalog.length === 0) return;
    if (initialWidget && design) { carried.current = true; const c = catalog.find((x) => x.name === initialWidget); if (c) addWidget(c); }
    else if (initialJob) { carried.current = true; harness.jobs().then((js) => { const j = js.find((x) => x.name === initialJob); if (j) startJob(j); }).catch(() => undefined); }
    else if (initialForm) { carried.current = true; if (initialForm === 'Add_Offer_To_Sites') setAdding({}); else { const c = catalog.find((x) => x.name === initialForm); if (c) { setFormInitial(initialValues); setForm(c); } } }
    else if (initialCompare) { carried.current = true; const c = catalog.find((x) => x.name === 'Add_Offer_To_Sites') ?? changes[0]; if (c) { setCompareForm(true); setForm(c); } }
  }, [catalog, design]);
  // a step that needs input opens its form; the rest of the job carries on after it
  const runSteps = async (steps: Job['steps']) => {
    for (let i = 0; i < steps.length; i++) {
      const st = steps[i];
      if (st.step === 'document') { setFromDoc(true); return; }
      if (st.step === 'options') { const c = catalog.find((x) => x.name === 'Add_Offer_To_Sites') ?? changes[0]; if (c) { setCompareForm(true); setForm(c); } return; }
      if (st.read) {
        const c = catalog.find((x) => x.name === st.read);
        if (c && (c.inputs ?? []).some((d) => d.required)) { setJobRest(steps.slice(i + 1)); setForm(c); return; }
        await toCanvas(() => harness.read(quoteId, st.read!, {}), c?.label ?? st.read!);
      }
    }
  };
  const left = (
    <RailPanel firstLabel="This quote" focusArtifacts={!!design} first={
    <div className="grid min-w-0 grid-cols-[minmax(0,1fr)] content-start gap-4"><SitePicker quoteId={quoteId} picked={picked.ids} onChange={pick} />
    <SavedViews quoteName={briefing?.quote.name} mine={saved.mine} shared={saved.shared}
      onHome={() => { setAnswers([]); setError(''); }}
      onOpen={openSaved}
      onShare={(v) => setSharing(v)}
      onRemove={(v) => harness.removeView(v.id).then(refreshViews).catch((e) => setError(String(e.message ?? e)))} /></div>
    } artifacts={
      <ArtifactsPanel quoteId={quoteId} mine={saved.mine} shared={saved.shared} designing={!!design}
        onOpenView={openSaved} onShare={(v) => setSharing(v)}
        onRemove={(v) => harness.removeView(v.id).then(refreshViews).catch((e) => setError(String(e.message ?? e)))}
        onWidget={addWidget} onJob={startJob}
        onNew={(k) => { if (k === 'view') setDesign((d) => d ?? { name: 'Untitled artifact', widgets: [], mode: 'design' }); if (k === 'document') setFromDoc(true); if (k === 'options') { const c = catalog.find((x) => x.name === 'Add_Offer_To_Sites') ?? changes[0]; if (c) { setCompareForm(true); setForm(c); } } }} />
    } />
  );

  const center = (
    <div className={`mx-auto grid w-full grid-cols-[minmax(0,1fr)] content-start gap-4 pb-24 ${adding || editing ? 'max-w-none' : 'max-w-4xl group-data-[full=true]/center:max-w-6xl'}`}>
      {/* breadcrumb, title, the facts as chips */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <span className="flex items-center gap-2 text-xs text-gray-600">
          <button onClick={onHome} className="inline-flex items-center gap-1 text-brand hover:underline"><ArrowLeft className="size-3.5" />My day</button>
          <span>/</span><span>{briefing ? `${briefing.quote.account ?? ''} · Enterprise Quote` : ''}</span>
        </span>
        {briefing && <span className="inline-flex items-center gap-1.5 rounded-full border border-gray-200 bg-white px-3 py-1 text-xs text-gray-700"><Building2 className="size-3.5" />{briefing.quote.account} · {briefing.quote.status}</span>}
      </div>
      <h1 className="text-2xl font-bold">{briefing ? briefing.quote.name : 'Loading quote…'}</h1>
      {briefing && <p className="-mt-2 text-gray-600">{briefing.lead}</p>}
      {chips.length > 0 && (
        <div className="flex flex-wrap gap-2">
          {chips.map(([l, v]) => {
            // each fact opens the view behind it, as an answer card on the quote
            const [cap, inputs, q] = CHIP_VIEW[l] ?? [];
            return cap
              ? <button key={l} disabled={busy} title={q} onClick={() => run(() => harness.read(quoteId, cap, inputs ?? {}), q)} className="cursor-pointer rounded-full border border-gray-200 bg-white px-3 py-1 text-xs hover:border-brand hover:bg-blue-50"><span className="text-gray-500">{l}</span> <span className="font-semibold">{v}</span></button>
              : <span key={l} className="rounded-full border border-gray-200 bg-white px-3 py-1 text-xs"><span className="text-gray-500">{l}</span> <span className="font-semibold">{v}</span></span>;
          })}
          {/* the main selling flow stays one click away on the quote; every other action is in the assistant's Actions tab */}
          <button disabled={busy} onClick={() => setAdding({})} className="ml-auto rounded-full bg-brand px-3 py-1 text-xs font-semibold text-white hover:opacity-90">+ Add products</button>
        </div>
      )}

      {picked.ids.length > 0 && (
        <div className="flex flex-wrap items-center gap-2 rounded-md border border-blue-200 bg-blue-50/60 px-3 py-2 text-sm text-blue-900">
          <MapPin className="size-4 text-brand" /><span><span className="font-semibold">Selected: {picked.label}.</span> Ask about "these sites", or leave a change's sites empty, and it applies to them.</span>
          <button className="ml-auto inline-flex items-center gap-1 text-xs text-gray-600 hover:underline" onClick={() => pick([], '')}><X className="size-3" />Clear</button>
        </div>
      )}

      {(waiting.length > 0 || optionSets.length > 0 || (briefing?.attention?.length ?? 0) > 0) && (
        <ul className="grid grid-cols-[minmax(0,1fr)] gap-2">
          {optionSets.filter((g) => g !== optionGroup).map((g) => {
            const rs = waitingAll.filter((r) => r.optionGroup === g);
            return (
              <li key={g} className="flex items-center justify-between gap-3 rounded-md border border-blue-200 bg-blue-50 px-3 py-2">
                <span className="text-blue-900"><span className="font-semibold">{rs.length === 1 ? '1 option left from a comparison:' : `${rs.length} options to compare:`}</span> {rs.map((r) => r.optionLabel).join(' · ')}</span>
                <button className={btn.neutral} onClick={() => setOptionGroup(g)}>Compare</button>
              </li>
            );
          })}
          {waiting.filter((r) => !answers.some((a) => a.result?.runId === r.runId)).map((r) => (
            <li key={r.runId} className="flex items-center justify-between gap-3 rounded-md border border-blue-200 bg-blue-50 px-3 py-2">
              <span className="text-blue-900"><span className="font-semibold">Waiting for you:</span> {r.title} <span className="rounded-full bg-white px-1.5 text-[11px] font-semibold text-brand">{r.statusWords}</span></span>
              <button className={btn.neutral} disabled={busy} onClick={() => run(() => harness.run(r.runId))}>Open</button>
            </li>
          ))}
          {(briefing?.attention ?? []).slice(0, 3).map((t) => (
            <li key={t.key} className="flex items-center justify-between gap-3 rounded-md border border-amber-200 bg-amber-50 px-3 py-2">
              <span className="flex items-center gap-2 text-amber-900"><AlertTriangle className="size-4" />{t.title}</span>
              {t.ask && <button className={btn.neutral} disabled={busy} onClick={() => ask(t.ask!)}>Look into it</button>}
            </li>
          ))}
        </ul>
      )}

      {optionGroup && <OptionsBoard quoteId={quoteId} group={optionGroup} onClose={() => setOptionGroup(null)} onDone={(a) => { setOptionGroup(null); if (a) show(a); refreshBriefing(); refreshRuns(); }} />}
      {plan && <PlanSteps quoteId={quoteId} saved={plan} onClose={() => setPlan(null)} onChanged={refreshBriefing} />}
      {!plan && fromDoc && <Card icon={LayoutGrid} title="Add from a customer document" subtitle="Sites and services from an RFP, site list or email, as steps you apply one by one"
        actions={<button className="text-xs text-gray-500 hover:underline" onClick={() => setFromDoc(false)}>Cancel</button>}><PlanFromDocument quoteId={quoteId} onPlan={(p) => { setPlan(p); setFromDoc(false); }} /></Card>}
      {leftover.length > 0 && (
        <div className="flex items-start justify-between gap-3 rounded border border-amber-200 bg-amber-50 p-3 text-amber-900">
          <p>Changes you had not applied were not kept: {leftover.map((l) => `${l.offers} (started ${l.started})`).join('; ')}. The quote may have changed since, so start again from Add products or Edit in working cart.</p>
          <button onClick={() => setLeftover([])} aria-label="Dismiss" className="shrink-0 rounded p-1 hover:bg-amber-100"><X className="size-4" /></button>
        </div>
      )}
      {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-3 text-red-800"><AlertTriangle className="mt-0.5 size-4" /> {error}</div>}
      {busy && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Working on it…</p>}

      <div id="newest" className="scroll-mt-4" />
      {adding && <AddProducts key={JSON.stringify(adding)} quoteId={quoteId} initialScope={adding.scope} prefill={adding.prefill} onRestored={(a) => show(a)} onClose={() => { setAdding(null); refreshBriefing(); refreshRuns(); }} onChanged={() => { refreshBriefing(); refreshRuns(); }} />}
      {editing && !adding && <EditLine key={editing.lineId} quoteId={quoteId} lineId={editing.lineId} offer={editing.offer} appliesTo={editing.appliesTo} onClose={() => { setEditing(null); refreshBriefing(); refreshRuns(); }} onChanged={() => { refreshBriefing(); refreshRuns(); }} />}
      {!adding && !editing && (<>
      {answers.map((a, i) => (
        <HarnessCard key={(a.result?.runId ?? a.result?.capability ?? '') + i} answer={a} busy={busy}
          onAnswer={(input, o, remember) => answerQuestion(a, input, o, remember)}
          onApply={() => a.result?.runId && run(() => harness.apply(quoteId, a.result?.runId!))}
          onDiscard={() => a.result?.runId && run(() => harness.discard(quoteId, a.result?.runId!))}
          onUndo={() => a.result?.runId && run(() => harness.undo(quoteId, a.result?.runId!))}
          onSave={async (name, all) => { await harness.saveView(quoteId, name, a.result?.capability!, (a.result?.inputs ?? {}) as Record<string, unknown>, all); refreshViews(); }}
          onUseRow={(cap, inputs, label) => run(() => harness.prepare(quoteId, cap, inputs), label)}
          onManageDiscounts={() => setDiscOpen(true)} onEditLine={(id, row) => setEditing({ lineId: id, ...row })}
          onPrepareAgain={() => prepareAgain(a)}
          onChange={a.result?.canPrepareAgain && catalog.some((x) => x.name === a.result?.capability) ? () => changeRequest(a) : undefined}
          onOpenInCart={a.result?.capability === 'Add_Offer_To_Sites' && (a.result?.summary as any)?.cartId ? () => openInCart(a) : undefined} />
      ))}
      {answers.length === 0 && briefing?.overviewCard && <HarnessCard answer={{ kind: 'read', result: { status: '' }, card: briefing.overviewCard }} />}

      </>)}

      {/* the main next step, as a bar at the bottom of the canvas */}
      {ready && (
        <div className="sticky bottom-4 flex items-center justify-between gap-3 rounded-xl border border-gray-200 bg-white px-4 py-3 shadow-lg">
          <span className="truncate">{ready.result.stale ? 'Out of date' : 'Ready'}: <span className="font-semibold">{ready.card.title}</span>{ready.card.hasDelta ? <span className="text-gray-600"> · {ready.card.deltaLabel}</span> : null}</span>
          <span className="flex shrink-0 gap-2">
            <button className={btn.neutral} disabled={busy} onClick={() => run(() => harness.discard(quoteId, ready.result.runId!))}>Discard</button>
            {/* the same choice as on the card: an out-of-date change is prepared again, never applied as it is */}
            {ready.result.stale
              ? ready.result.canPrepareAgain && <button className={btn.brand} disabled={busy} onClick={() => prepareAgain(ready)}>Prepare again</button>
              : <button className={btn.brand} disabled={busy} onClick={() => run(() => harness.apply(quoteId, ready.result.runId!))}>Apply</button>}
          </span>
        </div>
      )}
      {!ready && !adding && !editing && <AskBox placeholder="Ask about this quote, or say what to change" suggestions={SUGGESTIONS} busy={busy} onAsk={ask} />}
    </div>
  );

  /*
   * The assistant's Actions, in the order a seller works: add, change, discounts, remove, orders, look up. Each entry is one job with
   * one way to do it: adding products and templates is Add products (it asks for the locations first); a list of sites is the
   * document flow; discounts are one place; orders appear when the quote is ready for them; a new deal starts on My day.
   */
  const cap = (n: string) => catalog.find((c) => c.name === n);
  const item = (n: string, label?: string) => { const c = cap(n); return c ? { key: n, label: label ?? c.label, description: c.description, onClick: () => setForm(c) } : null; };
  const ordersReady = ((briefing as any)?.path?.steps ?? []).some((st: { label: string; state: string }) => st.label === 'Orders' && st.state !== 'todo');
  const actionGroups = ([
    { title: 'Add to the quote', items: [
      { key: 'add', label: 'Add products', description: 'Choose the locations, then products, cart templates and promotions; configure and price them in one working cart', onClick: () => setAdding({}) },
      cap('Add_Offer_To_Sites') ? { key: 'compareOffers', label: 'Compare offers for some sites', description: 'Two or three offers priced side by side with their standard settings; choose one, then apply, change or configure it', onClick: () => { setCompareForm(true); setForm(cap('Add_Offer_To_Sites')!); } } : null,
      { key: 'doc', label: 'Add sites and services from a document or list', description: 'Read an RFP, a site list or an email and prepare the sites, groups and offers it asks for', onClick: () => setFromDoc(true) },
      item('Create_Group'),
    ] },
    { title: 'Change what is on the quote', items: [
      item('Change_Setting', 'Change a setting on many sites'), item('Change_Quantity'), item('Add_Component'), item('Adjust_Price'), item('Remove_Promotion'),
      { key: 'editLine', label: 'Change one line in the working cart', description: 'Open Offers on the quote and choose Edit in working cart on the line', onClick: () => run(() => harness.read(quoteId, 'Quote_Lines', {}), 'Offers on the quote') },
    ] },
    { title: 'Discounts', items: [
      { key: 'discounts', label: 'Manage discounts', description: 'See the quote discounts and their approvals; add one or remove one', onClick: () => setDiscOpen(true) },
      item('Draft_Discount'), item('Decide_Discount'), item('Resubmit_Discount'), item('Apply_Approved_Discount'),
    ] },
    { title: 'Remove', items: [item('Remove_Lines'), item('Remove_Sites')] },
    ...(ordersReady ? [{ title: 'Orders', items: [item('Create_Orders'), item('Submit_Orders')] }] : []),
    { title: 'Look up', items: views.map((c) => ({ key: c.name, label: c.label, description: c.description, onClick: () => addWidget(c) })) },
  ] as { title: string; items: ({ key: string; label: string; description?: string; onClick: () => void } | null)[] }[])
    .map((g) => ({ ...g, items: g.items.filter((x): x is { key: string; label: string; description?: string; onClick: () => void } => !!x) }))
    .filter((g) => g.items.length > 0);

  const right = (
    <AssistantPanel status={status} path={(briefing as any)?.path} policy={(briefing as any)?.policy} thread={thread} activity={runs}
      suggestions={SUGGESTIONS} busy={busy} onAsk={ask} onOpenRun={(id) => run(() => harness.run(id))}
      actions={actionGroups} />
  );

  const canvas = design && (
    <DesignCanvas quoteId={quoteId} quoteName={briefing?.quote.name} account={briefing?.quote.account} design={design} onChange={setDesign}
      exitLabel={fromMyDay ? 'Back to My day' : 'Back to the quote'} onExit={() => { setDesign(null); if (fromMyDay) onHome(); }}
      starters={['Quote_Overview', 'Quote_Lines', 'Site_Breakdown', 'Quote_Discounts'].map((n) => views.find((v) => v.name === n)).filter((v): v is Capability => !!v).map((v) => ({ label: v.label, onClick: () => addWidget(v) }))}
      adding={busy} onSaved={() => refreshViews()} onShare={(id, name) => setSharing({ id, name } as SavedView)} />
  );
  return (
    <>
      <ThreePanels left={left} center={canvas ?? center} right={right} wide={!!design || !!adding || !!editing} />
      <DiscountsPanel mode="quote" quoteId={quoteId} open={discOpen} onClose={() => setDiscOpen(false)} onChanged={() => { refreshBriefing(); refreshRuns(); }} />
      {sharing && <ShareDialog view={sharing} onClose={() => setSharing(null)} onChanged={refreshViews} />}
      {form && (
        <CapabilityForm key={form.name + JSON.stringify(formInitial ?? {})} capability={form} quoteId={quoteId} initial={formInitial} initialLabels={formLabels} busy={busy} compareDefault={compareForm} onClose={() => { setForm(null); setFormInitial(undefined); setCompareForm(false); setJobRest(null); setChanging(null); setFormLabels(undefined); }}
          onOptions={async (inputs, vary, values) => { setForm(null); setCompareForm(false); setBusy(true); setError(''); try { const o = await harness.options(quoteId, form.name, inputs, vary, values); setOptionGroup(o.group); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); } }}
          onRun={async (inputs) => { const c = form; const replaces = changing; setForm(null); setChanging(null); setFormInitial(undefined); setFormLabels(undefined);
            if (replaces) { await run(() => harness.prepareAgain(quoteId, replaces, inputs), `Change: ${c.label}`); return; }
            await (c.kind === 'Read' ? toCanvas(() => harness.read(quoteId, c.name, inputs), c.label) : run(() => harness.prepare(quoteId, c.name, inputs), c.label));
            if (jobRest) { const rest = jobRest; setJobRest(null); runSteps(rest); } }} />
      )}
    </>
  );
}
