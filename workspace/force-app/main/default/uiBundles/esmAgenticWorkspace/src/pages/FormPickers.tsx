import { useEffect, useMemo, useState } from 'react';
import { X } from 'lucide-react';
import { harness, selection, type Choices } from '@/api/harness';

/** An offer (or a component) to choose: the ones on the quote first, then the catalogue as you type. Typing a name still works. */
export function OfferPicker({ quoteId, choices, withComponents, value, onChange, placeholder }: { quoteId: string; choices: Choices | null; withComponents?: boolean; value: string; onChange: (v: string) => void; placeholder?: string }) {
  const [found, setFound] = useState<{ name: string; family?: string }[]>([]);
  useEffect(() => {
    const q = value.trim();
    if (q.length < 2) { setFound([]); return; }
    const t = setTimeout(() => harness.offerSearch(quoteId, q).then(setFound).catch(() => setFound([])), 250);
    return () => clearTimeout(t);
  }, [quoteId, value]);
  const onQuote = [...(choices?.offers ?? []), ...(withComponents ? choices?.components ?? [] : [])];
  const id = useMemo(() => 'offers-' + Math.random().toString(36).slice(2), []);
  const names = new Set(onQuote.map((o) => o.name));
  return (
    <>
      <input list={id} className="mt-1 w-full rounded border border-gray-300 px-3 py-2 text-sm" value={value} onChange={(e) => onChange(e.target.value)} placeholder={placeholder ?? 'Choose or type an offer'} />
      <datalist id={id}>
        {onQuote.map((o) => <option key={'q' + o.name} value={o.name}>{`On this quote · ${o.lines} line${o.lines === 1 ? '' : 's'}`}</option>)}
        {found.filter((f) => !names.has(f.name)).map((f) => <option key={'c' + f.name} value={f.name}>{`Catalogue${f.family ? ' · ' + f.family : ''}`}</option>)}
      </datalist>
      {onQuote.length > 0 && !value && (
        <div className="mt-1 flex flex-wrap gap-1">
          {onQuote.slice(0, 6).map((o) => <button type="button" key={o.name} className="rounded-full border border-gray-200 px-2 py-0.5 text-xs text-gray-700 hover:border-brand hover:text-brand" onClick={() => onChange(o.name)}>{o.name}</button>)}
        </div>
      )}
    </>
  );
}

type Pick = { value: string; label: string };

/** Which sites: tick All, what is selected on screen, quote groups, towns, access types or single sites. The value is the words the harness reads ("group:Retail store, city:Leeds"). */
export function SitesPicker({ quoteId, choices, value, onChange, emptyMeans }: { quoteId: string; choices: Choices | null; value: string; onChange: (v: string) => void; emptyMeans?: string }) {
  const [picked, setPicked] = useState<Pick[]>([]);
  const [search, setSearch] = useState('');
  const [sites, setSites] = useState<{ id: string; name: string; city?: string }[]>([]);
  useEffect(() => { if (!value) setPicked([]); }, [value]);
  useEffect(() => {
    if (search.trim().length < 2) { setSites([]); return; }
    const t = setTimeout(() => harness.sites(quoteId, search.trim()).then((d) => setSites(d.sites.slice(0, 12))).catch(() => setSites([])), 250);
    return () => clearTimeout(t);
  }, [quoteId, search]);
  const set = (next: Pick[]) => { setPicked(next); onChange(next.map((p) => p.value).join(', ')); };
  const add = (p: Pick) => { if (!picked.some((x) => x.value === p.value)) set([...picked.filter((x) => x.value !== 'all'), p]); };
  const sel = selection.get();
  const opt = (v: string, l: string, n?: number) => <option key={v} value={v}>{l}{n != null ? ` (${n} site${n === 1 ? '' : 's'})` : ''}</option>;
  return (
    <div className="mt-1 grid gap-1.5">
      {picked.length > 0 && (
        <div className="flex flex-wrap gap-1">
          {picked.map((p) => <span key={p.value} className="inline-flex items-center gap-1 rounded-full bg-blue-50 px-2 py-0.5 text-xs text-brand">{p.label}<button type="button" aria-label={`Remove ${p.label}`} onClick={() => set(picked.filter((x) => x.value !== p.value))}><X className="size-3" /></button></span>)}
        </div>
      )}
      <select className="w-full rounded border border-gray-300 bg-white px-3 py-2 text-sm" value="" onChange={(e) => {
        const v = e.target.value; if (!v) return;
        const l = e.target.selectedOptions[0]?.text ?? v;
        if (v === 'all') set([{ value: 'all', label: 'All sites' }]); else add({ value: v, label: l });
      }}>
        <option value="">{picked.length ? 'Add more sites…' : emptyMeans ? `Choose sites (empty means ${emptyMeans})` : 'Choose sites…'}</option>
        {opt('all', 'All sites', choices?.total)}
        {sel.length > 0 && opt('selected', `Selected on screen (${sel.length})`)}
        {(choices?.groups ?? []).length > 0 && <optgroup label="Quote groups">{choices!.groups.map((g) => opt('group:' + g.name, g.name, g.sites))}</optgroup>}
        {(choices?.cities ?? []).length > 0 && <optgroup label="Towns">{choices!.cities.map((c) => opt('city:' + c.name, c.name, c.sites))}</optgroup>}
        {(choices?.access ?? []).length > 0 && <optgroup label="Access">{choices!.access.map((a) => opt(a.name === 'Not checked' ? 'not checked' : 'access:' + a.name, a.name, a.sites))}</optgroup>}
      </select>
      <input className="w-full rounded border border-gray-300 px-3 py-1.5 text-sm" value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Or find a site: name, street, town or postcode" />
      {sites.length > 0 && (
        <ul className="max-h-36 overflow-y-auto rounded border border-gray-100">
          {sites.map((x) => <li key={x.id}><button type="button" className="w-full px-2 py-1 text-left text-xs hover:bg-gray-50" onClick={() => { add({ value: x.id, label: x.name }); setSearch(''); }}>{x.name}{x.city ? ` · ${x.city}` : ''}</button></li>)}
        </ul>
      )}
    </div>
  );
}
