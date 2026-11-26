import { useEffect, useRef, useState } from 'react';
import { AlertTriangle, Check, Loader2, MapPin, Percent, Search, SlidersHorizontal, X } from 'lucide-react';
import { api, type Context, type Product, type ScopeParams } from './esmCart';
import FindProducts, { type Configuration, newConfiguration, hasContent } from './FindProducts';
import WorkingCart, { type CartReview } from './WorkingCart';
import HarnessCard from '@/pages/HarnessCard';
import { harness, type AddPrefill, type Answer } from '@/api/harness';
import LocationsTab from './LocationsTab';
import DiscountsPanel from './DiscountsPanel';
import { btn } from './ui';
import { registerDiscounts } from './Waterfall';

/**
 * Add products, as in the previous ESM New Experience: the locations first (groups, filters, a pasted list), then the products,
 * templates and promotions, then one working cart to configure and price, with the price waterfall, adjustments and quote discounts.
 * It opens in the middle of the quote and closes back to it.
 */
type Step = 'locations' | 'find' | 'configure';

export default function AddProducts({ quoteId, initialScope, prefill, onClose, onChanged, onRestored }: {
  quoteId: string; initialScope?: ScopeParams | null; prefill?: AddPrefill; onClose: () => void; onChanged: () => void;
  /** a prepared change opened here and then cancelled: it is prepared again from its record and shown on the quote */
  onRestored?: (a: Answer) => void;
}) {
  // opened from a prepared change: its own working cart, straight in Configure & price
  const existing = prefill?.existing;
  const appliedRef = useRef(false);
  const [quoteCtx, setQuoteCtx] = useState<Context | null>(null);   // the whole quote, for choosing locations
  const [ctx, setCtx] = useState<Context | null>(null);             // the chosen locations
  const [products, setProducts] = useState<Product[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [scope, setScope] = useState<ScopeParams>(initialScope ?? {});
  const [step, setStep] = useState<Step>(existing ? 'configure' : initialScope && (initialScope.groupIds?.length || initialScope.memberIds?.length) ? 'find' : 'locations');
  // asked for in words: the products, templates and promotion understood are already in the preview cart
  const [configs, setConfigs] = useState<Configuration[]>(() => [prefill ? { ...newConfiguration(0), productIds: prefill.productIds, templates: prefill.templates, promotionIds: prefill.promotionIds, existingCartId: existing?.cartId } : newConfiguration(0)]);
  const [refresh, setRefresh] = useState(0);
  const [discOpen, setDiscOpen] = useState(false);
  // the one review: every cart and its locations as one prepared change (apply, check, undo)
  const [review, setReview] = useState<Answer | null>(null);
  const [reviewBusy, setReviewBusy] = useState('');
  const [reviewNote, setReviewNote] = useState('');
  const pendingRef = useRef<CartReview | null>(null);
  const reviewRef = useRef<HTMLDivElement>(null);
  const WAIT = ['Preparing', 'Queued', 'Applying', 'Undoing'];
  const settle = async (a: Answer) => {
    for (let i = 0; i < 100 && a.result?.runId && WAIT.includes(a.result.status ?? ''); i++) { await new Promise((r) => setTimeout(r, 3000)); a = await harness.run(a.result.runId); setReview(a); }
    return a;
  };
  const runStep = async (label: string, fn: () => Promise<Answer>) => {
    setReviewBusy(label); setError(null);
    try { const a = await settle(await fn()); setReview(a); return a; }
    catch (e: any) { setError(String(e.message ?? e)); return null; } finally { setReviewBusy(''); }
  };
  const prepareReview = async (r: CartReview) => {
    pendingRef.current = r; setReviewNote('');
    setTimeout(() => reviewRef.current?.scrollIntoView({ behavior: 'smooth', block: 'start' }), 50);
    await runStep('ESM is pricing the change for every location…', () => harness.prepare(quoteId, 'Apply_Working_Cart', { cart: { configs: r.configs, discounts: { add: r.pendingDiscounts.add, remove: r.pendingDiscounts.remove } } }));
  };
  const applyReview = async () => {
    if (!review?.result?.runId) return;
    const a = await runStep('Applying through ESM…', () => harness.apply(quoteId, review.result!.runId!));
    if (a?.result?.status === 'Verified' || a?.result?.status === 'Mismatch') {
      appliedRef.current = true;
      leaveRef.current = null;   // the carts are on the quote now: nothing to remove when leaving
      onChanged();
    }
  };
  /* a prepared change opened here and not applied: prepared again from its record (as it was, freshly priced) and back on the quote */
  const restoreAndClose = async () => {
    if (existing && !appliedRef.current) {
      setReviewBusy('Putting the prepared change back…');
      try { const a = await harness.prepareAgain(quoteId, existing.runId); onRestored?.(a); } catch (e: any) { setError(String(e.message ?? e)); setReviewBusy(''); return; }
      setReviewBusy('');
    }
    onClose();
  };
  const discardReview = async () => { if (review?.result?.runId) await runStep('Discarding…', () => harness.discard(quoteId, review.result!.runId!)); leaveRef.current = null; setReview(null); if (existing) restoreAndClose(); else setStep('find'); };
  const undoReview = async () => { if (review?.result?.runId) { await runStep('Undoing through ESM…', () => harness.undo(quoteId, review.result!.runId!)); onChanged(); } };
  const reviewStatus = review?.result?.status ?? '';
  const ready = configs.filter(hasContent);
  const scopeKey = JSON.stringify(scope);

  // leaving an open working cart asks first, and removes it
  const leaveRef = useRef<(() => Promise<boolean>) | null>(null);
  const registerLeave = (fn: (() => Promise<boolean>) | null) => { leaveRef.current = fn; };
  const go = async (fn: () => void) => { if (leaveRef.current && !(await leaveRef.current())) return; leaveRef.current = null; fn(); };
  // in the working cart, discount changes go with the cart; elsewhere they work on the quote
  const cartDiscRef = useRef<(() => void) | null>(null);
  const registerCartDiscounts = (fn: (() => void) | null) => { cartDiscRef.current = fn; };
  const openDiscounts = () => { if (cartDiscRef.current) cartDiscRef.current(); else setDiscOpen(true); };

  useEffect(() => {
    setError(null);
    Promise.all([api.context(quoteId), api.catalog(quoteId)])
      .then(([c, p]) => { registerDiscounts((c.quoteAdjustments ?? []).filter((a) => a.kind === 'discount')); setQuoteCtx(c); setProducts(p.products); })
      .catch((e) => setError(String(e.message ?? e)));
  }, [quoteId, refresh]);
  useEffect(() => {
    if (step === 'locations') return;
    setCtx(null);
    api.context(quoteId, scope).then((c) => {
      setCtx(c);
      // a prepared change's cart skips Find products, where the number of locations is normally counted
      if (existing) setConfigs((prev) => prev.map((x) => (x.count == null ? { ...x, count: c.scope.total } : x)));
    }).catch((e) => setError(String(e.message ?? e)));
  }, [quoteId, scopeKey, step === 'locations']);

  const chooseLocations = (s: ScopeParams) => { setScope(s); setConfigs((prev) => (prev.some(hasContent) ? prev.map((c) => ({ ...c, target: newConfiguration(0).target, count: null })) : [newConfiguration(0)])); setStep('find'); };
  const close = () => { if (reviewStatus === 'Previewed' && review?.result?.runId) harness.discard(quoteId, review.result.runId).catch(() => undefined); go(() => (existing ? restoreAndClose() : onClose())); };

  const where = (() => {
    if (!ctx || step === 'locations') return 'Choose the locations';
    const gs = ctx.scope.byGroup.filter((g) => g.key !== 'Not in a group');
    return `${gs.length ? gs.map((g) => `${g.key} (${g.count.toLocaleString()})`).join(' + ') + ' · ' : ''}${ctx.scope.total.toLocaleString()} location${ctx.scope.total === 1 ? '' : 's'}`;
  })();
  const PATH: { key: Step; label: string; icon: typeof MapPin }[] = [
    { key: 'locations', label: where, icon: MapPin },
    { key: 'find', label: 'Find products', icon: Search },
    { key: 'configure', label: 'Configure & price', icon: SlidersHorizontal },
  ];
  const order: Step[] = ['locations', 'find', 'configure'];

  return (
    <section className="grid gap-4 text-sm">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-lg font-bold">{existing ? `Change: ${existing.title}` : 'Add products'}</h2>
          <p className="text-gray-600">{existing
            ? 'This is the prepared change\'s working cart. Change anything here; Review and apply replaces the prepared change. Cancel puts it back as it was, freshly priced.'
            : 'Choose the locations, then the products, templates and promotions, then configure and price them in one working cart.'}</p>
        </div>
        <span className="flex items-center gap-2">
          <button onClick={openDiscounts} className="inline-flex items-center gap-1.5 rounded-full border border-gray-300 bg-white px-3 py-1.5 font-medium text-brand hover:bg-gray-50"><Percent className="size-3.5" />Discounts</button>
          <button onClick={close} aria-label="Close Add products" title="Back to the quote" className="rounded p-1.5 text-gray-500 hover:bg-gray-100"><X className="size-5" /></button>
        </span>
      </div>

      <nav className="flex gap-1">
        {PATH.map((p, i) => {
          const current = p.key === step;
          const done = order.indexOf(p.key) < order.indexOf(step);
          // a prepared change's cart is changed here only (going back would rebuild it): Cancel puts the change back as it was
          const clickable = !existing && (p.key === 'locations' || (p.key === 'find' && step !== 'locations') || (p.key === 'configure' && step !== 'locations' && ready.length > 0));
          return (
            <button key={p.key} disabled={!clickable || current}
              onClick={() => { if (p.key === 'locations') go(() => setStep('locations')); else if (p.key === 'find') go(() => setStep('find')); else setStep('configure'); }}
              className={'flex min-w-0 flex-1 items-center justify-center gap-1.5 px-2 py-2 text-xs font-medium ' + (i === 0 ? 'rounded-l-full ' : '') + (i === PATH.length - 1 ? 'rounded-r-full ' : '') +
                (current ? 'bg-brand-dark text-white' : done ? 'bg-green-700 text-white hover:opacity-90' : 'bg-gray-200 text-gray-700')}>
              {done ? <Check className="size-3.5 shrink-0" /> : <p.icon className="size-3.5 shrink-0" />}<span className="truncate">{i + 1}. {p.label}</span>
            </button>
          );
        })}
      </nav>

      {prefill && !existing && (prefill.settings || prefill.productIds.length + prefill.templates.length > 0) && step !== 'locations' && (
        <p className="rounded-md border border-blue-200 bg-blue-50 px-3 py-2 text-sm text-blue-900">From your request: {[prefill.productIds.length + prefill.templates.length > 0 ? 'the products and templates you named are in the preview cart' : '', prefill.sitesLabel ? `for ${prefill.sitesLabel}` : ''].filter(Boolean).join(' ')}{prefill.settings ? `. Set ${prefill.settings} in Configure & price.` : '.'}</p>
      )}
      {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-3 text-red-800"><AlertTriangle className="mt-0.5 size-4" /> {error}</div>}
      {!quoteCtx ? (
        <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Reading the quote's locations and the catalogue…</p>
      ) : step === 'locations' ? (
        <LocationsTab ctx={quoteCtx} onAddProducts={chooseLocations} onChanged={() => { setRefresh((r) => r + 1); onChanged(); }} />
      ) : !ctx ? (
        <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Reading the chosen locations…</p>
      ) : step === 'find' ? (
        <FindProducts ctx={ctx} scope={scope} products={products} configs={configs} onChange={setConfigs} onConfigure={() => setStep('configure')} />
      ) : (
        <WorkingCart registerLeave={registerLeave} registerDiscounts={registerCartDiscounts} ctx={ctx} scope={scope} products={products} configs={ready}
          onTarget={(id, target, count) => setConfigs((prev) => prev.map((c) => (c.id === id ? { ...c, target, count } : c)))}
          onBack={() => (existing ? restoreAndClose() : setStep('find'))}
          onApplied={() => onChanged()}
          onReview={prepareReview}
          onNext={(ids) => { setRefresh((n) => n + 1); onChanged(); if (ids && ids.length) chooseLocations({ memberIds: ids }); else onClose(); }} />
      )}
      {(review || reviewBusy) && step === 'configure' && (
        <div ref={reviewRef} className="grid scroll-mt-4 gap-2">
          {reviewBusy && <p className="flex items-center gap-2 text-gray-600"><Loader2 className="size-4 animate-spin" />{reviewBusy}</p>}
          {review && <HarnessCard answer={review} busy={!!reviewBusy} onApply={applyReview} onDiscard={discardReview} onUndo={undoReview} />}
          {reviewNote && <p className="text-sm text-green-800">{reviewNote}</p>}
          {(reviewStatus === 'Verified' || reviewStatus === 'Mismatch' || reviewStatus === 'Undone') && (
            <div className="flex flex-wrap gap-2">
              <button className={btn.neutral} onClick={() => { setReview(null); setStep('locations'); setConfigs([newConfiguration(0)]); }}>Add more products</button>
              <button className={btn.brand} onClick={onClose}>Back to the quote</button>
            </div>
          )}
        </div>
      )}
      <DiscountsPanel mode="quote" quoteId={quoteId} open={discOpen} onClose={() => setDiscOpen(false)} onChanged={() => { setRefresh((n) => n + 1); onChanged(); }} />
    </section>
  );
}
