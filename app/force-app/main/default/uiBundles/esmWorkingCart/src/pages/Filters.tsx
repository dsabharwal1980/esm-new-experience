import { useEffect, useRef, useState, type ReactNode } from 'react';
import { CalendarDays, Check, ChevronDown, X } from 'lucide-react';
import type { Facet } from '@/api/esmCart';
import { Fragment } from 'react';

/* ---------- dates: "added" filters work on the day a record was created, in the user's time zone ---------- */
const iso = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
export type AddedPreset = 'any' | 'today' | 'yesterday' | '7' | '30' | 'before7' | 'custom';
export const ADDED_LABEL: Record<AddedPreset, string> = { any: 'Any time', today: 'Today', yesterday: 'Yesterday', '7': 'Last 7 days', '30': 'Last 30 days', before7: 'More than 7 days ago', custom: 'Custom range' };
/**
 * Exact bounds for a preset, sent as UTC times: the start of the day in the user's own time zone, and an exclusive end.
 * So "Today" means today where the user is, whatever time zone their Salesforce user has.
 */
export function presetRange(p: AddedPreset, custom: { from?: string; to?: string } = {}): { addedFrom?: string; addedTo?: string } {
  const startOf = (n: number) => { const d = new Date(); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() - n); return d; };
  const at = (d: Date) => d.toISOString();
  const localDay = (v: string, plus = 0) => { const [y, m, dd] = v.split('-').map(Number); return at(new Date(y, m - 1, dd + plus)); };
  if (p === 'today') return { addedFrom: at(startOf(0)), addedTo: at(startOf(-1)) };
  if (p === 'yesterday') return { addedFrom: at(startOf(1)), addedTo: at(startOf(0)) };
  if (p === '7') return { addedFrom: at(startOf(6)), addedTo: at(startOf(-1)) };
  if (p === '30') return { addedFrom: at(startOf(29)), addedTo: at(startOf(-1)) };
  if (p === 'before7') return { addedTo: at(startOf(6)) };
  if (p === 'custom') return { addedFrom: custom.from ? localDay(custom.from) : undefined, addedTo: custom.to ? localDay(custom.to, 1) : undefined };
  return {};
}
/** "Today 14:05", "Yesterday 09:12" or "3 Nov 2026 10:40". */
export function addedLabel(v?: string) {
  if (!v) return '';
  const d = new Date(v), now = new Date();
  const t = d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
  const days = Math.round((new Date(iso(now)).getTime() - new Date(iso(d)).getTime()) / 86400000);
  if (days === 0) return `Today ${t}`;
  if (days === 1) return `Yesterday ${t}`;
  return `${d.toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' })} ${t}`;
}
/** Added today (the user's own day): shown as a New badge, matching the Added today filter. */
export const isRecent = (v?: string) => !!v && iso(new Date(v)) === iso(new Date());

/** Popover with a button that shows the current choice; closes on outside click. */
function Popover({ label, active, children, width = 'w-72' }: { label: ReactNode; active?: boolean; children: (close: () => void) => ReactNode; width?: string }) {
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => { const h = (e: MouseEvent) => { if (ref.current && !ref.current.contains(e.target as Node)) setOpen(false); }; document.addEventListener('mousedown', h); return () => document.removeEventListener('mousedown', h); }, []);
  return (
    <div ref={ref} className="relative">
      <button type="button" onClick={() => setOpen(!open)} className={'inline-flex max-w-[16rem] items-center gap-1 rounded border px-2 py-1.5 text-sm ' + (active ? 'border-brand bg-brand-light text-brand' : 'border-gray-300 bg-white text-gray-800')}>
        <span className="truncate">{label}</span><ChevronDown className="size-3.5 shrink-0" />
      </button>
      {open && <div className={`absolute left-0 z-30 mt-1 ${width} rounded-md border border-gray-200 bg-white p-2 shadow-lg`}>{children(() => setOpen(false))}</div>}
    </div>
  );
}

/** "Added" filter: presets plus a custom from/to range. */
export function AddedFilter({ preset, custom, onChange, noun }: { preset: AddedPreset; custom: { from?: string; to?: string }; onChange: (p: AddedPreset, c: { from?: string; to?: string }) => void; noun: string }) {
  const [c, setC] = useState(custom);
  const label = preset === 'custom' ? `Added ${custom.from || '…'} – ${custom.to || '…'}` : preset === 'any' ? 'Added: any time' : `Added: ${ADDED_LABEL[preset].toLowerCase()}`;
  return (
    <Popover label={<span className="inline-flex items-center gap-1"><CalendarDays className="size-3.5" />{label}</span>} active={preset !== 'any'}>
      {(close) => (
        <div className="grid gap-1 text-sm">
          <p className="px-1 pb-1 text-xs text-gray-500">When the {noun} was added to the quote</p>
          {(['any', 'today', 'yesterday', '7', '30', 'before7'] as AddedPreset[]).map((p) => (
            <button key={p} onClick={() => { onChange(p, {}); close(); }} className="flex items-center justify-between rounded px-2 py-1 text-left hover:bg-gray-50">
              {ADDED_LABEL[p]}{preset === p && <Check className="size-4 text-brand" />}
            </button>
          ))}
          <div className="mt-1 grid gap-1 border-t border-gray-100 px-1 pt-2">
            <span className="text-xs font-medium text-gray-600">Custom range</span>
            <div className="flex items-center gap-1">
              <input type="date" value={c.from ?? ''} onChange={(e) => setC({ ...c, from: e.target.value })} className="w-full rounded border border-gray-300 px-1 py-1 text-xs" aria-label="Added from" />
              <span className="text-gray-400">–</span>
              <input type="date" value={c.to ?? ''} onChange={(e) => setC({ ...c, to: e.target.value })} className="w-full rounded border border-gray-300 px-1 py-1 text-xs" aria-label="Added to" />
            </div>
            <button disabled={!c.from && !c.to} onClick={() => { onChange('custom', c); close(); }} className="mt-1 rounded border border-brand bg-brand px-2 py-1 text-xs font-medium text-white disabled:opacity-40">Apply range</button>
          </div>
        </div>
      )}
    </Popover>
  );
}

/** Multi-select list with search and counts. */
export function MultiSelect({ label, options, value, onChange, single = false, searchable = true, placeholder, hint }: { label: string; options: Facet[]; value: string[]; onChange: (v: string[]) => void; single?: boolean; searchable?: boolean; placeholder?: string; hint?: string }) {
  const [q, setQ] = useState('');
  const key = (o: Facet) => o.id ?? o.name;
  const shown = options.filter((o) => !q || o.name.toLowerCase().includes(q.toLowerCase()));
  const names = options.filter((o) => value.includes(key(o))).map((o) => o.name);
  const text = names.length === 0 ? label : names.length === 1 ? `${label}: ${names[0]}` : `${label}: ${names.length} selected`;
  return (
    <Popover label={text} active={value.length > 0}>
      {(close) => (
        <div className="grid gap-1 text-sm">
          {hint && <p className="px-1 pb-1 text-xs text-gray-500">{hint}</p>}
          {searchable && options.length > 8 && <input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder={placeholder ?? `Search ${label.toLowerCase()}`} className="rounded border border-gray-300 px-2 py-1 text-sm" />}
          <div className="max-h-64 overflow-auto">
            {shown.length === 0 && <p className="p-2 text-xs text-gray-500">Nothing to choose from.</p>}
            {shown.map((o) => {
              const on = value.includes(key(o));
              return (
                <button key={key(o)} onClick={() => { if (single) { onChange(on ? [] : [key(o)]); close(); } else onChange(on ? value.filter((v) => v !== key(o)) : [...value, key(o)]); }}
                  className="flex w-full items-center gap-2 rounded px-2 py-1 text-left hover:bg-gray-50">
                  <span className={'flex size-4 shrink-0 items-center justify-center rounded-' + (single ? 'full' : 'sm') + ' border ' + (on ? 'border-brand bg-brand text-white' : 'border-gray-400')}>{on && <Check className="size-3" />}</span>
                  <span className="flex-1 truncate">{o.name}</span>{Number.isFinite(o.count) && <span className="tabular-nums text-xs text-gray-500">{o.count.toLocaleString()}</span>}
                </button>
              );
            })}
          </div>
          {value.length > 0 && <button onClick={() => onChange([])} className="justify-self-start px-2 text-xs text-brand hover:underline">Clear</button>}
        </div>
      )}
    </Popover>
  );
}

/** Active filters as removable chips, with Clear all. */
export function FilterChips({ chips, onClearAll }: { chips: { key: string; label: string; onRemove: () => void }[]; onClearAll: () => void }) {
  if (!chips.length) return null;
  return (
    <div className="flex flex-wrap items-center gap-1.5 text-xs">
      <span className="text-gray-500">Filtered by</span>
      {chips.map((c) => (
        <span key={c.key} className="inline-flex items-center gap-1 rounded-full border border-brand/30 bg-brand-light px-2 py-0.5 text-brand">
          {c.label}<button onClick={c.onRemove} title={`Remove ${c.label}`} className="rounded-full hover:bg-brand/10"><X className="size-3" /></button>
        </span>
      ))}
      <button onClick={onClearAll} className="ml-1 text-brand hover:underline">Clear all</button>
    </div>
  );
}

/** Sort dropdown. */
export function SortSelect({ value, options, onChange }: { value: string; options: [string, string][]; onChange: (v: string) => void }) {
  return (
    <label className="inline-flex items-center gap-1 text-xs text-gray-600">Sort
      <select value={value} onChange={(e) => onChange(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900">
        {options.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
      </select>
    </label>
  );
}

/** Highlights every search word in a text, so it is clear why a row matched. */
export function Hl({ text, words }: { text?: string | null; words: string[] }) {
  const t = text ?? '';
  const ws = words.filter((w) => w.length > 0);
  if (!t || !ws.length) return <>{t}</>;
  const re = new RegExp(`(${ws.map((w) => w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).join('|')})`, 'ig');
  return <>{t.split(re).map((part, i) => (i % 2 === 1 ? <mark key={i} className="rounded-sm bg-yellow-100 px-0.5 text-inherit">{part}</mark> : <Fragment key={i}>{part}</Fragment>))}</>;
}
export const words = (q: string) => q.trim().split(/\s+/).filter(Boolean).slice(0, 5);

/** Quick views: one click sets a useful combination of filters. */
export function QuickViews<T extends string>({ views, active, onPick }: { views: { id: T; label: string }[]; active?: T | null; onPick: (id: T) => void }) {
  return (
    <div className="flex flex-wrap items-center gap-1.5 text-xs">
      <span className="text-gray-500">Quick views</span>
      {views.map((v) => (
        <button key={v.id} onClick={() => onPick(v.id)} className={'rounded-full border px-2.5 py-0.5 ' + (active === v.id ? 'border-brand bg-brand text-white' : 'border-gray-300 bg-white text-gray-700 hover:border-brand hover:text-brand')}>{v.label}</button>
      ))}
    </div>
  );
}

/** Downloads rows as a CSV file that opens in Excel. */
export function downloadCsv(name: string, header: string[], rows: (string | number | null | undefined)[][]) {
  const esc = (v: string | number | null | undefined) => { const s = v == null ? '' : String(v); return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s; };
  const csv = '\ufeff' + [header, ...rows].map((r) => r.map(esc).join(',')).join('\r\n');
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
  a.download = name; document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}
