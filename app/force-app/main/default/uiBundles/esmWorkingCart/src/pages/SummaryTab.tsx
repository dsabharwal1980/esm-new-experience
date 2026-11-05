import { Fragment, useEffect, useState } from 'react';
import { ChevronDown, ChevronLeft, ChevronRight, Loader2, Pencil, Search, Trash2, Filter, Move, Repeat2 } from 'lucide-react';
import { api, type Context, type QuoteLineProduct, type QuoteLineVariant, type SummaryFacets, type SummaryFilters } from '@/api/esmCart';
import { AddedFilter, FilterChips, MultiSelect, SortSelect, presetRange, addedLabel, isRecent, ADDED_LABEL, type AddedPreset, Hl, words, QuickViews, downloadCsv } from './Filters';
import { Download } from 'lucide-react';
import { WaterfallTable, money, netOf, r2 } from './Waterfall';
import { ReviewDrawer } from './ScopePanel';
import { DiscountDetails } from './DiscountDetails';

/**
 * ESM Summary tab with today's columns. Two additions only:
 *  - expand a line to see its price waterfall (the Summary waterfall planned for 266)
 *  - select a root line and click Edit to open it in the new working cart
 */
export default function SummaryTab({ ctx, onEdit, onCount }: { ctx: Context; onEdit: (p: QuoteLineProduct) => void; onCount?: (n: number) => void }) {
  const [lines, setLines] = useState<QuoteLineProduct[] | null>(null);
  /* one row per root line, as in ESM: paged on the server, searched across products and locations */
  const [page, setPage] = useState(1); const [total, setTotal] = useState(0); const PAGE = 10;
  const [query, setQuery] = useState('');
  const [open, setOpen] = useState<Record<string, boolean>>({});
  const [selected, setSelected] = useState<string | null>(null);
  const [search, setSearch] = useState('');
  const [locs, setLocs] = useState<null | { v: QuoteLineVariant; name: string }>(null);
  /* filters: when the line was added, root product, a child product inside the bundle, group or location, quote group, action, monthly price; plus sorting */
  const [showFilters, setShowFilters] = useState(true);
  const [f, setF] = useState<SummaryFilters>({ sort: 'line' });
  const [added, setAdded] = useState<{ p: AddedPreset; c: { from?: string; to?: string } }>({ p: 'any', c: {} });
  const [facets, setFacets] = useState<SummaryFacets | null>(null);
  const [price, setPrice] = useState({ min: '', max: '' });
  const [sums, setSums] = useState<{ r: number; o: number } | null>(null);
  const [view, setView] = useState<string | null>(null);
  const [exporting, setExporting] = useState(false);
  const filters: SummaryFilters = { ...f, ...presetRange(added.p, added.c) };
  const fKey = JSON.stringify(filters);
  const set = (patch: Partial<SummaryFilters>) => { setPage(1); setView(null); setF((x) => ({ ...x, ...patch })); };
  useEffect(() => { api.summaryFacets(ctx.quote.id, f.rootProductIds ?? []).then(setFacets).catch(() => setFacets(null)); }, [ctx.quote.id, (f.rootProductIds ?? []).join(','), total]);
  useEffect(() => { if (price.min === (f.minMonthly ?? '') && price.max === (f.maxMonthly ?? '')) return; const t = setTimeout(() => set({ minMonthly: price.min, maxMonthly: price.max }), 500); return () => clearTimeout(t); }, [price.min, price.max]);
  useEffect(() => { const t = setTimeout(() => { setPage(1); setQuery(search.trim()); }, 400); return () => clearTimeout(t); }, [search]);
  const filtered = !!query || Object.entries(filters).some(([k, v]) => k !== 'sort' && v !== undefined && v !== '' && !(Array.isArray(v) && !v.length));
  useEffect(() => {
    setLines(null); setSelected(null);
    api.summaryLines(ctx.quote.id, page, PAGE, query, filters).then((data) => { setLines(data.rows); setTotal(data.total); setSums({ r: Number(data.recurringTotal ?? 0), o: Number(data.oneTimeTotal ?? 0) }); if (!filtered) onCount?.(data.total); }).catch(() => setLines([]));
  }, [ctx.quote.id, page, query, fKey]);
  const nameOf = (list: { id?: string; name: string }[] | undefined, id: string) => list?.find((o) => (o.id ?? o.name) === id)?.name ?? 'selected';
  const clearAll = () => { setPage(1); setF({ sort: f.sort }); setAdded({ p: 'any', c: {} }); setPrice({ min: '', max: '' }); setSearch(''); setView(null); };
  const PC: Record<string, string> = { promotion: 'Has a promotion', discount: 'Has a quote discount', manual: 'Has a manual price adjustment' };
  /* quick views: one click sets a useful combination */
  const pickView = (id: string) => {
    setPage(1); setSearch(''); setPrice({ min: '', max: '' }); setView(id);
    const base = { sort: id === 'today' || id === 'week' ? 'newest' : f.sort };
    setAdded(id === 'today' ? { p: 'today', c: {} } : id === 'week' ? { p: '7', c: {} } : { p: 'any', c: {} });
    setF(id === 'promo' ? { ...base, priceChanges: ['promotion'] } : id === 'manual' ? { ...base, priceChanges: ['manual'] } : id === 'groups' ? { ...base, appliedTo: 'group' } : base);
  };
  const ws = words(query);
  const exportCsv = async () => {
    setExporting(true);
    try {
      const all: QuoteLineProduct[] = [];
      for (let pg = 1; pg <= Math.min(25, Math.ceil(total / 200)); pg++) all.push(...(await api.summaryLines(ctx.quote.id, pg, 200, query, filters)).rows);
      downloadCsv(`${ctx.quote.name} - summary.csv`, ['Member/Group', 'Locations', 'Quantity', 'Offer', 'Monthly price', 'One-time price', 'Price changes', 'Added', 'Action'],
        all.map((qp) => { const v = qp.variants[0]; return [v.member ? v.member.replace(' (group)', '') : (v.site ?? ''), v.count, Number(v.quantity ?? 1), qp.name,
          r2(netOf(v.recurringTrail)), r2(v.oneTimeTrail.length ? netOf(v.oneTimeTrail) : v.oneTimeNet), promoRows(v).map((x) => x.label).join('; '), v.createdDate ? new Date(v.createdDate).toLocaleString() : '', v.action ?? 'Add']; }));
    } finally { setExporting(false); }
  };
  const chips = [
    ...(query ? [{ key: 'q', label: `Search: ${query}`, onRemove: () => setSearch('') }] : []),
    ...(added.p !== 'any' ? [{ key: 'added', label: added.p === 'custom' ? `Added ${added.c.from ?? '…'} – ${added.c.to ?? '…'}` : `Added ${ADDED_LABEL[added.p].toLowerCase()}`, onRemove: () => { setPage(1); setAdded({ p: 'any', c: {} }); } }] : []),
    ...(f.rootProductIds ?? []).map((id) => ({ key: 'r' + id, label: `Offer: ${nameOf(facets?.rootProducts, id)}`, onRemove: () => set({ rootProductIds: (f.rootProductIds ?? []).filter((x) => x !== id), childProductId: undefined }) })),
    ...(f.childProductId ? [{ key: 'c', label: `Includes: ${nameOf(facets?.childProducts, f.childProductId)}`, onRemove: () => set({ childProductId: undefined }) }] : []),
    ...(f.appliedTo ? [{ key: 'a', label: f.appliedTo === 'group' ? 'For a whole quote group' : 'For a single location', onRemove: () => set({ appliedTo: '' }) }] : []),
    ...(f.groupIds ?? []).map((id) => ({ key: 'g' + id, label: `Group: ${nameOf(facets?.groups, id)}`, onRemove: () => set({ groupIds: (f.groupIds ?? []).filter((x) => x !== id) }) })),
    ...(f.actions ?? []).map((a) => ({ key: 'x' + a, label: `Action: ${a}`, onRemove: () => set({ actions: (f.actions ?? []).filter((x) => x !== a) }) })),
    ...(price.min || price.max ? [{ key: 'p', label: `Monthly ${price.min || '0'} – ${price.max || 'any'}`, onRemove: () => setPrice({ min: '', max: '' }) }] : []),
    ...(f.priceChanges ?? []).map((x) => ({ key: 'pc' + x, label: PC[x] ?? x, onRemove: () => set({ priceChanges: (f.priceChanges ?? []).filter((y) => y !== x) }) })),
  ];
  const pages = Math.max(1, Math.ceil(total / PAGE));

  const rows = (lines ?? []).map((qp) => ({ key: qp.variants[0].lineId ?? qp.productId, qp, v: qp.variants[0] }));
  const sel = rows.find((r) => r.key === selected);
  /* a group line names the group and how many locations it stands for; a location line names the location */
  const memberGroup = (v: QuoteLineVariant) => v.member ? `${v.member.replace(' (group)', '')} (group) · ${v.count.toLocaleString()} locations` : (v.site ?? '1 location');
  const [disc, setDisc] = useState<string | null>(null);
  const [allPromos, setAllPromos] = useState<Record<string, boolean>>({});
  const promoRows = (v: QuoteLineVariant) => v.recurringTrail.filter((s) => s.kind === 'promotion' || s.kind === 'discount');
  const tool = 'rounded border border-gray-300 bg-white p-1.5 text-gray-600 disabled:opacity-40';

  return (
    <section className="grid gap-3 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
      <div className="flex flex-wrap items-end gap-3">
        <label className="grid gap-0.5 text-xs text-gray-600">View By<select className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900"><option>No Grouping</option><option>Group</option></select></label>
        <label className="grid gap-0.5 text-xs text-gray-600">Displaying<select className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900"><option>Summary View</option></select></label>
        <div className="relative ml-auto w-72"><Search className="absolute left-2 top-2 size-4 text-gray-400" /><input value={search} onChange={(e) => setSearch(e.target.value)} className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" placeholder="Search offer, location, postcode, group" title="Searches offer name and code, location name, city, postcode and street, and quote group (including the locations inside a group). A whole phrase such as a postcode is tried first, then each word." /></div>
        <div className="flex gap-1">
          <button className={tool} disabled title="Delete"><Trash2 className="size-4" /></button>
          <button className={tool + (showFilters ? ' border-brand text-brand' : '')} onClick={() => setShowFilters(!showFilters)} title={showFilters ? 'Hide filters' : 'Show filters'}><Filter className="size-4" /></button>
          <button className={tool} disabled title="Move"><Move className="size-4" /></button>
          <button className={tool + (sel ? ' border-brand text-brand' : '')} disabled={!sel} onClick={() => sel && onEdit({ ...sel.qp, lines: sel.v.count, variants: [sel.v] })} title="Edit in working cart"><Pencil className="size-4" /></button>
          <button className={tool} disabled title="Change offer"><Repeat2 className="size-4" /></button>
        </div>
        <button className="rounded border border-gray-300 bg-white px-3 py-1.5 text-gray-500" disabled>Validate</button>
        <button className="rounded border border-gray-300 bg-white px-3 py-1.5 text-gray-500" disabled>Enrich Quote</button>
      </div>
      {showFilters && (
        <div className="flex flex-wrap items-center gap-2 rounded border border-gray-200 bg-gray-50 p-2">
          <AddedFilter noun="line" preset={added.p} custom={added.c} onChange={(p, c) => { setPage(1); setAdded({ p, c }); }} />
          <MultiSelect label="Offer" hint="Lines for these offers" placeholder="Search offers" options={facets?.rootProducts ?? []} value={f.rootProductIds ?? []} onChange={(v) => set({ rootProductIds: v, childProductId: undefined })} />
          <MultiSelect label="Includes" single hint="Lines whose offer includes this item, for example a router or a licence" placeholder="Search, for example router" options={facets?.childProducts ?? []} value={f.childProductId ? [f.childProductId] : []} onChange={(v) => set({ childProductId: v[0] })} />
          <MultiSelect label="Applied to" single searchable={false} options={[{ id: 'group', name: 'A whole quote group', count: 0 }, { id: 'location', name: 'A single location', count: 0 }].map((o) => ({ ...o, count: o.id === 'group' ? (facets?.groups ?? []).reduce((t, g) => t + g.count, 0) : Math.max(0, (facets?.total ?? 0) - (facets?.groups ?? []).reduce((t, g) => t + g.count, 0)) }))} value={f.appliedTo ? [f.appliedTo] : []} onChange={(v) => set({ appliedTo: (v[0] as 'group' | 'location') ?? '' })} />
          {(facets?.groups.length ?? 0) > 0 && <MultiSelect label="Quote group" options={facets?.groups ?? []} value={f.groupIds ?? []} onChange={(v) => set({ groupIds: v })} />}
          {(facets?.actions.length ?? 0) > 1 && <MultiSelect label="Action" searchable={false} options={(facets?.actions ?? []).map((a) => ({ ...a, id: a.name }))} value={f.actions ?? []} onChange={(v) => set({ actions: v })} />}
          <MultiSelect label="Price changes" searchable={false} hint="Lines with these changes on the offer or anything it includes" options={Object.entries(PC).map(([id, name]) => ({ id, name, count: NaN }))} value={f.priceChanges ?? []} onChange={(v) => set({ priceChanges: v })} />
          <span className="inline-flex items-center gap-1 text-xs text-gray-600">Monthly
            <input inputMode="decimal" value={price.min} onChange={(e) => setPrice({ ...price, min: e.target.value.replace(/[^0-9.]/g, '') })} placeholder="min" className="w-16 rounded border border-gray-300 px-1.5 py-1 text-sm" aria-label="Minimum monthly price" />–
            <input inputMode="decimal" value={price.max} onChange={(e) => setPrice({ ...price, max: e.target.value.replace(/[^0-9.]/g, '') })} placeholder="max" className="w-16 rounded border border-gray-300 px-1.5 py-1 text-sm" aria-label="Maximum monthly price" /></span>
          <div className="ml-auto"><SortSelect value={f.sort ?? 'line'} onChange={(v) => set({ sort: v })} options={[['line', 'Line number'], ['newest', 'Newest added first'], ['oldest', 'Oldest added first'], ['product', 'Offer A–Z'], ['priceDesc', 'Monthly price, high to low'], ['priceAsc', 'Monthly price, low to high']]} /></div>
        </div>
      )}
      <QuickViews views={[{ id: 'today', label: 'Added today' }, { id: 'week', label: 'Added this week' }, { id: 'promo', label: 'With a promotion' }, { id: 'manual', label: 'Manual price adjustments' }, { id: 'groups', label: 'Quote group lines' }]} active={view} onPick={pickView} />
      <FilterChips chips={chips} onClearAll={clearAll} />
      <div className="flex items-center justify-between text-xs text-gray-600">
        <span>{total ? `Showing ${((page - 1) * PAGE + 1).toLocaleString()} - ${Math.min(page * PAGE, total).toLocaleString()} of ${total.toLocaleString()} records${filtered && facets ? ` (filtered from ${facets.total.toLocaleString()})` : ''}` : 'No records'}
          {filtered && total > 0 && sums && <span className="ml-2 rounded bg-gray-100 px-1.5 py-0.5 text-gray-700">These lines: monthly <b className="tabular-nums">{money(r2(sums.r))}</b> · one-time <b className="tabular-nums">{money(r2(sums.o))}</b></span>}
          {total > 0 && <button disabled={exporting} onClick={exportCsv} className="ml-2 inline-flex items-center gap-1 text-brand hover:underline disabled:opacity-50" title="Download these lines as a CSV file for Excel">{exporting ? <Loader2 className="size-3 animate-spin" /> : <Download className="size-3" />}Export{total > 5000 ? ' first 5,000' : ''}</button>}</span>
        {sel ? <button onClick={() => onEdit({ ...sel.qp, lines: sel.v.count, variants: [sel.v] })} className="inline-flex items-center gap-1 font-medium text-brand hover:underline"><Pencil className="size-3" />Edit {sel.qp.name} in working cart</button> : <span>Select a line to edit it</span>}
      </div>

      <div className="overflow-auto rounded border border-gray-200">
        <table className="w-full min-w-[1100px] text-left text-sm tabular-nums">
          <thead className="bg-gray-50 text-xs font-semibold text-gray-700">
            <tr>
              <th className="w-8 p-2" /><th className="p-2">Member/Group</th><th className="p-2 text-right">Quantity</th><th className="p-2">Products and Services</th>
              <th className="p-2 text-right">Monthly Price Total</th><th className="p-2 text-right">Monthly Cost Total</th><th className="p-2">Site Name</th>
              <th className="p-2 text-right">One Time Price Total</th><th className="p-2 text-right">One Time Cost Total</th><th className="p-2">Added</th><th className="p-2">Action</th>
            </tr>
          </thead>
          <tbody>
            {lines == null && <tr><td colSpan={11} className="p-3 text-gray-500"><Loader2 className="mr-2 inline size-4 animate-spin" />Loading…</td></tr>}
            {lines?.length === 0 && <tr><td colSpan={11} className="p-3 text-gray-500">{filtered ? <>No lines match these filters. <button onClick={clearAll} className="text-brand hover:underline">Clear all filters</button></> : 'No products yet.'}</td></tr>}
            {rows.map(({ key, qp, v }) => {
              const isOpen = open[key];
              const otNet = v.oneTimeTrail.length ? netOf(v.oneTimeTrail) : v.oneTimeNet;
              return (
                <Fragment key={key}>
                  <tr className={'border-t border-gray-200 align-top ' + (selected === key ? 'bg-blue-50' : '')}>
                    <td className="p-2"><input type="radio" name="sumsel" checked={selected === key} onChange={() => setSelected(key)} /></td>
                    <td className="max-w-[16rem] p-2 text-gray-700"><button title={`${memberGroup(v)} · view the locations on this line`} onClick={() => setLocs({ v, name: qp.name })} className="block max-w-full truncate text-left text-brand hover:underline"><Hl text={memberGroup(v)} words={ws} /></button>
                      {ws.length > 0 && v.member && !ws.every((w) => `${qp.name} ${memberGroup(v)}`.toLowerCase().includes(w.toLowerCase())) && <span className="mt-0.5 block text-[11px] text-gray-500">Matched a location in this group</span>}</td>
                    <td className="p-2 text-right">{Number(v.quantity ?? 1) >= 1 ? Number(v.quantity ?? 1).toLocaleString() : 1}</td>
                    <td className="p-2">
                      <button onClick={() => setOpen((x) => ({ ...x, [key]: !x[key] }))} className="inline-flex items-center gap-1 text-left">
                        {isOpen ? <ChevronDown className="size-4 text-gray-500" /> : <ChevronRight className="size-4 text-gray-500" />}<Hl text={qp.name} words={ws} />
                      </button>
                      {promoRows(v).slice(0, allPromos[key] ? undefined : 2).map((s, i) => {
                        const d = s.kind === 'discount' ? (ctx.quoteAdjustments ?? []).find((a) => a.kind === 'discount' && s.label.includes(a.name)) : undefined;
                        const dk = `${key}|${i}`;
                        return (
                          <div key={i} className="ml-5 mt-1 grid gap-1 text-xs text-gray-600">
                            <p>{s.kind === 'discount' ? 'Quote discount: ' : ''}{s.label.replace(/^(Promotion|Quote discount|Discount) · /, '')} <button onClick={() => (d ? setDisc(disc === dk ? null : dk) : setOpen((x) => ({ ...x, [key]: true })))} className="text-brand hover:underline">{d && disc === dk ? 'Hide Details' : 'View Details'}</button></p>
                            {d && disc === dk && <DiscountDetails d={d} impact={{ perLocation: r2(s.amount), total: r2(r2(s.amount) * v.count), locations: v.count, label: 'On this line' }} />}
                          </div>
                        );
                      })}
                      {promoRows(v).length > 2 && <button onClick={() => setAllPromos((x) => ({ ...x, [key]: !x[key] }))} className="ml-5 mt-1 text-xs text-brand hover:underline">{allPromos[key] ? 'Show fewer' : `+${promoRows(v).length - 2} more discounts and promotions`}</button>}
                    </td>
                    <td className="p-2 text-right">{money(r2(netOf(v.recurringTrail)))}</td>
                    <td className="p-2 text-right">{money(0)}</td>
                    <td className="p-2" />
                    <td className="p-2 text-right">{money(r2(otNet))}</td>
                    <td className="p-2 text-right">{money(0)}</td>
                    <td className="whitespace-nowrap p-2 text-xs text-gray-600" title={v.createdDate ? new Date(v.createdDate).toLocaleString() : ''}>{addedLabel(v.createdDate)}{isRecent(v.createdDate) && <span className="ml-1 rounded bg-blue-100 px-1 py-0.5 text-[10px] font-semibold text-brand">New</span>}</td>
                    <td className="p-2"><span className="rounded bg-green-700 px-1.5 py-0.5 text-xs font-medium text-white">{v.action ?? 'Add'}</span></td>
                  </tr>
                  {isOpen && (
                    <tr className="bg-gray-50"><td /><td colSpan={10} className="p-3">
                      <div className="grid gap-4 lg:grid-cols-2">
                        <WaterfallTable steps={v.recurringTrail} title="Monthly price, per location" empty="No monthly charge on this line." />
                        <WaterfallTable steps={v.oneTimeTrail} title="One-time price, per location" empty="No one-time charge on this line." />
                      </div>
                    </td></tr>
                  )}
                </Fragment>
              );
            })}
          </tbody>
        </table>
      </div>
      {pages > 1 && (
        <div className="flex items-center justify-end gap-1 text-sm">
          <button disabled={page <= 1} onClick={() => setPage(page - 1)} className="rounded border border-gray-300 px-2 py-1 disabled:opacity-40" title="Previous page"><ChevronLeft className="size-4" /></button>
          {Array.from({ length: pages }, (_, i) => i + 1).filter((n) => n === 1 || n === pages || Math.abs(n - page) <= 2).map((n, i, arr) => (
            <Fragment key={n}>{i > 0 && n - arr[i - 1] > 1 && <span className="px-1 text-gray-400">…</span>}
              <button onClick={() => setPage(n)} className={'min-w-8 rounded-full border px-2 py-1 ' + (n === page ? 'border-brand bg-brand text-white' : 'border-gray-300 bg-white')}>{n}</button></Fragment>
          ))}
          <button disabled={page >= pages} onClick={() => setPage(page + 1)} className="rounded border border-gray-300 px-2 py-1 disabled:opacity-40" title="Next page"><ChevronRight className="size-4" /></button>
        </div>
      )}
      {locs && <ReviewDrawer ctx={ctx} scope={locs.v.groupId ? {} : { memberIds: locs.v.memberIds ?? [] }} filter={locs.v.groupId ? { targetGroupIds: [locs.v.groupId] } : undefined}
        title={locs.v.member ? `${locs.v.member.replace(' (group)', '')} · locations` : 'Locations on this line'}
        subtitle={`${locs.v.count.toLocaleString()} location${locs.v.count === 1 ? '' : 's'} with ${locs.name} on this root line`} onClose={() => setLocs(null)} />}
    </section>
  );
}
