import { useEffect, useState } from 'react';
import { MapPin, Search, X } from 'lucide-react';
import { harness, type SiteRowLite } from '@/api/harness';

/**
 * The sites a request is about. Ticking groups or sites makes them the selection: "remove these", "add Static IP to the selected sites"
 * or a change form left on "selected" then means exactly them. The selection goes with every request until it is cleared.
 */
export default function SitePicker({ quoteId, picked, onChange }: { quoteId: string; picked: string[]; onChange: (ids: string[], label: string) => void }) {
  const [search, setSearch] = useState('');
  const [data, setData] = useState<{ groups: { id: string; name: string; sites: number }[]; sites: SiteRowLite[]; total: number } | null>(null);
  const [open, setOpen] = useState(false);
  const [names, setNames] = useState<Record<string, string>>({});
  useEffect(() => {
    if (!open) return;
    const t = setTimeout(() => harness.sites(quoteId, search).then((d) => { setData(d); setNames((n) => ({ ...n, ...Object.fromEntries([...d.groups.map((g) => [g.id, `${g.name} (${g.sites})`]), ...d.sites.map((x) => [x.id, x.name])]) })); }).catch(() => undefined), 200);
    return () => clearTimeout(t);
  }, [quoteId, search, open]);
  const toggle = (id: string) => {
    const next = picked.includes(id) ? picked.filter((x) => x !== id) : [...picked, id];
    onChange(next, label(next));
  };
  const label = (ids: string[]) => ids.length === 0 ? '' : ids.length === 1 ? names[ids[0]] ?? '1 selected' : `${ids.length} selected`;

  return (
    <div className="grid gap-1">
      <button className="flex items-center gap-1.5 text-left text-xs font-semibold uppercase tracking-wide text-gray-500 hover:text-gray-700" onClick={() => setOpen(!open)}>
        <MapPin className="size-3.5" />Sites{picked.length > 0 && <span className="rounded-full bg-blue-50 px-1.5 text-[11px] font-semibold normal-case text-brand">{picked.length} selected</span>}
        <span className="ml-auto text-[11px] font-normal normal-case text-brand">{open ? 'Hide' : 'Choose'}</span>
      </button>
      {open && (
        <div className="grid gap-1">
          <label className="relative block"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
            <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Site, street, town or postcode" className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" /></label>
          {picked.length > 0 && <button className="inline-flex items-center gap-1 justify-self-start text-xs text-gray-500 hover:underline" onClick={() => onChange([], '')}><X className="size-3" />Clear the selection</button>}
          {!search && (data?.groups ?? []).map((g) => (
            <label key={g.id} className="flex items-center gap-2 rounded px-2 py-1 hover:bg-gray-50">
              <input type="checkbox" checked={picked.includes(g.id)} onChange={() => toggle(g.id)} />
              <span className="min-w-0 flex-1 truncate font-medium">{g.name}</span><span className="text-[11px] text-gray-500">{g.sites} sites</span>
            </label>
          ))}
          <div className="max-h-64 overflow-y-auto">
            {(data?.sites ?? []).map((x) => (
              <label key={x.id} className="flex items-start gap-2 rounded px-2 py-1 hover:bg-gray-50">
                <input type="checkbox" className="mt-1" checked={picked.includes(x.id)} onChange={() => toggle(x.id)} />
                <span className="min-w-0 flex-1"><span className="block truncate">{x.name}</span>
                  <span className="block truncate text-[11px] text-gray-500">{[x.street, x.city, x.postcode].filter(Boolean).join(', ')}{x.group ? ` · ${x.group}` : ''}</span></span>
              </label>
            ))}
          </div>
          {data && data.sites.length < data.total && <p className="px-2 text-[11px] text-gray-500">Showing {data.sites.length} of {data.total.toLocaleString()} sites; search to find others, or tick a group.</p>}
        </div>
      )}
    </div>
  );
}
