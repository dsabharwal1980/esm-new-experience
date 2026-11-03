import { useEffect, useState } from 'react';
import { Search, ChevronLeft, ChevronRight, Loader2 } from 'lucide-react';
import { api, type Context, type Member, type ScopeParams } from '@/api/esmCart';
import { btn } from './ui';

const fmt = (n: number) => n.toLocaleString();

/**
 * ESM Location tab with today's layout: Group by, Displaying (Location View / Serviceability), search,
 * select groups or locations, then Add Products. Selection is passed to the new experience as ids.
 */
export default function LocationsTab({ ctx, onAddProducts }: { ctx: Context; onAddProducts: (s: ScopeParams) => void }) {
  const [groupBy, setGroupBy] = useState<'none' | 'group'>('none');
  const [view, setView] = useState<'location' | 'serviceability'>('location');
  const [groupIds, setGroupIds] = useState<string[]>([]);
  const [memberIds, setMemberIds] = useState<string[]>([]);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [data, setData] = useState<{ total: number; rows: Member[] }>({ total: 0, rows: [] });
  const [loading, setLoading] = useState(false);
  const pageSize = 15;
  const groups = ctx.scope.byGroup;
  const gid = (g: { id?: string; key: string }) => g.id ?? g.key;

  useEffect(() => {
    if (groupBy === 'group') return;
    const t = setTimeout(() => {
      setLoading(true);
      api.members(ctx.quote.id, { search, page, pageSize }).then((data) => setData({ total: data.total, rows: data.rows })).finally(() => setLoading(false));
    }, 200);
    return () => clearTimeout(t);
  }, [search, page, groupBy, ctx.quote.id]);

  const inGroup = (m: Member) => { const g = groups.find((x) => x.key === m.group); return !!g && groupIds.includes(gid(g)); };
  const checked = (m: Member) => inGroup(m) || memberIds.includes(m.id);
  const toggle = (m: Member) => { if (!inGroup(m)) setMemberIds((x) => (x.includes(m.id) ? x.filter((y) => y !== m.id) : [...x, m.id])); };
  const toggleGroup = (id: string) => setGroupIds((x) => (x.includes(id) ? x.filter((y) => y !== id) : [...x, id]));
  const selectedCount = groups.filter((g) => groupIds.includes(gid(g))).reduce((t, g) => t + g.count, 0) + memberIds.length;
  const pages = Math.max(1, Math.ceil(data.total / pageSize));
  // same columns as the ESM Location tab in this org
  const cols = view === 'location'
    ? ['Offer', 'Street Address', 'City', 'State', 'Country', 'Postal Code', 'Service Account', 'Premises', 'Service Point']
    : ['Street Address', 'City', 'Broadband Connection Type', 'Max Download Speed', 'Max Upload Speed'];
  const cell = (m: Member, c: string) => ({
    Offer: '---', 'Street Address': m.street ?? m.name, State: (m as any).state ?? '', 'Service Account': '', Premises: '', 'Service Point': '',
    City: m.city ?? '', 'Postal Code': m.postalCode ?? '', Country: m.country ?? '',
    'Broadband Connection Type': m.connectionType ?? '', 'Max Download Speed': String(m.maxDownload ?? ''), 'Max Upload Speed': String(m.maxUpload ?? ''),
  } as Record<string, string>)[c];

  return (
    <section className="grid gap-3 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
      <div className="flex flex-wrap items-end gap-3">
        <label className="grid gap-0.5 text-xs text-gray-600">Group by
          <select value={groupBy} onChange={(e) => setGroupBy(e.target.value as 'none' | 'group')} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900"><option value="none">No Grouping</option><option value="group">Group</option></select></label>
        <label className="grid gap-0.5 text-xs text-gray-600">Displaying
          <select value={view} onChange={(e) => setView(e.target.value as 'location' | 'serviceability')} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900"><option value="location">All</option><option value="serviceability">Serviceability</option></select></label>
        {groupBy === 'none' && <div className="relative ml-auto w-64"><Search className="absolute left-2 top-2 size-4 text-gray-400" /><input value={search} onChange={(e) => { setSearch(e.target.value); setPage(1); }} className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" placeholder="Search this list" /></div>}
      </div>

      <div className="overflow-auto rounded border border-gray-200">
        <table className="w-full text-left text-sm">
          <thead className="bg-gray-50 text-xs font-semibold text-gray-700">
            <tr><th className="w-8 p-2" />{groupBy === 'group' && <th className="p-2">Group</th>}{groupBy === 'none' && cols.map((c) => <th key={c} className="p-2">{c}</th>)}{groupBy === 'group' && <th className="p-2 text-right">Locations</th>}</tr>
          </thead>
          <tbody>
            {groupBy === 'group' ? groups.map((g) => (
              <tr key={gid(g)} className={'border-t border-gray-200 ' + (groupIds.includes(gid(g)) ? 'bg-blue-50' : '')}>
                <td className="p-2"><input type="checkbox" checked={groupIds.includes(gid(g))} onChange={() => toggleGroup(gid(g))} /></td>
                <td className="p-2 font-medium">{g.key}</td><td className="p-2 text-right tabular-nums">{fmt(g.count)}</td>
              </tr>
            )) : data.rows.map((m) => (
              <tr key={m.id} className={'border-t border-gray-200 ' + (checked(m) ? 'bg-blue-50' : '')}>
                <td className="p-2"><input type="checkbox" checked={checked(m)} disabled={inGroup(m)} onChange={() => toggle(m)} /></td>
                {cols.map((c) => <td key={c} className={'p-2 ' + (c === 'Offer' ? 'text-gray-400' : '')}>{cell(m, c)}</td>)}
              </tr>
            ))}
          </tbody>
        </table>
        {loading && groupBy === 'none' && <p className="flex items-center gap-2 p-3 text-gray-500"><Loader2 className="size-4 animate-spin" /> Loading…</p>}
      </div>

      <div className="flex flex-wrap items-center gap-3 text-xs text-gray-600">
        {groupBy === 'none' && <>
          <span className="tabular-nums">Showing {fmt((page - 1) * pageSize + 1)} - {fmt(Math.min(page * pageSize, data.total))} of {fmt(data.total)} records</span>
          <button disabled={page <= 1} onClick={() => setPage((p) => p - 1)} className="rounded border border-gray-300 bg-white p-1 disabled:opacity-40"><ChevronLeft className="size-4" /></button>
          <button disabled={page >= pages} onClick={() => setPage((p) => p + 1)} className="rounded border border-gray-300 bg-white p-1 disabled:opacity-40"><ChevronRight className="size-4" /></button>
        </>}
        <span className="ml-auto">View Selected ({fmt(selectedCount)})</span>
        <button disabled={!selectedCount} onClick={() => onAddProducts({ groupIds, memberIds })} className={btn.brand}>Add Products</button>
      </div>
    </section>
  );
}
