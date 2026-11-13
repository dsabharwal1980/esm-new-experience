import { useMemo, useState } from 'react';
import { Search, SlidersHorizontal, X } from 'lucide-react';
import type { LineSetting } from '@/api/esmCart';
import { Hl } from './Filters';

const has = (s: LineSetting, ws: string[]) => ws.length > 0 && ws.some((w) => `${s.label} ${s.value}`.toLowerCase().includes(w.toLowerCase()));

/**
 * The few settings that say what a line is: the ones the search matched first, then the offer's own, then its items'.
 * One per setting name, so a bundle shows "10 Gbps · Enterprise HA · Dual" rather than repeating itself.
 */
export function keySettings(settings: LineSetting[] = [], ws: string[] = [], max = 4): LineSetting[] {
  const order = [...settings.filter((s) => has(s, ws)), ...settings.filter((s) => s.root), ...settings.filter((s) => !s.root)];
  const seen = new Set<string>(); const out: LineSetting[] = [];
  for (const s of order) { if (seen.has(s.label)) continue; seen.add(s.label); out.push(s); if (out.length >= max) break; }
  return out;
}

/** One quiet line under the offer name: the key values (name on hover) and a link to every setting. */
export function KeySettingsLine({ settings = [], ws, open, onToggle }: { settings?: LineSetting[]; ws: string[]; open: boolean; onToggle: () => void }) {
  if (!settings.length) return null;
  const keys = keySettings(settings, ws);
  const matched = settings.filter((s) => has(s, ws));
  return (
    <div className="ml-5 mt-0.5 grid gap-0.5 text-[11px] leading-snug">
      <p className="flex flex-wrap items-center gap-x-1 text-gray-700">
        {keys.map((s, i) => (
          <span key={i} title={`${s.label}${s.root ? '' : ` · ${s.item}`}`} className="whitespace-nowrap">{i > 0 && <span className="mr-1 text-gray-300">·</span>}<Hl text={s.value} words={ws} /></span>
        ))}
        <button onClick={onToggle} aria-expanded={open} className="ml-1 inline-flex items-center gap-0.5 whitespace-nowrap font-medium text-brand hover:underline">
          <SlidersHorizontal className="size-3" />{open ? 'Hide settings' : `All ${settings.length} setting${settings.length === 1 ? '' : 's'}`}
        </button>
      </p>
      {matched.length > 0 && !open && <p className="text-gray-500">Matches {matched.slice(0, 2).map((s, i) => <span key={i}>{i > 0 && ', '}{s.label} <b className="font-semibold text-gray-800"><Hl text={s.value} words={ws} /></b>{s.root ? '' : ` (${s.item})`}</span>)}{matched.length > 2 ? ` and ${matched.length - 2} more` : ''}</p>}
    </div>
  );
}

/** An item's own settings in one line, for the item rows when a line is expanded. */
export function ItemSettings({ settings = [], item, ws }: { settings?: LineSetting[]; item: string; ws: string[] }) {
  const own = settings.filter((s) => s.item === item);
  if (!own.length) return null;
  return (
    <span className="mt-0.5 block text-[11px] leading-snug text-gray-500">
      {own.map((s, i) => <span key={i} className="whitespace-nowrap">{i > 0 && <span className="mx-1 text-gray-300">·</span>}{s.label} <span className="font-medium text-gray-800"><Hl text={s.value} words={ws} /></span></span>)}
    </span>
  );
}

/**
 * Every setting of the line, opened in place under the row (no side panel): the offer first, then each item,
 * as a calm grid of name and value, with its own find box. Values the main search matched stay highlighted.
 */
export function SettingsSheet({ settings = [], title, ws, onClose }: { settings?: LineSetting[]; title: string; ws: string[]; onClose: () => void }) {
  const [q, setQ] = useState('');
  const fw = q.trim() ? q.trim().split(/\s+/) : [];
  const all = [...ws, ...fw];
  const groups = useMemo(() => {
    const m = new Map<string, { root: boolean; rows: LineSetting[] }>();
    settings.forEach((s) => { const g = m.get(s.item) ?? { root: s.root, rows: [] }; g.rows.push(s); m.set(s.item, g); });
    return [...m.entries()];
  }, [settings]);
  const shown = groups.map(([item, g]) => [item, { ...g, rows: fw.length ? g.rows.filter((s) => fw.every((w) => `${item} ${s.label} ${s.value}`.toLowerCase().includes(w.toLowerCase()))) : g.rows }] as const).filter(([, g]) => g.rows.length);
  return (
    <div className="mx-2 mb-2 grid gap-3 rounded-xl border border-gray-200 bg-white p-3 shadow-sm">
      <div className="flex flex-wrap items-center gap-2">
        <SlidersHorizontal className="size-4 text-brand" />
        <p className="min-w-0 flex-1 truncate text-sm font-semibold text-gray-900">{title}<span className="ml-2 text-xs font-normal text-gray-500">{settings.length} setting{settings.length === 1 ? '' : 's'} across {groups.length} product{groups.length === 1 ? '' : 's'}</span></p>
        <label className="relative w-56"><Search className="absolute left-2 top-1.5 size-3.5 text-gray-400" />
          <input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder="Find a setting or value" className="w-full rounded border border-gray-300 py-1 pl-7 pr-2 text-xs" /></label>
        <button onClick={onClose} title="Close" className="rounded p-1 text-gray-500 hover:bg-gray-100"><X className="size-4" /></button>
      </div>
      {shown.length === 0 && <p className="text-xs text-gray-500">No setting matches “{q}”.</p>}
      {shown.map(([item, g]) => (
        <div key={item} className="grid gap-1.5">
          <p className={'text-xs ' + (g.root ? 'font-semibold text-gray-900' : 'font-medium text-gray-700')}>{g.root ? item : <><span className="mr-1 text-gray-400">└</span>{item}</>}</p>
          <div className="grid grid-cols-[repeat(auto-fill,minmax(11rem,1fr))] gap-1.5">
            {g.rows.map((s, i) => (
              <div key={i} className={'rounded-lg border px-2.5 py-1.5 ' + (has(s, all) ? 'border-amber-300 bg-amber-50' : 'border-gray-100 bg-gray-50')}>
                <p className="truncate text-[10px] uppercase tracking-wide text-gray-500" title={s.label}><Hl text={s.label} words={all} /></p>
                <p className="truncate text-sm font-semibold text-gray-900" title={s.value}><Hl text={s.value} words={all} /></p>
              </div>
            ))}
          </div>
        </div>
      ))}
    </div>
  );
}

/** For the CSV export: every setting as "Item › Name: value". */
export const settingsText = (settings: LineSetting[] = []) => settings.map((s) => `${s.root ? '' : `${s.item} › `}${s.label}: ${s.value}`).join('; ');
