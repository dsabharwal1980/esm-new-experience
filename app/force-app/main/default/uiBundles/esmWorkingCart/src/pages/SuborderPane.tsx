import { useEffect, useState } from 'react';
import { ChevronDown, ChevronRight, ExternalLink, Loader2, MapPin, Package, Search, Send } from 'lucide-react';
import { setup, type SubProduct, type SuborderDetail } from '@/api/quoteSetup';
import { Hl, words } from './Filters';

const money = (n?: number | null) => `€${(n ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
const recordUrl = (id: string) => `/lightning/r/Order/${id}/view`;
export const STATUS_STYLE: Record<string, string> = { 'Ready To Submit': 'bg-blue-50 text-blue-800', Submitted: 'bg-indigo-50 text-indigo-800', 'In Progress': 'bg-amber-50 text-amber-900', Complete: 'bg-green-50 text-green-800', Completed: 'bg-green-50 text-green-800', Activated: 'bg-green-50 text-green-800', Draft: 'bg-gray-100 text-gray-700', Cancelled: 'bg-red-50 text-red-800' };

/** One product of the suborder: name, code, quantity and price, every setting as a labelled chip, and its items inside. */
function ProductCard({ p, depth, ws }: { p: SubProduct; depth: number; ws: string[] }) {
  const [open, setOpen] = useState(p.items.length > 0 && p.items.length <= 4);
  return (
    <div className={'grid gap-2 rounded-xl border p-3 ' + (depth ? 'border-gray-100 bg-gray-50/70' : 'border-gray-200 bg-white shadow-sm')}>
      <div className="flex items-start gap-3">
        <span className={'mt-0.5 inline-flex size-8 shrink-0 items-center justify-center rounded-lg ' + (depth ? 'bg-white text-gray-500' : 'bg-blue-50 text-brand')}><Package className="size-4" /></span>
        <div className="min-w-0 flex-1">
          <p className={depth ? 'font-medium text-gray-900' : 'font-semibold text-gray-900'}><Hl text={p.name} words={ws} /></p>
          <p className="text-xs text-gray-500"><Hl text={p.code ?? ''} words={ws} />{p.quantity !== 1 ? ` · qty ${p.quantity}` : ''}{p.action ? ` · ${p.action}` : ''}</p>
        </div>
        <div className="text-right">
          <p className="font-semibold tabular-nums">{money(p.monthly)}<span className="text-xs font-normal text-gray-500"> /mo</span></p>
          {p.oneTime ? <p className="text-xs tabular-nums text-gray-600">{money(p.oneTime)} one-time</p> : null}
        </div>
      </div>
      {p.attributes.length > 0 && (
        <div className="flex flex-wrap gap-1.5 pl-11">
          {p.attributes.map((a) => (
            <span key={a.code} className="inline-flex items-baseline gap-1 rounded-md border border-gray-200 bg-white px-2 py-0.5 text-xs">
              <span className="uppercase tracking-wide text-[10px] text-gray-500">{a.label}</span><b className="font-semibold text-gray-900"><Hl text={a.value} words={ws} /></b>
            </span>
          ))}
        </div>
      )}
      {p.items.length > 0 && (
        <div className="grid gap-2 pl-11">
          <button onClick={() => setOpen(!open)} aria-expanded={open} className="inline-flex w-fit items-center gap-1 text-xs font-medium text-brand hover:underline">{open ? <ChevronDown className="size-3.5" /> : <ChevronRight className="size-3.5" />}{p.items.length} item{p.items.length === 1 ? '' : 's'} in this product</button>
          {open && p.items.map((c) => <ProductCard key={c.id} p={c} depth={depth + 1} ws={ws} />)}
        </div>
      )}
    </div>
  );
}

/** The selected suborder, beside the list: its facts, then each product with all its settings. Nothing to open. */
export default function SuborderPane({ orderId, position, quoteId, onSubmitted }: { orderId: string | null; position?: string; quoteId?: string; onSubmitted?: () => void }) {
  const [d, setD] = useState<SuborderDetail | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [note, setNote] = useState<string | null>(null);
  const submit = async () => {
    if (!d || !quoteId) return;
    setSubmitting(true); setNote(null); setError(null);
    try {
      const r = await setup.submitSuborders(quoteId, [d.id]);
      if (r.submitted) { setNote(`ESM submitted order ${d.number}: ${r.status}.`); onSubmitted?.(); setD(await setup.suborder(d.id)); }
      else setError(r.message ?? `ESM did not submit order ${d.number}.`);
    } catch (e) { setError(String((e as Error).message ?? e)); } finally { setSubmitting(false); }
  };
  const [error, setError] = useState<string | null>(null);
  const [q, setQ] = useState('');
  useEffect(() => { if (!orderId) return; setD(null); setError(null); setNote(null); setup.suborder(orderId).then(setD).catch((e) => setError(String(e.message ?? e))); }, [orderId]);
  if (!orderId) return <aside className="grid place-items-center rounded-xl border border-dashed border-gray-300 p-10 text-sm text-gray-500">Select a suborder to see what it holds.</aside>;
  const ws = words(q);
  const matches = (p: SubProduct): boolean => !ws.length || ws.every((w) => `${p.name} ${p.code ?? ''} ${p.attributes.map((a) => `${a.label} ${a.value}`).join(' ')}`.toLowerCase().includes(w.toLowerCase())) || p.items.some(matches);
  const fact = (label: string, value: React.ReactNode, sub?: React.ReactNode) => (
    <div className="min-w-0"><p className="text-[11px] font-semibold uppercase tracking-wide text-gray-500">{label}</p><div className="mt-0.5 truncate text-sm text-gray-900">{value}</div>{sub && <p className="truncate text-xs text-gray-500">{sub}</p>}</div>
  );
  return (
    <aside aria-label="Suborder" className="grid content-start gap-4 rounded-xl border border-gray-200 bg-gray-50/60 p-4 lg:sticky lg:top-2 lg:max-h-[calc(100vh-1rem)] lg:overflow-auto">
      {error && <p className="rounded border border-red-200 bg-red-50 p-2 text-sm text-red-800">{error}</p>}
      {!d && !error && <p className="flex items-center gap-2 text-sm text-gray-600"><Loader2 className="size-4 animate-spin" />Loading the suborder…</p>}
      {d && (
        <>
          <div className="flex items-start gap-3">
            <span className="inline-flex size-10 items-center justify-center rounded-xl bg-brand text-white"><MapPin className="size-5" /></span>
            <div className="min-w-0 flex-1">
              <p className="text-xs text-gray-500">Suborder {d.number}{position ? ` · ${position}` : ''}{d.primaryOrder ? ` · primary order ${d.primaryOrder}` : ''}</p>
              <h3 className="truncate text-lg font-bold text-gray-900">{d.location ?? 'Suborder'}</h3>
              {d.address && <p className="truncate text-xs text-gray-600">{d.address}</p>}
            </div>
            <div className="grid justify-items-end gap-1.5">
              {d.status === 'Ready To Submit' && quoteId && <button disabled={submitting} onClick={submit} title="Submits this suborder with ESM's own Submit Order" className="inline-flex items-center gap-1.5 rounded-md bg-brand px-3 py-1.5 text-xs font-semibold text-white hover:opacity-90 disabled:opacity-50">{submitting ? <Loader2 className="size-3.5 animate-spin" /> : <Send className="size-3.5" />}{submitting ? 'Submitting…' : 'Submit order'}</button>}
              <a href={recordUrl(d.id)} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1 text-xs font-medium text-brand hover:underline">Open in ESM<ExternalLink className="size-3" /></a>
            </div>
          </div>
          {note && <p className="rounded border border-green-200 bg-green-50 p-2 text-sm text-green-800">{note}</p>}
          <div className="grid grid-cols-2 gap-3 rounded-xl bg-white p-3 shadow-sm sm:grid-cols-4">
            {fact('Order status', <span className={'rounded-full px-2 py-0.5 text-xs font-medium ' + (STATUS_STYLE[d.status] ?? 'bg-gray-100 text-gray-700')}>{d.status}</span>)}
            {fact('Fulfilment', d.fulfilment ?? '–')}
            {fact('Start date', d.startDate ? new Date(d.startDate).toLocaleDateString() : '–')}
            {fact('Order amount', <b className="tabular-nums">{money(d.amount)}</b>, `${money(d.monthly)}/mo · ${money(d.oneTime)} one-time`)}
          </div>
          <div className="flex items-center gap-2">
            <p className="text-sm font-semibold text-gray-900">{d.productCount} product{d.productCount === 1 ? '' : 's'}{d.itemCount > d.productCount ? <span className="font-normal text-gray-500"> · {d.itemCount} lines with their items</span> : null}</p>
            {d.itemCount > 3 && <label className="relative ml-auto w-56"><Search className="absolute left-2 top-2 size-3.5 text-gray-400" />
              <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Find a product or setting" className="w-full rounded border border-gray-300 py-1 pl-7 pr-2 text-xs" /></label>}
          </div>
          <div className="grid gap-2">
            {d.products.filter(matches).map((p) => <ProductCard key={p.id} p={p} depth={0} ws={ws} />)}
            {d.products.length === 0 && <p className="text-sm text-gray-500">This suborder has no products yet.</p>}
          </div>
        </>
      )}
    </aside>
  );
}
