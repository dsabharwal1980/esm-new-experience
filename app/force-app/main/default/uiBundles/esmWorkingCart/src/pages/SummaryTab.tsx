import { Fragment, useEffect, useState } from 'react';
import { ChevronDown, ChevronLeft, ChevronRight, Loader2, Pencil, Search, Trash2, Filter, Move, Repeat2 } from 'lucide-react';
import { api, type Context, type QuoteLineProduct, type QuoteLineVariant } from '@/api/esmCart';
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
  useEffect(() => { const t = setTimeout(() => { setPage(1); setQuery(search.trim()); }, 400); return () => clearTimeout(t); }, [search]);
  useEffect(() => {
    setLines(null); setSelected(null);
    api.summaryLines(ctx.quote.id, page, PAGE, query).then((data) => { setLines(data.rows); setTotal(data.total); if (!query) onCount?.(data.total); }).catch(() => setLines([]));
  }, [ctx.quote.id, page, query]);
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
        <div className="relative ml-auto w-56"><Search className="absolute left-2 top-2 size-4 text-gray-400" /><input value={search} onChange={(e) => setSearch(e.target.value)} className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" placeholder="Search this list" /></div>
        <div className="flex gap-1">
          <button className={tool} disabled title="Delete"><Trash2 className="size-4" /></button>
          <button className={tool} disabled title="Filter"><Filter className="size-4" /></button>
          <button className={tool} disabled title="Move"><Move className="size-4" /></button>
          <button className={tool + (sel ? ' border-brand text-brand' : '')} disabled={!sel} onClick={() => sel && onEdit({ ...sel.qp, lines: sel.v.count, variants: [sel.v] })} title="Edit in working cart"><Pencil className="size-4" /></button>
          <button className={tool} disabled title="Change offer"><Repeat2 className="size-4" /></button>
        </div>
        <button className="rounded border border-gray-300 bg-white px-3 py-1.5 text-gray-500" disabled>Validate</button>
        <button className="rounded border border-gray-300 bg-white px-3 py-1.5 text-gray-500" disabled>Enrich Quote</button>
      </div>
      <div className="flex items-center justify-between text-xs text-gray-600">
        <span>{total ? `Showing ${((page - 1) * PAGE + 1).toLocaleString()} - ${Math.min(page * PAGE, total).toLocaleString()} of ${total.toLocaleString()} records` : 'No records'}</span>
        {sel ? <button onClick={() => onEdit({ ...sel.qp, lines: sel.v.count, variants: [sel.v] })} className="inline-flex items-center gap-1 font-medium text-brand hover:underline"><Pencil className="size-3" />Edit {sel.qp.name} in working cart</button> : <span>Select a line to edit it</span>}
      </div>

      <div className="overflow-auto rounded border border-gray-200">
        <table className="w-full min-w-[1000px] text-left text-sm tabular-nums">
          <thead className="bg-gray-50 text-xs font-semibold text-gray-700">
            <tr>
              <th className="w-8 p-2" /><th className="p-2">Member/Group</th><th className="p-2 text-right">Quantity</th><th className="p-2">Products and Services</th>
              <th className="p-2 text-right">Monthly Price Total</th><th className="p-2 text-right">Monthly Cost Total</th><th className="p-2">Site Name</th>
              <th className="p-2 text-right">One Time Price Total</th><th className="p-2 text-right">One Time Cost Total</th><th className="p-2">Action</th>
            </tr>
          </thead>
          <tbody>
            {lines == null && <tr><td colSpan={10} className="p-3 text-gray-500"><Loader2 className="mr-2 inline size-4 animate-spin" />Loading…</td></tr>}
            {lines?.length === 0 && <tr><td colSpan={10} className="p-3 text-gray-500">No products yet.</td></tr>}
            {rows.map(({ key, qp, v }) => {
              const isOpen = open[key];
              const otNet = v.oneTimeTrail.length ? netOf(v.oneTimeTrail) : v.oneTimeNet;
              return (
                <Fragment key={key}>
                  <tr className={'border-t border-gray-200 align-top ' + (selected === key ? 'bg-blue-50' : '')}>
                    <td className="p-2"><input type="radio" name="sumsel" checked={selected === key} onChange={() => setSelected(key)} /></td>
                    <td className="max-w-[16rem] p-2 text-gray-700"><button title={`${memberGroup(v)} · view the locations on this line`} onClick={() => setLocs({ v, name: qp.name })} className="block max-w-full truncate text-left text-brand hover:underline">{memberGroup(v)}</button></td>
                    <td className="p-2 text-right">{Number(v.quantity ?? 1) >= 1 ? Number(v.quantity ?? 1).toLocaleString() : 1}</td>
                    <td className="p-2">
                      <button onClick={() => setOpen((x) => ({ ...x, [key]: !x[key] }))} className="inline-flex items-center gap-1 text-left">
                        {isOpen ? <ChevronDown className="size-4 text-gray-500" /> : <ChevronRight className="size-4 text-gray-500" />}{qp.name}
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
                    <td className="p-2"><span className="rounded bg-green-700 px-1.5 py-0.5 text-xs font-medium text-white">{v.action ?? 'Add'}</span></td>
                  </tr>
                  {isOpen && (
                    <tr className="bg-gray-50"><td /><td colSpan={9} className="p-3">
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
