import { useEffect, useRef, useState } from 'react';
import { Check, Loader2, AlertTriangle, FileText, MapPin, Search, SlidersHorizontal, ListOrdered, Users, ShoppingCart, Info, Pencil, Percent, Package } from 'lucide-react';
import { api, type Context, type Product, type QuoteLineProduct, type QuoteSummary, type ScopeParams } from '@/api/esmCart';
import FindProducts, { type Configuration, newConfiguration, hasContent } from './FindProducts';
import WorkingCart from './WorkingCart';
import LocationsTab from './LocationsTab';
import OrdersTab, { FinalOrdersPanel } from './OrdersTab';
import { setup, type OrderCheck, type CustomerView } from '@/api/quoteSetup';
import SummaryTab from './SummaryTab';
import { registerDiscounts } from './Waterfall';
import DiscountsPanel from './DiscountsPanel';
import NewDealPanel, { type NewDealPrefill } from './NewDealPanel';
import StartPage from './StartPage';
import { IconTile } from './ui';
import { useCallback } from 'react';
import CoworkerPanel, { CoworkerButton } from '@/coworker/CoworkerPanel';
import { getOpenCart, setCoworkerOpen, useScreenBus } from '@/coworker/screenBus';
import type { Insight, CwSelection } from '@/api/coworker';
import { useCoworker, type Turn } from '@/coworker/useCoworker';
import type { Proposal } from '@/api/coworker';

type Tab = 'summary' | 'locations' | 'subscribers' | 'orders' | 'add';
const params = () => new URLSearchParams(window.location.search);
const qp = (k: string) => params().get(k) || params().get(`c__${k}`);
function scopeFromUrl(): ScopeParams {
  const list = (k: string) => (qp(k) || '').split(',').map((x) => x.trim()).filter(Boolean);
  return { groupIds: list('groupIds'), memberIds: list('memberIds') };
}
/** Opening from the ESM Locations tab passes the selection, so the user lands straight on Add products. */
function initialTab(): Tab {
  const t = qp('tab') as Tab | null;
  if (t && ['summary', 'locations', 'subscribers', 'orders', 'add'].includes(t)) return t;
  const s = scopeFromUrl();
  return s.groupIds?.length || s.memberIds?.length || qp('step') ? 'add' : 'summary';
}

export default function Home() {
  const [quotes, setQuotes] = useState<QuoteSummary[]>([]);
  const [quoteId, setQuoteId] = useState<string | null>(qp('quoteId'));
  const [quoteCtx, setQuoteCtx] = useState<Context | null>(null);   // whole quote (Summary, Locations)
  const [ctx, setCtx] = useState<Context | null>(null);             // selected locations (Add products)
  const [products, setProducts] = useState<Product[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [tab, setTab] = useState<Tab>(initialTab());
  const [scope, setScope] = useState<ScopeParams>(scopeFromUrl());
  const [step, setStep] = useState<'find' | 'configure'>('find');
  const [configs, setConfigs] = useState<Configuration[]>([newConfiguration(0)]);
  const [edit, setEdit] = useState<QuoteLineProduct | null>(null);
  const [summaryCount, setSummaryCount] = useState<number | null>(null);
  const [refresh, setRefresh] = useState(0);
  const ready = configs.filter(hasContent);
  /* one rule for every way out of the working cart: confirm and cancel it first */
  const leaveRef = useRef<(() => Promise<boolean>) | null>(null);
  const registerLeave = (fn: (() => Promise<boolean>) | null) => { leaveRef.current = fn; };
  const go = async (fn: () => void) => { if (leaveRef.current && !(await leaveRef.current())) return; leaveRef.current = null; fn(); };
  const scopeKey = JSON.stringify(scope);
  /* one Discounts panel: inside an open working cart the cart handles it (changes go with the cart); elsewhere it works on the quote */
  const [discOpen, setDiscOpen] = useState(false);
  const cartDiscRef = useRef<(() => void) | null>(null);
  const registerCartDiscounts = (fn: (() => void) | null) => { cartDiscRef.current = fn; };
  const openDiscounts = () => { if (cartDiscRef.current) cartDiscRef.current(); else setDiscOpen(true); };
  useEffect(() => { const h = () => openDiscounts(); window.addEventListener('esm:discounts', h); return () => window.removeEventListener('esm:discounts', h); }, []);

  /* ---------- the coworker: beside the quote, sees what is open, prepares work the user applies ---------- */
  const [cwOpen, setCwOpen] = useState(false);
  /* on the start page the coworker is open: bring what the customer sent and it prepares the quote */
  useEffect(() => { if (!quoteId) setCwOpen(true); }, [quoteId]);
  const [finalOpen, setFinalOpen] = useState(false);
  const [customer, setCustomer] = useState<CustomerView | null>(null);
  const [ordersKey, setOrdersKey] = useState(0);
  useEffect(() => { if (!quoteId) return; setCustomer(null); setup.account(quoteId).then(setCustomer).catch(() => null); }, [quoteId, ordersKey]);
  /* New deal: create an Enterprise Quote (existing or new opportunity), then open it on the Location tab */
  /* Create Enterprise Quote opens from the start page; a link can carry the customer and opportunity (c__account, c__opportunity) */
  const linkPrefill: NewDealPrefill | null = qp('account') || qp('opportunity') ? { accountName: qp('account') ?? undefined, opportunityName: qp('opportunity') ?? undefined } : null;
  const [dealOpen, setDealOpen] = useState(!qp('quoteId') && (!!linkPrefill || !!qp('newQuote')));
  const [dealPrefill, setDealPrefill] = useState<NewDealPrefill | null>(linkPrefill);
  const [quotesLoaded, setQuotesLoaded] = useState(false);
  /* a file attached to the coworker on the start page: its sites go to the new quote as soon as it exists */
  const [pendingFile, setPendingFile] = useState<File | null>(null);
  useEffect(() => { const h = (e: Event) => { setDealPrefill((e as CustomEvent).detail ?? null); setDealOpen(true); }; window.addEventListener('esm:newdeal', h); return () => window.removeEventListener('esm:newdeal', h); }, []);
  /* a coworker card opens the screen where the user does it */
  const [addSitesKey, setAddSitesKey] = useState(0);
  const screenRef = useRef<(d: any) => void>(() => {});
  screenRef.current = (d: any) => {
    const s = d?.screen;
    if (s === 'finalOrders') setFinalOpen(true);
    else if (s === 'newDeal') go(() => { setEdit(null); setQuoteId(null); setDealPrefill(d.prefill ?? null); setDealOpen(true); });
    else if (s === 'discounts') openDiscounts();
    else if (s === 'orders') go(() => { setEdit(null); setTab('orders'); });
    else if (s === 'addSites') go(() => { setEdit(null); setTab('locations'); setAddSitesKey(Date.now()); });
    else if (s === 'locations') go(() => { setEdit(null); setTab('locations'); setLocPreset({ key: Date.now(), f: { ids: d.memberIds ?? [], idGroups: d.groupIds ?? [], idsLabel: d.label ?? 'From the coworker' } }); });
  };
  useEffect(() => { const h = (e: Event) => screenRef.current((e as CustomEvent).detail); window.addEventListener('esm:screen', h); return () => window.removeEventListener('esm:screen', h); }, []);
  const [selection, setSelection] = useState<{ groupIds: string[]; memberIds: string[] }>({ groupIds: [], memberIds: [] });
  const [summarySel, setSummarySel] = useState<CwSelection | null>(null);
  /* what the coworker sees as selected, whichever screen it is on */
  const NONE: CwSelection = { groupIds: [], memberIds: [] };
  const bus = useScreenBus();
  useEffect(() => { setCoworkerOpen(cwOpen); }, [cwOpen]);
  const screenSel = (t: Tab): CwSelection => {
    if (bus.discounts) return bus.discounts;
    if (t === 'locations') { const n = selection.memberIds.length, g = selection.groupIds.length; return n + g ? { ...selection, source: 'locations', label: `${n ? `${n.toLocaleString()} location${n === 1 ? '' : 's'}` : ''}${n && g ? ' + ' : ''}${g ? `${g} group${g === 1 ? '' : 's'}` : ''} selected on the Location tab` } : NONE; }
    if (t === 'summary') return summarySel ?? NONE;
    if (t === 'add' && !edit && ((scope.memberIds?.length ?? 0) + (scope.groupIds?.length ?? 0) > 0)) { const n = ctx?.scope.total ?? scope.memberIds?.length ?? 0; return { source: 'working cart', groupIds: scope.groupIds ?? [], memberIds: scope.memberIds ?? [], label: `${n.toLocaleString()} location${n === 1 ? '' : 's'} in the working cart` }; }
    if (t === 'add' && edit) { const v = edit.variants[0]; return v ? { source: 'working cart', groupIds: v.groupId ? [v.groupId] : [], memberIds: v.groupId ? [] : (v.memberIds ?? []), lineIds: v.lineId ? [v.lineId] : [], label: `editing ${edit.name} · ${v.member ?? v.site ?? ''}` } : NONE; }
    return NONE;
  };
  const live = useRef({ quoteId, tab, sel: screenSel(tab), configs, editing: !!edit }); live.current = { quoteId, tab, sel: screenSel(tab), configs, editing: !!edit };
  const getContext = useCallback(() => {
    const l = live.current;
    if (!l.quoteId) return { quoteId: '', tab: 'start', selection: { groupIds: [], memberIds: [] }, start: true };
    const reviewing = l.tab === 'add' ? l.configs.find((c) => c.preparedCartId) : undefined;
    /* cartMode: an offer the user asks for goes into the cart open on screen ('add'); not while a quote line is being edited ('edit') */
    return { quoteId: l.quoteId, tab: l.tab === 'add' ? 'working cart' : l.tab, cartId: reviewing?.preparedCartId ?? (l.tab === 'add' ? getOpenCart() : null), cartMode: l.tab === 'add' ? (l.editing ? 'edit' : 'add') : null, selection: l.sel };
  }, []);
  const onQuoteChanged = useCallback(() => setRefresh((n) => n + 1), []);
  const cw = useCoworker(quoteId, getContext, onQuoteChanged);
  useEffect(() => {
    if (!pendingFile || !quoteCtx || quoteCtx.quote.id !== quoteId) return;
    const f = pendingFile; setPendingFile(null); setCwOpen(true);
    void cw.attach(f);
  }, [quoteCtx, quoteId, pendingFile]);
  useEffect(() => {
    const h = (e: KeyboardEvent) => { const t = e.target as HTMLElement; if (e.key === '/' && !['INPUT', 'TEXTAREA', 'SELECT'].includes(t.tagName) && !t.isContentEditable) { e.preventDefault(); setCwOpen(true); } };
    window.addEventListener('keydown', h); return () => window.removeEventListener('keydown', h);
  }, []);
  /* offers the coworker put into the cart open on screen: the cart shows them as soon as they are there */
  const cartEvent = (name: string, detail: Record<string, unknown>) => window.dispatchEvent(new CustomEvent(name, { detail }));
  const seenInCart = useRef(new Set<string>());
  useEffect(() => {
    cw.turns.forEach((t) => (t.view?.proposals ?? []).forEach((p) => {
      const k = `${t.view!.requestId}:${p.id}`;
      if (p.payload?.inOpenCart && p.state === 'Open' && !seenInCart.current.has(k)) { seenInCart.current.add(k); cartEvent('esm:cartchanged', { cartId: p.payload.cartId, focus: p.payload.rootLineId }); }
    }));
  }, [cw.turns]);
  /* Remove from cart on such a card: the cart's own delete takes the offer out, then the card is closed */
  const actCard = async (t: Turn, p: Proposal, op: 'apply' | 'undo' | 'discard' | 'recheck', edits?: Record<string, string>) => {
    const pl = p.payload ?? {};
    if (op === 'discard' && pl.inOpenCart && pl.cartId && pl.rootLineId) {
      try { await api.removeLine(pl.cartId, pl.rootLineId, pl.rootLineId); } catch { /* already taken out on the screen */ }
      cartEvent('esm:cartchanged', { cartId: pl.cartId });
    }
    return cw.act(t, p, op, edits);
  };
  /* the cart on screen was applied: its offers from the coworker are applied with it */
  const lastCart = useRef<string | null>(null);
  if (bus.openCart) lastCart.current = bus.openCart;
  const markCartApplied = () => cw.openProposals.filter(({ p }) => p.payload?.inOpenCart && p.payload.cartId === lastCart.current).forEach(({ turn, p }) => turn.view && cw.markApplied(turn.view.requestId, p.id));
  const pendingReview = useRef<Configuration | null>(null);
  /** Review opens the cart the coworker prepared in the normal working cart, for the same locations */
  const reviewProposal = (t: Turn, p: Proposal) => {
    const pl = p.payload ?? {}; if (!t.view || !pl.cartId) return;
    if (pl.inOpenCart) { if (tab === 'add') cartEvent('esm:cartfocus', { cartId: pl.cartId, lineId: pl.rootLineId }); return; }   // already in the cart on screen
    const cfg: Configuration = { ...newConfiguration(0), name: pl.productName ?? 'Prepared by coworker', productIds: Array.isArray(pl.productIds) ? pl.productIds : pl.productId ? [pl.productId] : [], preparedCartId: pl.cartId,
      proposal: { requestId: t.view.requestId, pid: p.id }, count: pl.locations ?? null };
    const s: ScopeParams = { groupIds: pl.groupIds ?? [], memberIds: pl.memberIds ?? [] };
    go(() => {
      setEdit(null);
      if (JSON.stringify(s) === scopeKey && ctx) { setConfigs([cfg]); setStep('configure'); }
      else { pendingReview.current = cfg; setScope(s); }
      setTab('add');
    });
  };
  const reviewing = tab === 'add' ? configs.find((c) => c.proposal) : undefined;
  const leaveReview = () => { if (reviewing?.proposal) cw.recheck(reviewing.proposal.requestId, reviewing.proposal.pid); };
  /* the card being reviewed was discarded, undone or expired: its working cart is gone, so leave it and say so */
  const reviewState = reviewing?.proposal ? cw.turns.flatMap((t) => (t.view?.requestId === reviewing.proposal!.requestId ? t.view.proposals : [])).find((p) => p.id === reviewing.proposal!.pid)?.state : undefined;
  useEffect(() => {
    if (!reviewing?.proposal || !reviewState || !['Discarded', 'Undone', 'Expired'].includes(reviewState)) return;
    leaveRef.current = null;
    setConfigs([newConfiguration(0)]); setStep('find'); setTab('summary');
    cw.note('The prepared working cart was closed', reviewState === 'Undone' ? 'The card was undone, so its working cart is gone; the quote is as before.' : 'The card was discarded, so its working cart was removed; nothing changed on the quote.', null);
  }, [reviewState]);
  const contextLabel = (() => {
    const s = screenSel(tab);
    if (s.source === 'discounts') return `Discounts · ${s.label}`;
    if (tab === 'locations') return s.label ? s.label.replace(' on the Location tab', '') : 'Location tab';
    if (tab === 'add') return reviewing ? 'Reviewing the prepared working cart' : s.label ? `Working cart · ${s.label.replace(' in the working cart', '')}` : 'Working cart';
    if (tab === 'summary') return s.label ? `Selected: ${s.label}` : 'Summary';
    if (tab === 'orders') return 'Orders tab';
    return 'Subscribers';
  })();

  useEffect(() => {
    api.quotes().then((data) => {
      setQuotes(data.quotes); setQuotesLoaded(true);
    }).catch((e) => setError(String(e.message ?? e)));
  }, []);
  useEffect(() => {
    if (!quoteId) return;
    if (!refresh) setQuoteCtx(null);
    setError(null);
    Promise.all([api.context(quoteId), api.catalog(quoteId)])
      .then(([c, p]) => { registerDiscounts((c.quoteAdjustments ?? []).filter((a) => a.kind === 'discount')); setQuoteCtx(c); setProducts(p.products); })
      .catch((e) => setError(String(e.message ?? e)));
  }, [quoteId, refresh]);
  useEffect(() => {
    if (!quoteId) return;
    setCtx(null); setStep('find'); setConfigs([newConfiguration(0)]);
    api.context(quoteId, scope).then((c) => { setCtx(c); if (pendingReview.current) { setConfigs([pendingReview.current]); setStep('configure'); pendingReview.current = null; } }).catch((e) => setError(String(e.message ?? e)));
  }, [quoteId, scopeKey]);

  /* a working cart that was applied finishes the pass: the next Add products starts with an empty preview cart, so the user picks the products again */
  const finishedRef = useRef(false);
  const startFresh = () => { finishedRef.current = false; setConfigs([newConfiguration(0)]); setStep('find'); };
  useEffect(() => { if (tab === 'add' && finishedRef.current && !edit) startFresh(); }, [tab]);
  /* a coworker check opens the screen and filter its setting names; the answer comes from the same data, without the AI */
  const [locPreset, setLocPreset] = useState<{ key: number; f: Record<string, unknown> } | null>(null);
  /* a coworker card's locations, shown on the Location tab */
  const showCard = (p: Proposal) => {
    const pl = p.payload ?? {};
    if (pl.inOpenCart && tab === 'add') { cartEvent('esm:cartlocations', { cartId: pl.cartId }); return; }   // the cart's own locations, without leaving it
    go(() => { setEdit(null); setTab('locations'); setLocPreset({ key: Date.now(), f: { ids: pl.memberIds ?? [], idGroups: pl.groupIds ?? [], idsLabel: `Coworker card: ${p.title}` } }); });
  };
  /* after a reviewed coworker cart is applied: back to the quote, newest lines first */
  const [newestFirst, setNewestFirst] = useState(0);
  const backToQuote = (msg?: { title: string; text: string }) => {
    setEdit(null); setRefresh((n) => n + 1); setNewestFirst(Date.now()); setTab('summary');
    if (msg) { setCwOpen(true); cw.note(msg.title, msg.text, null); }
  };
  const openCheck = (i: Insight) => {
    let where = '';
    if (i.screen === 'locations') { setTab('locations'); setLocPreset({ key: Date.now(), f: (i.filter as Record<string, unknown>) ?? {} }); where = i.filter ? 'They are shown on the Location tab, with the matching filter.' : 'See the Location tab.'; }
    else if (i.screen === 'summary') { setTab('summary'); where = 'See the Summary tab.'; }
    else if (i.screen === 'discounts') { openDiscounts(); where = 'The Discounts panel is open.'; }
    cw.note(i.title, where || 'Nothing to open for this check.', i.ask);
  };
  const fixOrder = (fix: OrderCheck['fix']) => go(() => { setEdit(null); if (fix === 'discounts') openDiscounts(); else setTab(fix === 'orders' ? 'orders' : fix); });
  const openAddProducts = (s: ScopeParams) => { setEdit(null); if (finishedRef.current) startFresh(); setScope(s); setTab('add'); };
  const openEdit = (p: QuoteLineProduct) => { setEdit(p); setTab('add'); };

  const head = quoteCtx;
  /* discounts awaiting approval or rejected: shown in the header, and they hold the quote back from orders */
  const discStatus = (() => {
    const by = new Map<string, string | undefined>();
    (head?.quoteAdjustments ?? []).filter((a) => a.kind === 'discount').forEach((a) => by.set(a.id, a.approvalStatus));
    const v = [...by.values()];
    return { total: by.size, waiting: v.filter((x) => x === 'Pending').length, rejected: v.filter((x) => x === 'Rejected').length };
  })();
  const TABS: { key: Tab; label: string; icon: typeof ListOrdered }[] = [
    { key: 'summary', label: `Summary (${summaryCount ?? '…'})`, icon: ListOrdered },
    { key: 'locations', label: `Location (${head ? head.scope.quoteTotal.toLocaleString() : '…'})`, icon: MapPin },
    { key: 'subscribers', label: 'Subscriber (0)', icon: Users },
    { key: 'orders', label: 'Orders', icon: Package },
    ...(tab === 'add' ? [{ key: 'add' as Tab, label: edit ? `Working cart · editing ${edit.name}` : 'Working cart · add products', icon: edit ? Pencil : ShoppingCart }] : []),
  ];

  const PATH = [
    { key: 'locations', label: 'Locations selected', done: true },
    { key: 'find', label: 'Find products', icon: Search },
    { key: 'configure', label: 'Configure & price', icon: SlidersHorizontal },
  ] as const;

  const dealPanel = (
<NewDealPanel open={dealOpen} prefill={dealPrefill} onClose={() => setDealOpen(false)} onCreated={(id, info) => {
        setDealOpen(false);
        api.quotes().then((data) => setQuotes(data.quotes)).catch(() => null);
        /* the start page's conversation has done its job: the next visit starts fresh */
        if (!quoteId) cw.clear();
        setEdit(null); setQuoteId(id); setTab('locations');
        cw.note(`Created ${info.quoteName}`, `Created the Enterprise Quote for ${info.accountName}${info.newOpportunity ? ' with a new opportunity' : ''}. Next: drop the customer's site list on the Location tab, or add sites one by one.`, null);
      }} />
  );
  if (!quoteId) return (
    <div className="flex min-h-screen bg-gray-50 text-sm text-gray-900">
      <div className="min-w-0 flex-1">
        <StartPage quotes={quotes} loading={!quotesLoaded} onOpen={(id) => { setEdit(null); setTab('summary'); setPendingFile(null); setQuoteId(id); }} onCreate={() => { setDealPrefill(null); setDealOpen(true); }}
          coworker={!cwOpen ? () => setCwOpen(true) : undefined} pendingFile={pendingFile?.name} />
        {dealPanel}
      </div>
      <CoworkerPanel open={cwOpen} onClose={() => setCwOpen(false)} turns={cw.turns} statusText={cw.statusText} working={cw.working} context={pendingFile ? `Start page · ${pendingFile.name}` : 'Start page'}
        startPage insights={[]} onAsk={cw.ask} onAct={cw.act} onReview={() => null} onClear={cw.clear} onAttach={(f) => { setPendingFile(f); void cw.attachForStart(f); }} onAnswer={cw.answer} />
    </div>
  );

  return (
    <div className="flex min-h-screen bg-gray-50 text-sm text-gray-900">
    <div className="min-w-0 flex-1">
      {/* ESM enterprise quote header (as today) + tabs */}
      <header className="mx-4 mt-4 rounded-md border border-gray-200 bg-white shadow-sm">
        <div className="flex flex-wrap items-start gap-3 px-4 pt-4">
          <IconTile icon={FileText} color="bg-[#88c651]" size="lg" solid />
          <div className="grid gap-0.5">
            <span className="text-xs text-brand"><button onClick={() => go(() => { setEdit(null); setQuoteId(null); })} className="hover:underline" title="Start page: create an Enterprise Quote or open another">Quotes</button>{head ? ` > ${head.quote.accountName} > ${head.quote.name}` : ''}</span>
            <h1 className="text-lg font-bold">{head ? head.quote.name : 'Loading quote…'}</h1>
            <span className="text-xs text-gray-500">Enterprise Quote</span>
            {customer && (() => {
              const others = customer.quotes.filter((x) => !x.thisQuote).length, sites = customer.installed.reduce((n, i) => n + i.sites, 0), orders = customer.orders.length;
              return (others + sites + orders > 0) && (
                <span className="text-[11px] text-gray-600" title={[...customer.installed.map((i) => `${i.product}: ${i.sites} sites`), ...customer.orders.map((o) => `${o.number} ${o.name ?? ''}: ${o.status}, ${o.suborders} suborders`)].join('\n')}>
                  {customer.account.name}: {others} other quote{others === 1 ? '' : 's'} · {sites} site{sites === 1 ? '' : 's'} with products installed · {orders} order{orders === 1 ? '' : 's'}
                </span>);
            })()}
          </div>
          <div className="ml-auto flex flex-wrap items-center gap-2">
            {quotes.length > 1 && (
              <select title="Switch quote (prototype only)" className="rounded border border-gray-300 bg-white px-2 py-1.5 text-xs" value={quoteId ?? ''} onChange={(e) => { const v = e.target.value; go(() => { setQuoteId(v); setEdit(null); }); }}>
                {quotes.map((q) => <option key={q.id} value={q.id}>{q.name}</option>)}
              </select>
            )}
            <CoworkerButton open={cwOpen} count={cw.insights.length} items={cw.insights.map((i) => i.title)} working={cw.working} onClick={() => setCwOpen((o) => !o)} />
            <div className="flex">
              <button disabled className="rounded-l-full border border-gray-300 bg-white px-3 py-1.5 font-medium text-brand">Add Assets</button>
              <button onClick={() => go(() => { setEdit(null); setStep('find'); setTab('locations'); })} className="rounded-r-full border-y border-r border-gray-300 bg-white px-3 py-1.5 font-medium text-brand hover:bg-gray-50">Add Products</button>
            </div>
            <div className="flex">
              <button disabled className="rounded-l-full border border-gray-300 bg-white px-3 py-1.5 font-medium text-brand">Configure Enterprise Guided Quote</button>
              <button onClick={openDiscounts} title="Price Changes: add or remove quote discounts" className="inline-flex items-center gap-1 border-y border-gray-300 bg-white px-3 py-1.5 font-medium text-brand hover:bg-gray-50"><Percent className="size-3.5" />Discounts{head ? ` (${discStatus.total})` : ''}
                {discStatus.waiting > 0 && <span className="rounded-full bg-amber-100 px-1.5 text-[11px] font-semibold text-amber-900" title="Awaiting approval by the deal desk">{discStatus.waiting} awaiting approval</span>}
                {discStatus.rejected > 0 && <span className="rounded-full bg-red-100 px-1.5 text-[11px] font-semibold text-red-800" title="Rejected: remove it or send it again">{discStatus.rejected} rejected</span>}</button>
              <button onClick={() => setFinalOpen(true)} title="Check the quote, see the suborders ESM will create, and create the final orders" className="rounded-r-full border border-gray-300 bg-white px-3 py-1.5 font-medium text-brand hover:bg-gray-50">Create Final Orders</button>
            </div>
          </div>
        </div>
        {head && (
          <dl className="flex flex-wrap gap-x-8 gap-y-2 px-4 pt-3">
            {/* totals across locations: each line's price times the locations it applies to; and at the expected count where groups have open slots */}
            {([['One Time Total', head.quote.oneTimeTotal, head.quote.oneTimeExpected], ['Monthly Total', head.quote.recurringTotal, head.quote.recurringExpected], ['Quote Total', head.quote.oneTimeTotal, head.quote.oneTimeExpected]] as [string, number | undefined, number | undefined][]).map(([l, v, ex]) => {
              const eur = (n: number) => '€' + Number(n).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 });
              return (
                <div key={l} className="grid gap-0.5" title="Across all locations: each line's price × quantity × the locations it applies to"><dt className="text-xs text-gray-500">{l}</dt><dd className="font-bold tabular-nums">{v == null ? '—' : eur(v)}</dd>
                  {ex != null && v != null && Number(ex) !== Number(v) && <dd className="text-[11px] text-gray-500" title="Including the open slots of quote groups (Expected Member Count)">{eur(ex)} at expected locations</dd>}</div>
              );
            })}
          </dl>
        )}
        <nav className="mt-3 flex gap-1 border-t border-gray-200 px-4">
          {TABS.map((t) => (
            <button key={t.key} onClick={() => { if (t.key === tab) return; go(() => { if (t.key !== 'add') { setEdit(null); leaveReview(); } setTab(t.key); }); }}
              className={'-mb-px inline-flex items-center gap-1.5 border-b-2 px-3 py-2.5 ' + (tab === t.key ? 'border-brand font-bold text-brand' : 'border-transparent text-gray-700 hover:border-gray-300')}>
              {t.key === 'add' && <t.icon className="size-4" />}{t.label}
            </button>
          ))}
        </nav>
      </header>

      <main className="grid gap-4 p-4">
        {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-3 text-red-800"><AlertTriangle className="mt-0.5 size-4" /> {error}</div>}
        {!quoteCtx ? (
          <div className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" /> Loading quote, locations and catalog…</div>
        ) : tab === 'summary' ? (
          <>
            {cw.openProposals.filter((x) => x.p.kind === 'cart' && !x.p.payload?.inOpenCart).map(({ turn, p }) => (
              <div key={turn.id + p.id} className="flex flex-wrap items-center gap-3 rounded-md border border-dashed border-brand bg-brand-light/40 px-4 py-2 text-sm">
                <span className="rounded-full bg-white px-2 py-0.5 text-[11px] font-semibold text-brand">Proposed</span>
                <span className="font-medium">{p.title}</span><span className="tabular-nums text-gray-700">{p.facts?.[2]}</span>
                <span className="ml-auto flex gap-2">
                  <button onClick={() => reviewProposal(turn, p)} className="text-xs font-medium text-brand hover:underline">Review</button>
                  <button onClick={() => { setCwOpen(true); cw.act(turn, p, 'apply'); }} className="text-xs font-medium text-brand hover:underline">Apply</button>
                </span>
              </div>
            ))}
            <SummaryTab key={refresh} ctx={quoteCtx} onEdit={openEdit} onCount={setSummaryCount} onSelection={setSummarySel} newestFirst={newestFirst} />
          </>
        ) : tab === 'locations' ? (
          <LocationsTab ctx={quoteCtx} onAddProducts={openAddProducts} onChanged={() => setRefresh((r) => r + 1)} onSelection={setSelection} preset={locPreset} openAddKey={addSitesKey} onPdf={(f) => { setCwOpen(true); cw.attach(f); }} />
        ) : tab === 'orders' ? (
          <OrdersTab quoteId={quoteCtx.quote.id} refreshKey={ordersKey} onOpenFinal={() => setFinalOpen(true)} onFix={fixOrder} />
        ) : tab === 'subscribers' ? (
          <section className="grid gap-3 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
            <div className="flex flex-wrap items-end gap-3">
              <label className="grid gap-0.5 text-xs text-gray-600">Group by<select className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900"><option>No Grouping</option></select></label>
            </div>
            <table className="w-full text-left text-sm"><thead className="bg-gray-50 text-xs font-semibold text-gray-700"><tr><th className="w-8 p-2" /><th className="p-2">Member/Group</th><th className="p-2">Subscriber Name</th><th className="p-2">Phone Number</th><th className="p-2">Email</th></tr></thead>
              <tbody><tr className="border-t border-gray-200"><td colSpan={5} className="p-3 text-gray-500"><Info className="mr-1 inline size-4" />No subscribers on this quote. This tab is unchanged: select subscribers here and click Add Products, the same as for locations.</td></tr></tbody></table>
          </section>
        ) : edit ? (
          <WorkingCart registerLeave={registerLeave} registerDiscounts={registerCartDiscounts} ctx={quoteCtx} scope={{}} products={products} configs={[]} edit={edit} onBack={() => { setEdit(null); setTab('summary'); }} onDone={() => { setEdit(null); setRefresh((n) => n + 1); setTab('summary'); }} />
        ) : !ctx ? (
          <div className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" /> Loading selected locations…</div>
        ) : (
          <>
            {/* Lightning path for the add-products journey */}
            <nav className="flex gap-1">
              {PATH.map((p, i) => {
                const current = p.key === step;
                const done = 'done' in p || (p.key === 'find' && step === 'configure');
                const clickable = p.key === 'locations' || p.key === 'find' || (p.key === 'configure' && ready.length > 0);
                return (
                  <button key={p.key} disabled={!clickable} onClick={() => { if (current) return; if (p.key === 'locations') go(() => { setStep('find'); setTab('locations'); }); else if (p.key === 'find') go(() => setStep('find')); else setStep('configure'); }}
                    className={'flex flex-1 items-center justify-center gap-1.5 py-2 text-xs font-medium ' + (i === 0 ? 'rounded-l-full ' : '') + (i === PATH.length - 1 ? 'rounded-r-full ' : '') +
                      (current ? 'bg-brand-dark text-white' : done ? 'bg-green-700 text-white' : 'bg-gray-200 text-gray-700')}>
                    {done && !current ? <Check className="size-3.5" /> : 'icon' in p ? <p.icon className="size-3.5" /> : null}
                    {p.key === 'locations' ? (() => { const gs = ctx.scope.byGroup.filter((g) => g.key !== 'Not in a group'); return `${gs.length ? gs.map((g) => `${g.key} (${g.count.toLocaleString()})`).join(' + ') + ' · ' : ''}${ctx.scope.total.toLocaleString()} locations selected`; })() : p.label}
                  </button>
                );
              })}
            </nav>
            {reviewing && step === 'configure' && (
              <div className="flex flex-wrap items-center gap-2 rounded-md border border-brand bg-brand-light px-4 py-2 text-sm">
                <span className="font-semibold text-brand">Prepared by the coworker</span>
                <span className="text-gray-700">Change anything here with the normal controls, then apply. Going back keeps the card, re-priced by ESM.</span>
              </div>
            )}
            {step === 'find' ? (
              <FindProducts ctx={ctx} scope={scope} products={products} configs={configs} onChange={setConfigs} onConfigure={() => setStep('configure')} />
            ) : (
              <WorkingCart onApplied={() => {
                finishedRef.current = true;
                markCartApplied();
                const r = configs.find((c) => c.proposal);
                if (r) setTimeout(() => backToQuote({ title: `Applied from the working cart: ${r.name}`,
                  text: `Added to ${(r.count ?? 0).toLocaleString()} location${r.count === 1 ? '' : 's'} on the quote${(r.count ?? 0) > 200 ? ' (large selections finish in the background)' : ''}. The new lines are at the top of the Summary tab, and the card shows it as applied.` }), 800);
              }} registerLeave={registerLeave} registerDiscounts={registerCartDiscounts} ctx={ctx} scope={scope} products={products} configs={ready} onTarget={(id, target, count) => setConfigs((prev) => prev.map((c) => (c.id === id ? { ...c, target, count } : c)))}
                onPreparedApplied={(pr) => cw.markApplied(pr.requestId, pr.pid)}
                onBack={() => { if (reviewing) { leaveReview(); setConfigs([newConfiguration(0)]); setTab('summary'); } else if (finishedRef.current) startFresh(); else setStep('find'); }} onDone={() => backToQuote()}
                onNext={(ids) => { setRefresh((n) => n + 1); if (ids && ids.length) openAddProducts({ memberIds: ids }); else { setStep('find'); setConfigs([newConfiguration(0)]); setTab('locations'); } }} />
            )}
          </>
        )}
      </main>
      {dealPanel}
      {quoteId && <DiscountsPanel mode="quote" quoteId={quoteId} open={discOpen} onClose={() => { setDiscOpen(false); cw.refreshInsights(); }} onChanged={() => { setRefresh((n) => n + 1); cw.refreshInsights(); }} />}
    </div>
    {head && <FinalOrdersPanel open={finalOpen} onClose={() => setFinalOpen(false)} quoteId={head.quote.id} quoteName={head.quote.name} onFix={fixOrder}
      onCreated={() => { setOrdersKey((k) => k + 1); setTab('orders'); setRefresh((n) => n + 1); cw.note('Final orders created', 'ESM created the primary order and is creating the suborders in the background; the Orders tab follows them.', null); }} />}
    <CoworkerPanel open={cwOpen} onClose={() => setCwOpen(false)} turns={cw.turns} statusText={cw.statusText} working={cw.working} context={contextLabel}
      insights={cw.insights} onAsk={cw.ask} onInsight={openCheck} onAct={actCard} onReview={reviewProposal} onShow={showCard} onClear={cw.clear} onAttach={cw.attach} onAnswer={cw.answer} inCart={tab === 'add'} />
    </div>
  );
}
