import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router';
import { AlertTriangle, ArrowLeft, LayoutGrid, Loader2 } from 'lucide-react';
import HarnessCard from './HarnessCard';
import SimpleView from './SimpleView';
import MiddleAnswer from './MiddleAnswer';
import { OverviewView, PricingView, ViewSwitch, type Persona } from './PersonaViews';
import NewQuoteCard, { DOCUMENT_GUIDE_ADD, isDocumentRequest, isNewQuoteRequest, type Typed } from './NewQuoteCard';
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
import QuoteView from './QuoteView';
import AssistantPanel, { type ThreadEntry } from './AssistantPanel';
import { RailPanel, ThreePanels, TopBar } from './Shell';
import ArtifactsPanel from './ArtifactsPanel';
import SitePicker from './SitePicker';
import { Card, btn } from './ui';
import type { Answer, Briefing, Capability, Job, Option, QuoteLineRow, QuoteView as QView, RunRow, SavedView, SiteFilter } from '@/api/harness';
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
  // the workspace fills exactly the window below whatever Salesforce shows above it (for example the "Logged in as" banner), so only
  // the middle scrolls and the assistant's box always stays in view
  const rootRef = useRef<HTMLDivElement>(null);
  const [appH, setAppH] = useState<number | null>(null);
  useLayoutEffect(() => {
    const fit = () => {
      const el = rootRef.current; if (!el) return;
      const top = el.getBoundingClientRect().top + window.scrollY;
      setAppH(Math.max(480, window.innerHeight - top));
      if (window.scrollY && window.innerWidth >= 1024) window.scrollTo(0, 0);
    };
    fit();
    const ts = [300, 1500, 4000].map((ms) => setTimeout(fit, ms));
    window.addEventListener('resize', fit);
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(fit) : null;
    ro?.observe(document.body);
    return () => { ts.forEach(clearTimeout); window.removeEventListener('resize', fit); ro?.disconnect(); };
  }, []);
  return (
    <div ref={rootRef} style={appH ? ({ '--app-h': `${appH}px` } as React.CSSProperties) : undefined}
      className="flex min-h-screen flex-col bg-gray-50 text-sm text-gray-900 lg:h-[var(--app-h,100vh)] lg:min-h-0 lg:overflow-hidden">
      <TopBar onAssistant={quoteId ? () => window.dispatchEvent(new Event('esm-design')) : undefined} onPickQuote={quoteId ? undefined : (id) => setParams({ quoteId: id, design: '1', from: 'myday' })} />
      {quoteId
        ? <QuoteWorkspace key={quoteId} quoteId={quoteId} fromMyDay={params.get('from') === 'myday'} initialOptions={params.get('options') ?? undefined} initialRun={params.get('run') ?? undefined} initialAsk={params.get('ask') ?? undefined} initialDesign={params.get('design') === '1'} initialWidget={params.get('widget') ?? undefined} initialJob={params.get('job') ?? undefined} initialCompare={params.get('compare') === '1'} initialForm={params.get('form') ?? undefined} initialValues={params.get('values') ? JSON.parse(params.get('values')!) : undefined} initialView={params.get('view') ?? undefined} onHome={() => setParams({})} onOpenQuote={(id) => setParams({ quoteId: id })} onNewFromDocument={(q) => setParams({ newdoc: q })} />
        : <MyDay key={params.get('newdoc') ?? 'myday'} onOpen={open} initialDoc={params.get('newdoc') ?? undefined} />}
    </div>
  );
}


const SUGGESTIONS = ['What needs attention?', 'Give me an overview of the quote', 'Which sites are on copper?', 'Which cart templates can I use?'];

/** Brings a part of the quote into view inside the middle panel only (the page and its top bar stay where they are). */
function toInCentre(id: string) {
  const el = document.getElementById(id); if (!el) return;
  const box = el.closest('section[data-full]') as HTMLElement | null;
  if (!box || box.scrollHeight <= box.clientHeight) return;
  box.scrollTo({ top: box.scrollTop + el.getBoundingClientRect().top - box.getBoundingClientRect().top - 16, behavior: 'smooth' });
}

/** Where on the quote a change shows its result: the section id and its name, said in the thread. */
function sectionOf(capability?: string): [string, string] | null {
  const c = capability ?? '';
  if (/Order/.test(c)) return ['q-orders', 'Orders'];
  if (/Discount/.test(c)) return ['q-discounts', 'Discounts'];
  if (/Workflow/.test(c)) return ['q-workflows', 'Workflows'];
  if (/Site|Group|Access_Result|Member/.test(c)) return ['q-sites', 'Sites'];
  if (/Offer|Line|Quantity|Price|Reprice|Component|Template|Setting|Cart|Promotion|Adjust/.test(c)) return ['q-offers', 'Offers'];
  return null;
}
/** Brings a section of the quote into view and outlines it for a few seconds, so it is clear where the result is. */
function highlight(id: string) {
  toInCentre(id);
  const el = document.getElementById(id); if (!el) return;
  // something new on the quote (a change prepared, a section an answer points to): a strong frame for a while, so the eye finds it
  el.classList.add('ring-4', 'ring-brand', 'ring-offset-2', 'rounded-lg', 'shadow-lg', 'transition-shadow');
  setTimeout(() => el.classList.remove('ring-4', 'ring-brand', 'ring-offset-2', 'shadow-lg'), 8000);
}

/** What happened to a change, in one line for the thread, said as it is: waiting on the quote, applied, not done and why. */
function changeLine(a: Answer): string {
  const st = a.result?.status ?? '', t = a.card?.title ?? a.result?.label ?? 'The change';
  const money = a.card?.hasDelta ? ` (${a.card.deltaLabel})` : '';
  if (st === 'Previewed') return a.result?.stale ? `${t}: ${a.result.stale}` : `${t}${money} is prepared and waits under Changes on the quote. Nothing changes until you apply it.`;
  if (st === 'Question') return a.result?.questions?.[0]?.prompt ?? 'One question first, under Changes on the quote.';
  if (WORKING.has(st)) return `${t}: ESM is working on it; it is under Changes on the quote.`;
  if (st === 'Verified' && a.result?.capability === 'Decide_Discount') return `Done: ${t}. It is recorded in the discount's approval history.`;
  if (st === 'Verified' && (a.result?.summary as any)?.needsApproval) return `Sent for approval: ${t}. Prices change once it is approved.`;
  if (st === 'Verified') return `Applied: ${t}${money}. Undo is on its card on the quote.`;
  if (st === 'Mismatch') return `Applied, but the quote does not read back as expected: ${t}. See it under Changes.`;
  if (st === 'Undone') return `Undone: ${t}.`;
  if (st === 'Discarded') return `Discarded: ${t}.`;
  if (st === 'Blocked' || st === 'Failed') return `Not done: ${a.result?.message ?? 'it could not be prepared.'}`;
  if (st === 'No change') return `Nothing to change: ${a.result?.message ?? t}.`;
  return oneLine(a);
}

/** One line for the thread: the full answer stays on the canvas. */
function oneLine(a: Answer): string {
  if (a.reply && !a.card) return a.reply;
  const c = a.card;
  if (!c) return a.reply ?? 'Done.';
  if (a.result?.status === 'Question') return a.result?.questions?.[0]?.prompt ?? 'One question first.';
  const money = c.hasComparison ? ` ${c.nowRecurring} → ${c.afterRecurring}.` : '';
  return `${c.title}${c.hasBadge ? ` (${(c.badgeLabel ?? '').charAt(0).toLowerCase() + (c.badgeLabel ?? '').slice(1)})` : ''}.${money}`;
}

function QuoteWorkspace({ fromMyDay, quoteId, initialOptions, initialRun, initialAsk, initialView, initialDesign, initialWidget, initialJob, initialCompare, initialForm, initialValues, onHome, onOpenQuote, onNewFromDocument }: { fromMyDay?: boolean; quoteId: string; initialForm?: string; initialValues?: Record<string, string>; initialDesign?: boolean; initialWidget?: string; initialJob?: string; initialCompare?: boolean; initialOptions?: string; initialRun?: string; initialAsk?: string; initialView?: string; onHome: () => void; onOpenQuote?: (quoteId: string) => void; onNewFromDocument?: (request: string) => void }) {
  const [briefing, setBriefing] = useState<Briefing | null>(null);
  const [catalog, setCatalog] = useState<Capability[]>([]);
  // the live quote in the middle (one read: header, changes waiting, lines, sites, discounts, orders, what may be done)
  const [view, setView] = useState<QView | null>(null);
  const [siteSearch, setSiteSearch] = useState('');
  const viewSeq = useRef(0);
  const [siteFilter, setSiteFilter] = useState<SiteFilter>({});
  const filterRef = useRef<SiteFilter>({}); filterRef.current = siteFilter;
  const loadView = (search = siteSearch) => { const n = ++viewSeq.current; return harness.quoteView(quoteId, search, filterRef.current).then((v) => { if (n === viewSeq.current) setView(v); return v; }).catch((e) => { setError(String(e.message ?? e)); return undefined; }); };
  const [siteBusy, setSiteBusy] = useState(false);
  useEffect(() => { setSiteBusy(true); loadView(siteSearch)?.finally(() => setSiteBusy(false)); }, [siteSearch, siteFilter]);
  // asking from the quote when the assistant is hidden opens it, so the answer is seen where the conversation is
  const [openRight, setOpenRight] = useState(0);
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
  /** the Simple view: products left, settings as buttons, totals right (no working cart to open) */
  // the view of the quote for the person looking at it: Full, Simple, Pricing (deal desk), Overview (account executive)
  const [persona, setPersona] = useState<Persona>('full');
  const simple = persona === 'simple';
  const setSimple = (on: boolean) => setPersona(on ? 'simple' : 'full');
  // a simple quote (no site list, or one site: a small business) opens in the Simple view, once
  const simpleOnce = useRef(false);
  useEffect(() => { if (!view || simpleOnce.current) return; simpleOnce.current = true; if ((view.totals.sites ?? 0) <= 1 && view.stage !== 'ordered') setSimple(true); }, [view]);
  // a prepared change whose request is being changed in its form: submitting prepares it again with the new values
  const [changing, setChanging] = useState<string | null>(null);
  const [formLabels, setFormLabels] = useState<Record<string, string> | undefined>(undefined);
  const [saved, setSaved] = useState<{ mine: SavedView[]; shared: SavedView[] }>({ mine: [], shared: [] });
  const [plan, setPlan] = useState<SavedPlan | null>(() => loadPlan(quoteId));
  const [fromDoc, setFromDoc] = useState(false);
  const [planRun, setPlanRun] = useState<string | undefined>(undefined);
  const [planLeft, setPlanLeft] = useState(0);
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
  // a job's parts (Get ready) are kept together and given as one briefing in the thread
  const jobGroup = useRef<{ label: string; answers: Answer[] } | null>(null);
  const flushJob = () => {
    const g = jobGroup.current; jobGroup.current = null;
    if (!g || g.answers.length === 0) return;
    setThread((t) => [...t, { q: g.label, a: `${g.answers.length} part${g.answers.length === 1 ? '' : 's'}`, at: Date.now(), group: g.answers }]);
    setOpenRight((n) => n + 1);
  };
  const toCanvas = async (fn: () => Promise<Answer>, label: string) => {
    if (!design && jobGroup.current) {
      setBusy(true); setError('');
      try { const a = await fn(); if (a?.card) jobGroup.current?.answers.push(a); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
      return;
    }
    if (!design) return run(fn, label);
    setBusy(true); setError('');
    try { const a = await fn(); if (a.card) setDesign((d) => (d ? { ...d, widgets: [...d.widgets, a] } : d)); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  /** A saved artifact opens on the canvas, every widget read again; a single saved view opens as an answer. */
  const openSaved = async (v: SavedView) => {
    setBusy(true); setError('');
    try {
      const r = await harness.openArtifact(quoteId, v.id);
      if (r.kind === 'artifact' && r.widgets) setDesign({ id: v.owner ? undefined : v.id, name: v.name, widgets: r.widgets.filter((w) => w.card), mode: 'preview', shared: !!v.owner });   // read-only only when someone else owns it (sharing your own keeps it yours)
      else show(r as Answer, v.name);   // labelled with the name it was saved under
    } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  const refreshBriefing = () => { loadView(); return harness.briefing(quoteId).then((b) => { setBriefing(b); setRuns(b.runs); }).catch(() => undefined); };
  useEffect(() => {
    // back to this tab (the quote may have changed in ESM or in another window): read it again
    const back = () => { if (document.visibilityState === 'visible') refreshBriefing(); };
    document.addEventListener('visibilitychange', back);
    return () => document.removeEventListener('visibilitychange', back);
  }, [quoteId]);

  /** Removing your own artifact or view; when it is shared, the people who have it are named first (they lose it too, and it cannot be undone). */
  const removeSaved = async (v: SavedView) => {
    try {
      if (v.shared) {
        const who = (await harness.shares(v.id).catch(() => ({ with: [] as { name: string }[] }))).with.map((p) => p.name);
        if (!window.confirm(`Remove "${v.name}"? ${who.length ? who.join(', ') + (who.length === 1 ? ' has' : ' have') + ' it and will lose it too.' : 'It is shared, and the people who have it will lose it too.'} This cannot be undone.`)) return;
      }
      await harness.removeView(v.id); refreshViews();
    } catch (e: any) { setError(String(e.message ?? e)); }
  };
  const refreshViews = () => harness.views(quoteId).then(setSaved).catch(() => undefined);
  /* one prepared change, the same three ways forward: Apply; Change (the same request, other values, prepared again); Open in working cart */
  const prepareAgain = (a: Answer, changes?: Record<string, unknown>) => a.result?.runId && run(() => harness.prepareAgain(quoteId, a.result!.runId!, changes), a.card?.title ? `Prepare again: ${a.card.title}` : undefined);
  const changeRequest = (a: Answer) => {
    const c = catalog.find((x) => x.name === a.result?.capability);
    if (!c || !a.result?.runId) return;
    const init = Object.fromEntries(Object.entries(a.result.inputs ?? {}).filter(([, v]) => typeof v === 'string' || typeof v === 'number').map(([k, v]) => [k, String(v)]));
    // the sites as they were resolved, by name (the record keeps them exactly; unchanged, they are used as they are)
    const s = (a.result.summary ?? {}) as Record<string, unknown>;
    // the sites by name: as prepared, or the quote's own groups and sites for the ids recorded
    const names: Record<string, string> = Object.fromEntries([...(view?.groups ?? []).map((g) => [g.id, `${g.name} (group)`]), ...(view?.sites ?? []).map((x) => [x.id, x.site])]);
    const ids = String(init.sites ?? '').split(/,\s*/).filter(Boolean);
    const named = ids.length && ids.every((i) => names[i]) ? ids.map((i) => names[i]).join(', ') : '';
    setFormLabels(s.sitesLabel ? { sites: `${String(s.sitesLabel)} (as prepared)` } : named ? { sites: named } : undefined);
    setChanging(a.result.runId); setFormInitial(init); setForm(c);
  };
  /* the prepared change's own working cart opens in Configure & price; the change is set aside meanwhile (see AddProducts) */
  const openInCart = async (a: Answer) => {
    const s = (a.result?.summary ?? {}) as Record<string, unknown>;
    const runId = a.result?.runId; if (!runId || !s.cartId) return;
    setBusy(true); setError('');
    try {
      await harness.handOver(quoteId, runId);
      loadView(); refreshRuns();   // it no longer waits: it is being changed in the working cart
      const ids = (x: unknown) => (Array.isArray(x) ? x.map(String) : []);
      setAdding({ scope: { groupIds: ids(s.groupIds), memberIds: ids(s.memberIds) },
        prefill: { productIds: s.productId ? [String(s.productId)] : [], templates: [], promotionIds: [], memberIds: ids(s.memberIds), groupIds: ids(s.groupIds), existing: { runId, cartId: String(s.cartId), title: a.card?.title ?? '' } } });
    } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  const refreshRuns = useCallback(() => harness.runs(quoteId).then(setRuns).catch(() => undefined), [quoteId]);
  // a quote just created from the assistant: its Thread starts with the conversation that led to it, and Activity is read again
  // while ESM finishes recording the creation
  useEffect(() => {
    let carried: { q: string; a: string; at: number }[] = [];
    try { const c = sessionStorage.getItem('esm.carry.' + quoteId); if (c) { carried = JSON.parse(c); sessionStorage.removeItem('esm.carry.' + quoteId); } } catch { carried = []; }
    if (!carried.length) return;
    setThread([...carried, { q: '', a: 'The quote is created and open. Next: add its sites ("Add a site called … at …"), or from a document; then the offers.', at: Date.now() }]);
    [2000, 6000, 15000].forEach((ms) => setTimeout(() => { refreshRuns(); }, ms));
  }, [quoteId]);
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
        if (r.kind === 'artifact' && r.widgets) setDesign({ id: (r.view as any)?.owner ? undefined : initialView, name: r.view?.name ?? 'Artifact', widgets: r.widgets.filter((w) => w.card), mode: 'preview', shared: !!(r.view as any)?.owner });
        else if ((r as Answer).result) show(r as Answer);
      }).catch((e) => setError(String(e.message ?? e))).finally(() => setBusy(false));
    }
    else if (initialAsk && (isDocumentRequest(initialAsk) || isNewQuoteRequest(initialAsk))) ask(initialAsk);
    else if (initialAsk) run(() => harness.ask(quoteId, initialAsk), initialAsk);
  }, [quoteId]);

  useEffect(() => { if (adding || editing) window.scrollTo({ top: 0 }); }, [adding, editing]);
  /**
   * Where an answer goes: a change (prepared, applied, undone) is on the quote, in Changes waiting, and the quote is read again;
   * an answer to a question goes into the assistant's thread, next to the question, and the assistant opens to show it.
   */
  const isChange = (a: Answer) => a.kind !== 'read' && !!a.result?.runId;
  /** a change opened from Activity: its own card at the top of the quote, with what it may still do (Undo, Discard, Apply) */
  const [opened, setOpened] = useState<Answer | null>(null);
  /** an answer about this quote that is not one of its sections: shown at the top of the quote, in the middle */
  const [centre, setCentre] = useState<{ answer: Answer; q: string } | null>(null);
  /** the change just prepared, shown open and framed with what to do next */
  const [fresh, setFresh] = useState<string | undefined>(undefined);
  // the opened change follows ESM's background work until it is done, then its section of the quote is brought into view
  useEffect(() => {
    const id = opened?.result?.runId;
    if (!id || !WORKING.has(opened?.result?.status ?? '')) return;
    const t = setTimeout(() => harness.run(id).then((a) => {
      setOpened(a);
      if (!WORKING.has(a.result?.status ?? '')) { refreshAll(); refreshRuns(); const sec = sectionOf(a.result?.capability); if (sec) setTimeout(() => highlight(sec[0]), 600); }
    }).catch(() => undefined), 3000);
    return () => clearTimeout(t);
  }, [opened]);
  const openRun = (id: string) => run(async () => { const a = await harness.run(id); setOpened(a); setTimeout(() => window.scrollTo({ top: 0 }), 50); return a; });
  /** changes whose result has been brought into view once (not again on every refresh) */
  const guided = useRef<Set<string>>(new Set());
  /** The quote and everything about it (banners, what needs attention, path, activity) read again. */
  const refreshAll = () => { loadView(); harness.briefing(quoteId).then((b) => { setBriefing(b); setRuns(b.runs); }).catch(() => undefined); };
  /** ESM makes the sub-orders one by one after the master order: the quote is read until their number stops changing (up to a minute). */
  const [ordersArriving, setOrdersArriving] = useState(false);
  const followOrders = async () => {
    setOrdersArriving(true);
    let last = -1, same = 0;
    for (let i = 0; i < 15 && same < 2; i++) {
      await new Promise((r) => setTimeout(r, 4000));
      const v = await loadView();
      const n = v?.orders?.subs?.length ?? v?.orders?.subOrders ?? 0;
      same = n > 0 && n === last ? same + 1 : 0; last = n;
    }
    setOrdersArriving(false);
    highlight('q-orders');
  };
  const show = (a: Answer, question?: string) => {
    if (!a?.result && !a?.reply) return;
    if (isChange(a)) {
      refreshAll(); refreshRuns();
      setOpened((o) => (o && o.result?.runId === a.result?.runId ? a : o));
      const st0 = a.result?.status ?? '';
      const sec = ['Verified', 'Mismatch', 'Undone'].includes(st0) ? sectionOf(a.result?.capability) : null;
      const line = changeLine(a) + (sec ? ` See ${sec[1]} on the quote.` : '');
      setThread((t) => (t.some((x) => x.runId === a.result?.runId) ? t.map((x) => (x.runId === a.result?.runId ? { ...x, a: line } : x)) : [...t, { q: question ?? a.card?.title ?? 'Change', a: line, at: Date.now(), runId: a.result?.runId }]));
      // not prepared (and why) is said in the thread, which opens so it is seen; the rest is on the quote, under Changes
      if (!['Previewed', 'Question', 'Preparing', 'Applying', 'Undoing', 'Verified', 'Mismatch'].includes(a.result?.status ?? '')) { if (['Blocked', 'Failed'].includes(a.result?.status ?? '')) setOpenRight((n) => n + 1); return; }
      // a change just prepared: the answer it came from (a comparison, a price) gives way to it, and it is shown open, framed, with what to do next
      if (['Previewed', 'Question', 'Preparing'].includes(st0) && a.result?.runId) { setFresh(a.result.runId); setCentre(null); }
      // where the result is: a prepared change waits under Changes; an applied one shows in its section of the quote
      setTimeout(() => (sec ? highlight(sec[0]) : document.getElementById('q-fresh') ? highlight('q-fresh') : toInCentre('q-waiting')), 900);
      // ESM may still be finishing in the background (repricing, sub-orders): the whole screen is read again a few times
      [4000, 10000, 20000, 32000].forEach((ms) => setTimeout(() => refreshAll(), ms));
      if (sec && a.result?.runId) guided.current.add(a.result.runId);
      if (a.result?.capability === 'Create_Orders' && sec) followOrders();
      return;
    }
    const q = question ?? a.card?.title ?? 'Answer';
    // an answer about the quote's own sites, offers, discounts or orders is shown on the quote, in the middle (its section filtered and outlined)
    // after the assistant's own question, the answer keeps the question first asked as its heading
    const asked = askedRef.current ?? q;
    if (a.result?.status !== 'Question' && !WORKING.has(a.result?.status ?? '')) askedRef.current = null;
    const shown = a.result?.status !== 'Question' && !WORKING.has(a.result?.status ?? '') ? showOnQuote(a, asked) : null;
    // everything else is shown in the middle too: a question with its choices, a written answer, an answer ESM is still working out
    // an answer to the assistant's question keeps the question first asked as its heading ("For all Retail store sites, compare ..."), not the reply
    if (!shown) { setSimple(false); setDesign(null); setCentre({ answer: a, q: asked }); setTimeout(() => highlight('q-answer'), 300); }
    const line = shown ?? (!a.result ? 'Answered in the middle, at the top of the quote.'
      : a.result.status === 'Question' ? 'One question first: answer it in the middle, or type the answer here.'
      : WORKING.has(a.result.status ?? '') ? 'ESM is working it out: it will show in the middle.'
      : `${(a.card?.title ?? 'The answer').replace(/[?:.]+$/, '')}: shown in the middle, at the top of the quote.`);
    setThread((t) => [...t.filter((x) => x.q.trim().toLowerCase() !== q.trim().toLowerCase()), { q, a: line, at: Date.now() }]);
    if (shown) return;
    // an answer ESM works out in the background (a price, a what-if, a comparison): followed until it is ready, then shown in its place
    const rid = a.result?.runId;
    if (a.kind === 'read' && rid && WORKING.has(a.result?.status ?? '')) setTimeout(() => harness.run(rid).then((b) => show(b, q)).catch(() => undefined), 3000);
  };
  /** A worked-out answer's next step: a question for the assistant (Add to this quote), or the change prepared (Apply this). */
  const next = (n: { label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> }) =>
    n.capability ? run(() => harness.prepare(quoteId, n.capability!, n.inputs ?? {}), n.label) : n.ask ? ask(n.ask) : undefined;
  /**
   * A read about something on this quote, shown on the quote itself rather than as a card: sites (the Sites section filtered to what was
   * asked, for example copper), offers, discounts, orders, workflows. Returns the line for the thread, or null when it is not about a section.
   */
  const showOnQuote = (a: Answer, asked?: string): string | null => {
    const c = a.result?.capability ?? '';
    const ins = (a.result?.inputs ?? {}) as Record<string, unknown>;
    if (c === 'Find_Sites' || c === 'Site_Breakdown') {
      const pick = (key: 'group' | 'town' | 'access', said: unknown) => {
        const w = String(said ?? '').trim().toLowerCase(); if (!w) return undefined;
        const choices = view?.siteFilters?.[key] ?? [];
        return (choices.find((x) => x.value.toLowerCase() === w) ?? choices.find((x) => x.value.toLowerCase().includes(w) || w.includes(x.value.toLowerCase())))?.value;
      };
      const f: SiteFilter = c === 'Find_Sites' ? { group: pick('group', ins.group), town: pick('town', ins.city), access: pick('access', ins.access) } : {};
      // asked for something the filters cannot show (a street, words to search): the answer stays a card
      const asked = c === 'Find_Sites' ? (['group', 'city', 'access'] as const).filter((k) => String(ins[k] ?? '').trim()).length : 0;
      if (ins.search || [f.group, f.town, f.access].filter(Boolean).length < asked) return null;
      setSimple(false); setDesign(null);
      setSiteFilter(f);
      setTimeout(() => highlight('q-sites'), 600);
      const d = (a.result?.data ?? {}) as { total?: number };
      const what = [f.access, f.town, f.group].filter(Boolean).join(', ');
      return c === 'Find_Sites'
        ? `${typeof d.total === 'number' ? d.total + ' sites' : 'The sites'}${what ? ` (${what})` : ''}: shown in the middle, under Sites${what ? ', filtered' : ''}. Clear the filters there to see every site.`
        : 'The sites are in the middle, under Sites: use the Group, Town and Access filters there to break them down.';
    }
    const sec = c === 'Quote_Lines' ? ['q-offers', 'Offers'] : c === 'Quote_Discounts' ? ['q-discounts', 'Discounts'] : c === 'Workflow_Status' ? ['q-workflows', 'Workflows'] : null;
    if (sec && document.getElementById(sec[0])) { setSimple(false); setDesign(null); setCentre(null); setTimeout(() => highlight(sec[0]), 600); return `${(a.card?.title ?? 'The answer').replace(/[?:.]+$/, '')}: shown in the middle, under ${sec[1]}.`; }
    // anything else about this quote (a price build, order readiness, a comparison, a price, a what-if...): a card at the top of the quote
    if (!a.card) return null;
    setSimple(false); setDesign(null); setCentre({ answer: a, q: asked ?? a.card.title });
    setTimeout(() => highlight('q-answer'), 300);
    return `${a.card.title.replace(/[?:.]+$/, '')}: shown in the middle, at the top of the quote.`;
  };
  const run = async (fn: () => Promise<Answer>, question?: string) => {
    setBusy(true); setError('');
    try {
      const a = await fn();
      // asking to add products or a template: Add products opens with what was understood already selected
      if (a?.kind === 'addProducts' && a.prefill) { setAdding({ scope: { groupIds: a.prefill.groupIds, memberIds: a.prefill.memberIds }, prefill: a.prefill }); if (question) setThread((t) => [...t, { q: question, a: 'Add products is open with what you asked for.', at: Date.now() }]); }
      else show(a, question);
    } catch (e: any) {
      setError(String(e.message ?? e));
      if (question) setThread((t) => [...t, { q: question, a: 'Not done: ' + String(e.message ?? e), at: Date.now() }]);
    } finally { setBusy(false); }
  };
  // the thread follows a change ESM finishes in the background (prepared, applied, undone): its line says where it stands now
  useEffect(() => {
    if (!view) return;
    const now = new Map(view.waiting.map((a) => [a.result.runId, a]));
    // a change ESM has just finished applying (or undoing): bring its section of the quote into view and say where it is
    const finished = [...now.values()].find((a) => ['Verified', 'Mismatch', 'Undone'].includes(a.result?.status ?? '') && a.result?.runId && !guided.current.has(a.result.runId) && thread.some((x) => x.runId === a.result?.runId));
    if (finished?.result?.runId) {
      guided.current.add(finished.result.runId);
      const sec = sectionOf(finished.result.capability);
      if (sec) { setTimeout(() => highlight(sec[0]), 400); if (finished.result.capability === 'Create_Orders') followOrders(); }
      refreshAll();
    }
    setThread((t) => t.map((x) => { const a = x.runId ? now.get(x.runId) : undefined; if (!a) return x; const sec = ['Verified', 'Mismatch', 'Undone'].includes(a.result?.status ?? '') ? sectionOf(a.result?.capability) : null; return { ...x, a: changeLine(a) + (sec ? ` See ${sec[1]} on the quote.` : '') }; }));
    // a change that left Changes while ESM was still working on it: read once more, so its line does not stay "working"
    thread.filter((x) => x.runId && !now.has(x.runId) && x.a.includes('ESM is working on it')).forEach((x) =>
      harness.run(x.runId!).then((a) => setThread((t) => t.map((y) => (y.runId === x.runId ? { ...y, a: changeLine(a) } : y)))).catch(() => undefined));
  }, [view]);
  // follow ESM's background work (preparing, applying, undoing): the quote is read again until it is done
  useEffect(() => {
    if (!view?.waiting.some((a) => WORKING.has(a.result?.status ?? ''))) return;
    const t = setTimeout(() => { loadView(); harness.briefing(quoteId).then((b) => { setBriefing(b); setRuns(b.runs); }).catch(() => undefined); }, 3000);
    return () => clearTimeout(t);
  }, [view]);

  // the quote's discounts are not changed once its orders exist (the orders would no longer match it)
  const openDiscounts = () => { if (view?.stage === 'ordered') { setError('The orders have been created, so the quote\'s discounts can no longer be changed.'); return; } setDiscOpen(true); };
  // a new quote asked for in the assistant: its own card in the middle; the quote that is open is not changed by it
  const [newAsk, setNewAsk] = useState<{ request: string; n: number } | null>(null);
  const [typedReply, setTypedReply] = useState<Typed | undefined>();
  function startNewQuote(q: string) { setNewAsk({ request: q, n: Date.now() }); setThread((t) => [...t, { q, a: 'Starting a new quote: it is in the middle, above this quote.', at: Date.now() }]); setTimeout(() => window.scrollTo({ top: 0 }), 50); }
  const ask = (q: string) => {
    if (isDocumentRequest(q)) {
      // a new quote from a document starts on My day's document card; adding from a document opens this quote's own card
      if (isNewQuoteRequest(q) && onNewFromDocument) return onNewFromDocument(q);
      setNewAsk(null); setFromDoc(true); setThread((t) => [...t, { q, a: DOCUMENT_GUIDE_ADD, at: Date.now() }]); setTimeout(() => window.scrollTo({ top: 0 }), 50); return;
    }
    if (isNewQuoteRequest(q)) return startNewQuote(q);
    // while the new quote waits on a question, what is typed is the answer
    if (newAsk) { setTypedReply({ text: q, n: Date.now() }); setThread((t) => [...t, { q, a: 'Answered in the new quote, in the middle.', at: Date.now() }]); return; }
    // while the answer in the middle asks a question, what is typed is the answer
    const open = centre?.answer.result?.status === 'Question' ? centre.answer.result.questions?.[0] : undefined;
    if (open && centre) {
      const hit = (open.options ?? []).find((o) => o.value !== null && (o.label.toLowerCase() === q.trim().toLowerCase() || String(o.value).toLowerCase() === q.trim().toLowerCase()));
      answerQuestion(centre.answer, open.typed?.input ?? open.input, hit ?? ({ label: q.trim(), value: q.trim() } as Option), false);
      return;
    }
    run(() => harness.ask(quoteId, q), q);
  };
  /** An approver's decision: the click is the decision, so it is prepared and applied in one go (the harness still checks and records it). */
  const decide = (inputs: Record<string, unknown>, label: string) => run(async () => {
    let a = await harness.prepare(quoteId, 'Decide_Discount', inputs);
    // ESM prepares it in the background: wait for it (up to a minute), then apply
    for (let i = 0; i < 20 && a.result?.runId && a.result.status === 'Preparing'; i++) { await new Promise((r) => setTimeout(r, 3000)); a = await harness.run(a.result.runId); }
    return a.result?.status === 'Previewed' && a.result.runId && !a.result.stale ? harness.apply(quoteId, a.result.runId) : a;
  }, label);
  /** the question first asked, kept as the heading while its answer comes back (after the assistant's own question) */
  const askedRef = useRef<string | null>(null);
  const answerQuestion = (a: Answer, input: string, o: Option, remember: boolean) => {
    if (centre && centre.answer.result?.status === 'Question') askedRef.current = centre.q;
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
  const money = (n?: number) => (n == null ? '—' : new Intl.NumberFormat(undefined, { style: 'currency', currency: briefing?.currency || 'EUR' }).format(Number(n)));
  const readyCount = (view?.waiting ?? []).filter((a) => a.result?.status === 'Previewed' && !a.result?.stale).length;
  const status = busy ? 'Working on it…' : (view?.waiting ?? []).some((a) => WORKING.has(a.result?.status ?? '')) ? 'ESM is working in the background…' : readyCount ? `${readyCount} change${readyCount === 1 ? ' is' : 's are'} waiting for you on the quote` : briefing ? `Keeping ${briefing.quote.name} in view` : 'Reading the quote…';


  /** A widget from the catalog: read it now (or ask for its inputs first) and show it on the canvas. */
  const addWidget = (c: Capability) => { if ((c.inputs ?? []).some((d) => d.required)) setForm(c); else toCanvas(() => harness.read(quoteId, c.name, {}), c.label); };
  /** A job: its steps in order, each an ordinary read, or the document or options flow. */
  const startJob = (j: Job) => { if (!design) jobGroup.current = { label: j.label, answers: [] }; runSteps(j.steps); };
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
  // what the person chose for one step (an offer, say) carries on to the next steps that take the same input
  const runSteps = async (steps: Job['steps'], carry: Record<string, unknown> = {}) => {
    for (let i = 0; i < steps.length; i++) {
      const st = steps[i];
      if (st.step === 'document') { flushJob(); setFromDoc(true); return; }
      if (st.step === 'options') { flushJob(); const c = catalog.find((x) => x.name === 'Add_Offer_To_Sites') ?? changes[0]; if (c) { setCompareForm(true); setForm(c); } return; }
      if (st.read) {
        const c = catalog.find((x) => x.name === st.read);
        if (c && (c.inputs ?? []).some((d) => d.required)) { setJobRest(steps.slice(i + 1)); setForm(c); return; }
        const given = Object.fromEntries(Object.entries(carry).filter(([k]) => (c?.inputs ?? []).some((d) => d.name === k)));
        await toCanvas(() => harness.read(quoteId, st.read!, given), c?.label ?? st.read!);
      }
    }
    flushJob();
  };
  const left = (
    <RailPanel firstLabel="This quote" focusArtifacts={!!design} first={
    <div className="grid min-w-0 grid-cols-[minmax(0,1fr)] content-start gap-4"><SitePicker quoteId={quoteId} picked={picked.ids} onChange={pick} />
    <SavedViews quoteName={briefing?.quote.name} mine={saved.mine} shared={saved.shared}
      onHome={() => { setError(''); window.scrollTo({ top: 0 }); }}
      onOpen={openSaved}
      onShare={(v) => setSharing(v)}
      onRemove={removeSaved} /></div>
    } artifacts={
      <ArtifactsPanel quoteId={quoteId} mine={saved.mine} shared={saved.shared} designing={!!design}
        onOpenView={openSaved} onShare={(v) => setSharing(v)}
        onRemove={removeSaved}
        onWidget={addWidget} onJob={startJob}
        onNew={(k) => { if (k === 'view') setDesign((d) => d ?? { name: 'Untitled artifact', widgets: [], mode: 'design' }); if (k === 'document') setFromDoc(true); if (k === 'options') { const c = catalog.find((x) => x.name === 'Add_Offer_To_Sites') ?? changes[0]; if (c) { setCompareForm(true); setForm(c); } } }} />
    } />
  );

  /* the full card of a change, with every choice it has */
  const renderCard = (a: Answer, compact = false, saveAs?: string) => (
    <HarnessCard answer={a} busy={busy} compact={compact} saveAs={saveAs}
      onAnswer={(input, o, remember) => answerQuestion(a, input, o, remember)}
      onApply={() => a.result?.runId && run(() => harness.apply(quoteId, a.result?.runId!))}
      onDiscard={() => a.result?.runId && run(() => harness.discard(quoteId, a.result?.runId!))}
      onUndo={() => a.result?.runId && run(() => harness.undo(quoteId, a.result?.runId!))}
      onSave={async (name, all, into) => {
        const w = [{ capability: a.result?.capability!, inputs: (a.result?.inputs ?? {}) as Record<string, unknown> }];
        // about the catalogue (a price, a comparison, offers, templates), not this quote: kept without a quote
        const general = ['Price_Offer', 'Compare_Offers', 'Compare_Templates', 'Find_Offers', 'Find_Promotions', 'Find_Templates'].includes(a.result?.capability ?? '');
        if (into) await harness.addToArtifact(into, w); else await harness.saveArtifact(general ? '' : quoteId, undefined, name, w, all || general);
        refreshViews();
      }}
      artifacts={saved.mine.map((v) => ({ id: v.id, name: v.name, widgets: v.widgets }))}
      onUseRow={(cap, inputs, label) => run(() => harness.prepare(quoteId, cap, inputs), label)}
      onNext={next}
      onManageDiscounts={openDiscounts} onEditLine={(id, row) => setEditing({ lineId: id, ...row })}
      onPrepareAgain={() => prepareAgain(a)}
      onChange={a.result?.canPrepareAgain && catalog.some((x) => x.name === a.result?.capability && (x.inputs ?? []).length > 0) ? () => changeRequest(a) : undefined}
      onOpenInCart={a.result?.capability === 'Add_Offer_To_Sites' && (a.result?.summary as any)?.cartId ? () => openInCart(a) : undefined} />
  );
  const formFor = (name: string, initial: Record<string, string>, labels?: Record<string, string>) => { const c = catalog.find((x) => x.name === name); if (!c) return; setFormInitial(initial); setFormLabels(labels); setForm(c); };
  const compareOffers = () => { const c = catalog.find((x) => x.name === 'Add_Offer_To_Sites'); if (c) { setCompareForm(true); setForm(c); } };

  const center = (
    <div className={`mx-auto grid w-full grid-cols-[minmax(0,1fr)] content-start gap-4 pb-24 ${adding || editing ? 'max-w-none' : 'max-w-4xl group-data-[full=true]/center:max-w-6xl'}`}>
      <span className="flex items-center gap-2 text-xs text-gray-600">
        <button onClick={onHome} className="inline-flex items-center gap-1 text-brand hover:underline"><ArrowLeft className="size-3.5" />My day</button>
        <span>/</span><span>{newAsk ? 'New quote' : view ? `${view.quote.account ?? ''} · Enterprise Quote` : ''}</span>
      </span>

      {picked.ids.length > 0 && (
        <div className="flex flex-wrap items-center gap-2 rounded-md border border-blue-200 bg-blue-50/60 px-3 py-2 text-sm text-blue-900">
          <MapPin className="size-4 text-brand" /><span><span className="font-semibold">Selected: {picked.label}.</span> Ask about "these sites", and it applies to them.</span>
          <button className="ml-auto inline-flex items-center gap-1 text-xs text-gray-600 hover:underline" onClick={() => pick([], '')}><X className="size-3" />Clear</button>
        </div>
      )}
      {leftover.length > 0 && (
        <div className="flex items-start justify-between gap-3 rounded border border-amber-200 bg-amber-50 p-3 text-amber-900">
          <p>Changes you had not applied were not kept: {leftover.map((l) => `${l.offers} (started ${l.started})`).join('; ')}. The quote may have changed since, so start again from Add products or Edit in working cart.</p>
          <button onClick={() => setLeftover([])} aria-label="Dismiss" className="shrink-0 rounded p-1 hover:bg-amber-100"><X className="size-4" /></button>
        </div>
      )}
      {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-3 text-red-800"><AlertTriangle className="mt-0.5 size-4 shrink-0" /><span className="min-w-0 break-words">{error}</span><button onClick={() => setError('')} aria-label="Dismiss" className="ml-auto shrink-0"><X className="size-4" /></button></div>}
      {busy && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Working on it…</p>}
      {centre && !adding && !editing && !newAsk && (
        <div id="q-answer" className="grid scroll-mt-4 gap-1">
          <MiddleAnswer answer={centre.answer} q={centre.q} backLabel="Back to the quote" onClose={() => setCentre(null)}
            onAnswer={(input, o) => answerQuestion(centre.answer, input, o, false)} renderCard={(a) => renderCard(a, false, centre.q)}
            onSave={async (name, into) => { const w = [{ question: centre.q }] as unknown as { capability: string; inputs: Record<string, unknown> }[]; if (into) await harness.addToArtifact(into, w); else await harness.saveArtifact('', undefined, name, w, true); refreshViews(); }}
            artifacts={saved.mine.map((v) => ({ id: v.id, name: v.name }))} />
        </div>
      )}
      {opened && !adding && !editing && !newAsk && (
        <div className="grid gap-1">
          <div className="flex items-center justify-between text-xs text-gray-500"><span>Opened from Activity</span><button className="inline-flex items-center gap-1 hover:underline" onClick={() => setOpened(null)}><X className="size-3.5" />Close</button></div>
          {renderCard(opened)}
        </div>
      )}
      {newAsk && !adding && !editing && <NewQuoteCard key={newAsk.n} contextQuoteId={quoteId} request={newAsk.request} typed={typedReply}
        onLine={(line) => setThread((t) => [...t, { q: '', a: line, at: Date.now() }])}
        onCreated={(id) => {
          const since = newAsk?.n ?? 0;
          try { sessionStorage.setItem('esm.carry.' + id, JSON.stringify(thread.filter((t) => t.at >= since - 1000).map((t) => ({ q: t.q, a: t.a, at: t.at })))); } catch { /* the quote opens with an empty Thread */ }
          setNewAsk(null); onOpenQuote ? onOpenQuote(id) : undefined;
        }} onClose={() => setNewAsk(null)} />}

      {(optionSets.some((g) => g !== optionGroup) || (briefing?.attention?.length ?? 0) > 0) && !adding && !editing && (
        <ul className="grid grid-cols-[minmax(0,1fr)] gap-2">
          {optionSets.filter((g) => g !== optionGroup).map((g) => {
            const rs = waitingAll.filter((r) => r.optionGroup === g);
            return (
              <li key={g} className="flex flex-wrap items-center justify-between gap-3 rounded-md border border-blue-200 bg-blue-50 px-3 py-2">
                <span className="min-w-0 text-blue-900"><span className="font-semibold">{rs.length === 1 ? '1 option left from a comparison:' : `${rs.length} options to compare:`}</span> {rs.map((r) => r.optionLabel).join(' · ')}{view?.stage === 'ordered' ? '. The orders have been created, so none can be applied.' : ''}</span>
                {view?.stage === 'ordered'
                  ? <button className={btn.neutral} disabled={busy} onClick={() => run(async () => { let last: Answer | null = null; for (const r of rs) last = await harness.discard(quoteId, r.runId); return last!; }, `Discard ${rs.length} option${rs.length === 1 ? '' : 's'}`)}>Discard</button>
                  : <button className={btn.neutral} onClick={() => setOptionGroup(g)}>Compare</button>}
              </li>
            );
          })}
          {(briefing?.attention ?? []).filter((t) => !String(t.key ?? '').startsWith('process:')).slice(0, 3).map((t) => (
            <li key={t.key} className="flex flex-wrap items-center justify-between gap-3 rounded-md border border-amber-200 bg-amber-50 px-3 py-2">
              <span className="flex min-w-0 items-center gap-2 text-amber-900"><AlertTriangle className="size-4 shrink-0" />{t.title}</span>
              {t.ask && <button className={btn.neutral} disabled={busy} onClick={() => ask(t.ask!)}>Look into it</button>}
            </li>
          ))}
        </ul>
      )}
      {optionGroup && <OptionsBoard quoteId={quoteId} group={optionGroup} onClose={() => setOptionGroup(null)} onDone={(a) => { setOptionGroup(null); if (a) show(a); refreshBriefing(); refreshRuns(); }} />}
      {plan && !adding && !editing && <PlanSteps quoteId={quoteId} saved={plan} onClose={() => setPlan(null)} onChanged={refreshBriefing} onShowing={setPlanRun} seen={view} onChangeStep={changeRequest} onOpenInCart={openInCart} onRemaining={setPlanLeft} waitingCaps={(view?.waiting ?? []).filter((a) => ['Previewed', 'Question', 'Preparing'].includes(a.result.status ?? '')).map((a) => a.result.capability ?? '')} />}
      {!plan && fromDoc && <Card icon={LayoutGrid} title="Add from a customer document" subtitle="Sites and services from an RFP, site list or email, as steps you apply one by one"
        actions={<button className="text-xs text-gray-500 hover:underline" onClick={() => setFromDoc(false)}>Cancel</button>}><PlanFromDocument quoteId={quoteId} onPlan={(p) => { setPlan(p); setFromDoc(false); }} /></Card>}

      {adding && <AddProducts key={JSON.stringify(adding)} quoteId={quoteId} initialScope={adding.scope} prefill={adding.prefill} onRestored={(a) => show(a)} onClose={() => { setAdding(null); refreshBriefing(); refreshRuns(); }} onChanged={() => { refreshBriefing(); refreshRuns(); }} />}
      {editing && !adding && <EditLine key={editing.lineId} quoteId={quoteId} lineId={editing.lineId} offer={editing.offer} appliesTo={editing.appliesTo} onClose={() => { setEditing(null); refreshBriefing(); refreshRuns(); }} onChanged={() => { refreshBriefing(); refreshRuns(); }} />}
      {view && !adding && !editing && !newAsk && <ViewSwitch value={persona} onChange={(p) => { setPersona(p); setCentre(null); }} />}
      {persona === 'pricing' && view && !adding && !editing && !newAsk && <PricingView view={view} money={money} onManageDiscounts={openDiscounts} onOpenFull={() => setPersona('full')} />}
      {persona === 'overview' && view && !adding && !editing && !newAsk && <OverviewView view={view} money={money} attention={(briefing?.attention ?? []) as { key: string; title: string; ask?: string }[]} onOpenFull={() => setPersona('full')} onAsk={(q) => { setPersona('full'); ask(q); }} />}
      {simple && view && !adding && !editing && !newAsk && (
        <SimpleView quoteId={quoteId} lines={view.lines} money={money} waiting={view.waiting} oneSite={(view.totals.sites ?? 0) <= 1}
          onClose={() => setSimple(false)} onSaved={() => { refreshAll(); refreshRuns(); }} onAddOffer={() => setAdding({})} />
      )}
      {persona === 'full' && !adding && !editing && !newAsk && (
        <QuoteView fresh={fresh} onSimple={() => setSimple(true)} view={view} busy={busy} money={money} ordersArriving={ordersArriving} hideRun={planRun} guided={(!!plan && planLeft > 0) || fromDoc} planLeft={plan ? planLeft : 0}
          onAdd={(ids) => setAdding(ids && ids.length ? { scope: { memberIds: ids } } : {})}
          onAddFromDocument={() => setFromDoc(true)}
          onCompare={catalog.some((x) => x.name === 'Add_Offer_To_Sites') ? compareOffers : undefined}
          onEditLine={(r: QuoteLineRow) => setEditing({ lineId: r.lineId, offer: r.offer, appliesTo: r.appliesTo })}
          onPrepare={(cap, inputs, label) => (cap === 'Decide_Discount' ? decide(inputs, label) : run(() => harness.prepare(quoteId, cap, inputs), label))}
          onForm={formFor}
          onManageDiscounts={openDiscounts}
          onSiteSearch={(t) => setSiteSearch(t)}
          siteFilter={siteFilter} onSiteFilter={setSiteFilter} siteBusy={siteBusy}
          onWorkflowPrepare={(w) => run(() => harness.workflowPrepare(w.id), w.next?.label ?? 'Prepare the result')} onReload={() => loadView()}
          onProcess={() => toCanvas(() => harness.read(quoteId, 'Process_Insights', { scope: 'This quote' }), 'How the quote is moving')}
          renderCard={(a) => renderCard(a)}
          onApply={(a) => run(() => harness.apply(quoteId, a.result.runId!))}
          onDiscard={(a) => run(() => harness.discard(quoteId, a.result.runId!))}
          onUndo={(a) => run(() => harness.undo(quoteId, a.result.runId!))}
          onDiscardAll={async (list) => { setBusy(true); setError(''); try { for (const a of list) await harness.discard(quoteId, a.result.runId!); setThread((t) => [...t, { q: `Discard ${list.length} changes`, a: `Discarded: ${list.map((a) => a.card.title).join('; ')}.`, at: Date.now() }]); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); loadView(); refreshRuns(); } }}
          onPrepareAgain={(a) => prepareAgain(a)} />
      )}
      {!adding && !editing && <AskBox hideWhenPanelOpen placeholder="Ask about this quote, or say what to change" suggestions={SUGGESTIONS} busy={busy} onAsk={(q) => { setOpenRight((n) => n + 1); ask(q); }} />}
    </div>
  );

  const right = (
    <AssistantPanel status={status} path={view?.path ?? (briefing as any)?.path} policy={(briefing as any)?.policy} thread={thread} activity={runs}
      suggestions={SUGGESTIONS} busy={busy} onAsk={ask} onOpenRun={openRun}
      renderAnswer={(a, q) => renderCard(a, true, q)}
      onOpenFull={(answers, name) => { if (answers.length === 1 && showOnQuote(answers[0], name)) return; setDesign({ name: name ?? answers[0]?.card?.title ?? 'Answers', widgets: answers, mode: 'design', fromThread: answers.length }); }}
      onSaveAll={async (answers, name, all) => {
        await harness.saveArtifact(quoteId, undefined, name, answers.map((a) => ({ capability: a.result.capability!, inputs: (a.result.inputs ?? {}) as Record<string, unknown> })), all);
        refreshViews();
      }} />
  );

  const canvas = design && (
    <DesignCanvas quoteId={quoteId} quoteName={briefing?.quote.name} account={briefing?.quote.account} design={design} onChange={setDesign}
      exitLabel={fromMyDay ? 'Back to My day' : 'Back to the quote'} onExit={() => { setDesign(null); if (fromMyDay) onHome(); }}
      starters={['Quote_Overview', 'Quote_Lines', 'Site_Breakdown', 'Quote_Discounts'].map((n) => views.find((v) => v.name === n)).filter((v): v is Capability => !!v).map((v) => ({ label: v.label, onClick: () => addWidget(v) }))}
      adding={busy} onSaved={() => refreshViews()} onShare={(id, name) => setSharing({ id, name } as SavedView)} />
  );
  return (
    <>
      <ThreePanels left={left} center={canvas ?? center} right={right} wide={!!design || !!adding || !!editing} ownScroll={!!design} openRight={openRight} />
      <DiscountsPanel mode="quote" quoteId={quoteId} open={discOpen} onClose={() => setDiscOpen(false)} onChanged={() => { refreshBriefing(); refreshRuns(); }} />
      {sharing && <ShareDialog view={sharing} onClose={() => setSharing(null)} onChanged={refreshViews} />}
      {form && (
        <CapabilityForm key={form.name + JSON.stringify(formInitial ?? {})} capability={form} quoteId={quoteId} initial={formInitial} initialLabels={formLabels} busy={busy} compareDefault={compareForm} onClose={() => { setForm(null); setFormInitial(undefined); setCompareForm(false); setJobRest(null); setChanging(null); setFormLabels(undefined); flushJob(); }}
          onOptions={async (inputs, vary, values) => { setForm(null); setCompareForm(false); setBusy(true); setError(''); try { const o = await harness.options(quoteId, form.name, inputs, vary, values); setOptionGroup(o.group); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); } }}
          onRun={async (inputs) => { const c = form; const replaces = changing; setForm(null); setChanging(null); setFormInitial(undefined); setFormLabels(undefined);
            if (replaces) { await run(() => harness.prepareAgain(quoteId, replaces, inputs), `Change: ${c.label}`); return; }
            if (c.name === 'Decide_Discount') { await decide(inputs, c.label); return; }
            await (c.kind === 'Read' ? toCanvas(() => harness.read(quoteId, c.name, inputs), c.label) : run(() => harness.prepare(quoteId, c.name, inputs), c.label));
            if (jobRest) { const rest = jobRest; setJobRest(null); runSteps(rest, inputs); } }} />
      )}
    </>
  );
}
