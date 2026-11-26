import { useMemo, useState, type ReactElement } from 'react';
import { Search, ChevronRight, Check, Plus, LayoutTemplate, Tag, Pencil, Info, X, Loader2, SlidersHorizontal } from 'lucide-react';
import type { CartTemplate, TemplateProduct } from './esmCart';
import { btn } from './ui';

const money = (n?: number | null) => (n == null ? '—' : Number(n).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 }));

/**
 * Cart Templates tab (as in ESM): approved templates for this quote's price list. A template is a pre-configured set of products
 * with their attribute values, promotions and price adjustments. Apply Template puts it in the active configuration; Configure & price
 * (ESM: Add to Configuration Cart) brings it into the working cart together with any products added from the Products tab.
 */
export default function CartTemplates({ templates, loading, error, selectedIds, onToggle, configName }: {
  templates: CartTemplate[]; loading: boolean; error?: string; selectedIds: string[]; onToggle: (t: CartTemplate) => void;
  availability?: (t: CartTemplate) => { ok: number; total: number; reason?: string } | null; configName?: string;
}) {
  const [search, setSearch] = useState('');
  const [category, setCategory] = useState('All');
  const [tags, setTags] = useState<string[]>([]);
  const [mrc, setMrc] = useState<{ min: string; max: string }>({ min: '', max: '' });
  const [otc, setOtc] = useState<{ min: string; max: string }>({ min: '', max: '' });
  const [open, setOpen] = useState<string | null>(null);

  const categories = useMemo(() => Array.from(new Set(templates.map((t) => t.category || 'Uncategorised'))).sort(), [templates]);
  const allTags = useMemo(() => Array.from(new Set(templates.flatMap((t) => t.tags))).sort(), [templates]);
  const inRange = (v: number | undefined, r: { min: string; max: string }) => (r.min === '' || (v ?? 0) >= Number(r.min)) && (r.max === '' || (v ?? 0) <= Number(r.max));
  const q = search.trim().toLowerCase();
  const list = templates.filter((t) => (category === 'All' || (t.category || 'Uncategorised') === category)
    && tags.every((x) => t.tags.includes(x)) && inRange(t.recurring, mrc) && inRange(t.oneTime, otc)
    && (!q || [t.name, t.description, t.category, ...t.tags, ...t.products.map((p) => p.name)].join(' ').toLowerCase().includes(q)));
  const chip = (on: boolean) => 'rounded-full border px-2.5 py-1 text-xs ' + (on ? 'border-brand bg-brand text-white' : 'border-gray-300 bg-white hover:border-brand');

  return (
    <div className="grid gap-4 xl:grid-cols-[240px_minmax(0,1fr)]">
      {/* LEFT RAIL: search and filters, as on the Products tab */}
      <aside className="grid content-start gap-4 xl:sticky xl:top-2 xl:max-h-[calc(100vh-1rem)] xl:self-start xl:overflow-y-auto">
        <section className="grid gap-4 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
          <div className="relative"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
            <input className="w-full rounded border border-gray-300 bg-white py-1.5 pl-8 pr-2" placeholder="Search templates by name, description or tag" value={search} onChange={(e) => setSearch(e.target.value)} /></div>
          <div className="grid gap-0.5">
            <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Category</p>
            {['All', ...categories].map((c) => (
              <button key={c} onClick={() => setCategory(c)} className={'flex items-center gap-2 rounded px-1.5 py-1 text-left ' + (category === c ? 'bg-blue-50 font-semibold text-brand' : 'hover:bg-gray-50')}>
                <span className="flex-1">{c === 'All' ? 'All templates' : c}</span>
                <span className="text-xs tabular-nums text-gray-500">{c === 'All' ? templates.length : templates.filter((t) => (t.category || 'Uncategorised') === c).length}</span>
              </button>
            ))}
          </div>
          {allTags.length > 0 && (
            <div className="grid gap-1.5 border-t border-gray-200 pt-3">
              <p className="flex items-center justify-between text-xs font-semibold uppercase tracking-wide text-gray-500">Tags{tags.length > 0 && <button onClick={() => setTags([])} className="font-normal normal-case text-brand hover:underline">Clear</button>}</p>
              <div className="flex flex-wrap gap-1">{allTags.map((x) => <button key={x} onClick={() => setTags((t) => (t.includes(x) ? t.filter((y) => y !== x) : [...t, x]))} className={chip(tags.includes(x))}>{x}</button>)}</div>
            </div>
          )}
          {([['Monthly total', mrc, setMrc], ['One-time total', otc, setOtc]] as const).map(([label, r, set]) => (
            <div key={label} className="grid gap-1.5 border-t border-gray-200 pt-3">
              <p className="flex items-center justify-between text-xs font-medium text-gray-700">{label}{(r.min !== '' || r.max !== '') && <button onClick={() => set({ min: '', max: '' })} className="font-normal text-brand hover:underline">Any</button>}</p>
              <div className="flex items-center gap-1 text-xs">
                <input inputMode="decimal" className="w-20 rounded border border-gray-300 px-2 py-1" placeholder="Min" value={r.min} onChange={(e) => set({ ...r, min: e.target.value.replace(/[^0-9.]/g, '') })} />
                <span className="text-gray-500">to</span>
                <input inputMode="decimal" className="w-20 rounded border border-gray-300 px-2 py-1" placeholder="Max" value={r.max} onChange={(e) => set({ ...r, max: e.target.value.replace(/[^0-9.]/g, '') })} />
              </div>
            </div>
          ))}
          <p className="flex items-start gap-1 border-t border-gray-200 pt-3 text-xs text-gray-500"><Info className="mt-0.5 size-3 shrink-0" />Approved templates for this quote's price list. A template brings in products with their options, promotions and price adjustments already set.</p>
        </section>
      </aside>

      {/* TEMPLATES: ESM's table, with full text and visible actions */}
      <section className="grid min-w-0 content-start gap-3">
        <div className="flex flex-wrap items-baseline justify-between gap-2">
          <div><p className="flex items-center gap-1 text-xs text-gray-500"><LayoutTemplate className="size-3" />Cart Templates</p><h2 className="text-lg font-bold">{category === 'All' ? 'All templates' : category}</h2></div>
          <span className="text-xs text-gray-600">Showing <span className="font-semibold text-gray-900">{list.length}</span> of {templates.length}</span>
        </div>
        {(tags.length > 0 || search) && <div className="flex flex-wrap gap-1.5">
          {search && <button onClick={() => setSearch('')} className="inline-flex items-center gap-1 rounded-full border border-gray-300 bg-white px-2.5 py-0.5 text-xs">“{search}”<X className="size-3" /></button>}
          {tags.map((x) => <button key={x} onClick={() => setTags((t) => t.filter((y) => y !== x))} className="inline-flex items-center gap-1 rounded-full border border-gray-300 bg-white px-2.5 py-0.5 text-xs">Tag: {x}<X className="size-3" /></button>)}
        </div>}
        {loading ? <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Loading templates…</p>
          : error ? <p className="text-red-700">{error}</p>
          : (
          <div className="overflow-x-auto rounded-md border border-gray-200 bg-white shadow-sm">
            <table className="w-full text-left text-sm">
              <thead className="bg-gray-50 text-xs font-semibold text-gray-700">
                <tr><th className="p-2 pl-3">Name and description</th><th className="p-2">Category</th><th className="p-2 text-right">One-time total</th><th className="p-2 text-right">Monthly total</th><th className="p-2">Tags</th><th className="p-2 pr-3 text-right">Actions</th></tr>
              </thead>
              <tbody>
                {list.map((t) => {
                  const on = selectedIds.includes(t.id); const isOpen = open === t.id;
                  const presets = t.lines.reduce((n, l) => n + l.options.filter((o) => o.preset).length, 0);
                  return [
                    <tr key={t.id} className={'border-t border-gray-200 align-top ' + (on ? 'bg-blue-50/60' : '')}>
                      <td className="min-w-[240px] p-2 pl-3">
                        <p className="font-semibold text-gray-900">{t.name}</p>
                        {t.description && <p className="text-xs text-gray-600">{t.description}</p>}
                        <p className="mt-1 text-xs text-gray-500">{t.products.length} product{t.products.length === 1 ? '' : 's'}{presets ? ` · ${presets} option${presets === 1 ? '' : 's'} pre-set` : ''}{t.promotions.length ? ` · ${t.promotions.length} promotion${t.promotions.length === 1 ? '' : 's'}` : ''}{t.adjustedLines ? ` · ${t.adjustedLines} price adjustment${t.adjustedLines === 1 ? '' : 's'}` : ''}</p>
                      </td>
                      <td className="p-2">{t.category ?? '—'}</td>
                      <td className="whitespace-nowrap p-2 pl-4 text-right tabular-nums">{money(t.oneTime)}</td>
                      <td className="whitespace-nowrap p-2 pl-4 text-right tabular-nums">{money(t.recurring)}</td>
                      <td className="p-2"><div className="flex max-w-[180px] flex-wrap gap-1">{t.tags.length ? t.tags.map((x) => <button key={x} title={`Show templates tagged ${x}`} onClick={() => setTags((cur) => (cur.includes(x) ? cur : [...cur, x]))} className={'rounded px-1.5 py-0.5 text-xs ' + (tags.includes(x) ? 'bg-brand text-white' : 'bg-gray-100 text-gray-700 hover:bg-gray-200')}>{x}</button>) : <span className="text-xs text-gray-400">—</span>}</div></td>
                      <td className="p-2 pr-3">
                        <div className="flex flex-col items-end gap-1.5">
                          <button onClick={() => onToggle(t)} className={(on ? btn.neutral : btn.brand) + ' whitespace-nowrap px-2 py-1 text-xs'}>{on ? <><Check className="size-3" />Applied · remove</> : <><Plus className="size-3" />Apply Template</>}</button>
                          <button onClick={() => setOpen(isOpen ? null : t.id)} className="inline-flex items-center gap-1 whitespace-nowrap text-xs text-brand hover:underline"><ChevronRight className={'size-3 transition-transform ' + (isOpen ? 'rotate-90' : '')} />{isOpen ? 'Hide details' : 'View details'}</button>
                        </div>
                      </td>
                    </tr>,
                    isOpen && <tr key={t.id + '-d'} className="border-t border-gray-100 bg-gray-50"><td colSpan={6} className="p-3 pl-3"><TemplateDetails t={t} /></td></tr>,
                  ];
                })}
                {!list.length && <tr><td colSpan={6} className="p-4 text-gray-500">No templates match. Templates must be approved and use this quote's price list.</td></tr>}
              </tbody>
            </table>
          </div>
        )}
        {selectedIds.length > 0 && configName && <p className="text-xs text-gray-600"><Check className="mr-1 inline size-3 text-green-700" />Applied templates are listed in {configName} on the right. Use Configure &amp; price to bring them, and any products, into the working cart.</p>}
      </section>
    </div>
  );
}

/** What the template brings in: every product and component with the options it sets, plus promotions and price adjustments. */
export function TemplateDetails({ t }: { t: CartTemplate }) {
  const children = (ref: string) => t.lines.filter((l) => l.parentRef === ref);
  const row = (l: TemplateProduct, depth: number): ReactElement => (
    <div key={l.ref} className="grid gap-1" style={{ marginLeft: depth * 20 }}>
      <div className="flex flex-wrap items-baseline gap-x-3">
        <span className="font-medium">{l.quantity > 1 ? `${l.quantity} × ` : ''}{l.name}</span>
        <span className="text-xs tabular-nums text-gray-600">{money(l.recurring)}/mo{l.oneTime ? ` · ${money(l.oneTime)} one-time` : ''}</span>
        {l.adjusted && <span className="inline-flex items-center gap-1 rounded border border-gray-300 bg-white px-1.5 text-xs"><Pencil className="size-3" />Price adjustment included</span>}
      </div>
      {l.options.length > 0 && (
        <div className="flex flex-wrap gap-1">
          {l.options.map((o) => (
            <span key={o.label} title={o.preset ? `Set by the template (catalog default: ${o.defaultValue ?? 'none'})` : 'Catalog default'}
              className={'rounded px-1.5 py-0.5 text-xs ' + (o.preset ? 'border border-blue-200 bg-blue-50 text-blue-900' : 'bg-white text-gray-700 ring-1 ring-gray-200')}>
              {o.preset && <SlidersHorizontal className="mr-0.5 inline size-3" />}{o.label}: <span className="font-medium">{o.value}</span>
            </span>
          ))}
        </div>
      )}
      {children(l.ref).map((c) => row(c, depth + 1))}
    </div>
  );
  const roots = t.lines.filter((l) => !l.parentRef);
  return (
    <div className="grid gap-3 text-sm">
      <div className="grid gap-3">{roots.map((l) => row(l, 0))}</div>
      {t.promotions.length > 0 && <p className="flex flex-wrap items-center gap-1 text-xs"><span className="text-gray-600">Promotions included:</span>{t.promotions.map((p) => <span key={p} className="inline-flex items-center gap-1 rounded bg-blue-50 px-1.5 py-0.5 text-blue-900"><Tag className="size-3" />{p}</span>)}</p>}
      <div className="flex flex-wrap gap-x-4 gap-y-1 border-t border-gray-200 pt-2 text-xs text-gray-600">
        <span><SlidersHorizontal className="mr-1 inline size-3 text-blue-800" />Highlighted options are pre-set by the template; the others are catalog defaults. All can be changed in the working cart.</span>
        <span><Info className="mr-1 inline size-3" />Not part of a template: locations, and discounts on the Enterprise Quote. Prices shown are before the quote's discounts.</span>
      </div>
    </div>
  );
}
