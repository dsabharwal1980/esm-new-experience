import { useEffect, useMemo, useRef, useState, type Dispatch, type SetStateAction } from 'react';
import { Check, Filter, Search, X, ArrowRight, Plus, Layers, Loader2 } from 'lucide-react';
import { api, catalogMeta, type CartTemplate, type Context, type Eligibility, type EligibilityReason, type Product, type ScopeParams } from './esmCart';
import { ReviewDrawer, LocationsPicker, type LocationFilter } from './ScopePanel';
import { useConfirm } from './ConfirmDialog';
import CartTemplates from './CartTemplates';
import { Card, IconTile, familyStyle, btn } from './ui';
import { Tag, LayoutGrid, ChevronRight, LayoutTemplate, Package, Ban, CheckCircle2, Users } from 'lucide-react';

/* ---------------- configurations: products configured once, applied to a target set of locations ---------------- */
export type Target = { groupIds: string[]; connectionType: string; city: string; /** locations taken out of the working cart */ excludeIds?: string[] };
export type Configuration = {
  id: string; name: string; productIds: string[]; target: Target;
  promotionIds?: string[]; // promotions chosen from the Promotions list; applied in the working cart (as ESM does today)
  templates?: { id: string; name: string }[]; // cart templates applied from the Cart Templates tab; brought into the working cart with the products
  count: number | null;   // locations in the target (live server count)
  copper: number | null;  // of which on copper access (drives availability)
  existingCartId?: string; // a prepared change's own working cart, opened to change it (used as it is, not rebuilt)
};
const LETTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
export const newConfiguration = (i: number): Configuration => ({
  id: `cfg-${Date.now()}-${i}`, name: `Set ${LETTERS[i % 26]}`, productIds: [], promotionIds: [], templates: [],
  target: { groupIds: [], connectionType: '', city: '' }, count: null, copper: null,
});

/** A configuration is ready to price when it has products or templates. */
export const hasContent = (c: Configuration) => c.productIds.length > 0 || (c.templates?.length ?? 0) > 0;
export const money = (n?: number | null) => (n == null ? '—' : n.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 }));
const fmt = (n?: number | null) => (n == null ? '…' : n.toLocaleString());
/** Root catalog the offer is published in (what ESM users choose first). */
export const famOf = (p: Product) => p.catalog ?? (p.family && p.family !== 'None' ? p.family : 'Other');
/** Child catalog inside the root catalog, if any. */
export const subOf = (p: Product) => p.subCatalog ?? 'General';
/** Icon key: the most specific catalog, else the product family. */
export const iconKey = (p: Product) => p.subCatalog ?? p.family ?? p.catalog;
const asList = (v: string | string[] | undefined) => (v == null ? [] : Array.isArray(v) ? v : [v]);


export function describeTarget(t: Target, ctx: Context) {
  const names = t.groupIds.map((id) => ctx.scope.byGroup.find((g) => (g.id ?? g.key) === id)?.key ?? id);
  const parts = [names.length ? names.join(', ') : 'All selected locations'];
  if (t.connectionType) parts.push(`${t.connectionType} access`);
  if (t.city) parts.push(t.city);
  return parts.join(' · ');
}
/** Two targets can overlap unless they differ on a dimension both of them constrain. */
function mayOverlap(a: Target, b: Target) {
  if (a.groupIds.length && b.groupIds.length && !a.groupIds.some((g) => b.groupIds.includes(g))) return false;
  if (a.connectionType && b.connectionType && a.connectionType !== b.connectionType) return false;
  if (a.city && b.city && a.city !== b.city) return false;
  return true;
}



export default function FindProducts({ ctx, scope, products: allProducts, configs, onChange, onConfigure }: {
  ctx: Context; scope: ScopeParams; products: Product[]; configs: Configuration[];
  onChange: Dispatch<SetStateAction<Configuration[]>>; onConfigure: () => void;
}) {
  const [confirmEl, confirm] = useConfirm();
  // several sets in one pass: each its own products and locations; all of them go to one review
  const [activeId, setActiveId] = useState(configs[0]?.id ?? '');
  const products = useMemo(() => allProducts.filter((p) => p.catalog), [allProducts]);
  const defaultCat = useMemo(() => {
    const bb = products.find((p) => /broadband/i.test(p.subCatalog ?? p.catalog ?? ''));
    const first = bb ?? products[0];
    return { family: first ? famOf(first) : 'All', sub: first?.subCatalog ?? 'All' };
  }, [products]);
  const [family, setFamily] = useState<string | null>(defaultCat.family);   // selected root catalog ('All' = every catalog)
  const [sub, setSub] = useState(defaultCat.sub);                           // selected child catalog inside the root catalog
  const [expanded, setExpanded] = useState<Record<string, boolean>>({ [defaultCat.family]: true });
  const [facets, setFacets] = useState<Record<string, string[]>>({}); // `${family}|${attr}` -> chosen values
  const [band, setBand] = useState('all');   // kept for compatibility, price ranges below replace it
  type Range = { min: string; max: string };
  const [mrc, setMrc] = useState<Range>({ min: '', max: '' });
  const [otc, setOtc] = useState<Range>({ min: '', max: '' });
  const [catSearch, setCatSearch] = useState('');
  const [showAllCats, setShowAllCats] = useState(false);
  const [openFacet, setOpenFacet] = useState<Record<string, boolean>>({});
  const [facetMore, setFacetMore] = useState<Record<string, boolean>>({});
  const [facetFind, setFacetFind] = useState<Record<string, string>>({});
  const [promosOpen, setPromosOpen] = useState(true);
  const [sort, setSort] = useState<'price' | 'name'>('price');
  const [shown, setShown] = useState(24);
  const [search, setSearch] = useState('');
  const [promo, setPromo] = useState<string | null>(null);   // selected promotion in the Promotions list
  const [view, setView] = useState<'products' | 'templates'>('products');
  /* eligibility from ESM's rules for the active configuration's locations: eligible products by default, ineligible on demand */
  const [eligView, setEligView] = useState<'eligible' | 'ineligible' | 'all'>('eligible');
  const [elig, setElig] = useState<Eligibility | null>(null);
  const [picking, setPicking] = useState(false);
  const [drawer, setDrawer] = useState<null | { title: string; subtitle: string; filter: LocationFilter }>(null);
  const [templates, setTemplates] = useState<CartTemplate[] | null>(null);
  const [tplError, setTplError] = useState('');
  useEffect(() => {
    if (view !== 'templates' || templates) return;
    api.templates(ctx.quote.id).then((r) => setTemplates(r.templates)).catch((e) => { setTemplates([]); setTplError(String(e.message ?? e)); });
  }, [view]);
  const promotions = useMemo(() => {
    const m = new Map<string, { id: string; name: string; value: number; method: string; charge: string; productIds: string[] }>();
    (ctx.quoteAdjustments ?? []).filter((a) => a.kind === 'promotion').forEach((a) => {
      const cur = m.get(a.id) ?? { id: a.id, name: a.name, value: a.value, method: a.method, charge: a.charge, productIds: [] };
      a.productIds.forEach((x) => { if (!cur.productIds.includes(x)) cur.productIds.push(x); });
      m.set(a.id, cur);
    });
    return Array.from(m.values()).filter((x) => x.productIds.some((id) => allProducts.some((q) => q.id === id)));
  }, [ctx, allProducts]);
  const active = configs.find((c) => c.id === activeId) ?? configs[0];
  const targetKey = active ? JSON.stringify(active.target) : '';
  useEffect(() => {
    if (!active) return;
    let gone = false; setElig(null);
    api.eligibility(ctx.quote.id, scope, { targetGroupIds: active.target.groupIds, connectionType: active.target.connectionType || undefined, city: active.target.city || undefined })
      .then((r) => { if (!gone) setElig(r); }).catch(() => { if (!gone) setElig({ total: 0, rules: 0, products: {} }); });
    return () => { gone = true; };
  }, [active?.id, targetKey]);
  const copperKey = ctx.scope.byConnectionType.find((b) => b.key.toLowerCase().includes('copper'))?.key;
  const pending = useRef(new Set<string>());

  /* live counts for each configuration's target: one server count per target, scales to thousands of locations */
  useEffect(() => {
    configs.forEach((c) => {
      const key = c.id + JSON.stringify(c.target);
      if (c.count != null || pending.current.has(key)) return;
      pending.current.add(key);
      const base = { scope, page: 1, pageSize: 1, targetGroupIds: c.target.groupIds, city: c.target.city || undefined };
      const wantCopper = copperKey && (!c.target.connectionType || c.target.connectionType === copperKey);
      Promise.all([
        api.members(ctx.quote.id, { ...base, connectionType: c.target.connectionType || undefined }),
        wantCopper ? api.members(ctx.quote.id, { ...base, connectionType: copperKey }) : Promise.resolve(null),
      ]).then(([all, cu]) => {
        pending.current.delete(key);
        onChange((prev) => prev.map((x) => (x.id === c.id && JSON.stringify(x.target) === JSON.stringify(c.target)
          ? { ...x, count: all.total, copper: cu ? cu.total : 0 } : x)));
      }).catch(() => pending.current.delete(key));
    });
  }, [configs]);

  /* ---------- catalog-driven facets, built from the attributes of products in the selected family ---------- */
  const families = useMemo(() => ['All', ...Array.from(new Set(products.map(famOf))).sort()], [products]);
  const inFamily = useMemo(() => products.filter((p) => family === 'All' || (family != null && famOf(p) === family && (sub === 'All' || subOf(p) === sub))), [products, family, sub]);
  const subsOf = (f: string) => Array.from(new Set(products.filter((p) => famOf(p) === f).map(subOf))).sort();
  const openCatalog = (f: string, s2 = 'All') => { setFamily(f); setSub(s2); setPromo(null); setShown(24); };
  const facetDefs = useMemo(() => {
    const m = new Map<string, Set<string>>();
    inFamily.forEach((p) => Object.entries(p.attributes ?? {}).forEach(([k, v]) => asList(v).forEach((x) => { if (!m.has(k)) m.set(k, new Set()); m.get(k)!.add(x); })));
    const sig = (p: Product, k: string) => JSON.stringify(asList(p.attributes?.[k]));
    return Array.from(m.entries())
      // useful only when the attribute varies across offers and has a manageable number of values
      .filter(([k, vals]) => vals.size >= 2 && vals.size <= 12 && new Set(inFamily.map((p) => sig(p, k))).size > 1
        && inFamily.filter((p) => p.attributes?.[k] != null).length * 2 >= inFamily.length)
      .map(([k, vals]) => ({ key: k, values: Array.from(vals).sort((a, b) => speed(a) - speed(b) || a.localeCompare(b)) }));
  }, [inFamily]);
  const chosen = (k: string) => facets[`${family}/${sub}|${k}`] ?? [];
  const toggleFacet = (k: string, v: string) => setFacets((f) => { const key = `${family}/${sub}|${k}`; const cur = f[key] ?? []; return { ...f, [key]: cur.includes(v) ? cur.filter((x) => x !== v) : [...cur, v] }; });
  const BANDS: Record<string, (p: Product) => boolean> = { all: () => true, lt25: (p) => (p.recurring ?? 0) < 25, mid: (p) => (p.recurring ?? 0) >= 25 && (p.recurring ?? 0) <= 100, gt100: (p) => (p.recurring ?? 0) > 100 };
  const results = inFamily
    .filter((p) => facetDefs.every((f) => {
      const want = chosen(f.key); if (!want.length) return true;
      const has = asList(p.attributes?.[f.key]);
      // "extras" are inclusive: an offer must include every extra asked for; other attributes are any-of
      return /extra/i.test(f.key) ? want.every((w) => has.includes(w)) : want.some((w) => has.includes(w));
    }))
    .filter(BANDS[band])
    .filter((p) => inRange(p.recurring, mrc) && inRange(p.oneTime, otc))
    .filter((p) => !search || `${p.name} ${p.code}`.toLowerCase().includes(search.toLowerCase()));
  function inRange(v: number | null | undefined, r: { min: string; max: string }) {
    const x = v ?? 0;
    if (r.min !== '' && x < Number(r.min)) return false;
    if (r.max !== '' && x > Number(r.max)) return false;
    return true;
  }
  const rangeLabel = (r: { min: string; max: string }) => (r.min !== '' && r.max !== '' ? `${r.min}–${r.max}` : r.min !== '' ? `${r.min} or more` : `up to ${r.max}`);
  /** Offers in the current catalog that match all other filters plus this value: the count shown next to each filter value. */
  const facetCount = (k: string, v: string) => inFamily.filter((p) => asList(p.attributes?.[k]).includes(v)
    && facetDefs.every((f) => f.key === k || !chosen(f.key).length || chosen(f.key).some((w) => asList(p.attributes?.[f.key]).includes(w)))
    && inRange(p.recurring, mrc) && inRange(p.oneTime, otc)).length;
  const blockedAt = (p: Product) => elig?.products[p.code]?.ineligible ?? 0;
  const eligibleCount = results.filter((p) => !blockedAt(p)).length;
  const ineligibleCount = results.length - eligibleCount;
  const visible = results.filter((p) => eligView === 'all' || (eligView === 'eligible' ? !blockedAt(p) : blockedAt(p) > 0)).slice().sort((a, b) =>
    sort === 'name' ? a.name.localeCompare(b.name)
    : (a.recurring ?? 0) - (b.recurring ?? 0) || a.name.localeCompare(b.name));
  const page = visible.slice(0, shown);
  const activeFacetCount = facetDefs.reduce((t, f) => t + chosen(f.key).length, 0);

  /* ---------- configuration operations ---------- */
  const update = (id: string, patch: Partial<Configuration>) => onChange((prev) => prev.map((c) => (c.id === id ? { ...c, ...patch } : c)));
  const toggleProduct = (p: Product) => {
    if (!active) return;
    const has = active.productIds.includes(p.id);
    update(active.id, { productIds: has ? active.productIds.filter((x) => x !== p.id) : [...active.productIds, p.id] });
  };
  /** Add with promotion: the offer and the promotion go into the configuration together; the promotion is applied in the working cart. */
  const addWithPromotion = (p: Product, promoId: string) => {
    if (!active) return;
    update(active.id, { productIds: active.productIds.includes(p.id) ? active.productIds : [...active.productIds, p.id], promotionIds: Array.from(new Set([...(active.promotionIds ?? []), promoId])) });
  };
  /** ESM's "Fix" done up front: add the product only for the locations that are eligible, by narrowing the configuration's target. */
  const fixable = (r: EligibilityReason) => r.required.length === 1 && (r.field === 'vlocity_cmt__BroadbandConnectionType__c' || r.field === 'vlocity_cmt__City__c');
  const addEligibleOnly = async (p: Product, r: EligibilityReason) => {
    if (!active) return;
    const narrowed: Target = { ...active.target, ...(r.field === 'vlocity_cmt__City__c' ? { city: r.required[0] } : { connectionType: r.required[0] }) };
    if (hasContent(active) && !(await confirm('Use only the eligible locations?', `The preview cart will apply to the ${fmt((elig?.total ?? 0) - (elig?.products[p.code]?.ineligible ?? 0))} eligible locations only, for all its products.`, 'Use eligible locations', 'Keep current locations'))) return;
    update(active.id, { target: narrowed, count: null, copper: null, productIds: active.productIds.includes(p.id) ? active.productIds : [...active.productIds, p.id] });
  };


  const productOf = (id: string) => products.find((p) => p.id === id);

  /* checks across configurations */
  const warnings: string[] = [];
  configs.forEach((a, i) => configs.slice(i + 1).forEach((b) => {
    // the same kind of product (product family) for locations that may overlap: usually one configuration should cover them
    const fams = (c: Configuration) => new Set(c.productIds.map((id) => productOf(id)?.family).filter(Boolean) as string[]);
    const shared = [...fams(a)].filter((x) => fams(b).has(x));
    if (shared.length && mayOverlap(a.target, b.target)) warnings.push(`${a.name} and ${b.name} both add ${shared.join(', ')} products and their locations may overlap. Narrow one of the targets.`);
  }));
  const ready = configs.filter(hasContent);
  const toggleTemplate = (t: CartTemplate) => {
    if (!active) return;
    const cur = active.templates ?? [];
    update(active.id, { templates: cur.some((x) => x.id === t.id) ? cur.filter((x) => x.id !== t.id) : [...cur, { id: t.id, name: t.name }] });
  };
  const monthlyOf = (c: Configuration) => c.productIds.reduce((t, id) => t + (productOf(id)?.recurring ?? 0) * (c.count ?? 0), 0)
    + (c.templates ?? []).reduce((t, x) => t + (templates?.find((y) => y.id === x.id)?.recurring ?? 0) * (c.count ?? 0), 0);

  const chip = (on: boolean) => 'rounded-full border px-2.5 py-1 text-xs ' + (on ? 'border-brand bg-brand text-white' : 'border-gray-300 bg-white hover:border-brand');

  const title = family === 'All' || family == null ? 'All catalogs' : sub !== 'All' ? sub : family;
  const appliedChips = facetDefs.flatMap((f) => chosen(f.key).map((v) => ({ k: f.key, v })));
  const productsView = (
    <>
      {/* LEFT RAIL: everything that narrows the list, in one place */}
      <aside className="grid min-w-0 content-start gap-4 xl:sticky xl:top-2 xl:max-h-[calc(100vh-1rem)] xl:self-start xl:overflow-y-auto xl:pr-2 [scrollbar-gutter:stable] [scrollbar-width:thin]">
        <section className="grid gap-4 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
          <div className="relative"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
            <input className="w-full rounded border border-gray-300 bg-white py-1.5 pl-8 pr-2" placeholder="Search offers" title="Search offers by name or code" value={search} onChange={(e) => setSearch(e.target.value)} /></div>

          <div className="grid gap-0.5">
            <div className="flex items-center justify-between"><p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Catalogs</p><span className="text-xs text-gray-500">{families.length - 1}</span></div>
            {families.length > 9 && <input className="mb-1 rounded border border-gray-300 px-2 py-1 text-xs" placeholder="Find a catalog" value={catSearch} onChange={(e) => setCatSearch(e.target.value)} />}
            <button onClick={() => openCatalog('All')} className={'flex items-center gap-2 rounded px-1.5 py-1 text-left ' + (family === 'All' && !promo ? 'bg-blue-50 font-semibold text-brand' : 'hover:bg-gray-50')}>
              <IconTile icon={LayoutGrid} size="sm" /><span className="flex-1" title={catalogMeta.source === 'ESM offers' ? `Products ESM offers for this quote${catalogMeta.hiddenByEsm ? ` (${catalogMeta.hiddenByEsm} on the price list are not offered by ESM)` : ''}. List prices from the price list; ESM prices each product when it is added.` : 'ESM offers could not be read: products on the price list are shown. ESM still checks each product when it is added.'}>All catalogs{catalogMeta.source && catalogMeta.source !== 'ESM offers' ? ' (price list)' : ''}</span><span className="text-xs tabular-nums text-gray-500">{products.length}</span>
            </button>
            {(() => { const list = families.filter((f) => f !== 'All' && (!catSearch || f.toLowerCase().includes(catSearch.toLowerCase()) || subsOf(f).some((x) => x.toLowerCase().includes(catSearch.toLowerCase()))));
              const cut = catSearch || showAllCats ? list : list.slice(0, 8);
              return <>{cut.map((f) => {
              const subs = subsOf(f).filter((x) => x !== 'General'); const isOpen = expanded[f] || family === f; const st = familyStyle(f);
              return (
                <div key={f} className="grid">
                  <button onClick={() => { openCatalog(f); setExpanded((e) => ({ ...e, [f]: true })); }}
                    className={'flex items-center gap-2 rounded px-1.5 py-1 text-left ' + (family === f && sub === 'All' && !promo ? 'bg-blue-50 font-semibold text-brand' : 'hover:bg-gray-50')}>
                    <IconTile icon={st.icon} size="sm" /><span className="flex-1">{f}</span>
                    <span className="text-xs tabular-nums text-gray-500">{products.filter((p) => famOf(p) === f).length}</span>
                    {subs.length > 0 && <ChevronRight onClick={(e) => { e.stopPropagation(); setExpanded((x) => ({ ...x, [f]: !isOpen })); }} className={'size-3.5 text-gray-400 transition-transform ' + (isOpen ? 'rotate-90' : '')} />}
                  </button>
                  {isOpen && subs.map((x) => (
                    <button key={x} onClick={() => openCatalog(f, x)} className={'ml-7 flex items-center gap-2 rounded px-1.5 py-1 text-left text-sm ' + (family === f && sub === x && !promo ? 'bg-blue-50 font-semibold text-brand' : 'text-gray-700 hover:bg-gray-50')}>
                      <span className="flex-1">{x}</span><span className="text-xs tabular-nums text-gray-500">{products.filter((p) => famOf(p) === f && subOf(p) === x).length}</span>
                    </button>
                  ))}
                </div>
              );
            })}
            {!catSearch && list.length > 8 && <button onClick={() => setShowAllCats((x) => !x)} className="px-1.5 py-1 text-left text-xs text-brand hover:underline">{showAllCats ? 'Show fewer catalogs' : `Show all ${list.length} catalogs`}</button>}
            {catSearch && !list.length && <p className="px-1.5 text-xs text-gray-500">No catalog matches “{catSearch}”.</p>}
            </>; })()}
          </div>

          {!promo && (
          <div className="grid gap-3 border-t border-gray-200 pt-3">
              <div className="flex items-center justify-between">
                <div><p className="flex items-center gap-1.5 text-xs font-semibold uppercase tracking-wide text-gray-500"><Filter className="size-3.5" />Filter {title}</p>{family !== 'All' && <p className="text-xs text-gray-500">From this catalog's attributes marked Filterable</p>}</div>
                {(activeFacetCount > 0 || mrc.min || mrc.max || otc.min || otc.max) && <button className="text-xs text-brand hover:underline" onClick={() => { setFacets((f) => Object.fromEntries(Object.entries(f).filter(([k]) => !k.startsWith(`${family}/${sub}|`)))); setMrc({ min: '', max: '' }); setOtc({ min: '', max: '' }); }}>Clear all</button>}
              </div>
              {facetDefs.map((f, i) => {
                const isOpen = openFacet[f.key] ?? (i < 3 || chosen(f.key).length > 0);
                const find = (facetFind[f.key] ?? '').toLowerCase();
                const vals = f.values.filter((v) => !find || v.toLowerCase().includes(find));
                const cut = facetMore[f.key] || find ? vals : vals.slice(0, 6);
                return (
                  <div key={f.key} className="grid gap-1.5 border-t border-gray-100 pt-2 first:border-t-0 first:pt-0">
                    <button onClick={() => setOpenFacet((o) => ({ ...o, [f.key]: !isOpen }))} className="flex items-center justify-between text-left text-xs font-medium text-gray-700">
                      <span>{f.key}{/extra/i.test(f.key) ? ' (must include)' : ''}{chosen(f.key).length > 0 && <span className="ml-1 rounded-full bg-brand px-1.5 text-[10px] text-white">{chosen(f.key).length}</span>}</span>
                      <ChevronRight className={'size-3.5 text-gray-400 transition-transform ' + (isOpen ? 'rotate-90' : '')} />
                    </button>
                    {isOpen && <>
                      {f.values.length > 10 && <input className="rounded border border-gray-300 px-2 py-1 text-xs" placeholder={`Search ${f.key.toLowerCase()}`} value={facetFind[f.key] ?? ''} onChange={(e) => setFacetFind((x) => ({ ...x, [f.key]: e.target.value }))} />}
                      <div className="flex flex-wrap gap-1">{cut.map((v) => { const n = facetCount(f.key, v); return <button key={v} disabled={!n && !chosen(f.key).includes(v)} onClick={() => toggleFacet(f.key, v)} className={chip(chosen(f.key).includes(v)) + ' disabled:opacity-40'}>{v} <span className="opacity-70">({n})</span></button>; })}</div>
                      {!find && vals.length > 6 && <button onClick={() => setFacetMore((x) => ({ ...x, [f.key]: !x[f.key] }))} className="justify-self-start text-xs text-brand hover:underline">{facetMore[f.key] ? 'Show less' : `Show ${vals.length - 6} more`}</button>}
                    </>}
                  </div>
                );
              })}
              {!facetDefs.length && <p className="text-xs text-gray-500">{family === 'All' ? 'Pick a catalog to filter by its attributes.' : 'No filterable attributes differ across these offers.'}</p>}
              {([['Monthly price', mrc, setMrc], ['One-time charge', otc, setOtc]] as const).map(([label, r, set]) => {
                const presets: [string, string, string][] = [['Under 50', '', '50'], ['50–100', '50', '100'], ['100–500', '100', '500'], ['Over 500', '500', '']];
                return (
                  <div key={label} className="grid gap-1.5 border-t border-gray-100 pt-2">
                    <p className="flex items-center justify-between text-xs font-medium text-gray-700">{label}{(r.min !== '' || r.max !== '') && <button onClick={() => set({ min: '', max: '' })} className="font-normal text-brand hover:underline">Any</button>}</p>
                    <div className="flex flex-wrap gap-1">{presets.map(([l, mn, mx]) => <button key={l} onClick={() => { set({ min: mn, max: mx }); setShown(24); }} className={chip(r.min === mn && r.max === mx)}>{l}</button>)}</div>
                    <div className="flex items-center gap-1 text-xs">
                      <input inputMode="decimal" className="w-20 rounded border border-gray-300 px-2 py-1" placeholder="Min" value={r.min} onChange={(e) => set({ ...r, min: e.target.value.replace(/[^0-9.]/g, '') })} />
                      <span className="text-gray-500">to</span>
                      <input inputMode="decimal" className="w-20 rounded border border-gray-300 px-2 py-1" placeholder="Max" value={r.max} onChange={(e) => set({ ...r, max: e.target.value.replace(/[^0-9.]/g, '') })} />
                    </div>
                  </div>
                );
              })}
              
            </div>
          )}

          {promotions.length > 0 && (
            <div className="grid gap-0.5 border-t border-gray-200 pt-3">
              <button onClick={() => setPromosOpen((x) => !x)} className="flex items-center justify-between text-left text-xs font-semibold uppercase tracking-wide text-gray-500">Promotions ({promotions.length})<ChevronRight className={'size-3.5 text-gray-400 transition-transform ' + (promosOpen ? 'rotate-90' : '')} /></button>
              {promosOpen && promotions.map((pr) => (
                <button key={pr.id} onClick={() => setPromo(pr.id)} className={'flex items-center gap-2 rounded px-1.5 py-1 text-left text-sm ' + (promo === pr.id ? 'bg-blue-50 font-semibold text-brand' : 'text-gray-700 hover:bg-gray-50')}>
                  <IconTile icon={Tag} size="sm" /><span className="flex-1">{pr.name}</span><span className="text-xs tabular-nums text-gray-500">{pr.productIds.length}</span>
                </button>
              ))}
            </div>
          )}
        </section>
      </aside>

      {/* CENTRE: results only */}
      <section className="grid min-w-0 content-start gap-3">
        {promo && (() => {
          const pr = promotions.find((x) => x.id === promo)!;
          const offers = allProducts.filter((p) => pr.productIds.includes(p.id));
          return (
            <section className="grid gap-3">
              <div>
                <p className="flex items-center gap-1 text-xs text-gray-500"><Tag className="size-3" />Promotions</p>
                <h2 className="text-lg font-bold">{pr.name}</h2>
                <p className="text-xs text-gray-600">{pr.method === 'percent' ? `${Math.abs(pr.value)}% off` : money(pr.value)} {pr.charge === 'recurring' ? 'the monthly price' : 'the one-time price'} · applies to {offers.length} offer{offers.length === 1 ? '' : 's'}. Adding an offer here adds the promotion with it, as in ESM today.</p>
              </div>
              <div className="grid grid-cols-[repeat(auto-fill,minmax(17rem,1fr))] gap-3">
                {offers.map((p) => {
                  const added = !!active?.productIds.includes(p.id) && !!active?.promotionIds?.includes(pr.id);
                  return (
                    <article key={p.id} className={'grid content-start gap-2 rounded-md border bg-white p-4 shadow-sm ' + (added ? 'border-brand ring-1 ring-brand' : 'border-gray-200')}>
                      <div className="flex items-start gap-3"><IconTile icon={familyStyle(iconKey(p)).icon} /><div className="min-w-0"><p className="font-bold text-brand">{p.name}</p><p className="break-all text-xs text-gray-500">{p.subCatalog ?? famOf(p)} · {p.code}</p></div></div>
                      <p className="text-xs text-gray-600">List {money(p.recurring)}/mo{pr.method === 'percent' && p.recurring ? ` · with promotion ${money(Math.round(p.recurring * (100 + pr.value)) / 100)}/mo before quote discounts` : ''}</p>
                      <button onClick={() => addWithPromotion(p, pr.id)} disabled={added} className={added ? btn.neutral : btn.brand}>{added ? <><Check className="size-4" /> Added with promotion</> : <><Tag className="size-4" /> Add with promotion</>}</button>
                    </article>
                  );
                })}
              </div>
            </section>
          );
        })()}
        {!promo && <>
        <div className="flex flex-wrap items-baseline justify-between gap-2">
          <div>
            <p className="flex items-center gap-1 text-xs text-gray-500">{family === 'All' ? 'All catalogs' : <>{family}{sub !== 'All' && <><ChevronRight className="size-3" />{sub}</>}</>}</p>
            <h2 className="text-lg font-bold">{title}</h2>
          </div>
          <div className="flex items-center gap-2 text-xs text-gray-600">
            <span>Showing <span className="font-semibold text-gray-900">{page.length}</span> of {visible.length} matching · {inFamily.length} in catalog</span>
            <select value={sort} onChange={(e) => setSort(e.target.value as any)} className="rounded border border-gray-300 bg-white px-1.5 py-1">
              <option value="price">Sort: monthly price</option><option value="name">Sort: name</option>
            </select>
          </div>
        </div>
        {(appliedChips.length > 0 || band !== 'all' || mrc.min || mrc.max || otc.min || otc.max) && (
          <div className="flex flex-wrap items-center gap-1.5">
            {appliedChips.map((c) => <button key={c.k + c.v} onClick={() => toggleFacet(c.k, c.v)} className="inline-flex items-center gap-1 rounded-full border border-gray-300 bg-white px-2.5 py-0.5 text-xs">{c.k}: {c.v}<X className="size-3" /></button>)}
            {(mrc.min || mrc.max) && <button onClick={() => setMrc({ min: '', max: '' })} className="inline-flex items-center gap-1 rounded-full border border-gray-300 bg-white px-2.5 py-0.5 text-xs">Monthly: {rangeLabel(mrc)}<X className="size-3" /></button>}
            {(otc.min || otc.max) && <button onClick={() => setOtc({ min: '', max: '' })} className="inline-flex items-center gap-1 rounded-full border border-gray-300 bg-white px-2.5 py-0.5 text-xs">One-time: {rangeLabel(otc)}<X className="size-3" /></button>}
            {band !== 'all' && <button onClick={() => setBand('all')} className="inline-flex items-center gap-1 rounded-full border border-gray-300 bg-white px-2.5 py-0.5 text-xs">Price: {({ lt25: 'under 25', mid: '25–100', gt100: 'over 100' } as Record<string, string>)[band]}<X className="size-3" /></button>}
          </div>
        )}
        <div className="flex flex-wrap items-center gap-x-1 gap-y-0 border-b border-gray-200 text-sm">
          {([['eligible', `Eligible (${eligibleCount})`], ['ineligible', `Not eligible (${ineligibleCount})`], ['all', `All (${results.length})`]] as const).map(([k, l]) => (
            <button key={k} onClick={() => { setEligView(k); setShown(24); }} className={'-mb-px border-b-2 px-3 py-1.5 ' + (eligView === k ? 'border-brand font-semibold text-brand' : 'border-transparent text-gray-600 hover:text-gray-900')}>{l}</button>
          ))}
          <span className="ml-auto pb-1 text-xs text-gray-500" title={elig?.evaluatedBy ? `Checked by ${elig.evaluatedBy}` : undefined}>{!elig ? 'Checking eligibility…' : `ESM's eligibility rules · ${fmt(elig.total)} location${elig.total === 1 ? '' : 's'}${elig.unsupported?.length ? ` · ${elig.unsupported.length} rule(s) not checked` : ''}`}</span>
        </div>
        <div className="grid grid-cols-[repeat(auto-fill,minmax(15rem,1fr))] gap-3">
          {page.map((p) => {
            const added = !!active?.productIds.includes(p.id);
            const attrs = Object.entries(p.attributes ?? {}).filter(([k]) => !/contract|extra/i.test(k)).slice(0, 3);
            const extras = asList(p.attributes?.['Inclusive extras']).filter((x) => x !== 'None');
            return (
              <article key={p.id} className={'grid min-w-0 content-start gap-2 rounded-md border bg-white p-3 shadow-sm ' + (added ? 'border-brand ring-1 ring-brand' : 'border-gray-200')}>
                <div className="flex items-start gap-3">
                  <IconTile icon={familyStyle(iconKey(p)).icon} />
                  <div className="min-w-0"><p className="font-bold text-brand">{p.name}</p><p className="break-all text-xs text-gray-500">{p.subCatalog ?? famOf(p)} · {p.code}</p></div>
                </div>
                {(attrs.length > 0 || extras.length > 0) && <div className="flex flex-wrap gap-1">{attrs.map(([k, v]) => <span key={k} title={k} className="rounded bg-gray-100 px-1.5 py-0.5 text-xs">{asList(v).join(', ')}</span>)}{extras.length > 0 && <span title={extras.join(', ')} className="rounded bg-gray-100 px-1.5 py-0.5 text-xs">{extras.join(', ')}</span>}</div>}
                <div className="grid grid-cols-[repeat(auto-fit,minmax(8.5rem,1fr))] gap-x-4 gap-y-2 rounded bg-gray-50 p-2">
                  <div className="min-w-0" title="List price from the quote's price list. ESM prices it when it is added."><p className="text-xs text-gray-500">Monthly list price</p><p className="whitespace-nowrap text-base font-semibold tabular-nums">{money(p.recurring)}</p></div>
                  <div className="min-w-0" title="List price from the quote's price list. ESM prices it when it is added."><p className="text-xs text-gray-500">One-time list price</p><p className="whitespace-nowrap text-base font-semibold tabular-nums">{money(p.oneTime)}</p></div>
                </div>
                {(() => {
                  const e = elig?.products[p.code]; const blocked = e?.ineligible ?? 0;
                  if (!blocked || !elig) return (
                    <button onClick={() => toggleProduct(p)} className={added ? btn.neutral : btn.brand}>
                      {added ? <><Check className="size-4" /> Added · remove</> : <><Plus className="size-4" /> Add</>}
                    </button>
                  );
                  const r = e!.reasons[0];
                  const found = Object.entries(r.found);
                  return (
                    <div className="grid gap-2">
                      <div className="grid gap-1 rounded border border-amber-200 bg-amber-50 p-2 text-xs text-amber-900">
                        <p className="flex items-center gap-1 font-semibold"><Ban className="size-3.5" />{blocked >= elig.total ? `Not eligible at any of the ${fmt(elig.total)} locations` : `Not eligible at ${fmt(blocked)} of ${fmt(elig.total)} locations`}</p>
                        {e!.reasons.map((x, i) => <p key={i}>{x.message ?? 'Does not meet the eligibility rule'} <span className="text-amber-800">({Object.entries(x.found).map(([v, n]) => `${fmt(n)} with ${v}`).join(', ')}; needs {x.required.join(' or ')})</span></p>)}
                        {found.length > 0 && <button onClick={() => setDrawer({ title: `Locations not eligible for ${p.name}`, subtitle: `${fmt(found[0][1])} locations with ${found[0][0]} · ${r.message ?? ''}`, filter: { targetGroupIds: active?.target.groupIds, city: r.field === 'vlocity_cmt__City__c' ? found[0][0] : active?.target.city || undefined, connectionType: r.field === 'vlocity_cmt__BroadbandConnectionType__c' ? found[0][0] : active?.target.connectionType || undefined } })} className="inline-flex items-center gap-1 justify-self-start font-medium text-brand hover:underline"><Users className="size-3" />View these locations</button>}
                      </div>
                      {fixable(r) && blocked < elig.total && <button onClick={() => addEligibleOnly(p, r)} className={btn.brand}><CheckCircle2 className="size-4" /> Add for the {fmt(elig.total - blocked)} eligible locations</button>}
                      <button onClick={() => toggleProduct(p)} className={btn.neutral + ' text-xs'}>{added ? <><Check className="size-4" /> Added · remove</> : <>Add for all {fmt(elig.total)} (fix later)</>}</button>
                    </div>
                  );
                })()}
              </article>
            );
          })}
          {!visible.length && <p className="text-gray-500">{eligView === 'ineligible' ? 'Every offer here is eligible at all locations in this configuration.' : 'No offers match these filters.'}</p>}
        </div>
        {visible.length > page.length && <button onClick={() => setShown((n) => n + 24)} className={btn.neutral + ' justify-self-center'}>Show {Math.min(24, visible.length - page.length)} more of {visible.length - page.length} remaining</button>}
        </>}
      </section>

      {drawer && <ReviewDrawer ctx={ctx} scope={scope} title={drawer.title} subtitle={drawer.subtitle} filter={drawer.filter} onClose={() => setDrawer(null)} />}
    </>
  );

  /** One working cart per pass, as in ESM: the products and templates chosen here go into one working cart for these locations. */
  const configPanel = (() => {
    const c = active!;
    const narrowed = !!(c.target.groupIds.length || c.target.connectionType || c.target.city);
    return (
      <aside className="grid content-start gap-4 xl:sticky xl:top-2 xl:self-start">
        <Card icon={Layers} color="bg-[#0176d3]" title={`Preview cart (${c.productIds.length + (c.templates?.length ?? 0)})`} subtitle={hasContent(c) ? `${c.productIds.length + (c.templates?.length ?? 0)} item${c.productIds.length + (c.templates?.length ?? 0) === 1 ? '' : 's'} · ${c.count == null ? '…' : fmt(c.count)} location${c.count === 1 ? '' : 's'}` : 'Nothing added yet'}>
          {configs.length > 1 && (
            <div className="flex flex-wrap gap-1">
              {configs.map((x) => (
                <button key={x.id} onClick={() => setActiveId(x.id)} title={`${x.productIds.length + (x.templates?.length ?? 0)} item(s) · ${x.count == null ? '…' : fmt(x.count)} location(s)`}
                  className={'rounded-full border px-2.5 py-0.5 text-xs ' + (x.id === c.id ? 'border-brand bg-blue-50 font-semibold text-brand' : 'border-gray-300 bg-white text-gray-700 hover:border-brand')}>
                  {x.name} · {x.productIds.length + (x.templates?.length ?? 0)}
                </button>
              ))}
            </div>
          )}
          <div className="grid gap-1 rounded-md border border-gray-200 bg-gray-50 p-2 text-xs">
            <p className="text-gray-500">{configs.length > 1 ? `${c.name} applies to` : 'Applies to'}</p>
            <p className="font-medium text-gray-900">{narrowed ? describeTarget(c.target, ctx) : 'All selected locations'} · <span className="tabular-nums">{c.count == null ? <Loader2 className="inline size-3 animate-spin" /> : fmt(c.count)}</span> location{c.count === 1 ? '' : 's'}{c.target.excludeIds?.length ? ` · ${fmt(c.target.excludeIds.length)} taken out` : ''}</p>
            <button onClick={() => setPicking(true)} className="inline-flex items-center gap-1 justify-self-start text-brand hover:underline"><Users className="size-3" />Locations ({c.count == null ? '…' : fmt(c.count)})</button>
            {picking && <LocationsPicker ctx={ctx} scope={scope} target={c.target} onClose={() => setPicking(false)} onDone={(t, n) => { setPicking(false); update(c.id, { target: t, count: n }); }} />}
          </div>
          {hasContent(c) ? (
            <div className="grid gap-1">
              <p className="text-xs text-gray-500">Root products and templates</p>
              {c.productIds.map((id) => { const p = productOf(id) ?? allProducts.find((q) => q.id === id); return p ? (
                <span key={id} className="flex items-center gap-2 rounded bg-gray-50 px-2 py-1 text-xs"><Package className="size-3 text-gray-500" /><span className="flex-1">{p.name}</span><span className="tabular-nums text-gray-600">{money(p.recurring)}/mo</span><button title="Remove" onClick={() => toggleProduct(p)} className="text-gray-400 hover:text-gray-900"><X className="size-3" /></button></span>
              ) : null; })}
              {(c.templates ?? []).map((x) => <span key={x.id} className="flex items-center gap-2 rounded border border-blue-200 bg-white px-2 py-1 text-xs text-blue-900"><LayoutTemplate className="size-3" /><span className="flex-1">Template: {x.name}</span></span>)}
              {(c.promotionIds ?? []).map((id) => { const pr = promotions.find((x) => x.id === id); return pr ? <span key={id} className="inline-flex items-center gap-1 rounded bg-blue-50 px-2 py-1 text-xs text-blue-900"><Tag className="size-3" />Promotion: {pr.name}</span> : null; })}
              {c.count != null && <p className="text-xs tabular-nums text-gray-600">Indicative {money(monthlyOf(c))}/mo at list price, before discounts</p>}
            </div>
          ) : <p className="text-xs text-gray-500">Nothing yet. Add products or a template.</p>}
          {hasContent(c) && <button onClick={() => { const n = newConfiguration(configs.length); onChange((prev) => [...prev, n]); setActiveId(n.id); setPicking(true); }}
            className="justify-self-start text-xs text-brand hover:underline" title="Different products for other locations: a new set with its own locations; every set goes into the same review">+ Another set for other locations</button>}
          {configs.length > 1 && !hasContent(c) && <button onClick={() => { onChange((prev) => prev.filter((x) => x.id !== c.id)); setActiveId(configs[0].id); }} className="justify-self-start text-xs text-gray-500 hover:underline">Remove this empty set</button>}
          <button disabled={!ready.length} onClick={onConfigure} className={btn.brand + ' py-2'}>
            {ready.length ? <>Add to working cart</> : 'Add products or a template'} <ArrowRight className="size-4" />
          </button>
        </Card>
      </aside>
    );
  })();

  return (
    <div className="grid gap-3">
      {confirmEl}
      {/* as in ESM: Products and Cart Templates side by side; both add to the same configuration */}
      <div className="flex items-end gap-1 border-b border-gray-200">
        {([['products', 'Products', Package], ['templates', 'Cart Templates', LayoutTemplate]] as const).map(([k, label, Icon]) => (
          <button key={k} onClick={() => setView(k)} className={'-mb-px inline-flex items-center gap-1.5 border-b-2 px-3 py-2 ' + (view === k ? 'border-brand font-bold text-brand' : 'border-transparent text-gray-700 hover:border-gray-300')}>
            <Icon className="size-4" />{label}{k === 'templates' && templates ? ` (${templates.length})` : ''}
          </button>
        ))}
        <span className="ml-auto pb-2 text-xs text-gray-500">Add root products, apply templates, or both. They go into the working cart together.</span>
      </div>
      {view === 'products' ? (
        <div className="grid gap-4 xl:grid-cols-[260px_minmax(0,1fr)_250px]">{productsView}{configPanel}</div>
      ) : (
        <div className="grid gap-4 xl:grid-cols-[minmax(0,1fr)_260px]">
          <div className="grid min-w-0 content-start gap-3">
            <CartTemplates templates={templates ?? []} loading={!templates} error={tplError} selectedIds={(active?.templates ?? []).map((x) => x.id)} onToggle={toggleTemplate}
              configName="the preview cart" />
          </div>
          {configPanel}
        </div>
      )}
    </div>
  );
}

/** Sort helper so speeds order numerically (76 Mbps < 1 Gbps < 1.6 Gbps). */
function speed(v: string) {
  const m = /([\d.]+)\s*(G|M)/i.exec(v);
  return m ? parseFloat(m[1]) * (m[2].toUpperCase() === 'G' ? 1000 : 1) : 0;
}
