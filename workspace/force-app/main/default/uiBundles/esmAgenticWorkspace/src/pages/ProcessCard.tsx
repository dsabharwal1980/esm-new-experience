import { useEffect, useState } from 'react';
import { Activity, ChevronDown, ChevronRight, Download, Loader2 } from 'lucide-react';
import type { ProcessOverview } from '@/api/harness';
import { harness } from '@/api/harness';

/** Saves text as a file in the browser. */
export function saveFile(fileName: string, mime: string, content: string) {
  const url = URL.createObjectURL(new Blob([content], { type: mime }));
  const a = document.createElement('a'); a.href = url; a.download = fileName; document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}

/** The event log for Apromore, as XES or CSV. */
export function DownloadLog({ quoteId }: { quoteId?: string }) {
  const [busy, setBusy] = useState<string | null>(null);
  const get = async (f: 'xes' | 'csv') => {
    setBusy(f);
    try { const r = await harness.eventLog(f, quoteId); saveFile(r.fileName, r.mime, r.content); } finally { setBusy(null); }
  };
  return (
    <span className="inline-flex flex-wrap items-center gap-2 text-xs">
      <button className="inline-flex items-center gap-1 rounded border border-gray-300 bg-white px-2 py-1 font-medium text-brand hover:border-brand" disabled={!!busy} onClick={() => get('xes')}>
        {busy === 'xes' ? <Loader2 className="size-3.5 animate-spin" /> : <Download className="size-3.5" />}Download for Apromore (XES)</button>
      <button className="text-brand hover:underline" disabled={!!busy} onClick={() => get('csv')}>{busy === 'csv' ? 'Preparing…' : 'or CSV'}</button>
    </span>
  );
}

/**
 * How the person's quotes move from start to order, from the quote-to-order event log: a few figures, the main routes, quotes that
 * went off the usual route, the slowest steps, changes prepared by agents compared with the person's, and the log for Apromore.
 */
export default function ProcessCard({ onOpenQuote }: { onOpenQuote: (quoteId: string) => void }) {
  const [open, setOpen] = useState(false);
  const [p, setP] = useState<ProcessOverview | null>(null);
  const [error, setError] = useState('');
  useEffect(() => { if (open && !p) harness.process().then(setP).catch((e) => setError(String(e.message ?? e))); }, [open]);
  const stat = (label: string, value?: string | number | null) => value === undefined || value === null ? null : (
    <div className="rounded-lg bg-gray-50 px-3 py-2"><p className="text-[11px] text-gray-500">{label}</p><p className="font-semibold tabular-nums text-gray-900">{value}</p></div>);
  return (
    <section className="grid gap-3 rounded-xl border border-gray-200 bg-white p-4 shadow-sm" aria-label="How your quotes are moving">
      <button className="flex items-center justify-between gap-2 text-left" onClick={() => setOpen(!open)}>
        <span className="flex items-center gap-2 font-semibold"><Activity className="size-4 text-brand" />How your quotes are moving</span>
        <span className="flex items-center gap-1 text-xs text-gray-500">From the quote-to-order log{open ? <ChevronDown className="size-4" /> : <ChevronRight className="size-4" />}</span>
      </button>
      {open && !p && !error && <p className="flex items-center gap-2 text-sm text-gray-500"><Loader2 className="size-4 animate-spin" />Reading the log…</p>}
      {error && <p className="text-sm text-red-700">{error}</p>}
      {open && p && (<>
        <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
          {stat('Quotes', p.quotes)}{stat('Reached orders', p.ordered)}{stat('Median time to orders', p.medianToOrder)}{stat('Off the usual route', p.offPath)}
        </div>
        {p.routes.length > 0 && <div className="grid gap-1"><p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Main routes</p>
          {p.routes.slice(0, 3).map((r) => <p key={r.name} className="flex justify-between gap-3 text-sm"><span className="min-w-0">{r.name}</span><span className="shrink-0 tabular-nums text-gray-600">{r.value}</span></p>)}</div>}
        {p.offPathQuotes.length > 0 && <div className="grid gap-1"><p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Off the usual route</p>
          {p.offPathQuotes.slice(0, 4).map((r) => <button key={r.quoteId} className="text-left text-sm hover:underline" onClick={() => onOpenQuote(r.quoteId)}><span className="font-medium">{r.name}</span> <span className="text-gray-600">· {r.detail}</span></button>)}</div>}
        {p.slowest.length > 0 && <div className="grid gap-1"><p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Slowest steps (prepared to applied)</p>
          {p.slowest.slice(0, 3).map((r) => <p key={r.name} className="flex justify-between gap-3 text-sm"><span>{r.name}</span><span className="shrink-0 tabular-nums text-gray-600">{r.value}</span></p>)}</div>}
        <div className="grid gap-1"><p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Who prepares the changes</p>
          {p.autonomy.rows.map((r) => <p key={r.name} className="text-sm"><span className="font-medium">{r.name}</span> <span className="text-gray-600">· {r.detail}</span></p>)}
          <p className="text-sm text-gray-700">{p.autonomy.whatIf}</p></div>
        <div className="flex flex-wrap items-center justify-between gap-2 border-t border-gray-100 pt-2">
          <p className="text-xs text-gray-500">{p.note}</p>
          <DownloadLog />
        </div>
      </>)}
    </section>
  );
}
