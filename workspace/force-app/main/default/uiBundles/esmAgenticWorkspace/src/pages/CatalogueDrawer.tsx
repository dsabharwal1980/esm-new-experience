import { Fragment, useEffect, useMemo, useState } from 'react';
import { ChevronDown, ChevronRight, Loader2, Search, X } from 'lucide-react';
import { harness, type CatalogueRow } from '@/api/harness';
import { btn } from './ui';

/**
 * The catalogue: what is available to sell, in one place, without asking or typing names. It slides over the screen and closes again,
 * so it adds nothing to the left panel or the centre. Each row opens for the full detail; on a quote, each row has the one action that
 * uses it there (the change is prepared and priced as usual, nothing is applied from here).
 */
export type CatalogueAction =
  | { kind: 'form'; capability: string; values: Record<string, string>; label: string }
  | { kind: 'prepare'; capability: string; inputs: Record<string, unknown>; label: string }
  | { kind: 'openQuote'; quoteId: string; ask: string };

type Tab = 'products' | 'promotions' | 'templates' | 'discounts';
const TABS: { id: Tab; label: string }[] = [
  { id: 'products', label: 'Products' }, { id: 'promotions', label: 'Promotions' }, { id: 'templates', label: 'Cart templates' }, { id: 'discounts', label: 'Discounts' },
];
const money = (v: unknown) => (typeof v === 'number' && v > 0 ? new Intl.NumberFormat(undefined, { style: 'currency', currency: 'EUR' }).format(v) : null);

export default function CatalogueDrawer({ quoteId, quoteName, onClose, onAction }: { quoteId?: string; quoteName?: string; onClose: () => void; onAction: (a: CatalogueAction) => void }) {
  const [tab, setTab] = useState<Tab>('products');
  const [data, setData] = useState<Record<string, CatalogueRow[]>>({});
  const [error, setError] = useState('');
  const [search, setSearch] = useState('');
  const [group, setGroup] = useState('');
  const [onlyQuote, setOnlyQuote] = useState(false);
  const [open, setOpen] = useState<string | null>(null);
  // filters on the attributes ESM marks as filterable (Access speed, Resilience…), with the values the offers allow
  const [attrSel, setAttrSel] = useState<Record<string, string>>({});
  const [moreFilters, setMoreFilters] = useState(false);
  useEffect(() => { const k = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); }; window.addEventListener('keydown', k); return () => window.removeEventListener('keydown', k); }, [onClose]);
  useEffect(() => {
    setSearch(''); setGroup(''); setOnlyQuote(false); setOpen(null); setAttrSel({});
    if (data[tab]) return;
    setError('');
    harness.catalogue(quoteId, tab).then((r) => setData((d) => ({ ...d, [tab]: r.rows }))).catch((e) => setError(String(e.message ?? e)));
  }, [tab, quoteId]);

  const rows = data[tab];
  const groupOf = (r: CatalogueRow) => (tab === 'products' ? r.family : tab === 'templates' ? r.category : tab === 'discounts' ? r.status : undefined) ?? '';
  const attrs = useMemo(() => {
    const m = new Map<string, Set<string>>();
    if (tab === 'products') for (const r of rows ?? []) for (const [k, vs] of Object.entries(r.filters ?? {})) { if (!m.has(k)) m.set(k, new Set()); vs.forEach((v) => m.get(k)!.add(v)); }
    return [...m.entries()].map(([label, vs]) => ({ label, values: [...vs], offers: (rows ?? []).filter((r) => r.filters?.[label]).length })).sort((a, b) => b.offers - a.offers);
  }, [rows, tab]);
  const groups = useMemo(() => [...new Set((rows ?? []).map(groupOf).filter(Boolean))].sort(), [rows, tab]);
  const words = search.toLowerCase().split(/\s+/).filter(Boolean);
  const inName = (r: CatalogueRow) => words.length > 0 && words.every((w) => r.name.toLowerCase().includes(w));
  const shown = (rows ?? []).filter((r) => {
    const hay = [r.name, r.description, r.family, r.category, r.code, r.quoteName, ...(r.offers ?? []), ...(r.products ?? [])].join(' ').toLowerCase();
    return (!search.trim() || words.every((w) => hay.includes(w))) && (!group || groupOf(r) === group) && (!onlyQuote || r.onQuote)
      && Object.entries(attrSel).every(([k, v]) => !v || (r.filters?.[k] ?? []).includes(v));
  }).sort((a, b) => Number(inName(b)) - Number(inName(a)));   // names that match come first

  const action = (r: CatalogueRow): { label: string; run: () => void } | null => {
    if (tab === 'products') return { label: 'Configure and add…', run: () => onAction({ kind: 'form', capability: 'Add_Offer_To_Sites', values: { offer: r.name }, label: `Add ${r.name}` }) };
    if (tab === 'promotions') {
      const offer = (r.offers ?? [])[0];
      return offer ? { label: 'Add with its offer…', run: () => onAction({ kind: 'form', capability: 'Add_Offer_To_Sites', values: { offer, promotion: r.name }, label: `Add ${offer} with ${r.name}` }) } : null;
    }
    if (tab === 'templates') return { label: 'Apply to this quote', run: () => onAction({ kind: 'prepare', capability: 'Apply_Template', inputs: { template: r.name }, label: `Apply the template ${r.name}` }) };
    if (!quoteId) return r.quoteId ? { label: 'Open the quote', run: () => onAction({ kind: 'openQuote', quoteId: r.quoteId!, ask: 'Show the discounts and their approvals' }) } : null;
    const st = (r.status ?? '').toLowerCase();
    if (st.startsWith('approved')) return { label: 'Apply to the price', run: () => onAction({ kind: 'prepare', capability: 'Apply_Approved_Discount', inputs: { discount: r.name }, label: `Apply the approved discount ${r.name}` }) };
    if (st.startsWith('rejected')) return { label: 'Resubmit…', run: () => onAction({ kind: 'form', capability: 'Resubmit_Discount', values: { discount: r.name }, label: `Resubmit ${r.name}` }) };
    if (st.startsWith('in the price')) return { label: 'Remove…', run: () => onAction({ kind: 'prepare', capability: 'Remove_Discount', inputs: { discount: r.name }, label: `Remove the discount ${r.name}` }) };
    return null;
  };

  const detail = (r: CatalogueRow) => {
    const lines: [string, string][] = [];
    if (r.description) lines.push(['About', r.description]);
    if (r.offers?.length) lines.push(['For', r.offers.join(', ')]);
    if (r.products?.length) lines.push(['Contains', r.products.join(', ')]);
    if (r.code) lines.push(['Code', r.code]);
    for (const [k, vs] of Object.entries(r.filters ?? {})) lines.push([k, vs.join(', ')]);
    if (r.from || r.until) lines.push(['Valid', `${r.from ?? '…'} to ${r.until ?? 'no end date'}`]);
    if (r.amount) lines.push(['Amount', `${r.amount}${r.appliesTo ? ' · ' + r.appliesTo : ''}`]);
    if (r.approval) lines.push(['Approval', r.approval + (r.approver ? ' · ' + r.approver : '')]);
    if (r.quoteName) lines.push(['Quote', r.quoteName]);
    return lines;
  };
  const sub = (r: CatalogueRow) => tab === 'products' ? r.family : tab === 'promotions' ? (r.offers?.length ? `For ${r.offers.slice(0, 2).join(', ')}${r.offers.length > 2 ? ` and ${r.offers.length - 2} more` : ''}` : 'For any offer')
    : tab === 'templates' ? [r.category, r.products?.length ? `${r.products.length} product${r.products.length === 1 ? '' : 's'}` : ''].filter(Boolean).join(' · ') : [r.amount, r.quoteName].filter(Boolean).join(' · ');
  const price = (r: CatalogueRow) => tab === 'discounts' ? r.status : money(r.monthly) ? `${money(r.monthly)}/mo` : tab === 'products' ? 'Priced when added' : null;

  return (
    <div className="fixed inset-0 z-40 flex" onClick={onClose}>
      <div className="w-14 shrink-0" />
      <div className="mt-[53px] flex h-[calc(100%-53px)] w-[min(760px,calc(100vw-4rem))] flex-col border-r border-gray-200 bg-white text-sm shadow-xl" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-start justify-between gap-3 border-b border-gray-100 px-5 pb-3 pt-4">
          <div>
            <p className="text-base font-bold">Catalogue</p>
            <p className="text-xs text-gray-500">{quoteId ? `What you can use on ${quoteName ?? 'this quote'}; nothing changes until you apply it.` : 'What is available to sell. Choose a quote when you use something.'}</p>
          </div>
          <button aria-label="Close the catalogue" onClick={onClose} className="rounded p-1 text-gray-500 hover:bg-gray-100"><X className="size-5" /></button>
        </div>
        <div className="flex gap-1 border-b border-gray-100 px-5">
          {TABS.map((t) => (
            <button key={t.id} onClick={() => setTab(t.id)} className={`-mb-px border-b-2 px-3 py-2 ${tab === t.id ? 'border-brand font-semibold text-brand' : 'border-transparent text-gray-600 hover:text-gray-900'}`}>
              {t.label}{data[t.id] ? <span className="ml-1 text-xs text-gray-400">{data[t.id].length}</span> : null}
            </button>
          ))}
        </div>
        <div className="flex flex-wrap items-center gap-2 px-5 py-3">
          <label className="relative min-w-48 flex-1"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
            <input aria-label="Search the catalogue" value={search} onChange={(e) => setSearch(e.target.value)} placeholder={tab === 'products' ? 'Search offers' : tab === 'promotions' ? 'Search promotions or offers' : tab === 'templates' ? 'Search templates or products' : 'Search discounts'} className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" /></label>
          {groups.length > 1 && (
            <select aria-label="Filter" value={group} onChange={(e) => setGroup(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1.5">
              <option value="">{tab === 'products' ? 'All families' : tab === 'templates' ? 'All categories' : 'All states'}</option>
              {groups.map((g) => <option key={g} value={g}>{g}</option>)}
            </select>
          )}
          {quoteId && (tab === 'products' || tab === 'promotions') && (
            <label className="flex items-center gap-1.5 text-xs text-gray-700"><input type="checkbox" checked={onlyQuote} onChange={(e) => setOnlyQuote(e.target.checked)} />{tab === 'products' ? 'On this quote' : 'Fits this quote'}</label>
          )}
        </div>
        {tab === 'products' && attrs.length > 0 && (
          <div className="flex flex-wrap items-center gap-2 px-5 pb-3">
            {(moreFilters ? attrs : attrs.slice(0, 4)).map((a) => (
              <select key={a.label} aria-label={a.label} value={attrSel[a.label] ?? ''} onChange={(e) => setAttrSel({ ...attrSel, [a.label]: e.target.value })}
                className={`rounded border px-2 py-1 text-xs ${attrSel[a.label] ? 'border-brand bg-blue-50 text-brand' : 'border-gray-300 bg-white text-gray-700'}`}>
                <option value="">{a.label}: any</option>
                {a.values.map((v) => <option key={v} value={v}>{a.label}: {v}</option>)}
              </select>
            ))}
            {attrs.length > 4 && <button className="text-xs text-brand hover:underline" onClick={() => setMoreFilters(!moreFilters)}>{moreFilters ? 'Fewer filters' : `More filters (${attrs.length - 4})`}</button>}
            {Object.values(attrSel).some(Boolean) && <button className="text-xs text-gray-500 hover:underline" onClick={() => setAttrSel({})}>Clear filters</button>}
          </div>
        )}
        <div className="min-h-0 flex-1 overflow-y-auto px-5 pb-5">
          {error && <p className="text-red-700">{error}</p>}
          {!rows && !error && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Reading the catalogue…</p>}
          {rows && shown.length === 0 && <p className="text-gray-500">{rows.length === 0 ? 'Nothing here yet.' : 'Nothing matches. Clear the search or the filter.'}</p>}
          <ul className="grid gap-1">
            {shown.map((r, i) => {
              const id = tab + i + r.name; const isOpen = open === id; const a = action(r);
              return (
                <li key={id} className="rounded-lg border border-gray-100">
                  <div className="flex items-center gap-3 px-3 py-2">
                    <button className="flex min-w-0 flex-1 items-start gap-2 text-left" onClick={() => setOpen(isOpen ? null : id)} aria-expanded={isOpen}>
                      {isOpen ? <ChevronDown className="mt-0.5 size-4 shrink-0 text-gray-400" /> : <ChevronRight className="mt-0.5 size-4 shrink-0 text-gray-400" />}
                      <span className="min-w-0"><span className="block font-medium leading-snug">{r.name}{r.onQuote && <span className="ml-2 rounded-full bg-blue-50 px-1.5 py-0.5 text-[11px] font-medium text-brand">{tab === 'promotions' ? 'fits this quote' : 'on this quote'}</span>}</span>
                        {sub(r) && <span className="block text-xs leading-snug text-gray-500">{sub(r)}</span>}</span>
                    </button>
                    {price(r) && <span className="shrink-0 text-xs tabular-nums text-gray-600">{price(r)}</span>}
                    {a && (quoteId || tab === 'discounts' || a.label) && <button className={btn.neutral} onClick={a.run}>{quoteId || tab === 'discounts' ? a.label : a.label.replace('this quote', 'a quote')}</button>}
                  </div>
                  {isOpen && (
                    <dl className="grid grid-cols-[6rem_minmax(0,1fr)] gap-x-3 gap-y-1 border-t border-gray-100 px-9 py-2 text-xs">
                      {detail(r).map(([k, v]) => <Fragment key={k}><dt className="text-gray-500">{k}</dt><dd className="text-gray-800">{v}</dd></Fragment>)}
                      {detail(r).length === 0 && <dd className="col-span-2 text-gray-500">No more detail in the catalogue.</dd>}
                    </dl>
                  )}
                </li>
              );
            })}
          </ul>
        </div>
      </div>
      <div className="flex-1 bg-slate-900/10" />
    </div>
  );
}
