import { useEffect, useRef, useState } from 'react';
import { AlertTriangle, Check, Loader2, MapPin, Percent, Search, SlidersHorizontal, X } from 'lucide-react';
import { api, type Context, type Product, type ScopeParams } from './esmCart';
import FindProducts, { type Configuration, newConfiguration, hasContent } from './FindProducts';
import WorkingCart from './WorkingCart';
import LocationsTab from './LocationsTab';
import DiscountsPanel from './DiscountsPanel';
import { registerDiscounts } from './Waterfall';

/**
 * Add products, as in the previous ESM New Experience: the locations first (groups, filters, a pasted list), then the products,
 * templates and promotions, then one working cart to configure and price, with the price waterfall, adjustments and quote discounts.
 * It opens in the middle of the quote and closes back to it.
 */
type Step = 'locations' | 'find' | 'configure';

export default function AddProducts({ quoteId, initialScope, onClose, onChanged }: {
  quoteId: string; initialScope?: ScopeParams | null; onClose: () => void; onChanged: () => void;
}) {
  const [quoteCtx, setQuoteCtx] = useState<Context | null>(null);   // the whole quote, for choosing locations
  const [ctx, setCtx] = useState<Context | null>(null);             // the chosen locations
  const [products, setProducts] = useState<Product[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [scope, setScope] = useState<ScopeParams>(initialScope ?? {});
  const [step, setStep] = useState<Step>(initialScope && (initialScope.groupIds?.length || initialScope.memberIds?.length) ? 'find' : 'locations');
  const [configs, setConfigs] = useState<Configuration[]>([newConfiguration(0)]);
  const [refresh, setRefresh] = useState(0);
  const [discOpen, setDiscOpen] = useState(false);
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
    api.context(quoteId, scope).then(setCtx).catch((e) => setError(String(e.message ?? e)));
  }, [quoteId, scopeKey, step === 'locations']);

  const chooseLocations = (s: ScopeParams) => { setScope(s); setConfigs([newConfiguration(0)]); setStep('find'); };
  const close = () => go(onClose);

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
          <h2 className="text-lg font-bold">Add products</h2>
          <p className="text-gray-600">Choose the locations, then the products, templates and promotions, then configure and price them in one working cart.</p>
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
          const clickable = p.key === 'locations' || (p.key === 'find' && step !== 'locations') || (p.key === 'configure' && step !== 'locations' && ready.length > 0);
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
          onBack={() => setStep('find')}
          onApplied={() => onChanged()}
          onNext={(ids) => { setRefresh((n) => n + 1); onChanged(); if (ids && ids.length) chooseLocations({ memberIds: ids }); else onClose(); }} />
      )}
      <DiscountsPanel mode="quote" quoteId={quoteId} open={discOpen} onClose={() => setDiscOpen(false)} onChanged={() => { setRefresh((n) => n + 1); onChanged(); }} />
    </section>
  );
}
