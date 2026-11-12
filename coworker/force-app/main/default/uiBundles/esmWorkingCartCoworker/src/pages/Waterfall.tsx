import { useState } from 'react';
import { ArrowRight, FileText, Link2, Pencil, Tag, Percent, Calculator, Settings2 } from 'lucide-react';
import type { Product, QuoteAdjustment, TrailStep } from '@/api/esmCart';

/** rounds to cents, half-cents away from zero (as the price shown in each step), so totals and steps agree */
export const r2 = (n: number) => Math.sign(n) * Math.round(Math.abs(n) * 100 + 1e-7) / 100;
export const money = (n: number) => (n < 0 ? '−' : '') + Math.abs(n).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 });
export const netOf = (s: TrailStep[]) => (s.length ? (s[s.length - 1].running ?? r2(s.reduce((t, x) => t + x.amount, 0))) : 0);

/** Recompute the running price after every step. */
export function withRunning(steps: TrailStep[]): TrailStep[] {
  let run = 0;
  return steps.map((s) => { run = r2(run + s.amount); return { ...s, running: run }; });
}

const KIND_ICON = { list: FileText, promotion: Tag, discount: Percent, adjustment: Pencil, rule: Settings2 } as const;
/**
 * Price vocabulary used everywhere in the experience:
 *  - Quote discount: added or removed with Discounts in the quote header (Price Changes); applies to every eligible line, or only to the products it names, including lines added later.
 *  - Promotion: an offer added to a line; applies only to the lines it is added to.
 *  - Price adjustment: a change a sales user makes to one line (lower, raise or override); never called a discount.
 *  - Pricing rule: a price-list rule applied automatically by pricing.
 */
/* the quote's discounts, so a discount step can say what it covers (all eligible lines, or only the products it names) */
let DISCOUNTS: { name: string; appliesToAll: boolean; productNames?: string[]; approvalStatus?: string }[] = [];
export const registerDiscounts = (list: { name: string; appliesToAll: boolean; productNames?: string[]; approvalStatus?: string }[]) => { DISCOUNTS = list; };
/* a quote discount that is not approved yet says so wherever its step is shown */
export const approvalNote = (label: string) => { const st = DISCOUNTS.find((d) => label.includes(d.name))?.approvalStatus; return st === 'Pending' ? ' · awaiting approval' : st === 'Rejected' ? ' · rejected' : ''; };
const discountOf = (label: string) => DISCOUNTS.find((d) => label.includes(d.name));
const discountScope = (label: string) => { const d = discountOf(label); return d && !d.appliesToAll ? `Only ${(d.productNames ?? []).join(', ') || 'the products it names'}` : 'All eligible lines on the quote'; };
const KIND_NAME = { list: 'List', promotion: 'Promotion', discount: 'Quote discount', adjustment: 'Price adjustment', rule: 'Pricing rule' } as const;
export const SCOPE = {
  list: { label: 'Price list', cls: 'bg-gray-100 text-gray-700' },
  rule: { label: 'Price list rule', cls: 'bg-gray-100 text-gray-700' },
  discount: { label: 'All eligible lines on the quote', cls: 'bg-blue-50 text-blue-900' },
  promotion: { label: 'This line (promotion added to it)', cls: 'border border-gray-300 bg-white text-gray-800' },
  adjustment: { label: 'This line only · by sales user', cls: 'border border-gray-300 bg-white text-gray-800' },
} as const;
const SOURCE = {
  list: { label: 'Price list', cls: 'bg-gray-100 text-gray-700' },
  quote: { label: 'Enterprise Quote', cls: 'bg-blue-50 text-blue-900' },
  cart: { label: 'Price adjustment', cls: 'border border-gray-300 bg-white text-gray-800' },
} as const;

/** One-line waterfall: 72.95 → Promotion −10.94 → 62.01 → Quote discount −6.20 → 55.81 → Price adjustment −0.81 → 55.00 */
export function WaterfallStrip({ steps, estimate }: { steps: TrailStep[]; estimate?: boolean }) {
  if (!steps.length) return null;
  return (
    <div className="flex flex-wrap items-center gap-x-1.5 gap-y-1 text-xs tabular-nums">
      {steps.map((s, i) => {
        const Icon = KIND_ICON[s.kind];
        return (
          <span key={i} className="inline-flex items-center gap-1.5">
            {i > 0 && (
              <>
                <ArrowRight className="size-3 text-gray-400" />
                <span className={'inline-flex items-center gap-0.5 rounded px-1 ' + SOURCE[s.source].cls}><Icon className="size-3" />{KIND_NAME[s.kind]} {money(s.amount)}</span>
                <ArrowRight className="size-3 text-gray-400" />
              </>
            )}
            <span className={i === steps.length - 1 ? 'font-semibold' : i === 0 ? 'text-gray-600' : ''}>{money(s.running ?? 0)}</span>
          </span>
        );
      })}
      {estimate && <span className="ml-1 inline-flex items-center gap-0.5 rounded bg-amber-100 px-1 text-amber-800"><Calculator className="size-3" />Estimate</span>}
    </div>
  );
}

/** Full waterfall table: every step, why it applied, the change and the price after the step. */
export function WaterfallTable({ steps, title, estimate, where = 'on the Enterprise Quote', onRemove, busy, empty }: { steps: TrailStep[]; title: string; estimate?: boolean; where?: string; onRemove?: (s: TrailStep) => void; busy?: boolean; empty?: string }) {
  /* each charge type in its own bordered box (Monthly, One-time), shown side by side */
  if (!steps.length) return empty ? <div className="grid content-start gap-1.5 rounded-md border border-gray-300 bg-white p-3"><p className="text-xs font-semibold text-gray-700">{title}</p><p className="text-xs text-gray-500">{empty}</p></div> : null;
  return (
    <div className="grid content-start gap-1.5 rounded-md border border-gray-300 bg-white p-3">
      <p className="text-xs text-gray-500"><span className="font-semibold text-gray-700">{title}</span>{estimate ? ' · estimated from the quote\'s promotions and discounts' : ` · as priced ${where}`}</p>
      <table className="w-full text-left text-xs tabular-nums">
        <thead className="text-gray-500"><tr><th className="py-1 font-normal">Step</th><th className="py-1 font-normal">Applies to</th><th className="py-1 text-right font-normal">Change</th><th className="py-1 text-right font-normal">Price after step</th></tr></thead>
        <tbody>
          {steps.map((s, i) => {
            const Icon = KIND_ICON[s.kind];
            return (
              <tr key={i} className="border-t border-gray-200 align-top">
                <td className="py-1.5 pr-2"><span className="flex items-center gap-1 font-medium"><Icon className="size-3" />{s.label}
                  {s.kind === 'discount' && <button onClick={() => window.dispatchEvent(new Event('esm:discounts'))} title="Add or remove quote discounts" className="ml-1 font-normal text-brand hover:underline">Change</button>}
                  {onRemove && (s.kind === 'promotion' || (s.kind === 'adjustment' && s.adjustmentId)) && <button disabled={busy} onClick={() => onRemove(s)} className="ml-1 font-normal text-brand hover:underline disabled:opacity-50">Remove</button>}
                  </span><span className="text-gray-500">{s.how}{s.kind === 'discount' ? (discountOf(s.label) && !discountOf(s.label)!.appliesToAll ? ' · applies only to the products it names, including ones added later' : ' · also applies to lines added later') + approvalNote(s.label) : ''}</span></td>
                <td className="py-1.5 pr-2">{(() => { const by = SCOPE[s.kind] ?? SCOPE.list;
                  return <span className={'rounded px-1.5 py-0.5 ' + by.cls}>{s.kind === 'discount' ? <Link2 className="mr-0.5 inline size-3" /> : null}{s.kind === 'discount' ? discountScope(s.label) : by.label}</span>; })()}</td>
                <td className="py-1.5 text-right">{i === 0 ? '' : money(s.amount)}</td>
                <td className={'py-1.5 text-right ' + (i === steps.length - 1 ? 'font-semibold' : '')}>{money(s.running ?? 0)}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

/**
 * Price impact of a line, by source: how much quote discounts, promotions and price adjustments change it (per location).
 * Read from the line's own pricing log, so it is the same whether the line is new, opened from the Summary tab, or on the quote.
 */
export function PriceImpact({ monthly, oneTime, locations }: { monthly: TrailStep[]; oneTime: TrailStep[]; locations?: number }) {
  const rows = (['discount', 'promotion', 'adjustment', 'rule'] as const).map((k) => {
    const m = r2(monthly.filter((s) => s.kind === k).reduce((t, s) => t + s.amount, 0));
    const o = r2(oneTime.filter((s) => s.kind === k).reduce((t, s) => t + s.amount, 0));
    const names = Array.from(new Set([...monthly, ...oneTime].filter((s) => s.kind === k).map((s) => s.label.replace(/^(Promotion|Quote discount|Pricing rule) · /, ''))));
    return { k, m, o, names };
  }).filter((r) => r.m || r.o);
  if (!rows.length) return null;
  const Icon = (k: keyof typeof KIND_ICON) => KIND_ICON[k];
  return (
    <div className="grid gap-1 rounded border border-gray-200 bg-white p-2 text-xs">
      <p className="font-medium text-gray-700">Price impact on this line{locations && locations > 1 ? <span className="font-normal text-gray-500"> · per location, and across {locations.toLocaleString()} locations</span> : <span className="font-normal text-gray-500"> · per location</span>}</p>
      {rows.map((r) => { const I = Icon(r.k); return (
        <div key={r.k} className="flex flex-wrap items-baseline gap-x-2">
          <span className={'inline-flex items-center gap-1 rounded px-1.5 py-0.5 ' + SCOPE[r.k].cls}><I className="size-3" />{KIND_NAME[r.k]}</span>
          <span className="text-gray-600">{r.k === 'adjustment' ? 'by sales user' : r.names.join(', ')}</span>
          <span className="ml-auto tabular-nums">{r.m ? <>{money(r.m)}/mo</> : null}{r.m && r.o ? ' · ' : ''}{r.o ? <>{money(r.o)} one-time</> : null}
            {locations && locations > 1 && r.m ? <span className="text-gray-500"> ({money(r2(r.m * locations))}/mo in total)</span> : null}</span>
        </div>
      ); })}
    </div>
  );
}

/** Does a quote-level promotion/discount apply to this product? (all items, explicit product, or family[:technology]) */
function appliesTo(a: QuoteAdjustment, p: Product) {
  if (a.appliesToAll) return true;
  if (a.productIds.includes(p.id)) return true;
  const fam = p.family ?? '';
  const tech = p.attributes?.['Technology type'];
  return (a.families ?? []).some((f) => f === fam || (tech && f === `${fam}:${Array.isArray(tech) ? tech[0] : tech}`));
}

/**
 * ESTIMATED waterfall for a NEW working-cart line: list price, then the quote's promotions, then its discounts,
 * each on the running price (the order pricing applies them), then any manual adjustment made in this cart.
 */
export function estimateTrail(p: Product, charge: 'recurring' | 'oneTime', adjustments: QuoteAdjustment[], priceList: string, manual = 0): TrailStep[] {
  const list = (charge === 'recurring' ? p.recurring : p.oneTime) ?? 0;
  if (!list) return [];
  const steps: TrailStep[] = [{ source: 'list', kind: 'list', label: 'List price', how: `Price list ${priceList}`, amount: list }];
  let run = list;
  (['promotion', 'discount'] as const).forEach((kind) => adjustments
    .filter((a) => a.kind === kind && a.charge === charge && appliesTo(a, p))
    .forEach((a) => {
      const delta = a.method === 'percent' ? r2((run * a.value) / 100) : a.value;
      steps.push({ source: 'quote', kind, label: `${kind === 'promotion' ? 'Promotion' : 'Quote discount'} · ${a.name}`, how: a.method === 'percent' ? `${Math.abs(a.value)}% of ${money(run)}` : 'Fixed amount', amount: delta });
      run = r2(run + delta);
    }));
  if (manual) steps.push({ source: 'cart', kind: 'adjustment', label: 'Price adjustment', how: 'Entered in this working cart', amount: manual });
  return withRunning(steps);
}

/**
 * A price with its waterfall on hover (or keyboard focus): list price, then each quote discount, promotion and manual
 * adjustment with its amount and where it came from, then the net. For an offer with items, the items are added at the end.
 */
export function PriceHover({ amount, steps, title, items, align = 'right', strong }: {
  amount: number; steps: TrailStep[]; title: string; items?: { label: string; amount: number; count: number }; align?: 'left' | 'right'; strong?: boolean;
}) {
  const [pos, setPos] = useState<{ top: number; left: number } | null>(null);
  const open = !!pos;
  /* the pop-up floats above the page (the table scrolls sideways and would cut it off), next to the price */
  const show = (el: HTMLElement) => {
    const r = el.getBoundingClientRect(); const w = 384;
    const left = Math.max(8, Math.min(window.innerWidth - w - 8, align === 'right' ? r.right - w : r.left));
    const below = window.innerHeight - r.bottom > 260;
    setPos({ top: below ? r.bottom + 4 : Math.max(8, r.top - 4 - 260), left });
  };
  const setOpen = (v: boolean) => { if (!v) setPos(null); };
  const hasDetail = steps.length > 0 || !!items;
  if (!hasDetail) return <span className={strong ? 'font-semibold' : ''}>{money(amount)}</span>;
  const own = steps.length ? (steps[steps.length - 1].running ?? amount) : 0;
  return (
    <span className="relative inline-block" onMouseEnter={(e) => show(e.currentTarget)} onMouseLeave={() => setOpen(false)}>
      <button type="button" onFocus={(e) => show(e.currentTarget)} onBlur={() => setOpen(false)} aria-label={`${title}: ${money(amount)}, show how this price was reached`}
        className={'cursor-help border-b border-dotted border-gray-400 tabular-nums hover:border-brand hover:text-brand ' + (strong ? 'font-semibold' : '')}>{money(amount)}</button>
      {open && (
        <div role="tooltip" style={{ top: pos!.top, left: pos!.left }} className="pointer-events-none fixed z-50 w-96 rounded-md border border-gray-200 bg-white p-3 text-left text-xs font-normal text-gray-800 shadow-xl">
          <p className="mb-1.5 font-semibold text-gray-700">{title}</p>
          <table className="w-full tabular-nums">
            <tbody>
              {steps.map((s, i) => {
                const Icon = KIND_ICON[s.kind]; const by = SCOPE[s.kind] ?? SCOPE.list;
                return (
                  <tr key={i} className="border-t border-gray-100 align-top first:border-t-0">
                    <td className="py-1 pr-2"><span className="flex items-center gap-1 font-medium"><Icon className="size-3 shrink-0" />{s.label}</span>
                      <span className="text-gray-500">{s.how}{s.kind === 'discount' && approvalNote(s.label) ? <b className="font-medium text-amber-800">{approvalNote(s.label)}</b> : null}</span> <span className={'ml-0.5 whitespace-nowrap rounded px-1 py-px text-[10px] ' + by.cls}>{s.kind === 'discount' ? discountScope(s.label) : by.label}</span></td>
                    <td className="whitespace-nowrap py-1 pr-2 text-right text-gray-600">{i === 0 ? '' : money(s.amount)}</td>
                    <td className={'whitespace-nowrap py-1 text-right ' + (i === steps.length - 1 && !items ? 'font-semibold' : '')}>{money(s.running ?? 0)}</td>
                  </tr>
                );
              })}
              {items && <>
                <tr className="border-t border-gray-200 align-top"><td className="py-1 pr-2"><span className="font-medium">{items.label}</span><span className="block text-gray-500">{items.count} item{items.count === 1 ? '' : 's'} inside this offer, each with its own price steps (expand the line to see them)</span></td>
                  <td className="whitespace-nowrap py-1 pr-2 text-right text-gray-600">+{money(items.amount)}</td><td className="whitespace-nowrap py-1 text-right">{money(r2(own + items.amount))}</td></tr>
                <tr className="border-t border-gray-300"><td className="py-1 font-semibold">Offer total</td><td /><td className="py-1 text-right font-semibold">{money(amount)}</td></tr>
              </>}
            </tbody>
          </table>
          <p className="mt-1.5 text-[11px] text-gray-500">Per location, as priced on the Enterprise Quote.</p>
        </div>
      )}
    </span>
  );
}
