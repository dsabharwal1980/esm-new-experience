import { useState } from 'react';
import { ArrowRight, CheckCircle2, Plus } from 'lucide-react';
import { btn } from './ui';

/** A worked-out answer from ESM (price an offer, what if, compare offers): its rows, facts and the next step. */
export type AnswerData = {
  title?: string; layout?: 'compare' | 'proposal'; offers?: string[]; differences?: number;
  by?: string; groupings?: Record<string, Record<string, unknown>[]>; totalMonthly?: number; totalOneTime?: number; customer?: string; quote?: string;
  rows?: Record<string, unknown>[]; facts?: string[];
  /** the other settings it was priced with */
  settingsUsed?: { label: string; value: string }[];
  next?: { label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> } | null;
  adds?: { offer: string; label: string; ask?: string; capability?: string; inputs?: Record<string, unknown>;
    /** a second way, said smaller ("or add to sites") */
    alt?: { label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> } }[] | null;
};
export const isAnswerData = (d: unknown): d is AnswerData => !!d && typeof d === 'object' && Array.isArray((d as AnswerData).rows) && Array.isArray((d as AnswerData).facts);

const eur = (v: unknown) => (v === null || v === undefined || v === '' ? '—' : typeof v === 'number' ? new Intl.NumberFormat('en-IE', { style: 'currency', currency: 'EUR' }).format(v) : String(v));

/**
 * The answer as a table. Compare offers is laid out as the compare screen sellers know (a column per offer, sections, the differences
 * marked, "Show differences only", Add to this quote under each offer); price and what-if answers are one row per option.
 */
export default function AnswerTable({ data, compact, busy, onNext }: {
  data: AnswerData; compact?: boolean; busy?: boolean;
  /** the next step: a question for the assistant (ask), or a change to prepare (capability and inputs) */
  onNext?: (n: { label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> }) => void;
}) {
  const [diffOnly, setDiffOnly] = useState(false);
  const rows = data.rows ?? [];
  const facts = (data.facts ?? []).filter(Boolean);

  if (data.layout === 'proposal') return <Proposal data={data} />;

  if (data.layout === 'compare') {
    const offers = data.offers ?? [];
    const shown = rows.filter((r) => !diffOnly || r.differs === true);
    let section = '';
    return (
      <div className="grid gap-2">
        <label className="flex items-center gap-2 text-xs text-gray-700">
          <input type="checkbox" checked={diffOnly} onChange={(e) => setDiffOnly(e.target.checked)} />Show differences only{typeof data.differences === 'number' ? ` (${data.differences})` : ''}
        </label>
        <div className="overflow-x-auto rounded-lg border border-gray-200">
          <table className="w-full min-w-[28rem] text-left text-sm">
            <thead className="bg-gray-50 text-xs text-gray-600">
              <tr><th className="w-1/4 px-3 py-2 font-semibold" />{offers.map((o) => <th key={o} className="px-3 py-2 font-semibold text-gray-900">{o}</th>)}</tr>
            </thead>
            <tbody>
              {shown.map((r, i) => {
                const s = String(r.section ?? '');
                const head = s && s !== section ? (section = s) : null;
                return [
                  head && <tr key={'h' + i} className="bg-gray-50/70"><td colSpan={offers.length + 1} className="px-3 pt-2.5 pb-1 text-[11px] font-semibold uppercase tracking-wide text-gray-500">{head}</td></tr>,
                  <tr key={i} className={`border-t border-gray-100 ${r.differs === true ? 'bg-amber-50/60' : ''}`}>
                    <td className="px-3 py-1.5 font-medium text-gray-700">{String(r.option)}</td>
                    {offers.map((_, k) => { const v = String(r['offer' + (k + 1)] ?? '—'); return (
                      <td key={k} className={`px-3 py-1.5 break-words ${compact && s === 'Details' ? 'text-xs' : ''} ${v === 'Included' ? 'text-green-800' : ''}`}>
                        {v === 'Included' ? <span className="inline-flex items-center gap-1"><CheckCircle2 className="size-3.5" />Included</span> : v}
                      </td>); })}
                  </tr>,
                ];
              })}
              {shown.length === 0 && <tr><td colSpan={offers.length + 1} className="px-3 py-3 text-gray-500">No differences.</td></tr>}
            </tbody>
            {data.adds && onNext && (
              <tfoot><tr className="border-t border-gray-200"><td />{offers.map((o) => { const a = data.adds!.find((x) => x.offer === o); return (
                <td key={o} className="px-3 py-2">{a && <span className="inline-grid justify-items-start gap-1">
                  <button className={btn.neutral + ' inline-flex items-center gap-1 px-2 py-1 text-xs'} disabled={busy} onClick={() => onNext({ label: a.label, ask: a.ask, capability: a.capability, inputs: a.inputs })}><Plus className="size-3.5" />{a.label}</button>
                  {a.alt && <button className="text-[11px] text-brand hover:underline" disabled={busy} onClick={() => onNext({ label: a.alt!.label, ask: a.alt!.ask, capability: a.alt!.capability, inputs: a.alt!.inputs })}>{a.alt.label}</button>}
                </span>}</td>); })}</tr></tfoot>
            )}
          </table>
        </div>
        {facts.length > 0 && <ul className="grid gap-0.5 text-xs text-gray-600">{facts.map((f, i) => <li key={i}>{f}</li>)}</ul>}
      </div>
    );
  }

  // price an offer, what if: one row per option
  const hasContract = rows.some((r) => r.contractValue !== null && r.contractValue !== undefined);
  return (
    <div className="grid gap-2">
      {rows.length > 0 && (
        <div className="overflow-x-auto rounded-lg border border-gray-200">
          <table className="w-full text-left text-sm">
            <thead className="bg-gray-50 text-xs text-gray-600">
              <tr><th className="px-3 py-2 font-semibold">Option</th><th className="px-3 py-2 text-right font-semibold">Monthly</th><th className="px-3 py-2 text-right font-semibold">One-time</th>{hasContract && <th className="px-3 py-2 text-right font-semibold">Contract value</th>}</tr>
            </thead>
            <tbody>
              {rows.map((r, i) => (
                <tr key={i} className="border-t border-gray-100">
                  <td className="px-3 py-1.5 font-medium text-gray-800">{String(r.option ?? '')}</td>
                  {r.note ? <td colSpan={hasContract ? 3 : 2} className="px-3 py-1.5 text-gray-500">{String(r.note)}</td> : <>
                    <td className="px-3 py-1.5 text-right tabular-nums">{eur(r.monthly)}</td>
                    <td className="px-3 py-1.5 text-right tabular-nums">{eur(r.oneTime)}</td>
                    {hasContract && <td className="px-3 py-1.5 text-right tabular-nums">{eur(r.contractValue)}</td>}
                  </>}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {(data.settingsUsed ?? []).length > 0 && (
        <div className="grid gap-1">
          <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Priced with</p>
          <div className="flex flex-wrap gap-1.5">{(data.settingsUsed ?? []).map((x) => <span key={x.label} className="rounded-full border border-gray-200 bg-gray-50 px-2 py-0.5 text-xs text-gray-700"><span className="text-gray-500">{x.label}</span> {x.value}</span>)}</div>
        </div>
      )}
      {facts.length > 0 && <ul className="grid gap-0.5 text-xs text-gray-600">{facts.map((f, i) => <li key={i}>{f}</li>)}</ul>}
      {data.next && onNext && (
        <button className={btn.brand + ' inline-flex items-center gap-1 justify-self-start'} disabled={busy} onClick={() => onNext(data.next!)}>{data.next.label}<ArrowRight className="size-3.5" /></button>
      )}
    </div>
  );
}

const BY: { key: string; label: string; col: string }[] = [
  { key: 'solution', label: 'By solution', col: 'Solution' }, { key: 'group', label: 'By site group', col: 'Site group' },
  { key: 'town', label: 'By town', col: 'Town' }, { key: 'access', label: 'By access', col: 'Access' },
];
/** The proposal: the quote's pricing grouped by solution, site group, town or access, with the totals, ready to download as CSV. */
function Proposal({ data }: { data: AnswerData }) {
  const [by, setBy] = useState(data.by ?? 'solution');
  const rows = data.groupings?.[by] ?? data.rows ?? [];
  const col = BY.find((b) => b.key === by)?.col ?? 'Group';
  const sites = rows.reduce((n, r) => n + Number(r.sites ?? 0), 0);
  const csv = () => {
    const q = (v: unknown) => `"${String(v ?? '').replace(/"/g, '""')}"`;
    const lines = [[col, 'Sites', 'Offers', 'Monthly', 'One-time'].map(q).join(','), ...rows.map((r) => [r.option, r.sites, r.offers, Number(r.monthly ?? 0).toFixed(2), Number(r.oneTime ?? 0).toFixed(2)].map(q).join(',')),
      ['Total', '', '', Number(data.totalMonthly ?? 0).toFixed(2), Number(data.totalOneTime ?? 0).toFixed(2)].map(q).join(',')];
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([lines.join('\n')], { type: 'text/csv' }));
    a.download = `Proposal - ${data.quote ?? 'quote'} - ${col}.csv`; a.click();
  };
  return (
    <div className="grid gap-2">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div role="tablist" aria-label="Group the proposal" className="inline-flex rounded-md border border-gray-300 bg-white p-0.5 text-xs">
          {BY.map((b) => <button key={b.key} role="tab" aria-selected={by === b.key} onClick={() => setBy(b.key)} className={`rounded px-2.5 py-1 font-medium ${by === b.key ? 'bg-brand text-white' : 'text-gray-700 hover:bg-gray-50'}`}>{b.label}</button>)}
        </div>
        <button className={btn.neutral + ' px-2 py-1 text-xs'} onClick={csv}>Download CSV</button>
      </div>
      {data.customer && <p className="text-xs text-gray-600">For {data.customer} · {data.quote}</p>}
      <div className="overflow-x-auto rounded-lg border border-gray-200">
        <table className="w-full min-w-[30rem] text-left text-sm">
          <thead className="bg-gray-50 text-xs text-gray-600"><tr><th className="px-3 py-2">{col}</th><th className="px-3 py-2 text-right">Sites</th><th className="px-3 py-2">Offers</th><th className="px-3 py-2 text-right">Monthly</th><th className="px-3 py-2 text-right">One-time</th></tr></thead>
          <tbody>
            {rows.map((r, i) => (
              <tr key={i} className="border-t border-gray-100">
                <td className="px-3 py-1.5 font-medium">{String(r.option ?? '')}</td>
                <td className="px-3 py-1.5 text-right tabular-nums">{String(r.sites ?? '')}</td>
                <td className="px-3 py-1.5 text-xs text-gray-600">{String(r.offers ?? '')}</td>
                <td className="px-3 py-1.5 text-right tabular-nums">{eur(r.monthly)}</td>
                <td className="px-3 py-1.5 text-right tabular-nums">{eur(r.oneTime)}</td>
              </tr>
            ))}
            <tr className="border-t border-gray-200 bg-gray-50 font-semibold"><td className="px-3 py-1.5">Total</td><td className="px-3 py-1.5 text-right tabular-nums">{by === 'solution' ? '' : sites}</td><td /><td className="px-3 py-1.5 text-right tabular-nums">{eur(data.totalMonthly)}</td><td className="px-3 py-1.5 text-right tabular-nums">{eur(data.totalOneTime)}</td></tr>
          </tbody>
        </table>
      </div>
      <ul className="grid gap-0.5 text-xs text-gray-600">{(data.facts ?? []).filter(Boolean).map((f, i) => <li key={i}>{f}</li>)}</ul>
    </div>
  );
}
