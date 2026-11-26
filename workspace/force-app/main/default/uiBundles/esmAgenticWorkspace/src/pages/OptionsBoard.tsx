import { useEffect, useState } from 'react';
import { Loader2, Sparkles, X } from 'lucide-react';
import { btn } from './ui';
import type { Answer, OptionSet } from '@/api/harness';
import { harness, WORKING } from '@/api/harness';

/**
 * Options side by side, as in the Revenue IDE: each one an ordinary prepared change, priced by ESM. The assistant's pick is the fullest
 * option under the budget (when one is given), else the cheapest. Choosing one applies it and discards the others.
 */
export default function OptionsBoard({ quoteId, group, onDone, onClose }: { quoteId: string; group: string; onDone: (chosen?: Answer) => void; onClose: () => void }) {
  const [set, setSet] = useState<OptionSet | null>(null);
  const [budget, setBudget] = useState('');
  const [busy, setBusy] = useState(''); const [error, setError] = useState('');
  const load = () => harness.optionSet(group, budget ? Number(budget) : undefined).then(setSet).catch((e) => setError(String(e.message ?? e)));
  useEffect(() => { load(); }, [group]);
  useEffect(() => {
    if (!set || set.ready) return;
    const t = setTimeout(load, 3000);
    return () => clearTimeout(t);
  }, [set]);
  const choose = async (runId: string) => {
    setBusy(runId); setError('');
    try { const a = await harness.chooseOption(quoteId, group, runId); onDone(a as Answer); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(''); }
  };
  const pick = set?.options.find((o) => o.runId === set.pick);
  return (
    <section className="grid gap-3 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div><p className="font-semibold">{set?.options.length ?? ''} ways to do it</p><p className="text-xs text-gray-500">Each one built and priced by ESM. Choosing one keeps it ready for you to review and apply; the others are discarded.</p></div>
        <div className="flex items-center gap-2 text-xs">
          <label className="flex items-center gap-1.5 text-gray-600">Budget a month
            <input value={budget} onChange={(e) => setBudget(e.target.value.replace(/[^0-9.]/g, ''))} onBlur={load} className="w-24 rounded border border-gray-300 px-2 py-1" placeholder="optional" /></label>
          <button aria-label="Close the options" onClick={onClose} className="text-gray-400 hover:text-gray-700"><X className="size-4" /></button>
        </div>
      </div>
      <div className="grid gap-3 md:grid-cols-3">
        {(set?.options ?? []).map((o, i) => {
          const isPick = set?.pick === o.runId; const working = WORKING.has(o.status);
          return (
            <div key={o.runId} className={`grid content-start gap-2 rounded-xl border p-3 ${isPick ? 'border-brand ring-2 ring-blue-100' : 'border-gray-200'}`}>
              <div className="flex items-center justify-between"><span className="rounded-full bg-gray-100 px-2 py-0.5 text-xs font-semibold">Option {i + 1}</span>
                {isPick && <span className="inline-flex items-center gap-1 text-xs font-semibold text-brand"><Sparkles className="size-3.5" />Assistant's pick</span>}</div>
              <p className="font-semibold">{o.label}</p>
              <p className="text-xs text-gray-600">{o.card.title}</p>
              {working ? <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />ESM is pricing it…</p> : (
                <>
                  {o.card.hasComparison ? <p className="text-xl font-semibold tabular-nums">{o.card.afterRecurring}</p> : o.card.stats?.[0] && <p className="text-xl font-semibold tabular-nums">{o.card.stats[0].value}</p>}
                  {o.card.hasDelta && <p className={`text-xs ${o.card.deltaVariant === 'success' ? 'text-green-700' : 'text-amber-800'}`}>{o.card.deltaLabel}</p>}
                  <ul className="grid gap-1 text-xs text-gray-700">{(o.card.items ?? []).slice(0, 3).map((it, j) => <li key={j}>· {it.title}</li>)}</ul>
                  {o.status === 'Question' && <p className="text-xs text-amber-800">Needs an answer first: open it from Waiting for you.</p>}
                </>
              )}
              <button className={isPick ? btn.brand : btn.neutral} disabled={!!busy || o.status !== 'Previewed'} onClick={() => choose(o.runId)}>{busy === o.runId ? 'Choosing…' : 'Choose this'}</button>
            </div>
          );
        })}
      </div>
      {set?.ready && pick && <p className="rounded-lg bg-blue-50 px-3 py-2 text-sm"><span className="font-semibold">Assistant's pick is Option {set.options.indexOf(pick) + 1}: {pick.label}.</span> {set.pickWhy}</p>}
      {error && <p className="rounded border border-red-200 bg-red-50 p-2 text-red-800">{error}</p>}
    </section>
  );
}
