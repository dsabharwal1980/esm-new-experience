import { useEffect, useMemo, useState } from 'react';
import { X } from 'lucide-react';
import { harness, selection, type Choices } from '@/api/harness';

/** An offer (or a component) to choose: the ones on the quote first, then the catalogue as you type. Typing a name still works. */
/** Several offers on the quote, ticked as chips (comma-separated value); none ticked means all of them. */
export function OffersPicker({ choices, value, onChange }: { choices: Choices | null; value: string; onChange: (v: string) => void }) {
  const picked = value.split(',').map((x) => x.trim()).filter(Boolean);
  const offers = choices?.offers ?? [];
  const toggle = (n: string) => onChange((picked.includes(n) ? picked.filter((x) => x !== n) : [...picked, n]).join(', '));
  return (
    <div className="mt-1 flex flex-wrap gap-1.5">
      <button type="button" onClick={() => onChange('')} className={`rounded-full border px-2.5 py-1 text-xs ${picked.length === 0 ? 'border-brand bg-blue-50 font-semibold text-brand' : 'border-gray-200 text-gray-700 hover:border-brand'}`}>All offers</button>
      {offers.map((o) => (
        <button type="button" key={o.name} onClick={() => toggle(o.name)} className={`rounded-full border px-2.5 py-1 text-xs ${picked.includes(o.name) ? 'border-brand bg-blue-50 font-semibold text-brand' : 'border-gray-200 text-gray-700 hover:border-brand'}`}>{o.name}</button>
      ))}
      {offers.length === 0 && <span className="text-xs text-gray-500">Reading the offers on the quote…</span>}
    </div>
  );
}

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
export function SitesPicker({ quoteId, choices, value, onChange, emptyMeans, initialLabel }: { quoteId: string; choices: Choices | null; value: string; onChange: (v: string) => void; emptyMeans?: string; initialLabel?: string }) {
  // a value given at the start (for example the sites a prepared change was for) shows as a chip, named, and can be removed
  const [picked, setPicked] = useState<Pick[]>(() => (value ? [{ value, label: initialLabel || value }] : []));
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

/** An offer's settings, each a list of its allowed values; untouched ones keep the offer's default. The value is "Setting = value; …". */
export function SettingsPicker({ offer, value, onChange }: { offer: string; value: string; onChange: (v: string) => void }) {
  const [settings, setSettings] = useState<{ label: string; values: string[]; default?: string }[] | null>(null);
  const [picked, setPicked] = useState<Record<string, string>>({});
  useEffect(() => {
    if (!offer.trim()) { setSettings([]); return; }
    const t = setTimeout(() => harness.settingsOf(offer.trim()).then((r) => setSettings(r.settings)).catch(() => setSettings([])), 300);
    return () => clearTimeout(t);
  }, [offer]);
  useEffect(() => { if (!value) setPicked({}); }, [value]);
  const set = (label: string, v: string) => {
    const next = { ...picked, [label]: v }; if (!v) delete next[label];
    setPicked(next); onChange(Object.entries(next).map(([k, x]) => `${k} = ${x}`).join('; '));
  };
  if (!offer.trim()) return <p className="mt-1 text-xs text-gray-500">Choose the offer first; its settings appear here.</p>;
  if (settings === null) return <p className="mt-1 text-xs text-gray-500">Reading the settings…</p>;
  if (settings.length === 0) return <p className="mt-1 text-xs text-gray-500">No settings to choose for this offer.</p>;
  return (
    <div className="mt-1 grid gap-1.5 sm:grid-cols-2">
      {settings.map((st) => (
        <label key={st.label} className="grid gap-0.5 text-xs text-gray-600">{st.label}
          <select className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900" value={picked[st.label] ?? ''} onChange={(e) => set(st.label, e.target.value)}>
            <option value="">{st.default ? `${st.default} (default)` : 'Default'}</option>
            {st.values.filter((v) => v !== st.default).map((v) => <option key={v} value={v}>{v}</option>)}
          </select>
        </label>
      ))}
    </div>
  );
}

/** The promotions ESM applies to the chosen offer (ESM's own rule, the one the change is checked with), to choose one or none. */
export function PromotionPicker({ offer, value, onChange }: { quoteId?: string; offer: string; value: string; onChange: (v: string) => void }) {
  const [promos, setPromos] = useState<{ name: string; description?: string }[] | null>(null);
  const o = offer.trim();
  useEffect(() => {
    if (!o) { setPromos([]); return; }
    setPromos(null);
    const t = setTimeout(() => harness.promotionsFor(o).then(setPromos).catch(() => setPromos([])), 300);
    return () => clearTimeout(t);
  }, [o]);
  // a promotion chosen earlier that does not apply to this offer is not kept
  useEffect(() => { if (promos && value && !promos.some((p) => p.name === value)) onChange(''); }, [promos]);
  return (
    <select className="mt-1 w-full rounded border border-gray-300 bg-white px-3 py-2 text-sm" value={value} disabled={!o || promos === null} onChange={(e) => onChange(e.target.value)}>
      <option value="">{!o ? 'Choose the offer first' : promos === null ? 'Reading the promotions…' : promos.length === 0 ? 'No promotion applies to this offer' : 'No promotion'}</option>
      {(promos ?? []).map((p) => <option key={p.name} value={p.name} title={p.description}>{p.name}</option>)}
    </select>
  );
}
