import { useState } from 'react';
import { AlertTriangle, CheckCircle2, ChevronDown, ChevronRight, Circle } from 'lucide-react';
import type { Answer, PriceStep, QuoteView as QView } from '@/api/harness';
import { btn } from './ui';

export type Persona = 'full' | 'simple' | 'pricing' | 'overview';
const PERSONAS: { key: Persona; label: string; who: string }[] = [
  { key: 'full', label: 'Full', who: 'Everything on the quote (configurator)' },
  { key: 'simple', label: 'Simple', who: 'Products left, settings right' },
  { key: 'pricing', label: 'Pricing', who: 'Price build, discounts and approvals (deal desk)' },
  { key: 'overview', label: 'Overview', who: 'The big picture (account executive)' },
];

/** The view switch on the quote: the same quote, shown for the person looking at it. */
export function ViewSwitch({ value, onChange }: { value: Persona; onChange: (p: Persona) => void }) {
  return (
    <div className="flex flex-wrap items-center gap-2 text-xs">
      <span className="text-gray-500">View</span>
      <div role="tablist" aria-label="Quote view" className="inline-flex rounded-md border border-gray-300 bg-white p-0.5">
        {PERSONAS.map((p) => (
          <button key={p.key} role="tab" aria-selected={value === p.key} title={p.who} onClick={() => onChange(p.key)}
            className={`rounded px-2.5 py-1 font-medium ${value === p.key ? 'bg-brand text-white' : 'text-gray-700 hover:bg-gray-50'}`}>{p.label}</button>
        ))}
      </div>
      <span className="text-gray-500">{PERSONAS.find((p) => p.key === value)?.who}</span>
    </div>
  );
}

const Stat = ({ label, value, detail }: { label: string; value: string; detail?: string }) => (
  <div className="grid gap-0.5 rounded-lg border border-gray-200 bg-white px-3 py-2"><span className="text-xs text-gray-500">{label}</span><span className={`${value.length > 11 ? 'text-base' : 'text-lg'} break-all font-bold tabular-nums`}>{value}</span>{detail && <span className="text-[11px] text-gray-500">{detail}</span>}</div>
);

/**
 * Pricing (the deal desk): what the quote costs and why. Totals, each offer with its price build per site and in total, the discounts
 * with their approvals, and the changes waiting with their price effect. Read only; the changes are made in the Full view or by asking.
 */
export function PricingView({ view, money, onManageDiscounts, onOpenFull }: { view: QView; money: (n?: number) => string; onManageDiscounts: () => void; onOpenFull: () => void }) {
  const [open, setOpen] = useState<string | null>(null);
  const monthly = view.totals.monthly ?? 0, oneTime = view.totals.oneTime ?? 0;
  const waiting = view.waiting.filter((a) => ['Previewed', 'Question'].includes(a.result?.status ?? ''));
  return (
    <section className="grid gap-4" aria-label="Pricing view">
      <div className="grid gap-2 sm:grid-cols-4">
        <Stat label="Monthly" value={money(monthly)} />
        <Stat label="One-time" value={money(oneTime)} />
        <Stat label="12 months" value={money(monthly * 12 + oneTime)} detail="monthly × 12 + one-time" />
        <Stat label="Discounts" value={String(view.discounts.length)} detail={`${view.discounts.filter((d) => /pend|submit/i.test(d.status ?? '')).length} awaiting approval`} />
      </div>

      <div className="grid gap-2">
        <h2 className="text-base font-bold">Offers and how each price is built</h2>
        <div className="overflow-x-auto rounded-lg border border-gray-200 bg-white">
          <table className="w-full min-w-[34rem] text-left text-sm">
            <thead className="bg-gray-50 text-xs text-gray-600"><tr><th className="px-3 py-2">Offer</th><th className="px-3 py-2">Where</th><th className="px-3 py-2 text-right">Sites</th><th className="px-3 py-2 text-right">Each a month</th><th className="px-3 py-2 text-right">Monthly</th><th className="px-3 py-2 text-right">One-time</th></tr></thead>
            <tbody>
              {view.lines.map((r) => {
                const steps = (r.monthlySteps ?? []) as PriceStep[];
                const isOpen = open === r.lineId;
                return [
                  <tr key={r.lineId} className="cursor-pointer border-t border-gray-100 hover:bg-gray-50" onClick={() => setOpen(isOpen ? null : r.lineId)}>
                    <td className="px-3 py-1.5 font-medium"><span className="inline-flex items-center gap-1">{isOpen ? <ChevronDown className="size-3.5" /> : <ChevronRight className="size-3.5" />}{r.offer}</span></td>
                    <td className="px-3 py-1.5 text-gray-600">{r.appliesTo || 'On the quote'}</td>
                    <td className="px-3 py-1.5 text-right tabular-nums">{r.sites ?? 1}</td>
                    <td className="px-3 py-1.5 text-right tabular-nums">{money(r.monthlyEach ?? (r.sites ? Number(r.monthly ?? 0) / r.sites : r.monthly))}</td>
                    <td className="px-3 py-1.5 text-right font-medium tabular-nums">{money(r.monthly)}</td>
                    <td className="px-3 py-1.5 text-right tabular-nums">{money(r.oneTime)}</td>
                  </tr>,
                  isOpen && (
                    <tr key={r.lineId + 'b'} className="bg-gray-50/60"><td colSpan={6} className="px-6 py-2">
                      {steps.length === 0 ? <p className="text-xs text-gray-500">ESM gives no price steps for this line.</p> : (
                        <div className="grid max-w-md gap-0.5 text-xs">
                          {steps.map((st, k) => <p key={k} className="flex justify-between gap-3"><span className="text-gray-700">{st.label}{st.how && st.kind !== 'list' ? <span className="text-gray-400"> · {st.how}</span> : null}</span><span className={`tabular-nums ${Number(st.amount) < 0 ? 'text-green-800' : ''}`}>{money(st.amount)}</span></p>)}
                          <p className="flex justify-between gap-3 border-t border-gray-200 pt-0.5 font-medium"><span>Per site a month</span><span className="tabular-nums">{money(steps[steps.length - 1].running ?? r.monthlyEach)}</span></p>
                        </div>
                      )}
                    </td></tr>
                  ),
                ];
              })}
              <tr className="border-t border-gray-200 bg-gray-50 font-semibold"><td className="px-3 py-1.5" colSpan={4}>Quote total</td><td className="px-3 py-1.5 text-right tabular-nums">{money(monthly)}</td><td className="px-3 py-1.5 text-right tabular-nums">{money(oneTime)}</td></tr>
            </tbody>
          </table>
        </div>
      </div>

      <div className="grid gap-2">
        <div className="flex items-center justify-between"><h2 className="text-base font-bold">Discounts and approvals</h2><button className="text-xs text-brand hover:underline" onClick={onManageDiscounts}>Manage discounts</button></div>
        {view.discounts.length === 0 ? <p className="text-sm text-gray-600">No discounts on this quote.</p> : (
          <ul className="divide-y divide-gray-100 rounded-lg border border-gray-200 bg-white text-sm">
            {view.discounts.map((d) => (
              <li key={d.id} className="flex flex-wrap items-baseline justify-between gap-2 px-3 py-2">
                <span className="font-medium">{d.name}</span>
                <span className="text-xs text-gray-600">{[d.amount, d.appliesTo, d.status, d.approver ? `approver ${d.approver}` : ''].filter(Boolean).join(' · ')}</span>
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="grid gap-2">
        <h2 className="text-base font-bold">Changes waiting, and their price effect</h2>
        {waiting.length === 0 ? <p className="text-sm text-gray-600">Nothing waiting.</p> : (
          <ul className="divide-y divide-gray-100 rounded-lg border border-gray-200 bg-white text-sm">
            {waiting.map((a: Answer) => (
              <li key={a.result?.runId} className="flex flex-wrap items-baseline justify-between gap-2 px-3 py-2">
                <span className="font-medium">{a.card?.title}</span>
                <span className="text-xs tabular-nums text-gray-700">{a.card?.hasComparison ? `${a.card.nowRecurring} → ${a.card.afterRecurring}${a.card.hasDelta ? ` (${a.card.deltaLabel})` : ''}` : a.result?.status === 'Question' ? 'Needs an answer' : ''}</span>
              </li>
            ))}
          </ul>
        )}
        <button className={btn.neutral + ' justify-self-start'} onClick={onOpenFull}>Review them in the Full view</button>
      </div>
    </section>
  );
}

/** Overview (the account executive): where the deal stands at a glance. Totals, the path to order, what needs attention, sites and offers in brief. */
export function OverviewView({ view, money, attention, onOpenFull, onAsk }: { view: QView; money: (n?: number) => string; attention: { key: string; title: string; ask?: string }[]; onOpenFull: () => void; onAsk: (q: string) => void }) {
  const steps = view.path?.steps ?? [];
  const byOffer = new Map<string, { sites: number; monthly: number }>();
  view.lines.forEach((r) => { const x = byOffer.get(r.offer) ?? { sites: 0, monthly: 0 }; x.sites += r.sites ?? 1; x.monthly += Number(r.monthly ?? 0); byOffer.set(r.offer, x); });
  return (
    <section className="grid gap-4" aria-label="Overview view">
      <div className="grid gap-2 sm:grid-cols-4">
        <Stat label="Monthly" value={money(view.totals.monthly)} />
        <Stat label="One-time" value={money(view.totals.oneTime)} />
        <Stat label="Sites" value={String(view.totals.sites ?? 0)} detail={(view.groups ?? []).length ? `${(view.groups ?? []).length} groups` : undefined} />
        <Stat label="Offers" value={String(byOffer.size)} detail={`${view.lines.length} lines`} />
      </div>

      <div className="grid gap-2 rounded-lg border border-gray-200 bg-white p-3">
        <div className="flex items-center justify-between"><h2 className="text-base font-bold">Path to order</h2><span className="text-sm font-semibold text-brand">{view.path?.left ? `${view.path.left} step${view.path.left === 1 ? '' : 's'} to order` : view.stage === 'ordered' ? 'Ordered' : 'Ready'}</span></div>
        <ol className="grid gap-1.5 sm:grid-cols-5">
          {steps.map((s) => (
            <li key={s.label} className="grid gap-0.5 text-sm">
              <span className="flex items-center gap-1 font-medium">{s.state === 'done' ? <CheckCircle2 className="size-4 text-green-700" /> : s.state === 'current' ? <Circle className="size-4 text-amber-600" /> : <Circle className="size-4 text-gray-300" />}{s.label}</span>
              <span className="text-xs text-gray-600">{s.detail}</span>
            </li>
          ))}
        </ol>
      </div>

      <div className="grid gap-2">
        <h2 className="text-base font-bold">Needs attention</h2>
        {attention.length === 0 ? <p className="text-sm text-gray-600">Nothing needs attention.</p> : (
          <ul className="grid gap-1.5">
            {attention.map((a) => (
              <li key={a.key} className="flex flex-wrap items-center justify-between gap-2 rounded-md border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-900">
                <span className="flex items-center gap-1.5"><AlertTriangle className="size-4" />{a.title}</span>
                {a.ask && <button className="text-xs font-medium text-brand hover:underline" onClick={() => onAsk(a.ask!)}>Look into it</button>}
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="grid gap-4 md:grid-cols-2">
        <div className="grid content-start gap-2">
          <h2 className="text-base font-bold">Offers</h2>
          <ul className="divide-y divide-gray-100 rounded-lg border border-gray-200 bg-white text-sm">
            {[...byOffer.entries()].map(([o, x]) => <li key={o} className="flex justify-between gap-2 px-3 py-2"><span><span className="font-medium">{o}</span> <span className="text-xs text-gray-500">{x.sites} site{x.sites === 1 ? '' : 's'}</span></span><span className="tabular-nums">{money(x.monthly)}</span></li>)}
            {byOffer.size === 0 && <li className="px-3 py-2 text-gray-600">No offers yet.</li>}
          </ul>
        </div>
        <div className="grid content-start gap-2">
          <h2 className="text-base font-bold">Sites by group</h2>
          <ul className="divide-y divide-gray-100 rounded-lg border border-gray-200 bg-white text-sm">
            {(view.groups ?? []).map((g) => <li key={g.id} className="flex justify-between gap-2 px-3 py-2"><span>{g.name}</span><span className="tabular-nums">{g.sites ?? 0}</span></li>)}
            {(view.groups ?? []).length === 0 && <li className="px-3 py-2 text-gray-600">{view.totals.sites ? `${view.totals.sites} sites, not in groups` : 'No sites: offers are on the quote itself'}</li>}
          </ul>
        </div>
      </div>
      <button className={btn.neutral + ' justify-self-start'} onClick={onOpenFull}>Open the Full view</button>
    </section>
  );
}
