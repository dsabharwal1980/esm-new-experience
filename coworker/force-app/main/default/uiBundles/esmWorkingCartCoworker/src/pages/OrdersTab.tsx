import { useEffect, useRef, useState } from 'react';
import { AlertTriangle, ArrowRight, Box, CheckCircle2, ChevronLeft, ChevronRight, Circle, Download, ExternalLink, Filter, Loader2, MapPin, Package, Rocket, Search, Send, X } from 'lucide-react';
import { setup, type OrderCheck, type OrderFilters, type OrderPreview, type OrdersView, type SubOrder } from '@/api/quoteSetup';
import { FilterChips, MultiSelect, SortSelect, Hl, words, downloadCsv } from './Filters';
import SuborderPane from './SuborderPane';
import { btn } from './ui';

const fmt = (n?: number | null) => (n ?? 0).toLocaleString();
const gbp = (n?: number | null) => `€${(n ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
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
      {tile(MapPin, pv.forLocations, 'For locations', 'one per location')}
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
 * The Orders tab: the primary order, then every suborder (one per location, open slot or the independent items), with status counts. While ESM is still
 * creating suborders the tab shows the progress and refreshes itself.
 */
export default function OrdersTab({ quoteId, onOpenFinal, onFix, refreshKey }: {
  quoteId: string; onOpenFinal: () => void; onFix: (fix: OrderCheck['fix']) => void; refreshKey?: number;
}) {
  const [v, setV] = useState<OrdersView | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState('');
  /* the same kind of filters as the Summary and Location tabs: status, what the suborder is for, city, product; sort; export */
  const [f, setF] = useState<OrderFilters>({ sort: 'number' });
  const [showFilters, setShowFilters] = useState(true);
  const [exporting, setExporting] = useState(false);
  const [previewId, setPreviewId] = useState<string | null>(null);
  /* the first suborder is selected; ↑/↓ moves through the list */
  useEffect(() => { if (v?.suborders.length && !v.suborders.some((x) => x.id === previewId)) setPreviewId(v.suborders[0].id); }, [v]);
  useEffect(() => {
    const h = (e: KeyboardEvent) => {
      const t = e.target as HTMLElement; if (['INPUT', 'TEXTAREA', 'SELECT'].includes(t.tagName) || !v?.suborders.length) return;
      if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
      const i = v.suborders.findIndex((x) => x.id === previewId);
      const n = e.key === 'ArrowDown' ? Math.min(v.suborders.length - 1, i + 1) : Math.max(0, i - 1);
      if (n !== i) { e.preventDefault(); setPreviewId(v.suborders[n].id); document.getElementById('so-' + v.suborders[n].id)?.scrollIntoView({ block: 'nearest' }); }
    };
    window.addEventListener('keydown', h); return () => window.removeEventListener('keydown', h);
  }, [v, previewId]);
  const set = (patch: Partial<OrderFilters>) => { setPage(1); setF((x) => ({ ...x, ...patch })); };
  const fKey = JSON.stringify(f);
  const [tick, setTick] = useState(0);
  /* submitting: ESM's own submit, in its background job when there are several */
  const [sub, setSub] = useState<{ jobId?: string; total: number; done: number; failed: number; finished: boolean; message?: string | null } | null>(null);
  const [subBusy, setSubBusy] = useState(false);
  const submitReady = async () => {
    const n = v?.byStatus?.['Ready To Submit'] ?? 0;
    if (!n || !window.confirm(`Submit ${n} suborder${n === 1 ? '' : 's'} that ${n === 1 ? 'is' : 'are'} Ready To Submit? ESM sends them to fulfilment; this cannot be undone here.`)) return;
    setSubBusy(true);
    try {
      const r = await setup.submitSuborders(quoteId);
      setSub(r.done ? { total: r.total, done: r.submitted ?? 0, failed: r.failed ?? 0, finished: true, message: r.message } : { jobId: r.jobId, total: r.total, done: 0, failed: 0, finished: false });
      setTick((x) => x + 1);
    } catch (e) { setSub({ total: 0, done: 0, failed: 0, finished: true, message: String((e as Error).message ?? e) }); } finally { setSubBusy(false); }
  };
  useEffect(() => {
    if (!sub?.jobId || sub.finished) return;
    const t = setTimeout(() => { setup.submitStatus(sub.jobId!).then((s) => { setSub({ ...sub, done: s.priced, failed: s.failed, finished: s.done, message: s.message }); setTick((x) => x + 1); }).catch(() => setTick((x) => x + 1)); }, 4000);
    return () => clearTimeout(t);
  }, [sub]);
  const started = useRef(Date.now());
  useEffect(() => { started.current = Date.now(); }, [refreshKey]);
  useEffect(() => {
    const t = setTimeout(() => { setup.orders(quoteId, { page, search: search.trim(), ...f }).then((r) => { setV(r); setError(null); }).catch((e) => setError(String(e.message ?? e))); }, search ? 250 : 0);
    return () => clearTimeout(t);
  }, [quoteId, page, search, fKey, tick, refreshKey]);
  /* ESM creates the suborders in the background: follow them for up to five minutes */
  const creating = !!v?.master && (v.all ?? 0) < (v.expected ?? 0) && Date.now() - started.current < 5 * 60e3;
  useEffect(() => { if (!creating) return; const t = setTimeout(() => setTick((n) => n + 1), 4000); return () => clearTimeout(t); }, [creating, v]);

  const facet = (m?: Record<string, number>) => Object.entries(m ?? {}).sort((a, b) => b[1] - a[1]).map(([k, n]) => ({ id: k, name: k, count: n }));
  const filtered = !!search.trim() || !!(f.statuses?.length || f.kinds?.length || f.cities?.length || f.products?.length);
  const ws = words(search);
  const chips = [
    ...(search.trim() ? [{ key: 'q', label: `Search: ${search.trim()}`, onRemove: () => setSearch('') }] : []),
    ...(f.statuses ?? []).map((x) => ({ key: 's' + x, label: `Status: ${x}`, onRemove: () => set({ statuses: (f.statuses ?? []).filter((y) => y !== x) }) })),
    ...(f.kinds ?? []).map((x) => ({ key: 'k' + x, label: `For: ${KIND_LABEL[x as keyof typeof KIND_LABEL] ?? x}`, onRemove: () => set({ kinds: (f.kinds ?? []).filter((y) => y !== x) }) })),
    ...(f.cities ?? []).map((x) => ({ key: 'c' + x, label: `City: ${x}`, onRemove: () => set({ cities: (f.cities ?? []).filter((y) => y !== x) }) })),
    ...(f.products ?? []).map((x) => ({ key: 'p' + x, label: `Product: ${x}`, onRemove: () => set({ products: (f.products ?? []).filter((y) => y !== x) }) })),
  ];
  const exportCsv = async () => {
    setExporting(true);
    try {
      const all = await setup.orders(quoteId, { search: search.trim(), ...f, all: true });
      downloadCsv(`Suborders ${all.master?.number ?? ''}`, ['Suborder', 'For', 'Kind', 'City', 'Postcode', 'Products', 'Status', 'Fulfilment', 'Items', 'Monthly', 'One-time'],
        all.suborders.map((r) => [r.number, r.label, KIND_LABEL[r.kind], r.city, r.postcode, (r.products ?? []).join('; '), r.status, r.fulfilment, r.lines, r.monthly, r.oneTime]));
    } finally { setExporting(false); }
  };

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

      {/* submit: ESM's own submit for the suborders that are Ready To Submit */}
      {!creating && ((v.byStatus?.['Ready To Submit'] ?? 0) > 0 || sub) && (
        <div className="flex flex-wrap items-center gap-3 rounded-xl border border-blue-200 bg-blue-50/60 p-3">
          <Send className="size-5 text-brand" />
          <div className="min-w-0 flex-1 text-sm">
            {!sub && <p><b>{fmt(v.byStatus?.['Ready To Submit'])}</b> suborder{(v.byStatus?.['Ready To Submit'] ?? 0) === 1 ? ' is' : 's are'} Ready To Submit. Submitting sends them to fulfilment with ESM's own Submit Order; open a suborder to submit just that one.</p>}
            {sub && !sub.finished && <p className="flex items-center gap-2"><Loader2 className="size-4 animate-spin text-brand" />ESM is submitting the suborders in the background: {fmt(sub.done)} of {fmt(sub.total)} done{sub.failed ? `, ${fmt(sub.failed)} failed` : ''}. You can leave this screen.</p>}
            {sub && sub.finished && <p className={sub.failed || (sub.message && !sub.done) ? 'text-red-800' : 'text-green-800'}>{sub.total ? `ESM submitted ${fmt(sub.done)} of ${fmt(sub.total)} suborders${sub.failed ? `; ${fmt(sub.failed)} failed` : ''}.` : ''} {sub.message ?? ''}</p>}
          </div>
          {(v.byStatus?.['Ready To Submit'] ?? 0) > 0 && (!sub || sub.finished) && <button disabled={subBusy} onClick={submitReady} className={btn.brand + ' px-4'}>{subBusy ? <Loader2 className="size-4 animate-spin" /> : <Send className="size-4" />}Submit {fmt(v.byStatus?.['Ready To Submit'])} ready</button>}
        </div>
      )}

      {/* where the suborders are: one bar, a colour per status; click to filter */}
      {(() => {
        const entries = Object.entries(v.byStatus ?? {}).sort((a, b) => b[1] - a[1]); const all = entries.reduce((n, [, c]) => n + c, 0) || 1;
        const BAR: Record<string, string> = { 'Ready To Submit': 'bg-blue-500', Submitted: 'bg-indigo-500', 'In Progress': 'bg-amber-500', Complete: 'bg-green-600', Completed: 'bg-green-600', Activated: 'bg-green-600', Cancelled: 'bg-red-500' };
        return (
          <div className="grid gap-1.5">
            <div className="flex h-3 overflow-hidden rounded-full bg-gray-100">{entries.map(([st, c]) => <button key={st} title={`${st}: ${c}`} onClick={() => set({ statuses: f.statuses?.length === 1 && f.statuses[0] === st ? [] : [st] })} className={(BAR[st] ?? 'bg-gray-400') + ' h-full transition-all hover:opacity-80'} style={{ width: `${(c / all) * 100}%` }} />)}</div>
            <div className="flex flex-wrap gap-3 text-xs text-gray-700">{entries.map(([st, c]) => <button key={st} onClick={() => set({ statuses: f.statuses?.length === 1 && f.statuses[0] === st ? [] : [st] })} className={'inline-flex items-center gap-1.5 rounded px-1 ' + (f.statuses?.includes(st) ? 'ring-2 ring-brand' : '')}><span className={'size-2.5 rounded-full ' + (BAR[st] ?? 'bg-gray-400')} />{st} <b className="tabular-nums">{fmt(c)}</b></button>)}</div>
          </div>
        );
      })()}

      {/* search, filters, sort and export, as on the Summary and Location tabs */}
      <div className="flex flex-wrap items-end gap-3">
        <div className="relative w-72"><Search className="absolute left-2 top-2 size-4 text-gray-400" /><input value={search} onChange={(e) => { setPage(1); setSearch(e.target.value); }} placeholder="Search location, order, postcode, product" className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" title="Searches location, order number, town, postcode and product" /></div>
        <button onClick={() => setShowFilters(!showFilters)} title={showFilters ? 'Hide filters' : 'Show filters'} className={'rounded border p-1.5 ' + (showFilters ? 'border-brand text-brand' : 'border-gray-300 text-gray-600')}><Filter className="size-4" /></button>
        <div className="ml-auto"><SortSelect value={f.sort ?? 'number'} onChange={(v) => set({ sort: v })} options={[['number', 'Order number'], ['location', 'Location A–Z'], ['city', 'City'], ['monthly', 'Monthly, highest first'], ['status', 'Status']]} /></div>
      </div>
      {showFilters && (
        <div className="flex flex-wrap items-center gap-2 rounded border border-gray-200 bg-gray-50 p-2">
          <MultiSelect label="Status" searchable={false} hint="ESM status of the suborder" options={facet(v.byStatus)} value={f.statuses ?? []} onChange={(x) => set({ statuses: x })} />
          <MultiSelect label="Suborder for" searchable={false} hint="One suborder per location, per open slot (expected locations not added yet), and one for the independent items" options={(['location', 'openSlot', 'independent'] as const).filter((k) => v.byKind?.[k]).map((k) => ({ id: k, name: KIND_LABEL[k], count: v.byKind?.[k] ?? 0 }))} value={f.kinds ?? []} onChange={(x) => set({ kinds: x })} />
          <MultiSelect label="City" options={facet(v.byCity)} value={f.cities ?? []} onChange={(x) => set({ cities: x })} />
          <MultiSelect label="Product" placeholder="Search products" hint="Suborders with this product" options={facet(v.byProduct)} value={f.products ?? []} onChange={(x) => set({ products: x })} />
        </div>
      )}
      <FilterChips chips={chips} onClearAll={() => { setSearch(''); setPage(1); setF({ sort: f.sort }); }} />
      <div className="flex flex-wrap items-center gap-3 text-xs text-gray-600">
        <span className="tabular-nums">{v.total ? <>Showing {fmt((page - 1) * (v.pageSize ?? 50) + 1)} - {fmt(Math.min(page * (v.pageSize ?? 50), v.total))} of {fmt(v.total)} suborders{filtered ? ` (filtered from ${fmt(v.all)}) · ${gbp(v.filteredMonthly)} a month` : ''}</> : filtered ? 'No suborders match these filters.' : 'No suborders yet.'}</span>
        {v.total > 0 && <button disabled={exporting} onClick={exportCsv} className="inline-flex items-center gap-1 text-brand hover:underline disabled:opacity-50" title="Download these suborders as a CSV file for Excel">{exporting ? <Loader2 className="size-3 animate-spin" /> : <Download className="size-3" />}Export</button>}
      </div>

      {/* the list beside the selected suborder: nothing hides the list */}
      <div className="grid items-start gap-4 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.15fr)]">
        <div className="grid min-w-0 gap-2">
      {/* one row per suborder */}
      <div className="max-h-[70vh] overflow-auto rounded border border-gray-200">
        <table className="w-full text-left text-sm">
          <thead className="sticky top-0 bg-gray-50 text-xs font-semibold text-gray-700"><tr><th className="p-2">Suborder</th><th className="p-2">For</th><th className="p-2">Status</th><th className="p-2 text-right">Monthly</th></tr></thead>
          <tbody>
            {v.suborders.length === 0 && <tr><td colSpan={4} className="p-3 text-gray-500">{creating ? 'The first suborders appear here in a moment.' : 'No suborders match.'}</td></tr>}
            {v.suborders.map((r) => {
              const sel = r.id === previewId;
              return (
                <tr key={r.id} id={'so-' + r.id} onClick={() => setPreviewId(r.id)} aria-selected={sel} className={'cursor-pointer border-t border-gray-100 align-top ' + (sel ? 'bg-blue-50 shadow-[inset_3px_0_0_0] shadow-brand' : 'hover:bg-gray-50')}>
                  <td className="whitespace-nowrap p-2 font-medium text-brand">{r.number}</td>
                  <td className="p-2">
                    <span className="flex items-center gap-1.5 font-medium text-gray-900">{r.kind === 'location' ? <MapPin className="size-3.5 text-gray-400" /> : r.kind === 'openSlot' ? <Circle className="size-3.5 text-gray-400" /> : <Box className="size-3.5 text-gray-400" />}<Hl text={r.label} words={ws} /></span>
                    <span className="block pl-5 text-xs text-gray-500"><Hl text={[r.city, r.postcode].filter(Boolean).join(' · ')} words={ws} /></span>
                    {(r.products ?? []).length > 0 && <span className="mt-1 flex flex-wrap gap-1 pl-5">{(r.products ?? []).map((x) => <span key={x} className="rounded bg-gray-100 px-1.5 py-0.5 text-[11px] text-gray-700"><Hl text={x} words={ws} /></span>)}</span>}
                  </td>
                  <td className="p-2"><span className={'whitespace-nowrap rounded-full px-2 py-0.5 text-xs font-medium ' + (STATUS_STYLE[r.status] ?? 'bg-gray-100 text-gray-700')}>{r.status}</span></td>
                  <td className="p-2 text-right tabular-nums">{gbp(r.monthly)}{r.oneTime ? <span className="block text-[11px] text-gray-500">{gbp(r.oneTime)} one-time</span> : null}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      <div className="flex items-center justify-between text-xs text-gray-600">
        <span />
        <span className="flex items-center gap-2">
          <button disabled={page <= 1} onClick={() => setPage(page - 1)} className="rounded border border-gray-300 p-1 disabled:opacity-40"><ChevronLeft className="size-4" /></button>
          Page {page} of {pages}
          <button disabled={page >= pages} onClick={() => setPage(page + 1)} className="rounded border border-gray-300 p-1 disabled:opacity-40"><ChevronRight className="size-4" /></button>
        </span>
      </div>
        </div>
        <SuborderPane orderId={previewId} quoteId={quoteId} onSubmitted={() => setTick((x) => x + 1)} position={(() => { const i = v.suborders.findIndex((x) => x.id === previewId); return i >= 0 ? `${(page - 1) * (v.pageSize ?? 50) + i + 1} of ${fmt(v.total)}` : undefined; })()} />
      </div>
    </section>
  );
}
