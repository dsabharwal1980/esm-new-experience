import { useEffect, useRef, useState } from 'react';
import {
  Check, Link2, Layers, History, Tag, Percent, FileText, Pencil, Rocket, Receipt,
  Loader2, RefreshCw, HelpCircle, AlertTriangle, Save, Trash2, Plus, Users, Search, X,
} from 'lucide-react';
import { api, perfAction, type AppliedPromotion, type Context, type Product, type QuoteAdjustment, type QuoteLineProduct, type ScopeParams } from './esmCart';
import { type Configuration, type Target, describeTarget } from './FindProducts';
import { LocationsPicker } from './ScopePanel';
import { DiscountDetails } from './DiscountDetails';
import DiscountsPanel, { noPending, pendingCount, type PendingDiscounts } from './DiscountsPanel';
import { RootBlock, TreeHeader } from './CartTree';
import { Card, btn } from './ui';
import { money, netOf, r2 } from './Waterfall';

type Cart = { cartId?: string; status: string; busy?: boolean; error?: string; lines: QuoteLineProduct[]; fromTemplate?: Record<string, string>; notes?: string[] };
type Job = { status: string; detail?: string; error?: boolean };

/** Adjust Price, as in ESM's working cart: Monthly / One-time, adjust by Percentage, Absolute amount or Override price. */
function AdjustPanel({ v, busy, onApply }: { v: QuoteLineProduct['variants'][number]; busy: boolean; onApply: (a: { charge: 'monthly' | 'oneTime'; method: 'Percent' | 'Absolute' | 'Override'; value: number; label: string }) => void }) {
  const hasOne = v.oneTimeTrail.length > 0; const hasMonthly = v.recurringTrail.length > 0 || !hasOne;
  const [charge, setCharge] = useState<'monthly' | 'oneTime'>(hasMonthly ? 'monthly' : 'oneTime');
  const [method, setMethod] = useState<'Percent' | 'Absolute' | 'Override'>('Percent');
  const [dir, setDir] = useState<'lower' | 'raise'>('lower');
  const [raw, setRaw] = useState('');
  const current = netOf(charge === 'monthly' ? v.recurringTrail : v.oneTimeTrail);
  const n = Number(raw);
  const valid = raw !== '' && !Number.isNaN(n) && n >= 0 && (method !== 'Percent' || n <= 100);
  const signed = method === 'Override' ? n : (dir === 'lower' ? -n : n);
  const after = !valid ? null : method === 'Override' ? n : method === 'Percent' ? r2(current * (1 + signed / 100)) : r2(current + signed);
  const unit = charge === 'monthly' ? '/mo' : ' one-time';
  const label = method === 'Override' ? `Override ${charge === 'monthly' ? 'monthly' : 'one-time'} price to ${money(n)}`
    : `${dir === 'lower' ? 'Lower' : 'Raise'} the ${charge === 'monthly' ? 'monthly' : 'one-time'} price by ${method === 'Percent' ? `${n}%` : money(n)}`;
  const seg = (on: boolean) => 'px-2.5 py-1 ' + (on ? 'bg-brand text-white' : 'bg-white text-gray-700 hover:bg-gray-50');
  return (
    <div className="grid gap-2 rounded bg-gray-50 p-3 text-xs">
      <div className="flex flex-wrap items-center gap-3">
        <span className="font-medium text-gray-700">Adjust Price <span className="font-normal text-gray-500">· this line only</span></span>
        <div className="inline-flex overflow-hidden rounded border border-gray-300">
          {hasMonthly && <button onClick={() => setCharge('monthly')} className={seg(charge === 'monthly')}>Monthly</button>}
          {hasOne && <button onClick={() => setCharge('oneTime')} className={seg(charge === 'oneTime') + ' border-l border-gray-300'}>One-time</button>}
        </div>
        <span className="text-gray-500">Current price {money(current)}{unit}</span>
      </div>
      <div className="flex flex-wrap items-end gap-2">
        <label className="grid gap-0.5"><span className="text-gray-600">Adjust by</span>
          <select value={method} onChange={(e) => setMethod(e.target.value as any)} className="rounded border border-gray-300 bg-white px-2 py-1">
            <option value="Percent">Percentage</option><option value="Absolute">Absolute amount</option><option value="Override">Override price</option>
          </select></label>
        {method !== 'Override' && (
          <div className="grid gap-0.5"><span className="text-gray-600">Type</span>
            <div className="inline-flex overflow-hidden rounded border border-gray-300">
              <button onClick={() => setDir('lower')} className={seg(dir === 'lower')}>Lower price</button>
              <button onClick={() => setDir('raise')} className={seg(dir === 'raise') + ' border-l border-gray-300'}>Raise price</button>
            </div></div>
        )}
        <label className="grid gap-0.5"><span className="text-gray-600">{method === 'Override' ? 'New price' : method === 'Percent' ? 'Value (%)' : 'Value'}</span>
          <input inputMode="decimal" value={raw} onChange={(e) => setRaw(e.target.value.replace(/[^0-9.]/g, ''))} placeholder={method === 'Percent' ? 'e.g. 10' : 'e.g. 20.00'} className="w-28 rounded border border-gray-300 bg-white px-2 py-1" /></label>
        <button disabled={busy || !valid} onClick={() => { onApply({ charge, method, value: signed, label }); setRaw(''); }} className={btn.brand + ' py-1 text-xs'}><Check className="size-3" />Add</button>
      </div>
      <p className="text-gray-600">{after == null ? (method === 'Percent' && n > 100 ? 'A percentage can be at most 100.' : 'Enter a value to see the new price.') : <>New price <span className="font-semibold tabular-nums text-gray-900">{money(current)} → {money(after)}{unit}</span> per location · {label.toLowerCase()}</>}</p>
      <p className="text-gray-500">A price adjustment changes this line only. It is not a quote discount: quote discounts are added with Discounts in the quote header and apply to every eligible line, or to the products they name. You can add several adjustments; each appears as its own step in the price details, where you can remove it.</p>
    </div>
  );
}

/** One line of a real working cart: actual waterfall from the pricing log + real actions (promotion, adjustment, attributes). */
type LineItem = QuoteLineProduct & { copy?: number };
/** Price of a line for totals: for a bundle, the offer with all its components and add-ons; otherwise the line itself. */
const qtyOf = (v: QuoteLineProduct['variants'][number]) => (v.quantity && v.quantity > 1 ? v.quantity : 1);
/** Quantity the effective totals were calculated with (group lines on an Enterprise Quote can carry a fractional quantity). */
const calcQty = (v: QuoteLineProduct['variants'][number]) => (v.quantity && v.quantity > 0 ? v.quantity : 1);
/** Bundle price per unit: the offer with all its components and add-ons, from the root line's effective totals. */
const unitBundle = (total: number | null | undefined, v: QuoteLineProduct['variants'][number]) => (total == null ? null : total / calcQty(v));
/* a line's own price is ESM's stored price (rounded by ESM at each step, as it goes onto the quote and orders); the price steps are only the explanation */
const ownMonthly = (v: QuoteLineProduct['variants'][number]) => (v.recurringNet != null ? Number(v.recurringNet) : netOf(v.recurringTrail));
const isBundleLine = (v: QuoteLineProduct['variants'][number]) => { const u = unitBundle(v.bundleRecurring, v); return (v.components ?? 0) > 0 && u != null && u - ownMonthly(v) > 0.005; };
/** Price of a line for totals: a bundle's offer with its components, otherwise the line itself; times the line quantity. */
const lineMonthly = (v: QuoteLineProduct['variants'][number]) => (isBundleLine(v) ? unitBundle(v.bundleRecurring, v)! : ownMonthly(v)) * qtyOf(v);
const lineOneTime = (v: QuoteLineProduct['variants'][number]) => {
  const own = v.oneTimeNet != null ? Number(v.oneTimeNet) : (v.oneTimeTrail.length ? netOf(v.oneTimeTrail) : 0); const u = unitBundle(v.bundleOneTime, v);
  return (isBundleLine(v) && u != null && u > own ? u : own) * qtyOf(v);
};
/**
 * Promotion band, as in ESM's working cart: "Promotion: [Add] <name> · View Details" above the product, with remove.
 * View Details shows what the promotion is, what it takes off this line and for how long.
 */
function PromotionBands({ steps, oneTime = [], applied, promotions, onRemove, busy }: {
  steps: QuoteLineProduct['variants'][number]['recurringTrail']; oneTime?: QuoteLineProduct['variants'][number]['oneTimeTrail']; applied: AppliedPromotion[]; promotions: QuoteAdjustment[];
  onRemove: (s: QuoteLineProduct['variants'][number]['recurringTrail'][number]) => void; busy: boolean;
}) {
  const [open, setOpen] = useState<string | null>(null);
  const key = (id?: string) => (id ?? '').slice(0, 15);
  const groups = new Map<string, typeof steps>();
  [...steps, ...oneTime].filter((s) => s.kind === 'promotion').forEach((s) => { const k = key(s.promotionId) || s.label; groups.set(k, [...(groups.get(k) ?? []), s]); });
  if (!groups.size) return null;
  const fmtDate = (d?: string) => (d ? new Date(d).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : '');
  return (
    <div className="grid gap-1.5">
      {Array.from(groups.entries()).map(([k, ss]) => {
        const info = applied.find((a) => key(a.promotionId) === k);
        const def = promotions.find((a) => a.kind === 'promotion' && key(a.id) === k);
        const name = info?.name ?? ss[0].label.replace(/^Promotion · /, '');
        const monthly = r2(steps.filter((x) => x.kind === 'promotion' && (key(x.promotionId) || x.label) === k).reduce((t, x) => t + x.amount, 0));
        const once = r2(oneTime.filter((x) => x.kind === 'promotion' && (key(x.promotionId) || x.label) === k).reduce((t, x) => t + x.amount, 0));
        const isOpen = open === k;
        return (
          <div key={k} className="rounded border border-blue-200 bg-blue-50 text-xs text-blue-950">
            <div className="flex flex-wrap items-center gap-2 px-2.5 py-1.5">
              <span className="font-semibold">Promotion:</span>
              <span className="rounded bg-green-700 px-1.5 py-0.5 text-[11px] font-medium text-white">Add</span>
              <span className="font-medium">{name}</span>
              <button onClick={() => setOpen(isOpen ? null : k)} className="text-brand hover:underline">{isOpen ? 'Hide Details' : 'View Details'}</button>
              <button disabled={busy} title="Remove this promotion from this line" onClick={() => onRemove(ss[0])} className="ml-auto inline-flex items-center gap-1 text-gray-600 hover:text-red-700 disabled:opacity-50"><Trash2 className="size-3.5" />Remove</button>
            </div>
            {isOpen && (
              <dl className="grid gap-x-6 gap-y-1 border-t border-blue-200 px-2.5 py-2 sm:grid-cols-2">
                {info?.description && <div className="sm:col-span-2"><dt className="text-gray-600">Description</dt><dd>{info.description}</dd></div>}
                <div><dt className="text-gray-600">Discount</dt><dd>{def ? `${def.method === 'percent' ? `${Math.abs(def.value)}% off` : `${money(Math.abs(def.value))} off`} the ${def.charge === 'recurring' ? 'monthly' : 'one-time'} price` : ss[0].how}</dd></div>
                <div><dt className="text-gray-600">On this line</dt><dd className="tabular-nums">{monthly ? `${money(monthly)}/mo` : ''}{monthly && once ? ' · ' : ''}{once ? `${money(once)} one-time` : ''} per location</dd></div>
                <div><dt className="text-gray-600">Valid</dt><dd>{info?.startDate ? `From ${fmtDate(info.startDate)}` : 'Now'}{info?.endDate ? ` to ${fmtDate(info.endDate)}` : ', no end date'}</dd></div>
                <div><dt className="text-gray-600">Duration</dt><dd>{info?.duration ? `${info.duration} ${(info.durationUnit ?? 'months').toLowerCase()}` : 'For as long as the product is on the quote'}</dd></div>
                {info?.code && <div><dt className="text-gray-600">Code</dt><dd>{info.code}</dd></div>}
                <div><dt className="text-gray-600">Combining</dt><dd>{info?.cannotBeCombined ? 'Cannot be combined with other promotions' : 'Can be combined with other promotions'}</dd></div>
              </dl>
            )}
          </div>
        );
      })}
    </div>
  );
}

/** Add more root products to a configuration's working cart without leaving it: the same locations get every product in the configuration. */
function AddProductsDrawer({ products, configName, onAdd, onClose }: { products: Product[]; configName: string; onAdd: (p: Product) => Promise<void>; onClose: () => void }) {
  const [q, setQ] = useState(''); const [cat, setCat] = useState(''); const [busy, setBusy] = useState(''); const [done, setDone] = useState<string[]>([]);
  const cats = Array.from(new Set(products.filter((p) => p.catalog).map((p) => p.subCatalog ?? p.catalog!))).sort();
  const list = products.filter((p) => p.catalog && p.pricebookEntryId && (!cat || (p.subCatalog ?? p.catalog) === cat) && (!q || `${p.name} ${p.code}`.toLowerCase().includes(q.toLowerCase()))).slice(0, 60);
  return (
    <div className="fixed inset-x-0 bottom-0 top-9 z-50 flex justify-end bg-black/30" onClick={onClose}>
      <div className="flex h-full w-full max-w-xl flex-col bg-white shadow-xl" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-center justify-between border-b border-gray-200 p-4">
          <div><p className="font-semibold">Add products to {configName}</p><p className="text-xs text-gray-500">Added to this working cart, for the same locations</p></div>
          <button onClick={onClose} className="rounded p-1 hover:bg-gray-100"><X className="size-5" /></button>
        </div>
        <div className="flex flex-wrap gap-2 border-b border-gray-200 p-4">
          <div className="relative flex-1"><Search className="absolute left-2 top-2 size-4 text-gray-400" /><input autoFocus className="w-full rounded-md border border-gray-300 py-1.5 pl-8 pr-2" placeholder="Search products by name or code" value={q} onChange={(e) => setQ(e.target.value)} /></div>
          <select className="rounded-md border border-gray-300 px-2 py-1.5" value={cat} onChange={(e) => setCat(e.target.value)}><option value="">All catalogs</option>{cats.map((c) => <option key={c}>{c}</option>)}</select>
        </div>
        <div className="flex-1 overflow-auto">
          {list.map((p) => (
            <div key={p.id} className="flex items-center gap-3 border-b border-gray-100 px-4 py-2">
              <div className="min-w-0 flex-1"><p className="font-medium">{p.name}</p><p className="text-xs text-gray-500">{p.subCatalog ?? p.catalog} · {money(p.recurring ?? 0)}/mo{p.oneTime ? ` · ${money(p.oneTime)} one-time` : ''}</p></div>
              <button disabled={!!busy} onClick={async () => { setBusy(p.id); try { await onAdd(p); setDone((d) => [...d, p.id]); } finally { setBusy(''); } }} className={(done.includes(p.id) ? btn.neutral : btn.brand) + ' px-2 py-1 text-xs'}>
                {busy === p.id ? <><Loader2 className="size-3 animate-spin" />Adding</> : done.includes(p.id) ? <><Check className="size-3" />Added · add another</> : <><Plus className="size-3" />Add</>}
              </button>
            </div>
          ))}
          {!list.length && <p className="p-4 text-gray-500">No products match.</p>}
        </div>
      </div>
    </div>
  );
}

export type CartReview = {
  configs: { cartId: string; name: string; groupIds: string[]; memberIds: string[]; locations: number; label: string; leftOut: number; why: string }[];
  pendingDiscounts: PendingDiscounts; syncDiscounts: () => Promise<void>;
};

export default function WorkingCart({ ctx, scope, products, configs, onBack, edit, onDone, onTarget, onNext, onApplied, registerLeave, registerDiscounts, onReview, onReviewEdit }: {
  ctx: Context; scope: ScopeParams; products: Product[]; configs: Configuration[]; onBack: () => void; edit?: QuoteLineProduct | null; onDone?: () => void;
  /** lets the page ask before the user leaves: any way out of an unfinished working cart cancels it */
  registerLeave?: (fn: (() => Promise<boolean>) | null) => void;
  /** the quote header's Discounts button opens this cart's panel while the cart is open */
  registerDiscounts?: (fn: (() => void) | null) => void;
  onTarget?: (configId: string, target: Target, count: number) => void;
  /** after Apply: start the next working cart for other locations, or for the locations this cart did not cover */
  onNext?: (memberIds?: string[]) => void;
  /** called once this working cart has been applied: the pass is finished, so the next Add products starts with an empty preview cart */
  onApplied?: () => void;
  /** In the workspace: the carts are not applied here; they go to one review (apply, check, undo) with their groups and locations. */
  onReview?: (r: CartReview) => void;
  /** In the workspace: an edited line is not saved here; it goes to the review (save, check, undo). */
  onReviewEdit?: (r: { cartId: string; rootIds: string[] }) => void;
}) {
  const [uncovered, setUncovered] = useState<string[] | null>(null);
  const [adding, setAdding] = useState<string | null>(null);
  const [expandAll, setExpandAll] = useState<{ n: number; open: boolean }>({ n: 0, open: true });
  const [issues, setIssues] = useState<Record<string, number>>({});
  const [viewing, setViewing] = useState<string | null>(null);
  const [showLegend, setShowLegend] = useState(false);
  const [carts, setCarts] = useState<Record<string, Cart>>({});
  const [jobs, setJobs] = useState<Record<string, Job>>({});
  const adjustments = ctx.quoteAdjustments ?? [];
  /* discounts as they are in this working cart (the quote's, plus or minus changes made in the cart) */
  const [cartAdj, setCartAdj] = useState<QuoteAdjustment[] | null>(null);
  const [pendingDisc, setPendingDisc] = useState<PendingDiscounts>(noPending);
  const [discPanel, setDiscPanel] = useState(false);
  const [discSync, setDiscSync] = useState<{ text: string; error?: boolean } | null>(null);
  const appliedDiscounts = cartAdj ?? adjustments.filter((a) => a.kind === 'discount' && a.applied);
  const [discOpen, setDiscOpen] = useState<string | null>(null);
  const [discByRoot, setDiscByRoot] = useState<Record<string, Record<string, number>>>({});
  const keys = edit ? ['edit'] : configs.map((c) => c.id);
  /** each root line is its own entry: clones and separate copies appear as their own rows */
  const linesOf = (k: string): LineItem[] => (carts[k]?.lines ?? []).flatMap((qp) => qp.variants.map((vv, i) => ({ ...qp, variants: [vv], copy: qp.variants.length > 1 ? i + 1 : 0 })));
  const setCart = (k: string, patch: Partial<Cart>) => setCarts((x) => ({ ...x, [k]: { ...(x[k] ?? { status: '', lines: [] }), ...patch } }));
  /* Leaving an unfinished working cart cancels it (as Cancel does in ESM): confirm, then remove the temporary cart */
  const [asking, setAsking] = useState<((ok: boolean) => void) | null>(null);
  const live = useRef({ carts, jobs }); live.current = { carts, jobs };
  async function leave(): Promise<boolean> {
    const { carts: cs, jobs: js } = live.current;
    const open = Object.entries(cs).filter(([k, c]) => c.cartId && !(js[k] && !js[k].error));
    if (!open.length) return true;
    if (!(await new Promise<boolean>((resolve) => setAsking(() => resolve)))) return false;
    setAsking(null);
    await Promise.all(open.map(([, c]) => api.discardCart(ctx.quote.id, c.cartId!).catch(() => null)));
    return true;
  }
  useEffect(() => { registerLeave?.(leave); return () => registerLeave?.(null); }, []);
  /* Closing or reloading the tab: the browser asks first; if the person leaves anyway, the unapplied carts are removed on the way out.
     They are never brought back later: the quote may have changed in the meantime, so a new cart is always built from the quote as it is. */
  useEffect(() => {
    const openCarts = () => Object.entries(live.current.carts).filter(([k, c]) => c.cartId && !(live.current.jobs[k] && !live.current.jobs[k].error)).map(([, c]) => c.cartId!);
    const warn = (e: BeforeUnloadEvent) => { if (openCarts().length) { e.preventDefault(); e.returnValue = 'Your working-cart changes will not be kept.'; } };
    const gone = () => openCarts().forEach((id) => api.discardOnExit(ctx.quote.id, id));
    window.addEventListener('beforeunload', warn);
    window.addEventListener('pagehide', gone);
    return () => { window.removeEventListener('beforeunload', warn); window.removeEventListener('pagehide', gone); };
  }, []);
  useEffect(() => { registerDiscounts?.(() => setDiscPanel(true)); return () => registerDiscounts?.(null); }, []);
  // the line as it was opened: Save is offered once something in it has changed (a setting, the quantity, a price, a promotion, a discount)
  const [editBase, setEditBase] = useState<string | null>(null);
  const reload = async (k: string, cartId: string) => {
    const d = await api.quoteLines(cartId); setCart(k, { lines: d.products, status: 'Ready' });
    if (k === 'edit') setEditBase((b) => b ?? JSON.stringify(d.products));
  };
  // any change made in the cart counts too: a setting can change without changing the price the summary shows
  const [editTouched, setEditTouched] = useState(false);
  const editChanged = !!edit && (editTouched || (editBase !== null && JSON.stringify(carts['edit']?.lines ?? null) !== editBase));

  /* build the real working carts */
  useEffect(() => {
    let cancelled = false;
    (async () => {
      if (edit) {
        try {
          setCart('edit', { status: 'Opening the line in a working cart with its discounts and adjustments' });
          const r = await api.openForEdit(ctx.quote.id, edit.variants.map((v) => v.lineId!).filter(Boolean));
          if (cancelled) return; setCart('edit', { cartId: r.WorkingCartId }); await reload('edit', r.WorkingCartId);
        } catch (e: any) { setCart('edit', { status: 'Error', error: String(e.message ?? e) }); }
        return;
      }
      for (const c of configs) {
        try {
          if (c.existingCartId) {   // the prepared change's cart, with everything ESM built and priced in it
            setCart(c.id, { cartId: c.existingCartId, status: 'Opening the prepared working cart' });
            await reload(c.id, c.existingCartId);
            continue;
          }
          setCart(c.id, { status: 'Creating working cart' });
          const r = await api.createWorkingCart(ctx.quote.id);
          if (cancelled) return;
          setCart(c.id, { cartId: r.WorkingCartId, status: `Adding ${c.productIds.length} offer${c.productIds.length === 1 ? '' : 's'} and pricing` });
          const pbes = c.productIds.map((id) => products.find((p) => p.id === id)?.pricebookEntryId).filter(Boolean) as string[];
          if (pbes.length) await api.addToCart(r.WorkingCartId, pbes);
          /* Apply Template: each template brings in its products with their options, promotions and price adjustments; price once after */
          const fromTemplate: Record<string, string> = {}; const notes: string[] = [];
          for (const t of c.templates ?? []) {
            setCart(c.id, { status: `Applying template ${t.name}` });
            perfAction(`Apply template ${t.name}`);
            try {
              const res = await api.applyTemplate(r.WorkingCartId, t.id);
              if (res.success) res.addedRootLineIds.forEach((id) => { fromTemplate[id] = t.name; });
              else notes.push(`${t.name} couldn't be added: ${res.messages.join(' ').replace(/\s+/g, ' ').trim() || 'the template could not be applied.'} Nothing from this template was added.`);
            } catch (e: any) { notes.push(`${t.name} couldn't be added: ${String(e.message ?? e)}`); }
          }
          if ((c.templates ?? []).length) { setCart(c.id, { status: 'Pricing', fromTemplate, notes }); await api.priceCart(r.WorkingCartId); }
          for (const promoId of c.promotionIds ?? []) {
            setCart(c.id, { status: 'Applying promotion and pricing' });
            await api.applyPromotion(r.WorkingCartId, promoId);
          }
          await reload(c.id, r.WorkingCartId);
        } catch (e: any) { setCart(c.id, { status: 'Error', error: String(e.message ?? e) }); }
      }
    })();
    return () => { cancelled = true; };
  }, []);

  /* apply: each configuration's working cart to its own target on the Enterprise Quote */
  async function applyConfig(c: Configuration, dry = false): Promise<boolean> {
    const cart = carts[c.id]; if (!cart?.cartId) return false;
    try {
      const excluded = new Set(c.target.excludeIds ?? []);
      // As in ESM: an offer for a whole quote group is applied to the group (one aggregate line per group on the Summary);
      // only a cart narrowed to some locations (eligible sites, city, access, locations taken out) is applied location by location.
      const notNarrowed = !c.target.connectionType && !c.target.city && !excluded.size;
      const selGroups = scope.groupIds ?? [], selMembers = scope.memberIds ?? [];
      let wholeGroups = notNarrowed && (c.target.groupIds.length > 0 || selGroups.length > 0);
      let groupIds: string[] = [], memberIds: string[] = [];
      if (wholeGroups && c.target.groupIds.length > 0) groupIds = c.target.groupIds;
      else if (wholeGroups) { groupIds = selGroups; memberIds = selMembers; }
      else {
        setJobs((j) => ({ ...j, [c.id]: { status: 'Finding target locations' } }));
        memberIds = (await api.memberIds(ctx.quote.id, scope, c.target)).ids.filter((id) => !excluded.has(id));
      }
      /* eligibility gate (ESM-DEVIATION R-02): ESM's standard apply does not check the eligibility matrix, so the Bulk Eligibility API
         finds the locations ESM's matrix rejects for the products in this cart and they are left out (location by location) */
      let leftOut = 0; const why: string[] = [];
      const codes = [...new Set(linesOf(c.id).map((l) => products.find((p) => p.id === l.productId)?.code).filter(Boolean) as string[])];
      if (codes.length) {
        setJobs((j) => ({ ...j, [c.id]: { status: 'Checking eligibility' } }));
        const el = await api.bulkEligibility(ctx.quote.id, { groupIds, memberIds }, codes);
        const bad = new Set<string>();
        for (const [code, e] of Object.entries(el.products)) if (e.ineligible > 0) {
          (e.memberIds ?? []).forEach((id) => bad.add(id));
          why.push(`${products.find((p) => p.code === code)?.name ?? code}: ${e.reasons.map((r) => r.message).filter(Boolean).join('; ') || 'not eligible'}`);
        }
        if (bad.size) {
          if (groupIds.length) { memberIds = (await api.memberIds(ctx.quote.id, { groupIds, memberIds }, {})).ids.filter((id) => !excluded.has(id)); groupIds = []; wholeGroups = false; }
          const before = memberIds.length; memberIds = memberIds.filter((id) => !bad.has(id)); leftOut = before - memberIds.length;
          if (!memberIds.length) { setJobs((j) => ({ ...j, [c.id]: { status: 'Not applied', detail: `None of the locations can take this cart (${why.join(' · ')}). Nothing was changed.`, error: true } })); return false; }
        }
      }
      const outNote = leftOut ? ` · ${leftOut.toLocaleString()} location${leftOut === 1 ? '' : 's'} left out, not eligible by ESM's rules (${why.join(' · ')})` : '';
      const n = wholeGroups ? (c.count ?? 0) : memberIds.length;
      if (dry) {   // the workspace: collected for the one review, applied there
        reviewed.current.push({ cartId: cart.cartId, name: c.name, groupIds, memberIds, locations: n, label: `${describeTarget(c.target, ctx)}`.replace(/^All selected locations$/, `${n.toLocaleString()} location${n === 1 ? '' : 's'}`), leftOut, why: why.join(' · ') });
        setJobs((j) => ({ ...j, [c.id]: { status: 'In the review', detail: `${n.toLocaleString()} location${n === 1 ? '' : 's'}${outNote}` } }));
        return true;
      }
      if (memberIds.length > 200) {
        setJobs((j) => ({ ...j, [c.id]: { status: 'Applying in the background', detail: `${n.toLocaleString()} locations` } }));
        const r = await api.applyToQuoteGrouped(ctx.quote.id, cart.cartId, groupIds, memberIds, true, (t) => setJobs((j) => ({ ...j, [c.id]: { status: 'Applying in the background', detail: t } })));
        setJobs((j) => ({ ...j, [c.id]: { status: 'Background job started', detail: `${n.toLocaleString()} locations · job ${r.jobId ?? ''}${outNote}` } }));
      } else {
        setJobs((j) => ({ ...j, [c.id]: { status: 'Applying', detail: `${n.toLocaleString()} locations` } }));
        await api.applyToQuoteGrouped(ctx.quote.id, cart.cartId, groupIds, memberIds, false, (t) => setJobs((j) => ({ ...j, [c.id]: { status: 'Applying', detail: t } })));
        setJobs((j) => ({ ...j, [c.id]: { status: 'Applied', detail: `${wholeGroups ? `to ${groupIds.length === 1 ? 'the group' : `${groupIds.length} groups`}${memberIds.length ? ` and ${memberIds.length.toLocaleString()} locations` : ''}` : `to ${n.toLocaleString()} locations`}${outNote}` } }));
      }
      return true;
    } catch (e: any) { setJobs((j) => ({ ...j, [c.id]: { status: 'Failed', detail: String(e.message ?? e), error: true } })); return false; }
  }
  /* discount changes made in the cart reach the quote together with the products */
  async function syncDiscounts() {
    if (!pendingCount(pendingDisc)) return;
    setDiscSync({ text: 'Saving your discount changes to the quote and repricing it' });
    try {
      const r = await api.syncDiscounts(ctx.quote.id, pendingDisc.add, pendingDisc.remove.map((d) => d.name));
      await api.repriceAll(ctx.quote.id, (d, t) => setDiscSync({ text: `Repricing the quote with your discount changes: ${d.toLocaleString()} of ${t.toLocaleString()} lines` }));
      setDiscSync({ text: `Discount changes saved to the quote${r.added ? `: ${r.added} added` : ''}${r.removed ? `${r.added ? ',' : ':'} ${r.removed} removed` : ''}. Lines already on the quote are repriced.` });
      setPendingDisc(noPending);
    } catch (e: any) { setDiscSync({ text: `The products were applied, but the discount changes could not be saved: ${String(e.message ?? e)}. Use Discounts in the quote header to make them.`, error: true }); }
  }
  const reviewed = useRef<CartReview['configs']>([]);
  async function reviewAll() {
    reviewed.current = [];
    let ok = false;
    for (const c of configs) ok = (await applyConfig(c, true)) || ok;
    if (ok) onReview?.({ configs: reviewed.current, pendingDiscounts: pendingDisc, syncDiscounts });
  }
  async function applyAll() {
    let ok = false;
    for (const c of configs) ok = (await applyConfig(c)) || ok;
    if (ok && pendingCount(pendingDisc)) await syncDiscounts();   // also removes copies ESM made of discounts already on the quote
    else if (ok) {
      /* ESM's apply copies the cart's discounts onto the quote: copies of discounts that are already there are removed, then the quote is repriced */
      try { const r = await api.removeCopiedDiscounts(ctx.quote.id); if (r.removed) await api.repriceAll(ctx.quote.id); } catch { /* the quote keeps both; Discounts shows them */ }
    }
    if (ok) onApplied?.();
    const c = configs[0];
    if (c && (c.target.connectionType || c.target.city || c.target.groupIds.length || c.target.excludeIds?.length)) {
      try {
        const [all, covered] = await Promise.all([api.memberIds(ctx.quote.id, scope, {}), api.memberIds(ctx.quote.id, scope, c.target)]);
        const out = new Set(c.target.excludeIds ?? []);
        const done = new Set(covered.ids.filter((id) => !out.has(id))); setUncovered(all.ids.filter((id) => !done.has(id)));
      } catch { setUncovered(null); }
    }
  }
  async function saveEdit() {
    const cart = carts.edit; if (!cart?.cartId || !edit) return;
    if (onReviewEdit) { setJobs({ edit: { status: 'In the review' } }); onReviewEdit({ cartId: cart.cartId, rootIds: edit.variants.map((v) => v.lineId!).filter(Boolean) }); return; }
    setJobs({ edit: { status: 'Saving to the Enterprise Quote' } });
    try {
      const r = await api.saveEdit(ctx.quote.id, cart.cartId, edit.variants.map((v) => v.lineId!).filter(Boolean),
        (d, n) => setJobs({ edit: { status: 'Saving to the Enterprise Quote', detail: `ESM is repricing the quote: ${d.toLocaleString()} of ${n.toLocaleString()} lines` } }));
      await syncDiscounts();
      const mixed = !!r.warning && r.warning.startsWith('Lines from different');
      setJobs({ edit: r.removedLines ? { status: 'Saved', detail: 'Saved to the Enterprise Quote.' + (mixed ? ` ${r.warning}` : '') }
        : { status: 'Not saved', detail: `ESM did not copy the change to the quote, so nothing was replaced${r.warning && !mixed ? ` (${r.warning})` : ''}.`, error: true } });
    } catch (e: any) { setJobs({ edit: { status: 'Failed', detail: String(e.message ?? e), error: true } }); }
  }
  const allApplied = !edit && !onReview && configs.length > 0 && configs.every((c) => jobs[c.id] && !jobs[c.id].error && jobs[c.id].status !== 'Applying' && jobs[c.id].status !== 'Finding target locations');
  const ready = keys.every((k) => carts[k]?.status === 'Ready');
  // totals for both charge types: monthly and one-time, each times the locations the cart applies to
  const totals = keys.reduce((t, k) => {
    const n = edit ? edit.lines : (configs.find((c) => c.id === k)?.count ?? 0);
    return linesOf(k).reduce((u, qp) => {
      const v = qp.variants[0];
      return { mrc: u.mrc + lineMonthly(v) * n, otc: u.otc + lineOneTime(v) * n };
    }, t);
  }, { mrc: 0, otc: 0 });

  const cartIds = keys.map((k) => carts[k]?.cartId).filter(Boolean) as string[];
  const loadCartDiscounts = () => {
    if (!cartIds[0]) return;
    api.discounts(cartIds[0]).then((d) => setCartAdj(d.discounts.flatMap((x) => x.pricing.map((p) => ({ ...x, kind: 'discount' as const, charge: p.charge, method: p.method, value: p.value, applied: true, productIds: x.productIds ?? [] }))))).catch(() => null);
  };
  useEffect(() => { if (ready) loadCartDiscounts(); }, [ready, cartIds.join(',')]);
  /* once the cart is applied or saved it is gone: the header's Discounts button works on the quote again */
  useEffect(() => { if (allApplied || jobs.edit?.status === 'Saved') registerDiscounts?.(null); }, [allApplied, jobs.edit?.status]);
  const cartLocations = edit ? edit.lines : (configs[0]?.count ?? 0);

  return (
    <div className="grid gap-4">
      <DiscountsPanel mode="cart" quoteId={ctx.quote.id} cartIds={cartIds} locations={cartLocations} pending={pendingDisc} onPending={setPendingDisc}
        open={discPanel} onClose={() => setDiscPanel(false)} onChanged={() => { if (edit) setEditTouched(true); keys.forEach((k) => carts[k]?.cartId && reload(k, carts[k].cartId!)); loadCartDiscounts(); }} />
      {asking && (
        <div className="fixed inset-0 z-50 grid place-items-center bg-black/30 p-4" role="dialog" aria-modal="true">
          <div className="grid w-full max-w-md gap-3 rounded-md bg-white p-5 shadow-xl">
            <h2 className="text-base font-bold">Cancel this working cart?</h2>
            <p className="text-gray-700">{edit ? 'Your changes to this line are not saved. The line on the quote stays as it was.' : configs.some((c) => c.existingCartId) ? 'Your changes here are not kept. The prepared change comes back under Changes on the quote, as it was and freshly priced.' : 'Nothing in it is added to the quote. The products you picked stay selected in Find products.'}</p>
            {pendingCount(pendingDisc) > 0 && <p className="text-gray-700">The discount change{pendingCount(pendingDisc) === 1 ? '' : 's'} you made in this cart ({[...pendingDisc.add.map((d) => `adding ${d.name}`), ...pendingDisc.remove.map((d) => `removing ${d.name}`)].join(', ')}) {pendingCount(pendingDisc) === 1 ? 'is' : 'are'} dropped too. The quote's discounts stay as they were.</p>}
            <div className="flex justify-end gap-2">
              <button onClick={() => { const r = asking; setAsking(null); r(false); }} className={btn.neutral}>Keep working</button>
              <button onClick={() => asking(true)} className={btn.brand}>Cancel working cart</button>
            </div>
          </div>
        </div>
      )}
      <Card icon={edit ? Pencil : Link2} title={edit ? <>Editing {edit.name} on {edit.lines === 1 ? (edit.variants[0]?.site ?? '1 location') : `${edit.lines.toLocaleString()} locations`}</> : <>Working cart · {ctx.quote.name}</>}
        subtitle={edit ? 'Opened from Offers on the quote with its promotions, discounts and adjustments' : `${ctx.quote.accountName} · price list ${ctx.quote.priceList} `}
        actions={<div className="flex gap-2"><button onClick={() => setShowLegend((x) => !x)} className={btn.neutral + ' px-2'} title="How to read a price"><HelpCircle className="size-4" /></button><button title={edit ? 'Close without saving; the line on the quote stays as it was' : 'Close the working cart without adding anything to the quote'} onClick={async () => { if (await leave()) onBack(); }} className={btn.neutral}><X className="size-4" /> Cancel</button></div>}>
        {(() => {
          /* any number of quote discounts in one compact line; the full list and each discount's details open below on demand */
          const n = edit ? edit.lines : (configs[0]?.count ?? 0);
          const live = new Set(keys.flatMap((k) => linesOf(k).map((l) => l.variants[0].lineId)));
          const perOf = (d: QuoteAdjustment) => r2(Object.entries(discByRoot).filter(([id]) => live.has(id)).map(([, by]) => by).reduce((t, by) => t + Object.entries(by).filter(([l]) => l.includes(d.name)).reduce((u, [, v]) => u + v, 0), 0));
          const short = (d: QuoteAdjustment) => `${d.method === 'percent' ? `${Math.abs(d.value)}%` : `€${money(Math.abs(d.value))}`} ${d.charge === 'oneTime' ? 'one-time' : 'monthly'} · ${d.appliesToAll ? 'all items' : 'named products'}`;
          const shown = appliedDiscounts.slice(0, 2); const more = appliedDiscounts.length - shown.length;
          const total = r2(appliedDiscounts.reduce((t, d) => t + perOf(d), 0));
          const open = discOpen !== null;
          return (
            <div className="grid gap-2 text-xs">
              <div className="flex min-w-0 flex-wrap items-center gap-2">
                <span className="inline-flex items-center gap-1 font-medium text-gray-700" title="A quote discount applies to every eligible line on the quote, or only to the products it names, including lines added later. Add or remove one with Manage: inside this working cart the change is saved with Apply."><Percent className="size-3" />Quote discounts ({appliedDiscounts.length})</span>
                {appliedDiscounts.length === 0 && <span className="text-gray-500">none on this quote</span>}
                {pendingCount(pendingDisc) > 0 && <span className="rounded bg-amber-100 px-1.5 py-0.5 font-medium text-amber-900" title="Saved to the quote when you apply this cart; dropped if you cancel">{pendingCount(pendingDisc)} change{pendingCount(pendingDisc) === 1 ? '' : 's'} pending · saved with {edit ? 'Save' : 'Apply'}</span>}
                <button disabled={!ready || !!Object.keys(jobs).length} onClick={() => setDiscPanel(true)} className="inline-flex items-center gap-1 rounded-full border border-gray-300 px-2 py-0.5 text-brand hover:border-brand disabled:opacity-40" title="Add or remove a quote discount in this working cart"><Plus className="size-3" />Manage</button>
                {shown.map((a) => (
                  <button key={a.id} title={`${a.name}: view details`} onClick={() => setDiscOpen(discOpen === a.id ? null : a.id)}
                    className={'inline-flex max-w-xs items-center gap-1 truncate rounded-full border px-2 py-0.5 text-blue-900 hover:border-brand ' + (discOpen === a.id ? 'border-brand bg-white' : 'border-blue-200 bg-blue-50')}>
                    <span className="truncate">{a.name}</span><span className="shrink-0 text-blue-800/80">· {short(a)}</span>
                  </button>
                ))}
                {more > 0 && <button onClick={() => setDiscOpen('__all')} className="rounded-full border border-gray-300 px-2 py-0.5 text-gray-700 hover:border-brand">+{more} more</button>}
                {appliedDiscounts.length > 0 && <>
                  <span className="text-gray-500">· included in the prices below{total ? ` · ${money(total)}/mo per location in this cart` : ''}</span>
                  <button onClick={() => setDiscOpen(open ? null : '__all')} className="text-brand hover:underline">{open ? 'Hide' : 'View all'}</button>
                </>}
              </div>
              {open && (
                <div className="grid gap-1 rounded border border-gray-200 bg-white p-2">
                  <div className="grid grid-cols-[minmax(0,2fr)_minmax(0,1.2fr)_minmax(0,2fr)_minmax(0,1.4fr)_70px] gap-2 border-b border-gray-200 pb-1 font-medium text-gray-500">
                    <span>Quote discount</span><span>Discount</span><span>Applies to</span><span className="text-right">In this cart</span><span />
                  </div>
                  {appliedDiscounts.map((d) => {
                    const per = perOf(d); const isOpen = discOpen === d.id;
                    return (
                      <div key={d.id} className="grid gap-1 border-b border-gray-100 py-1 last:border-0">
                        <div className="grid grid-cols-[minmax(0,2fr)_minmax(0,1.2fr)_minmax(0,2fr)_minmax(0,1.4fr)_70px] items-center gap-2">
                          <span className="truncate font-medium text-gray-900" title={d.name}>{d.name}</span>
                          <span>{d.method === 'percent' ? `${Math.abs(d.value)}% off` : `${money(Math.abs(d.value))} off`} {d.charge === 'recurring' ? 'monthly' : 'one-time'}</span>
                          <span className="truncate" title={d.appliesToAll ? '' : (d.productNames ?? []).join(', ')}>{d.appliesToAll ? 'All eligible lines' : `Only ${(d.productNames ?? []).join(', ')}`}</span>
                          <span className="text-right tabular-nums">{per ? `${money(per)}/mo · ${money(r2(per * n))} total` : 'Not on these lines'}</span>
                          <button onClick={() => setDiscOpen(isOpen ? '__all' : d.id)} className="text-right text-brand hover:underline">{isOpen ? 'Hide' : 'Details'}</button>
                        </div>
                        {isOpen && <DiscountDetails d={d} impact={per ? { perLocation: per, total: r2(per * n), locations: n } : null} />}
                      </div>
                    );
                  })}
                </div>
              )}
            </div>
          );
        })()}
        {showLegend && <div className="grid gap-1.5 border-t border-gray-200 pt-3 text-xs text-gray-600">
          <span className="font-medium text-gray-700">How to read a price</span>
          <span className="flex flex-wrap items-center gap-1.5"><span className="rounded bg-gray-100 px-1.5 py-0.5"><FileText className="mr-0.5 inline size-3" />List price</span>The starting price from the price list.</span>
          <span className="flex flex-wrap items-center gap-1.5"><span className="rounded bg-blue-50 px-1.5 py-0.5 text-blue-900"><Percent className="mr-0.5 inline size-3" />Quote discount</span>Added or removed with Discounts in the quote header. Applies to every eligible line on the quote, or only to the products it names, including lines added later.</span>
          <span className="flex flex-wrap items-center gap-1.5"><span className="rounded border border-gray-300 bg-white px-1.5 py-0.5 text-gray-800"><Tag className="mr-0.5 inline size-3" />Promotion</span>An offer added to a line. Applies only to the lines it is added to.</span>
          <span className="flex flex-wrap items-center gap-1.5"><span className="rounded border border-gray-300 bg-white px-1.5 py-0.5 text-gray-800"><Pencil className="mr-0.5 inline size-3" />Price adjustment</span>A change a sales user makes to one line: lower, raise or override its price. This line only.</span>
        </div>}
      </Card>

      {/* totals and the one main action, across the full width */}
      <div className="flex flex-wrap items-center gap-x-6 gap-y-2 rounded-md border border-gray-200 bg-white px-4 py-3 shadow-sm">
        <span className="flex items-center gap-2"><Receipt className="size-4 text-gray-500" /><span className="font-semibold">{edit ? 'New price for this line' : 'Total for this change'}</span>
          <span className="text-xs text-gray-500">{edit ? (edit.lines === 1 ? 'for this location' : `across all ${edit.lines.toLocaleString()} locations`) : `${(configs[0]?.count ?? 0).toLocaleString()} locations · after discounts and promotions`}</span></span>
        <span className="tabular-nums"><span className="text-xs text-gray-500">Monthly </span><span className="text-lg font-semibold">{money(r2(totals.mrc))}</span></span>
        <span className="tabular-nums"><span className="text-xs text-gray-500">One-time </span><span className="text-lg font-semibold">{money(r2(totals.otc))}</span></span>
        <span className="ml-auto flex flex-wrap items-center gap-2">
          {pendingCount(pendingDisc) > 0 && !discSync && <span className="max-w-xs text-xs text-amber-900">Includes {pendingCount(pendingDisc)} discount change{pendingCount(pendingDisc) === 1 ? '' : 's'}: lines already on the quote are repriced too.</span>}
          {discSync && <span className={'max-w-sm text-xs ' + (discSync.error ? 'text-red-700' : 'text-green-800')}>{discSync.text}</span>}
          {(allApplied || jobs.edit?.status === 'Saved') && onDone && <button onClick={onDone} className={btn.neutral}><Check className="size-4" /> Open the Summary tab</button>}
          {edit ? (
            <>{!editChanged && !jobs.edit && <span className="text-xs text-gray-500">Change a setting, the quantity, a price or a promotion to save.</span>}
            <button disabled={!ready || !!jobs.edit || !editChanged} onClick={saveEdit} title={editChanged ? `Updates this line on the quote for all ${edit.lines.toLocaleString()} locations. Nothing changes on the quote until you save.` : 'Nothing has changed yet'} className={btn.brand + ' py-2'}><Save className="size-4" /> {edit.lines === 1 ? 'Save' : `Save to ${edit.lines.toLocaleString()} locations`}</button></>
          ) : (
            onReview ? <button disabled={!ready || Object.values(jobs).some((j) => !j.error)} onClick={reviewAll} title="Prepares one change for every cart and its locations: you see the totals before and after, then apply it; it can be undone." className={btn.brand + ' py-2'}><Rocket className="size-4" /> {(() => { const n = configs.reduce((t, c) => t + (c.count ?? 0), 0); return `Review and apply${configs.length > 1 ? ` ${configs.length} sets` : ''} to ${n.toLocaleString()} location${n === 1 ? '' : 's'}`; })()}</button> : <button disabled={!ready || Object.keys(jobs).length > 0} onClick={applyAll} title="Adds every root product in this working cart to its locations on the quote. Large selections are added in the background." className={btn.brand + ' py-2'}><Rocket className="size-4" /> Apply to {(configs[0]?.count ?? 0).toLocaleString()} locations</button>
          )}
        </span>
      </div>

      {allApplied && onNext && (
        <div className="flex flex-wrap items-center gap-2 rounded-md border border-green-200 bg-green-50 px-4 py-3 text-sm text-green-900">
          {(() => {
            /* say plainly which locations are left and why, so the next step is obvious */
            const c0 = configs[0]; const done = c0?.count ?? 0; const left = uncovered?.length ?? 0; const all = done + left;
            const out = c0?.target.excludeIds?.length ?? 0;
            const why = [c0?.target.connectionType ? `not on ${c0.target.connectionType} access` : '', c0?.target.city ? `not in ${c0.target.city}` : '', out ? `${out.toLocaleString()} you took out` : ''].filter(Boolean).join('; ');
            return <>
              <Check className="size-4" />
              <span><span className="font-medium">Applied to {done.toLocaleString()}{left ? ` of the ${all.toLocaleString()}` : ''} locations{left ? ' you selected' : ''}.</span>{left ? ` ${left.toLocaleString()} ${left === 1 ? 'is' : 'are'} not included yet${why ? `: ${why}` : ''}.` : ''}</span>
              <span className="ml-auto flex flex-wrap gap-2">
                {left > 0 && <button title={`Opens Find products for exactly these ${left.toLocaleString()} locations, for their own working cart`} onClick={() => onNext(uncovered!)} className={btn.brand}><Plus className="size-4" /> Continue with the {left.toLocaleString()} remaining locations</button>}
                <button title="Back to the Location tab to select other locations" onClick={() => onNext()} className={btn.neutral}><Users className="size-4" /> Choose other locations</button>
              </span>
            </>;
          })()}
        </div>
      )}
      <section className="grid gap-3">
        {keys.map((k) => {
          const c = configs.find((x) => x.id === k); const cart = carts[k] ?? { status: 'Starting', lines: [] };
          const roots = linesOf(k);
          const issueCount = Object.entries(issues).filter(([id]) => roots.some((r) => r.variants[0].lineId === id)).reduce((t, [, n]) => t + n, 0);
          const others = (lineId?: string) => roots.filter((x) => x.variants[0].lineId !== lineId).map((x) => ({ lineId: x.variants[0].lineId ?? '', productId: x.productId, name: x.name })).filter((x) => x.lineId);
          return (
            <div key={k} className="grid gap-2 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
              <div className="flex flex-wrap items-start gap-2">
                {edit ? <History className="mt-0.5 size-4 text-gray-500" /> : <Layers className="mt-0.5 size-4 text-gray-500" />}
                <div className="min-w-0 flex-1">
                  <p className="font-semibold">{edit ? 'Line being edited' : `Products (${roots.length})`}</p>
                  <p className="text-xs text-gray-500">{edit ? `${edit.variants.map((v) => v.member ?? `${v.count} locations`).join(', ')}` : <>Applies to {c ? describeTarget(c.target, ctx) : ''} · {(c?.count ?? 0).toLocaleString()} location{(c?.count ?? 0) === 1 ? '' : 's'}{c?.target.excludeIds?.length ? ` · ${c.target.excludeIds.length} taken out` : ''}</>}</p>
                </div>
                <span className="flex flex-wrap items-center gap-1.5 text-xs">
                  <button onClick={() => setExpandAll((x) => ({ n: x.n + 1, open: false }))} className="text-brand hover:underline">Collapse All</button>
                  <span className="text-gray-300">|</span>
                  <button onClick={() => setExpandAll((x) => ({ n: x.n + 1, open: true }))} className="text-brand hover:underline">Expand All</button>
                  {cart.cartId && <button title="Reload the working cart from the server" onClick={() => reload(k, cart.cartId!)} className={btn.neutral + ' ml-2 px-2 py-0.5 text-xs'}><RefreshCw className="size-3" />Sync Cart</button>}
                  {!edit && c && !jobs[k] && <>
                    <button title="Add more root products for the same locations" disabled={!cart.cartId || cart.status !== 'Ready'} onClick={() => setAdding(k)} className={btn.neutral + ' px-2 py-0.5 text-xs'}><Plus className="size-3" />Add products</button>
                    <button title="See and change the locations this working cart applies to" onClick={() => setViewing(k)} className={btn.neutral + ' px-2 py-0.5 text-xs'}><Users className="size-3" />Locations ({(c.count ?? 0).toLocaleString()})</button>
                  </>}
                  {jobs[k] && <span className={'rounded-full px-2 py-0.5 text-xs ' + (jobs[k].error ? 'bg-red-50 text-red-700' : jobs[k].status.startsWith('Appl') && jobs[k].status !== 'Applied' ? 'bg-blue-50 text-blue-800' : 'bg-green-50 text-green-800')}>{jobs[k].status}</span>}
                </span>
              </div>
              {cart.status !== 'Ready' && cart.status !== 'Error' && <p className="flex items-center gap-2 text-xs text-gray-600"><Loader2 className="size-4 animate-spin" />{cart.status}…</p>}
              {(cart.notes ?? []).map((n, i) => <p key={i} className="flex items-start gap-1 rounded border border-amber-200 bg-amber-50 p-2 text-xs text-amber-900"><AlertTriangle className="mt-0.5 size-4 shrink-0" />{n}</p>)}
              {cart.error && <p className="flex items-start gap-1 text-xs text-red-700"><AlertTriangle className="mt-0.5 size-4 shrink-0" />{cart.error}</p>}
              {issueCount > 0 && <p className="flex items-center gap-2 rounded bg-red-700 px-3 py-2 text-sm text-white"><AlertTriangle className="size-4" />Review {issueCount} item{issueCount === 1 ? '' : 's'} in your cart: they are marked on the lines below.</p>}
              {jobs[k]?.detail && <p className={'text-xs ' + (jobs[k].error ? 'text-red-700' : 'text-gray-600')}>{jobs[k].detail}</p>}
              {cart.cartId && roots.length > 0 && <TreeHeader />}
              {cart.cartId && roots.map((qp) => (
                <RootBlock rootQtyFixed={!!edit} key={qp.variants[0].lineId ?? qp.productId} cartId={cart.cartId!} qp={qp} products={products} promotions={adjustments} otherRoots={others(qp.variants[0].lineId)}
                  template={cart.fromTemplate?.[qp.variants[0].lineId ?? '']} expand={expandAll} deps={{ AdjustPanel, PromotionBands }} locations={edit ? edit.lines : (c?.count ?? undefined)}
                  onChanged={() => { if (k === 'edit') setEditTouched(true); return reload(k, cart.cartId!); }} onIssues={(id, n) => setIssues((x) => (x[id] === n ? x : { ...x, [id]: n }))} onDiscounts={(id, by) => setDiscByRoot((x) => ({ ...x, [id]: by }))} />
              ))}
              {cart.status === 'Ready' && !roots.length && <p className="text-sm text-gray-500">This working cart has no products.</p>}
            </div>
          );
        })}
      </section>
      {adding && (() => { const c = configs.find((x) => x.id === adding); const cart = carts[adding]; return c && cart?.cartId ? (
        <AddProductsDrawer products={products} configName={c.name} onClose={() => setAdding(null)} onAdd={async (p) => { perfAction(`Add product ${p.name}`); await api.addToCart(cart.cartId!, [p.pricebookEntryId!]); await reload(adding, cart.cartId!); }} />
      ) : null; })()}
      {viewing && (() => { const c = configs.find((x) => x.id === viewing); return c ? (
        <LocationsPicker ctx={ctx} scope={scope} target={c.target} onClose={() => setViewing(null)} onDone={(t, n) => { setViewing(null); onTarget?.(c.id, t, n); }} />
      ) : null; })()}
    </div>
  );
}
