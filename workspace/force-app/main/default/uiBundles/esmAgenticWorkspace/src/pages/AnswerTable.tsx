import { useState } from 'react';
import { ArrowRight, CheckCircle2, Plus } from 'lucide-react';
import { btn } from './ui';

/** A worked-out answer from ESM (price an offer, what if, compare offers): its rows, facts and the next step. */
export type AnswerData = {
  title?: string; layout?: 'compare'; offers?: string[]; differences?: number;
  rows?: Record<string, unknown>[]; facts?: string[];
  next?: { label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> } | null;
  adds?: { offer: string; label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> }[] | null;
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
                <td key={o} className="px-3 py-2">{a && <button className={btn.neutral + ' inline-flex items-center gap-1 px-2 py-1 text-xs'} disabled={busy} onClick={() => onNext({ label: a.label, ask: a.ask, capability: a.capability, inputs: a.inputs })}><Plus className="size-3.5" />{a.label}</button>}</td>); })}</tr></tfoot>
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
      {facts.length > 0 && <ul className="grid gap-0.5 text-xs text-gray-600">{facts.map((f, i) => <li key={i}>{f}</li>)}</ul>}
      {data.next && onNext && (
        <button className={btn.brand + ' inline-flex items-center gap-1 justify-self-start'} disabled={busy} onClick={() => onNext(data.next!)}>{data.next.label}<ArrowRight className="size-3.5" /></button>
      )}
    </div>
  );
}
