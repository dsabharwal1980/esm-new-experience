import { useEffect, useState } from 'react';
import { MapPin, Search, X, ChevronLeft, ChevronRight, Loader2, Users } from 'lucide-react';
import { api, type Context, type Member, type ScopeParams, type Bucket } from '@/api/esmCart';
import { IconTile, btn } from './ui';
import type { Target } from './FindProducts';

const fmt = (n: number) => n.toLocaleString();

function Bars({ title, buckets, total }: { title: string; buckets: Bucket[]; total: number }) {
  if (!buckets.length) return null;
  return (
    <div className="grid gap-1.5">
      <p className="text-xs text-gray-500">{title}</p>
      {buckets.slice(0, 6).map((b) => (
        <div key={b.key} className="grid gap-0.5">
          <div className="flex justify-between text-xs"><span className="truncate pr-2">{b.key}</span><span className="tabular-nums text-gray-600">{fmt(b.count)}</span></div>
          <div className="h-1.5 rounded-full bg-gray-200"><div className="h-1.5 rounded-full bg-brand" style={{ width: `${Math.max(2, (b.count / Math.max(1, total)) * 100)}%` }} /></div>
        </div>
      ))}
      {buckets.length > 6 && <p className="text-xs text-gray-400">+ {buckets.length - 6} more</p>}
    </div>
  );
}

/** Review drawer: server-side paging and search, so it works for thousands of locations. */
export type LocationFilter = { targetGroupIds?: string[]; connectionType?: string; city?: string };
export function ReviewDrawer({ ctx, scope, onClose, title, subtitle, filter }: { ctx: Context; scope: ScopeParams; onClose: () => void; title?: string; subtitle?: string; filter?: LocationFilter }) {
  const [search, setSearch] = useState('');
  const [groupId, setGroupId] = useState('');
  const [page, setPage] = useState(1);
  const [data, setData] = useState<{ total: number; rows: Member[] }>({ total: 0, rows: [] });
  const [loading, setLoading] = useState(false);
  const pageSize = 25;
  useEffect(() => {
    const t = setTimeout(() => {
      setLoading(true);
      api.members(ctx.quote.id, { scope, search, groupId: groupId || undefined, page, pageSize, targetGroupIds: filter?.targetGroupIds, connectionType: filter?.connectionType, city: filter?.city })
        .then((data) => setData({ total: data.total, rows: data.rows }))
        .finally(() => setLoading(false));
    }, 250);
    return () => clearTimeout(t);
  }, [search, groupId, page]);
  const pages = Math.max(1, Math.ceil(data.total / pageSize));
  return (
    <div className="fixed inset-x-0 bottom-0 top-9 z-50 flex justify-end bg-black/30" onClick={onClose}>
      <div className="flex h-full w-full max-w-2xl flex-col bg-white shadow-xl" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-center justify-between border-b border-gray-200 p-4">
          <div><p className="font-semibold">{title ?? 'Locations in scope'}</p><p className="text-xs text-gray-500">{subtitle ?? `${fmt(ctx.scope.total)} locations · selected on the ESM Locations tab`}</p></div>
          <button onClick={onClose} className="rounded p-1 hover:bg-gray-100"><X className="size-5" /></button>
        </div>
        <div className="flex flex-wrap gap-2 border-b border-gray-200 p-4">
          <div className="relative flex-1"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
            <input className="w-full rounded-md border border-gray-300 py-1.5 pl-8 pr-2" placeholder="Search address, city or postcode" value={search} onChange={(e) => { setSearch(e.target.value); setPage(1); }} /></div>
          {!filter?.targetGroupIds?.length && <select className="rounded-md border border-gray-300 px-2 py-1.5" value={groupId} onChange={(e) => { setGroupId(e.target.value); setPage(1); }}>
            <option value="">All groups</option>
            {ctx.scope.byGroup.map((g) => <option key={g.key} value={g.id ?? g.key}>{g.key} ({fmt(g.count)})</option>)}
          </select>}
        </div>
        <div className="flex-1 overflow-auto">
          <table className="w-full text-left text-sm">
            <thead className="sticky top-0 bg-gray-50 text-xs text-gray-500"><tr><th className="p-2">Location</th><th className="p-2">City</th><th className="p-2">Group</th><th className="p-2">Access</th><th className="p-2">Address</th></tr></thead>
            <tbody>
              {data.rows.map((m) => (
                <tr key={m.id} className="border-t border-gray-100">
                  <td className="p-2">{m.name}<span className="block text-xs text-gray-500">{m.postalCode}</span></td>
                  <td className="p-2">{m.city}</td><td className="p-2">{m.group ?? '—'}</td>
                  <td className="p-2">{m.connectionType ?? 'Not checked'}{m.maxDownload ? <span className="block text-xs text-gray-500">up to {m.maxDownload} Mbps</span> : null}</td>
                  <td className="p-2">{m.addressStatus ?? '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
          {loading && <p className="flex items-center gap-2 p-4 text-gray-500"><Loader2 className="size-4 animate-spin" /> Loading…</p>}
        </div>
        <div className="flex items-center justify-between border-t border-gray-200 p-3 text-xs">
          <span className="tabular-nums text-gray-600">{fmt(data.total)} matching · page {page} of {fmt(pages)}</span>
          <span className="flex gap-1">
            <button disabled={page <= 1} onClick={() => setPage((p) => p - 1)} className="rounded border border-gray-300 p-1 disabled:opacity-40"><ChevronLeft className="size-4" /></button>
            <button disabled={page >= pages} onClick={() => setPage((p) => p + 1)} className="rounded border border-gray-300 p-1 disabled:opacity-40"><ChevronRight className="size-4" /></button>
          </span>
        </div>
      </div>
    </div>
  );
}

/** One-line version for busy screens: total, groups, copper sites, and a Review link. */
export function ScopeSummary({ ctx, scope }: { ctx: Context; scope: ScopeParams }) {
  const [open, setOpen] = useState(false);
  const s = ctx.scope;
  const groups = s.byGroup.filter((g) => g.key !== 'Not in a group');
  const copper = s.byConnectionType.find((b) => b.key.toLowerCase().includes('copper'))?.count ?? 0;
  return (
    <div className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-md border border-gray-200 bg-white px-3 py-2 shadow-sm">
      <MapPin className="size-4 text-green-700" />
      <span><span className="font-bold tabular-nums">{fmt(s.total)}</span> locations selected</span>
      <span className="text-xs text-gray-500">{groups.map((g) => `${g.key} ${fmt(g.count)}`).join(' · ')}{copper ? ` · ${fmt(copper)} on copper` : ''}</span>
      <button onClick={() => setOpen(true)} className="ml-auto inline-flex items-center gap-1 text-xs font-medium text-brand hover:underline"><Users className="size-3.5" />Review locations</button>
      {open && <ReviewDrawer ctx={ctx} scope={scope} onClose={() => setOpen(false)} />}
    </div>
  );
}

export default function ScopePanel({ ctx, scope }: { ctx: Context; scope: ScopeParams }) {
  const [open, setOpen] = useState(false);
  const s = ctx.scope;
  const groups = s.byGroup.filter((g) => g.key !== 'Not in a group').length;
  return (
    <section className="grid gap-4 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
      <div className="grid gap-1">
        <p className="flex items-center gap-2 text-base font-bold"><IconTile icon={MapPin} color="bg-[#3ba755]" /> Configuring for</p>
        <p className="text-2xl font-semibold tabular-nums">{fmt(s.total)} <span className="text-sm font-normal text-gray-500">locations</span></p>
        <p className="text-xs text-gray-500">
          {s.total === s.quoteTotal ? 'All locations on the quote' : `${fmt(s.total)} of ${fmt(s.quoteTotal)} on the quote`}
          {groups ? ` · ${groups} group${groups === 1 ? '' : 's'}` : ''} · selected on the ESM Locations tab
        </p>
      </div>
      <Bars title="By quote group" buckets={s.byGroup} total={s.total} />
      <Bars title="By access technology" buckets={s.byConnectionType} total={s.total} />
      <Bars title="Top cities" buckets={s.byCity} total={s.total} />
      <div className="flex gap-2">
        <button onClick={() => setOpen(true)} className={btn.neutral + ' flex-1'}><Users className="size-4" /> Review locations</button>
      </div>
      <p className="text-xs text-gray-500">To change the selection, go back to the Locations tab. Each configuration you build can target all of these locations or a subset.</p>
      {open && <ReviewDrawer ctx={ctx} scope={scope} onClose={() => setOpen(false)} />}
    </section>
  );
}

/**
 * One panel for the working cart's locations: filter by quote group, access technology and city, untick locations to take them out
 * (tick again to put them back), then Done. Server-side paging and search, so it works for thousands of locations.
 */
export function LocationsPicker({ ctx, scope, target, onDone, onClose }: { ctx: Context; scope: ScopeParams; target: Target; onDone: (t: Target, count: number) => void; onClose: () => void }) {
  const [t, setT] = useState<Target>(target);
  const [ex, setEx] = useState<Set<string>>(new Set(target.excludeIds ?? []));
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [data, setData] = useState<{ total: number; rows: Member[] }>({ total: 0, rows: [] });
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const pageSize = 25;
  useEffect(() => {
    const h = setTimeout(() => {
      setLoading(true);
      api.members(ctx.quote.id, { scope, search, page, pageSize, targetGroupIds: t.groupIds, connectionType: t.connectionType || undefined, city: t.city || undefined })
        .then((d) => setData({ total: d.total, rows: d.rows })).finally(() => setLoading(false));
    }, 250);
    return () => clearTimeout(h);
  }, [search, page, JSON.stringify([t.groupIds, t.connectionType, t.city])]);
  const pages = Math.max(1, Math.ceil(data.total / pageSize));
  const toggle = (id: string) => setEx((x) => { const n = new Set(x); if (n.has(id)) n.delete(id); else n.add(id); return n; });
  const done = async () => {
    setSaving(true);
    try {
      const ids = (await api.memberIds(ctx.quote.id, scope, { targetGroupIds: t.groupIds, connectionType: t.connectionType || undefined, city: t.city || undefined })).ids;
      const out = ids.filter((id) => ex.has(id));
      onDone({ ...t, excludeIds: out }, ids.length - out.length);
    } finally { setSaving(false); }
  };
  const sel = 'rounded-md border border-gray-300 bg-white px-2 py-1.5 text-sm';
  return (
    <div className="fixed inset-x-0 bottom-0 top-9 z-50 flex justify-end bg-black/30" onClick={onClose}>
      <div className="flex h-full w-full max-w-2xl flex-col bg-white shadow-xl" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-center justify-between border-b border-gray-200 p-4">
          <div><p className="font-semibold">Locations in this working cart</p><p className="text-xs text-gray-500">Untick a location to take it out of this working cart; tick it again to put it back.</p></div>
          <button onClick={onClose} className="rounded p-1 hover:bg-gray-100"><X className="size-5" /></button>
        </div>
        <div className="flex flex-wrap gap-2 border-b border-gray-200 p-4">
          <div className="relative min-w-[200px] flex-1"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
            <input className="w-full rounded-md border border-gray-300 py-1.5 pl-8 pr-2" placeholder="Search address, city or postcode" value={search} onChange={(e) => { setSearch(e.target.value); setPage(1); }} /></div>
          <select className={sel} value={t.groupIds[0] ?? ''} onChange={(e) => { setT({ ...t, groupIds: e.target.value ? [e.target.value] : [] }); setPage(1); }}>
            <option value="">All groups</option>{ctx.scope.byGroup.filter((g) => g.id).map((g) => <option key={g.key} value={g.id}>{g.key} ({fmt(g.count)})</option>)}
          </select>
          <select className={sel} value={t.connectionType} onChange={(e) => { setT({ ...t, connectionType: e.target.value }); setPage(1); }}>
            <option value="">Any access</option>{ctx.scope.byConnectionType.filter((b) => b.key !== 'Not set').map((b) => <option key={b.key}>{b.key}</option>)}
          </select>
          <select className={sel} value={t.city} onChange={(e) => { setT({ ...t, city: e.target.value }); setPage(1); }}>
            <option value="">Any city</option>{ctx.scope.byCity.filter((b) => b.key !== 'Not set').map((b) => <option key={b.key}>{b.key}</option>)}
          </select>
        </div>
        <div className="flex-1 overflow-auto">
          <table className="w-full text-left text-sm">
            <thead className="sticky top-0 bg-gray-50 text-xs text-gray-500"><tr><th className="w-8 p-2" /><th className="p-2">Location</th><th className="p-2">City</th><th className="p-2">Group</th><th className="p-2">Access</th></tr></thead>
            <tbody>
              {data.rows.map((m) => (
                <tr key={m.id} className={'border-t border-gray-100 ' + (ex.has(m.id) ? 'text-gray-400' : '')}>
                  <td className="p-2"><input type="checkbox" checked={!ex.has(m.id)} onChange={() => toggle(m.id)} aria-label={`Include ${m.name}`} /></td>
                  <td className="p-2">{m.name}<span className="block text-xs text-gray-500">{m.postalCode}</span></td>
                  <td className="p-2">{m.city}</td><td className="p-2">{m.group ?? '—'}</td><td className="p-2">{m.connectionType ?? 'Not checked'}</td>
                </tr>
              ))}
            </tbody>
          </table>
          {loading && <p className="flex items-center gap-2 p-4 text-gray-500"><Loader2 className="size-4 animate-spin" /> Loading…</p>}
        </div>
        <div className="flex flex-wrap items-center gap-2 border-t border-gray-200 p-3 text-xs">
          <span className="tabular-nums text-gray-700">Applies to <span className="font-semibold">{fmt(Math.max(0, data.total - ex.size))}</span> of {fmt(data.total)} locations{ex.size ? ` · ${fmt(ex.size)} taken out` : ''}</span>
          <span className="flex gap-1">
            <button disabled={page <= 1} onClick={() => setPage((p) => p - 1)} className="rounded border border-gray-300 p-1 disabled:opacity-40"><ChevronLeft className="size-4" /></button>
            <button disabled={page >= pages} onClick={() => setPage((p) => p + 1)} className="rounded border border-gray-300 p-1 disabled:opacity-40"><ChevronRight className="size-4" /></button>
          </span>
          <span className="ml-auto flex gap-2">
            <button onClick={onClose} className={btn.neutral + ' py-1 text-xs'}>Cancel</button>
            <button disabled={saving} onClick={done} className={btn.brand + ' py-1 text-xs'}>{saving ? <Loader2 className="size-3 animate-spin" /> : null}Done</button>
          </span>
        </div>
      </div>
    </div>
  );
}
