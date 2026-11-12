import { useMemo, useState } from 'react';
import { ArrowRight, FileText, MapPin, Plus, Search, Sparkles } from 'lucide-react';
import type { QuoteSummary } from '@/api/esmCart';
import { btn } from './ui';

/**
 * What the app shows when it is opened without a quote (App Launcher): start an Enterprise Quote, or open a recent one.
 * The Account and Opportunity pages stay as they are in ESM; a link can open this page filled in (c__account, c__opportunity).
 */
export default function StartPage({ quotes, loading, onOpen, onCreate, coworker, pendingFile }: {
  quotes: QuoteSummary[]; loading: boolean; onOpen: (id: string) => void; onCreate: () => void;
  /** the coworker app: open the coworker (when closed); the file attached to it, carried to the new quote */
  coworker?: () => void; pendingFile?: string;
}) {
  const [q, setQ] = useState('');
  const shown = useMemo(() => {
    const w = q.trim().toLowerCase();
    return (w ? quotes.filter((x) => `${x.name} ${x.accountName}`.toLowerCase().includes(w)) : quotes).slice(0, 30);
  }, [q, quotes]);
  return (
    <main className="mx-auto grid w-full max-w-5xl gap-6 p-6">
      <section className="flex flex-wrap items-center gap-5 rounded-2xl border border-gray-200 bg-white p-6 shadow-sm">
        <span className="inline-flex size-12 items-center justify-center rounded-2xl bg-brand text-white"><FileText className="size-6" /></span>
        <div className="min-w-0 flex-1">
          <h1 className="text-xl font-bold">ESM New Experience</h1>
          <p className="text-sm text-gray-600">Create an Enterprise Quote for a customer, on an open or a new opportunity. It opens ready for its sites.</p>
        </div>
        <div className="flex flex-wrap gap-2">
          {coworker && <button onClick={coworker} className={btn.neutral + ' px-4 py-2'}><Sparkles className="size-4" />Ask the coworker</button>}
          <button onClick={onCreate} className={btn.brand + ' px-4 py-2'}><Plus className="size-4" />Create Enterprise Quote</button>
        </div>
        {pendingFile && <p className="w-full rounded-lg bg-blue-50 px-3 py-2 text-xs text-gray-700"><Sparkles className="mr-1 inline size-3.5 text-brand" />{pendingFile}: its sites go onto the new quote as a plan card as soon as you create it.</p>}
      </section>

      <section className="grid gap-3 rounded-2xl border border-gray-200 bg-white p-5 shadow-sm">
        <div className="flex flex-wrap items-center gap-3">
          <h2 className="text-base font-bold">Recent Enterprise Quotes</h2>
          <label className="relative ml-auto w-72"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
            <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search quote or customer" className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" /></label>
        </div>
        {loading ? <p className="text-gray-500">Loading quotes…</p> : shown.length === 0 ? <p className="text-gray-500">No quotes match.</p> : (
          <ul className="grid gap-1">
            {shown.map((x) => (
              <li key={x.id}>
                <button onClick={() => onOpen(x.id)} className="flex w-full items-center gap-3 rounded-lg border border-gray-200 px-3 py-2 text-left hover:border-brand hover:bg-blue-50/40">
                  <FileText className="size-4 text-gray-400" />
                  <span className="min-w-0 flex-1"><span className="block truncate font-medium">{x.name}</span><span className="text-xs text-gray-500">{x.accountName} · {x.status}</span></span>
                  <span className="inline-flex items-center gap-1 text-xs text-gray-600"><MapPin className="size-3.5" />{x.members.toLocaleString()}</span>
                  <ArrowRight className="size-4 text-brand" />
                </button>
              </li>
            ))}
          </ul>
        )}
      </section>
    </main>
  );
}
