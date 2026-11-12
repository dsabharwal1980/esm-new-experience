import { useEffect, useRef, useState } from 'react';
import { AlertTriangle, ArrowRight, Box, CheckCircle2, ChevronLeft, ChevronRight, Circle, ExternalLink, Layers, Loader2, MapPin, Package, Rocket, Search, X } from 'lucide-react';
import { setup, type OrderCheck, type OrderPreview, type OrdersView, type SubOrder } from '@/api/quoteSetup';
import { btn } from './ui';

const fmt = (n?: number | null) => (n ?? 0).toLocaleString();
const gbp = (n?: number | null) => `£${(n ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
const recordUrl = (id: string) => `/lightning/r/Order/${id}/view`;

/** what each suborder is for, in the words ESM uses: one per location, one per open slot in a group, one for the independent items */
function Breakdown({ pv }: { pv: OrderPreview }) {
  const tile = (Icon: typeof MapPin, n: number, label: string, hint: string) => (
    <div className="rounded-xl border border-gray-200 bg-white p-3">
      <p className="flex items-center gap-1.5 text-xs text-gray-500"><Icon className="size-3.5" />{label}</p>
      <p className="text-2xl font-bold tabular-nums text-gray-900">{fmt(n)}</p>
      <p className="text-[11px] text-gray-500">{hint}</p>
    </div>
  );
  return (
    <div className="grid gap-2 sm:grid-cols-3">
      {tile(MapPin, pv.forLocations, 'For locations', 'one per location, also inside a group')}
      {tile(Circle, pv.openSlots, 'For open slots', 'expected members not added yet')}
      {tile(Box, pv.independent, 'Independent items', 'all of them in one suborder')}
    </div>
  );
}

/**
 * Create Final Orders: a checklist first (nothing hidden: what blocks, what only warns, with a link to fix it), the exact
 * suborders ESM will create, then ESM's own final-order procedure as the user. Progress follows the suborders as ESM creates them.
 */
export function FinalOrdersPanel({ open, onClose, quoteId, quoteName, onFix, onCreated }: {
  open: boolean; onClose: () => void; quoteId: string; quoteName: string; onFix: (fix: OrderCheck['fix']) => void; onCreated: (masterId: string) => void;
}) {
  const [pv, setPv] = useState<OrderPreview | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  useEffect(() => { if (!open) return; setPv(null); setError(null); setBusy(false); setup.orderPreview(quoteId).then(setPv).catch((e) => setError(String(e.message ?? e))); }, [open, quoteId]);
  const create = async () => {
    setBusy(true); setError(null);
    try { const r = await setup.createFinalOrders(quoteId); onCreated(r.masterOrderId); onClose(); }
    catch (e: any) { setError(String(e.message ?? e)); setBusy(false); }
  };
  if (!open) return null;
  const blocking = pv?.checks.filter((c) => !c.ok && c.blocking) ?? [];
  return (
    <div className="fixed inset-x-0 bottom-0 top-9 z-50 flex justify-end bg-black/20" onClick={onClose}>
      <aside role="dialog" aria-label="Create final orders" onClick={(e) => e.stopPropagation()} onKeyDown={(e) => { if (e.key === 'Escape') onClose(); }} className="flex h-full w-full max-w-xl flex-col bg-white shadow-xl">
        <header className="flex items-start gap-3 border-b border-gray-200 p-4">
          <span className="inline-flex size-9 items-center justify-center rounded-lg bg-brand text-white"><Rocket className="size-4" /></span>
          <div className="min-w-0 flex-1"><h2 className="text-base font-bold">Create final orders</h2><p className="truncate text-xs text-gray-500">{quoteName}</p></div>
          <button onClick={onClose} title="Close" className="text-gray-500 hover:text-gray-800"><X className="size-5" /></button>
        </header>
        <div className="grid flex-1 content-start gap-5 overflow-auto p-4 text-sm">
          {!pv && !error && <p className="flex items-center gap-2 text-gray-600"><Loader2 className="size-4 animate-spin" />Checking the quote…</p>}
          {pv && (
            <>
              <section className="grid gap-2">
                <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Ready to order?</p>
                <ul className="grid gap-1.5">
                  {pv.checks.map((c) => (
                    <li key={c.key} className={'flex items-start gap-2 rounded-lg border p-2.5 ' + (c.ok ? 'border-gray-200' : c.blocking ? 'border-red-200 bg-red-50' : 'border-amber-200 bg-amber-50')}>
                      {c.ok ? <CheckCircle2 className="mt-0.5 size-4 shrink-0 text-green-600" /> : <AlertTriangle className={'mt-0.5 size-4 shrink-0 ' + (c.blocking ? 'text-red-600' : 'text-amber-600')} />}
                      <span className="flex-1">{c.text}{!c.ok && !c.blocking && <span className="block text-[11px] text-gray-600">You can still order; this is worth a look first.</span>}</span>
                      {!c.ok && <button onClick={() => { onFix(c.fix); onClose(); }} className="inline-flex shrink-0 items-center gap-0.5 text-xs font-medium text-brand hover:underline">{c.fix === 'orders' ? 'See orders' : 'Fix'}<ArrowRight className="size-3" /></button>}
                    </li>
                  ))}
                </ul>
              </section>
              <section className="grid gap-2">
                <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">What ESM will create</p>
                <div className="rounded-xl bg-gray-50 p-3">
                  <p className="flex items-center gap-2 font-semibold"><Package className="size-4 text-brand" />1 primary order <span className="text-gray-400">→</span> {fmt(pv.suborders)} suborder{pv.suborders === 1 ? '' : 's'}</p>
                  <p className="mt-0.5 text-xs text-gray-500">Each suborder is fulfilled on its own, so one late site never holds up the rest.</p>
                </div>
                <Breakdown pv={pv} />
                {pv.openSlotGroups.length > 0 && (
                  <p className="text-xs text-gray-600">Open slots: {pv.openSlotGroups.map((g) => `${g.group} ${fmt(g.locations)} of ${fmt(g.expected)} (${fmt(g.openSlots)} open)`).join(' · ')}. Add the missing locations first, or order now and they are fulfilled when known.</p>
                )}
              </section>
            </>
          )}
          {error && <p className="flex items-start gap-1.5 rounded border border-red-200 bg-red-50 p-2 text-xs text-red-800"><AlertTriangle className="mt-0.5 size-3.5 shrink-0" />{error}</p>}
        </div>
        <footer className="flex items-center gap-2 border-t border-gray-200 p-4">
          <span className="flex-1 text-xs text-gray-500">{!pv ? '' : blocking.length ? `${blocking.length} thing${blocking.length === 1 ? '' : 's'} to sort out first.` : 'Runs ESM’s standard final-order procedure, as you.'}</span>
          <button onClick={onClose} className={btn.neutral}>Cancel</button>
          <button disabled={!pv?.ready || busy} onClick={create} className={btn.brand + ' px-4'}>{busy ? <Loader2 className="size-4 animate-spin" /> : <Rocket className="size-4" />}Create {pv ? fmt(pv.suborders + 1) : ''} orders</button>
        </footer>
      </aside>
    </div>
  );
}

const STATUS_STYLE: Record<string, string> = { 'Ready To Submit': 'bg-blue-50 text-blue-800', Submitted: 'bg-indigo-50 text-indigo-800', 'In Progress': 'bg-amber-50 text-amber-900', Completed: 'bg-green-50 text-green-800', Activated: 'bg-green-50 text-green-800', Draft: 'bg-gray-100 text-gray-700', Cancelled: 'bg-red-50 text-red-800' };
const KIND_LABEL: Record<SubOrder['kind'], string> = { location: 'Location', openSlot: 'Open slot', independent: 'Independent items' };

/**
 * The Orders tab: the primary order, then every suborder by quote group and location, with status counts. While ESM is still
 * creating suborders the tab shows the progress and refreshes itself.
 */
export default function OrdersTab({ quoteId, groups, onOpenFinal, onFix, refreshKey }: {
  quoteId: string; groups: { id?: string; key: string; count: number }[]; onOpenFinal: () => void; onFix: (fix: OrderCheck['fix']) => void; refreshKey?: number;
}) {
  const [v, setV] = useState<OrdersView | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState('');
  const [groupId, setGroupId] = useState('');
  const [status, setStatus] = useState('');
  const [tick, setTick] = useState(0);
  const started = useRef(Date.now());
  useEffect(() => { started.current = Date.now(); }, [refreshKey]);
  useEffect(() => {
    const t = setTimeout(() => { setup.orders(quoteId, { page, search: search.trim(), groupId, status }).then((r) => { setV(r); setError(null); }).catch((e) => setError(String(e.message ?? e))); }, search ? 250 : 0);
    return () => clearTimeout(t);
  }, [quoteId, page, search, groupId, status, tick, refreshKey]);
  /* ESM creates the suborders in the background: follow them for up to five minutes */
  const creating = !!v?.master && (v.all ?? 0) < (v.expected ?? 0) && Date.now() - started.current < 5 * 60e3;
  useEffect(() => { if (!creating) return; const t = setTimeout(() => setTick((n) => n + 1), 4000); return () => clearTimeout(t); }, [creating, v]);

  if (error) return <section className="rounded-md border border-red-200 bg-red-50 p-4 text-sm text-red-800">{error}</section>;
  if (!v) return <section className="flex items-center gap-2 rounded-md border border-gray-200 bg-white p-6 text-sm text-gray-600"><Loader2 className="size-4 animate-spin" />Loading orders…</section>;

  if (!v.master) {
    const pv = v.preview;
    return (
      <section className="grid gap-5 rounded-md border border-gray-200 bg-white p-6 shadow-sm">
        <div className="flex flex-wrap items-center gap-4">
          <span className="inline-flex size-12 items-center justify-center rounded-2xl bg-brand text-white"><Package className="size-6" /></span>
          <div className="min-w-0 flex-1">
            <h3 className="text-lg font-bold">No orders yet</h3>
            <p className="text-sm text-gray-600">{pv ? (pv.ready ? `Ready: ordering now creates 1 primary order and ${fmt(pv.suborders)} suborders.` : 'A few things to sort out before ordering.') : ''}</p>
          </div>
          <button disabled={!pv} onClick={onOpenFinal} className={btn.brand + ' px-4'}><Rocket className="size-4" />Create final orders</button>
        </div>
        {pv && <Breakdown pv={pv} />}
        {pv && pv.checks.filter((c) => !c.ok).map((c) => (
          <p key={c.key} className={'flex items-center gap-2 rounded-lg border p-2.5 text-sm ' + (c.blocking ? 'border-red-200 bg-red-50' : 'border-amber-200 bg-amber-50')}>
            <AlertTriangle className={'size-4 ' + (c.blocking ? 'text-red-600' : 'text-amber-600')} /><span className="flex-1">{c.text}</span>
            <button onClick={() => onFix(c.fix)} className="text-xs font-medium text-brand hover:underline">Fix</button>
          </p>
        ))}
      </section>
    );
  }

  const pct = v.expected ? Math.min(100, Math.round(((v.all ?? 0) / v.expected) * 100)) : 100;
  const pages = Math.max(1, Math.ceil(v.total / (v.pageSize ?? 50)));
  /* rows grouped by quote group, in the order they come */
  const sections: { name: string; rows: SubOrder[] }[] = [];
  for (const r of v.suborders) {
    const name = r.kind === 'location' ? (r.group ?? 'Not in a quote group') : r.kind === 'openSlot' ? 'Open slots' : 'Independent items';
    let s = sections.find((x) => x.name === name); if (!s) sections.push((s = { name, rows: [] })); s.rows.push(r);
  }
  return (
    <section className="grid gap-4 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
      {/* the primary order */}
      <div className="flex flex-wrap items-center gap-4 rounded-xl border border-gray-200 bg-gradient-to-r from-blue-50 to-white p-4">
        <span className="inline-flex size-11 items-center justify-center rounded-xl bg-brand text-white"><Package className="size-5" /></span>
        <div className="min-w-0 flex-1">
          <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Primary order</p>
          <p className="flex flex-wrap items-center gap-2 text-lg font-bold">{v.master.number}
            <span className={'rounded-full px-2 py-0.5 text-xs font-medium ' + (STATUS_STYLE[v.master.status] ?? 'bg-gray-100 text-gray-700')}>{v.master.status}</span>
            <a href={recordUrl(v.master.id)} target="_blank" rel="noreferrer" className="inline-flex items-center gap-0.5 text-xs font-medium text-brand hover:underline">Open in ESM<ExternalLink className="size-3" /></a></p>
          <p className="text-xs text-gray-500">Created {new Date(v.master.created).toLocaleString()}</p>
        </div>
        <div className="grid grid-cols-3 gap-4 text-right">
          <div><p className="text-xs text-gray-500">Suborders</p><p className="text-xl font-bold tabular-nums">{fmt(v.all)}{creating ? <span className="text-sm font-normal text-gray-500"> of {fmt(v.expected)}</span> : ''}</p></div>
          <div><p className="text-xs text-gray-500">Monthly</p><p className="text-xl font-bold tabular-nums">{gbp(v.monthly)}</p></div>
          <div><p className="text-xs text-gray-500">One-time</p><p className="text-xl font-bold tabular-nums">{gbp(v.oneTime)}</p></div>
        </div>
      </div>
      {creating && (
        <div className="grid gap-1">
          <p className="flex items-center gap-2 text-sm text-gray-700"><Loader2 className="size-4 animate-spin text-brand" />ESM is creating the suborders: {fmt(v.all)} of {fmt(v.expected)}</p>
          <div className="h-2 overflow-hidden rounded-full bg-gray-100"><div className="h-full rounded-full bg-brand transition-all" style={{ width: `${pct}%` }} /></div>
        </div>
      )}

      {/* counts that filter */}
      <div className="flex flex-wrap items-center gap-2 text-xs">
        <Layers className="size-4 text-gray-400" />
        {(['location', 'openSlot', 'independent'] as const).filter((k) => v.byKind?.[k]).map((k) => <span key={k} className="rounded-full bg-gray-100 px-2 py-1 text-gray-700">{KIND_LABEL[k]}: <b className="tabular-nums">{fmt(v.byKind?.[k])}</b></span>)}
        <span className="mx-1 h-4 w-px bg-gray-200" />
        {Object.entries(v.byStatus ?? {}).map(([s, n]) => (
          <button key={s} onClick={() => { setPage(1); setStatus(status === s ? '' : s); }} className={'rounded-full px-2 py-1 ' + (status === s ? 'ring-2 ring-brand ' : '') + (STATUS_STYLE[s] ?? 'bg-gray-100 text-gray-700')}>{s}: <b className="tabular-nums">{fmt(n)}</b></button>
        ))}
        <div className="ml-auto flex items-center gap-2">
          <select value={groupId} onChange={(e) => { setPage(1); setGroupId(e.target.value); }} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm">
            <option value="">All quote groups</option>{groups.filter((g) => g.id).map((g) => <option key={g.id} value={g.id}>{g.key}</option>)}
          </select>
          <label className="relative"><Search className="absolute left-2 top-2 size-4 text-gray-400" /><input value={search} onChange={(e) => { setPage(1); setSearch(e.target.value); }} placeholder="Search location, order, postcode" className="w-64 rounded border border-gray-300 py-1.5 pl-8 pr-2 text-sm" /></label>
        </div>
      </div>

      {/* suborders by quote group */}
      <div className="overflow-auto rounded border border-gray-200">
        <table className="w-full text-left text-sm">
          <thead className="bg-gray-50 text-xs font-semibold text-gray-700"><tr><th className="p-2">Suborder</th><th className="p-2">For</th><th className="p-2">Town / postcode</th><th className="p-2">Status</th><th className="p-2 text-right">Items</th><th className="p-2 text-right">Monthly</th><th className="p-2 text-right">One-time</th></tr></thead>
          <tbody>
            {v.suborders.length === 0 && <tr><td colSpan={7} className="p-3 text-gray-500">{creating ? 'The first suborders appear here in a moment.' : 'No suborders match.'}</td></tr>}
            {sections.map((s) => [
              <tr key={'h' + s.name} className="border-t border-gray-200 bg-gray-50/60"><td colSpan={7} className="px-2 py-1.5 text-xs font-semibold text-gray-600">{s.name} · {fmt(s.rows.length)}{v.total > v.suborders.length ? ' on this page' : ''}</td></tr>,
              ...s.rows.map((r) => (
                <tr key={r.id} className="border-t border-gray-100">
                  <td className="p-2"><a href={recordUrl(r.id)} target="_blank" rel="noreferrer" className="font-medium text-brand hover:underline">{r.number}</a></td>
                  <td className="p-2"><span className="flex items-center gap-1.5">{r.kind === 'location' ? <MapPin className="size-3.5 text-gray-400" /> : r.kind === 'openSlot' ? <Circle className="size-3.5 text-gray-400" /> : <Box className="size-3.5 text-gray-400" />}{r.label}</span></td>
                  <td className="p-2 text-gray-600">{[r.city, r.postcode].filter(Boolean).join(' · ')}</td>
                  <td className="p-2"><span className={'rounded-full px-2 py-0.5 text-xs font-medium ' + (STATUS_STYLE[r.status] ?? 'bg-gray-100 text-gray-700')}>{r.status}</span>{r.fulfilment && <span className="block text-[11px] text-gray-500">{r.fulfilment}</span>}</td>
                  <td className="p-2 text-right tabular-nums">{fmt(r.lines)}</td>
                  <td className="p-2 text-right tabular-nums">{gbp(r.monthly)}</td>
                  <td className="p-2 text-right tabular-nums">{gbp(r.oneTime)}</td>
                </tr>
              )),
            ])}
          </tbody>
        </table>
      </div>
      <div className="flex items-center justify-between text-xs text-gray-600">
        <span>{fmt(v.total)} suborder{v.total === 1 ? '' : 's'}{v.total !== v.all ? ` (filtered from ${fmt(v.all)})` : ''}</span>
        <span className="flex items-center gap-2">
          <button disabled={page <= 1} onClick={() => setPage(page - 1)} className="rounded border border-gray-300 p-1 disabled:opacity-40"><ChevronLeft className="size-4" /></button>
          Page {page} of {pages}
          <button disabled={page >= pages} onClick={() => setPage(page + 1)} className="rounded border border-gray-300 p-1 disabled:opacity-40"><ChevronRight className="size-4" /></button>
        </span>
      </div>
    </section>
  );
}
