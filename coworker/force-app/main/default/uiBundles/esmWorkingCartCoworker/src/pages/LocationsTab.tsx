import { useEffect, useState } from 'react';
import { Search, ChevronLeft, ChevronRight, Loader2, Filter, CheckSquare, ClipboardList, Download, FolderPlus, X, MapPin, Upload } from 'lucide-react';
import AddSitesPanel from './AddSitesPanel';
import { setup, type Installed } from '@/api/quoteSetup';
import { api, type Context, type Member, type MemberFacets, type MemberFilters, type MemberIdResult, type ScopeParams } from '@/api/esmCart';
import { btn } from './ui';
import { AddedFilter, FilterChips, MultiSelect, SortSelect, presetRange, addedLabel, isRecent, ADDED_LABEL, type AddedPreset, Hl, words, QuickViews, downloadCsv } from './Filters';

const fmt = (n: number) => n.toLocaleString();

/**
 * ESM Location tab with today's layout: Group by, Displaying (Location View / Serviceability), search,
 * select groups or locations, then Add Products. Selection is passed to the new experience as ids.
 */
export default function LocationsTab({ ctx, onAddProducts, onChanged, onSelection, preset, onPdf, openAddKey }: { ctx: Context; onAddProducts: (s: ScopeParams) => void; onPdf?: (f: File) => void; openAddKey?: number; onChanged?: () => void; onSelection?: (s: { groupIds: string[]; memberIds: string[] }) => void;
  /** filters to apply from outside, for example when a coworker check is clicked (a new key applies them again) */
  preset?: { key: number; f: Partial<MemberFilters> } | null }) {
  const [groupBy, setGroupBy] = useState<'none' | 'group'>('none');
  const [view, setView] = useState<'location' | 'serviceability'>('location');
  const [groupIds, setGroupIds] = useState<string[]>([]);
  const [memberIds, setMemberIds] = useState<string[]>([]);
  /* the coworker sees what is selected here, so the user never has to name it */
  useEffect(() => { onSelection?.({ groupIds, memberIds }); }, [groupIds, memberIds]);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [data, setData] = useState<{ total: number; rows: Member[] }>({ total: 0, rows: [] });
  const [loading, setLoading] = useState(false);
  const [addOpen, setAddOpen] = useState(false);
  const [dropFile, setDropFile] = useState<File | null>(null);
  const [addMode, setAddMode] = useState<'file' | 'one'>('file');
  const [reload, setReload] = useState(0);
  /* what the customer already has installed at these sites (from past orders), shown on the rows and as a filter */
  const [installed, setInstalled] = useState<Installed[]>([]);
  const [hasSel, setHasSel] = useState<string[]>([]);
  useEffect(() => { setup.account(ctx.quote.id).then((v) => setInstalled(v.installed.filter((i) => i.onThisQuote > 0))).catch(() => setInstalled([])); }, [ctx.quote.id]);
  const hasAt = new Map<string, string[]>();
  installed.forEach((i) => i.memberIds.forEach((id) => hasAt.set(id, [...(hasAt.get(id) ?? []), i.product])));
  useEffect(() => { if (openAddKey) { setDropFile(null); setAddMode('file'); setAddOpen(true); } }, [openAddKey]);
  const [dragging, setDragging] = useState(false);
  const pageSize = 15;
  const groups = ctx.scope.byGroup;
  const gid = (g: { id?: string; key: string }) => g.id ?? g.key;

  /* search and filters: when the location was added, quote group, city, access, address status, with or without products; plus sorting */
  const [showFilters, setShowFilters] = useState(true);
  const [f, setF] = useState<MemberFilters>(preset ? { sort: 'name', ...preset.f } : { sort: 'name' });
  useEffect(() => { if (!f.ids?.length) setHasSel([]); }, [f.ids]);
  /* a preset (a coworker check or card) always shows the plain list, so the filtered locations are visible */
  useEffect(() => { if (preset) { setF({ sort: 'name', ...preset.f }); setGroupBy('none'); setSearch(''); setPage(1); setShowFilters(true); } }, [preset?.key]);
  const [added, setAdded] = useState<{ p: AddedPreset; c: { from?: string; to?: string } }>({ p: 'any', c: {} });
  const [facets, setFacets] = useState<MemberFacets | null>(null);
  const [selecting, setSelecting] = useState(false);
  const [qview, setQview] = useState<string | null>(null);
  const [pasteOpen, setPasteOpen] = useState(false);
  const [pasteText, setPasteText] = useState('');
  const [pasteResult, setPasteResult] = useState<MemberIdResult | null>(null);
  const [exporting, setExporting] = useState(false);
  const [saveAs, setSaveAs] = useState<null | { info: MemberIdResult | null; name: string; busy: boolean; done?: string; error?: string }>(null);
  const filters: MemberFilters = { ...f, idsLabel: undefined, ...presetRange(added.p, added.c) };
  const fKey = JSON.stringify(filters);
  const set = (patch: Partial<MemberFilters>) => { setPage(1); setQview(null); setF((x) => ({ ...x, ...patch })); };
  const filtered = !!search.trim() || Object.entries(filters).some(([k, v]) => k !== 'sort' && v !== undefined && v !== '' && !(Array.isArray(v) && !v.length));
  useEffect(() => { api.memberFacets(ctx.quote.id).then(setFacets).catch(() => setFacets(null)); }, [ctx.quote.id, reload]);
  useEffect(() => {
    if (groupBy === 'group') return;
    const t = setTimeout(() => {
      setLoading(true);
      api.memberList(ctx.quote.id, page, pageSize, search.trim(), filters).then((data) => setData({ total: data.total, rows: data.rows })).finally(() => setLoading(false));
    }, 250);
    return () => clearTimeout(t);
  }, [search, page, groupBy, ctx.quote.id, fKey, reload]);
  const selectAllMatching = () => { setSelecting(true); api.memberListIds(ctx.quote.id, search.trim(), filters).then((r) => setMemberIds((x) => Array.from(new Set([...x, ...r.ids])))).finally(() => setSelecting(false)); };
  const nameOf = (list: { id?: string; name: string }[] | undefined, id: string) => list?.find((o) => (o.id ?? o.name) === id)?.name ?? id;
  const clearAll = () => { setPage(1); setF({ sort: f.sort }); setAdded({ p: 'any', c: {} }); setSearch(''); setQview(null); setPasteResult(null); };
  const ws = words(search);
  /* quick views */
  const pickView = (id: string) => {
    setPage(1); setSearch(''); setQview(id); setPasteResult(null);
    setAdded(id === 'today' ? { p: 'today', c: {} } : { p: 'any', c: {} });
    const notValid = (facets?.addressStatuses ?? []).map((a) => a.name).filter((n) => n.toLowerCase() !== 'valid');
    setF({ sort: id === 'today' ? 'newest' : f.sort, ...(id === 'notquoted' ? { products: 'without' } : id === 'address' ? { addressStatuses: notValid } : id === 'nogroup' ? { groupIds: ['none'] } : id === 'copper' ? { connectionTypes: ['Copper'] } : {}) });
  };
  /* a pasted list from Excel: one value per line, or separated by commas, semicolons or tabs */
  const applyPaste = () => {
    const vals = Array.from(new Set(pasteText.split(/[\n\r,;\t]+/).map((v) => v.trim()).filter(Boolean))).slice(0, 1000);
    if (!vals.length) return;
    setPasteOpen(false); setQview(null); setPage(1);
    const next = { ...f, list: vals };
    setF(next);
    api.memberListIds(ctx.quote.id, search.trim(), { ...next, ...presetRange(added.p, added.c) }).then(setPasteResult).catch(() => setPasteResult(null));
  };
  const exportCsv = async () => {
    setExporting(true);
    try {
      const all: Member[] = [];
      for (let pg = 1; pg <= Math.min(25, Math.ceil(data.total / 200)); pg++) all.push(...(await api.memberList(ctx.quote.id, pg, 200, search.trim(), filters)).rows);
      downloadCsv(`${ctx.quote.name} - locations.csv`, ['Location', 'Street Address', 'City', 'Postal Code', 'Country', 'Quote Group', 'Address Status', 'Access', 'Max Download', 'Max Upload', 'Added'],
        all.map((m) => [m.name, m.street ?? '', m.city ?? '', m.postalCode ?? '', m.country ?? '', m.group ?? '', m.addressStatus ?? '', checked_(m) ? m.connectionType ?? '' : 'Not checked yet', checked_(m) ? m.maxDownload ?? '' : '', checked_(m) ? m.maxUpload ?? '' : '', m.createdDate ? new Date(m.createdDate).toLocaleString() : '']));
    } finally { setExporting(false); }
  };
  /*
   * Save the filtered locations as a new quote group (standard ESM procedure). Only locations that are not in a group yet:
   * a location belongs to one group, and moving it out of a group would leave that group's lines no longer applying to it.
   */
  const openSaveAs = () => {
    setSaveAs({ info: null, name: '', busy: false });
    api.memberListIds(ctx.quote.id, search.trim(), filters).then((info) => setSaveAs((x) => x && { ...x, info }));
  };
  const doSaveAs = async () => {
    if (!saveAs?.info || !saveAs.name.trim()) return;
    const ids = saveAs.info.ungroupedIds;
    if (!ids.length) return;
    setSaveAs({ ...saveAs, busy: true, error: undefined });
    try {
      await api.createGroup(ctx.quote.id, saveAs.name.trim(), ids);
      setSaveAs({ ...saveAs, busy: false, done: `Quote group "${saveAs.name.trim()}" created with ${ids.length.toLocaleString()} location${ids.length === 1 ? '' : 's'}.` });
      api.memberFacets(ctx.quote.id).then(setFacets); onChanged?.();
    } catch (e: any) { setSaveAs({ ...saveAs, busy: false, error: String(e?.message ?? e) }); }
  };
  const chips = [
    ...(search.trim() ? [{ key: 'q', label: `Search: ${search.trim()}`, onRemove: () => setSearch('') }] : []),
    ...(added.p !== 'any' ? [{ key: 'added', label: added.p === 'custom' ? `Added ${added.c.from ?? '…'} – ${added.c.to ?? '…'}` : `Added ${ADDED_LABEL[added.p].toLowerCase()}`, onRemove: () => { setPage(1); setAdded({ p: 'any', c: {} }); } }] : []),
    ...(f.groupIds ?? []).map((id) => ({ key: 'g' + id, label: `Group: ${nameOf(facets?.groups, id)}`, onRemove: () => set({ groupIds: (f.groupIds ?? []).filter((x) => x !== id) }) })),
    ...(f.cities ?? []).map((c) => ({ key: 'c' + c, label: `City: ${c}`, onRemove: () => set({ cities: (f.cities ?? []).filter((x) => x !== c) }) })),
    ...(f.connectionTypes ?? []).map((c) => ({ key: 't' + c, label: `Access: ${c === 'notchecked' ? 'not checked yet' : c}`, onRemove: () => set({ connectionTypes: (f.connectionTypes ?? []).filter((x) => x !== c) }) })),
    ...(f.addressStatuses ?? []).map((c) => ({ key: 'a' + c, label: `Address: ${c}`, onRemove: () => set({ addressStatuses: (f.addressStatuses ?? []).filter((x) => x !== c) }) })),
    ...(f.products ? [{ key: 'p', label: f.products === 'with' ? 'Already quoted' : 'Not quoted yet', onRemove: () => set({ products: '' }) }] : []),
    ...(f.offerIds ?? []).map((id) => ({ key: 'o' + id, label: `Has offer: ${nameOf(facets?.offers, id)}`, onRemove: () => set({ offerIds: (f.offerIds ?? []).filter((x) => x !== id) }) })),
    ...(f.ids?.length || f.idGroups?.length ? [{ key: 'ids', label: f.idsLabel ?? 'Locations from the coworker card', onRemove: () => set({ ids: undefined, idGroups: undefined, idsLabel: undefined }) }] : []),
    ...(f.list?.length ? [{ key: 'list', label: `Pasted list: ${f.list.length.toLocaleString()} value${f.list.length === 1 ? '' : 's'}`, onRemove: () => { set({ list: undefined }); setPasteResult(null); } }] : []),
  ];

  const inGroup = (m: Member) => { const g = groups.find((x) => x.key === m.group); return !!g && groupIds.includes(gid(g)); };
  const checked = (m: Member) => inGroup(m) || memberIds.includes(m.id);
  const toggle = (m: Member) => { if (!inGroup(m)) setMemberIds((x) => (x.includes(m.id) ? x.filter((y) => y !== m.id) : [...x, m.id])); };
  const toggleGroup = (id: string) => setGroupIds((x) => (x.includes(id) ? x.filter((y) => y !== id) : [...x, id]));
  const selectedCount = groups.filter((g) => groupIds.includes(gid(g))).reduce((t, g) => t + g.count, 0) + memberIds.length;
  const pages = Math.max(1, Math.ceil(data.total / pageSize));
  // same columns as the ESM Location tab in this org
  const cols = view === 'location'
    ? ['Offer', 'Location', 'Street Address', 'City', 'State', 'Country', 'Postal Code', 'Quote Group', 'Service Account', 'Premises', 'Service Point', 'Added']
    : ['Location', 'Street Address', 'City', 'Quote Group', 'Address Status', 'Broadband Connection Type', 'Max Download Speed', 'Max Upload Speed', 'Added'];
  /* access and speeds come from the serviceability check, which runs after the address is verified */
  const checked_ = (m: Member) => (m.addressStatus ?? '').toLowerCase() === 'valid' && !!m.connectionType;
  const cell = (m: Member, c: string) => ({
    Offer: '---', 'Street Address': m.street ?? m.name, State: (m as any).state ?? '', 'Service Account': '', Premises: '', 'Service Point': '',
    City: m.city ?? '', 'Postal Code': m.postalCode ?? '', Country: m.country ?? '',
    'Broadband Connection Type': checked_(m) ? (m.connectionType ?? '') : 'Not checked yet', 'Max Download Speed': checked_(m) ? String(m.maxDownload ?? '') : '', 'Max Upload Speed': checked_(m) ? String(m.maxUpload ?? '') : '',
    'Quote Group': m.group ?? '', 'Address Status': m.addressStatus ?? '', Added: addedLabel(m.createdDate), Location: m.name,
  } as Record<string, string>)[c];

  const openAdd = (file?: File | null, mode: 'file' | 'one' = 'file') => { setDropFile(file ?? null); setAddMode(mode); setAddOpen(true); };
  const empty = !loading && !filtered && data.total === 0 && (ctx.scope.quoteTotal ?? ctx.scope.total) === 0;
  const panel = <AddSitesPanel open={addOpen} onClose={() => setAddOpen(false)} quoteId={ctx.quote.id} groups={facets?.groups ?? []} existingNames={[]} initialFile={dropFile} startMode={addMode}
    onPdf={onPdf} onAdded={(n) => { if (n) { setReload((r) => r + 1); onChanged?.(); } }} />;

  if (empty) return (
    <section className="grid gap-3 rounded-md border border-gray-200 bg-white p-6 shadow-sm">
      <div onDragOver={(e) => { e.preventDefault(); setDragging(true); }} onDragLeave={() => setDragging(false)} onDrop={(e) => { e.preventDefault(); setDragging(false); const f = e.dataTransfer.files[0]; if (f) openAdd(f); }}
        className={'grid place-items-center gap-3 rounded-2xl border-2 border-dashed px-6 py-14 text-center ' + (dragging ? 'border-brand bg-blue-50' : 'border-gray-300')}>
        <span className="inline-flex size-14 items-center justify-center rounded-2xl bg-brand text-white"><MapPin className="size-7" /></span>
        <h3 className="text-xl font-bold text-gray-900">Where does {ctx.quote.accountName ?? 'the customer'} need service?</h3>
        <p className="max-w-lg text-sm text-gray-600">Drop the customer's site list here (Excel or CSV{onPdf ? ', or a PDF the coworker reads' : ''}). You check a preview, fix anything in place, and the sites go into quote groups by type. Or add them one by one.</p>
        <div className="flex flex-wrap justify-center gap-2">
          <button onClick={() => openAdd()} className={btn.brand + ' px-4'}><Upload className="size-4" />Choose a file</button>
          <button onClick={() => openAdd(null, 'one')} className={btn.neutral}>Add sites one by one</button>
        </div>
        <p className="text-xs text-gray-400">ESM checks every address in the background once the sites are on the quote.</p>
      </div>
      {panel}
    </section>
  );

  return (
    <section className="grid gap-3 rounded-md border border-gray-200 bg-white p-4 shadow-sm">
      {panel}
      <div className="flex flex-wrap items-end gap-3">
        <label className="grid gap-0.5 text-xs text-gray-600">Group by
          <select value={groupBy} onChange={(e) => setGroupBy(e.target.value as 'none' | 'group')} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900"><option value="none">No Grouping</option><option value="group">Group</option></select></label>
        <label className="grid gap-0.5 text-xs text-gray-600">Displaying
          <select value={view} onChange={(e) => setView(e.target.value as 'location' | 'serviceability')} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900"><option value="location">All</option><option value="serviceability">Serviceability</option></select></label>
        {groupBy === 'none' && <div className="relative ml-auto w-72"><Search className="absolute left-2 top-2 size-4 text-gray-400" /><input value={search} onChange={(e) => { setSearch(e.target.value); setPage(1); }} className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" placeholder="Search name, address, city, postcode, group" title="Searches location name, street, city, postal code and quote group" /></div>}
        <button onClick={() => openAdd()} className={btn.neutral + (groupBy === 'none' ? '' : ' ml-auto')} title="Add sites from the customer's file, or one by one"><MapPin className="size-4" />Add sites</button>
        {groupBy === 'none' && <button onClick={() => setShowFilters(!showFilters)} title={showFilters ? 'Hide filters' : 'Show filters'} className={'rounded border p-1.5 ' + (showFilters ? 'border-brand text-brand' : 'border-gray-300 text-gray-600')}><Filter className="size-4" /></button>}
      </div>
      {groupBy === 'none' && showFilters && (
        <div className="flex flex-wrap items-center gap-2 rounded border border-gray-200 bg-gray-50 p-2">
          <AddedFilter noun="location" preset={added.p} custom={added.c} onChange={(p, c) => { setPage(1); setAdded({ p, c }); }} />
          <MultiSelect label="Quote group" options={facets?.groups ?? []} value={f.groupIds ?? []} onChange={(v) => set({ groupIds: v })} />
          <MultiSelect label="City" options={(facets?.cities ?? []).map((o) => ({ ...o, id: o.name }))} value={f.cities ?? []} onChange={(v) => set({ cities: v })} />
          <MultiSelect label="Address status" searchable={false} hint="Result of the address check" options={(facets?.addressStatuses ?? []).map((o) => ({ ...o, id: o.name }))} value={f.addressStatuses ?? []} onChange={(v) => set({ addressStatuses: v })} />
          <MultiSelect label="Access" searchable={false} hint="Known once the address is verified and its serviceability checked" options={[...(facets?.connectionTypes ?? []).map((o) => ({ ...o, id: o.name })), ...(facets?.notChecked ? [{ id: 'notchecked', name: 'Not checked yet', count: facets.notChecked }] : [])]} value={f.connectionTypes ?? []} onChange={(v) => set({ connectionTypes: v })} />
          <MultiSelect label="Quoted" single searchable={false} hint="Whether the location already has an offer on this quote, directly or through its quote group" options={[{ id: 'with', name: 'Already quoted', count: facets?.quoted ?? NaN }, { id: 'without', name: 'Not quoted yet', count: facets?.notQuoted ?? NaN }]} value={f.products ? [f.products] : []} onChange={(v) => set({ products: (v[0] as 'with' | 'without') ?? '' })} />
          {installed.length > 0 && <MultiSelect label="Already has" searchable={false} hint="Products already installed at the site, from the customer's past orders" options={installed.map((i) => ({ id: i.product, name: i.product, count: i.onThisQuote }))} value={hasSel}
            onChange={(v) => { setHasSel(v); const ids = Array.from(new Set(installed.filter((i) => v.includes(i.product)).flatMap((i) => i.memberIds))); set(v.length ? { ids, idGroups: [], idsLabel: `Already has ${v.join(' or ')}` } : { ids: undefined, idGroups: undefined, idsLabel: undefined }); }} />}
          {(facets?.offers?.length ?? 0) > 0 && <MultiSelect label="Offer on quote" hint="Locations that already have this offer, directly or through their quote group" placeholder="Search offers" options={facets?.offers ?? []} value={f.offerIds ?? []} onChange={(v) => set({ offerIds: v })} />}
          <button onClick={() => setPasteOpen(!pasteOpen)} className={'inline-flex items-center gap-1 rounded border px-2 py-1.5 text-sm ' + (f.list?.length ? 'border-brand bg-brand-light text-brand' : 'border-gray-300 bg-white text-gray-800')} title="Paste site names, postcodes or addresses from Excel"><ClipboardList className="size-3.5" />Paste a list</button>
          <div className="ml-auto"><SortSelect value={f.sort ?? 'name'} onChange={(v) => set({ sort: v })} options={[['name', 'Name A–Z'], ['newest', 'Newest added first'], ['oldest', 'Oldest added first'], ['city', 'City'], ['group', 'Quote group']]} /></div>
        </div>
      )}
      {groupBy === 'none' && pasteOpen && (
        <div className="grid gap-2 rounded border border-brand/30 bg-brand-light/40 p-3 text-sm">
          <p className="text-gray-700">Paste location names, postcodes or street addresses, one per line or separated by commas, for example a column copied from Excel. Up to 1,000 values; they must match exactly (capitals do not matter).</p>
          <textarea autoFocus value={pasteText} onChange={(e) => setPasteText(e.target.value)} rows={5} className="w-full rounded border border-gray-300 p-2 font-mono text-xs" placeholder={'Store 0401 London\nEC1A 4AA\n10 High Street'} />
          <div className="flex items-center gap-2">
            <button onClick={applyPaste} disabled={!pasteText.trim()} className={btn.brand}>Find these locations</button>
            <button onClick={() => setPasteOpen(false)} className={btn.neutral}>Cancel</button>
            <span className="text-xs text-gray-500">{Array.from(new Set(pasteText.split(/[\n\r,;\t]+/).map((v) => v.trim()).filter(Boolean))).length.toLocaleString()} values</span>
          </div>
        </div>
      )}
      {groupBy === 'none' && pasteResult && f.list?.length ? (
        <p className={'rounded px-2 py-1 text-xs ' + (pasteResult.unmatched.length ? 'bg-amber-50 text-amber-900' : 'bg-green-50 text-green-800')}>
          Found {pasteResult.total.toLocaleString()} location{pasteResult.total === 1 ? '' : 's'} for {(f.list.length - pasteResult.unmatched.length).toLocaleString()} of {f.list.length.toLocaleString()} pasted values.
          {pasteResult.unmatched.length > 0 && <> Not found: {pasteResult.unmatched.slice(0, 8).join(', ')}{pasteResult.unmatched.length > 8 ? ` and ${pasteResult.unmatched.length - 8} more` : ''}. <button onClick={() => navigator.clipboard?.writeText(pasteResult.unmatched.join('\n'))} className="text-brand hover:underline">Copy the values not found</button></>}
        </p>
      ) : null}
      {groupBy === 'none' && <QuickViews views={[{ id: 'today', label: 'Added today' }, { id: 'notquoted', label: 'Not quoted yet' }, { id: 'address', label: 'Address needs checking' }, { id: 'nogroup', label: 'Not in a group' }, { id: 'copper', label: 'Copper access' }]} active={qview} onPick={pickView} />}
      {groupBy === 'none' && <FilterChips chips={chips} onClearAll={clearAll} />}

      <div className="max-h-[70vh] overflow-auto rounded border border-gray-200">
        <table className="w-full text-left text-sm">
          <thead className="sticky top-0 z-20 bg-gray-50 text-xs font-semibold text-gray-700 shadow-[0_1px_0_0_rgba(229,231,235,1)]">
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
                {cols.map((c) => <td key={c} className={'p-2 ' + (c === 'Offer' ? 'text-gray-400' : c === 'Added' ? 'whitespace-nowrap text-xs text-gray-600' : '')}>{['Location', 'Street Address', 'City', 'Postal Code', 'Quote Group'].includes(c) ? <Hl text={cell(m, c)} words={ws} /> : cell(m, c)}{c === 'Location' && hasAt.has(m.id) && <span title="Already installed at this site (past order)" className="ml-1 whitespace-nowrap rounded bg-green-50 px-1 py-0.5 text-[10px] font-semibold text-green-800">Has {hasAt.get(m.id)!.join(', ')}</span>}{c === 'Added' && isRecent(m.createdDate) && <span className="ml-1 rounded bg-blue-100 px-1 py-0.5 text-[10px] font-semibold text-brand">New</span>}</td>)}
              </tr>
            ))}
          </tbody>
        </table>
        {loading && groupBy === 'none' && <p className="flex items-center gap-2 p-3 text-gray-500"><Loader2 className="size-4 animate-spin" /> Loading…</p>}
      </div>

      <div className="flex flex-wrap items-center gap-3 text-xs text-gray-600">
        {groupBy === 'none' && <>
          <span className="tabular-nums">{data.total ? <>Showing {fmt((page - 1) * pageSize + 1)} - {fmt(Math.min(page * pageSize, data.total))} of {fmt(data.total)} records{filtered ? ` (filtered from ${fmt(ctx.scope.quoteTotal || ctx.scope.total)})` : ''}</> : filtered ? <>No locations match these filters. <button onClick={clearAll} className="text-brand hover:underline">Clear all filters</button></> : 'No records'}</span>
          <button disabled={page <= 1} onClick={() => setPage((p) => p - 1)} className="rounded border border-gray-300 bg-white p-1 disabled:opacity-40"><ChevronLeft className="size-4" /></button>
          <button disabled={page >= pages} onClick={() => setPage((p) => p + 1)} className="rounded border border-gray-300 bg-white p-1 disabled:opacity-40"><ChevronRight className="size-4" /></button>
        </>}
        {groupBy === 'none' && filtered && data.total > 0 && <button disabled={selecting} onClick={selectAllMatching} className="inline-flex items-center gap-1 text-brand hover:underline disabled:opacity-50">{selecting ? <Loader2 className="size-3 animate-spin" /> : <CheckSquare className="size-3" />}Select all {fmt(data.total)} matching</button>}
        {memberIds.length > 0 && <button onClick={() => setMemberIds([])} className="text-brand hover:underline">Clear selection</button>}
        {groupBy === 'none' && data.total > 0 && <button disabled={exporting} onClick={exportCsv} className="inline-flex items-center gap-1 text-brand hover:underline disabled:opacity-50" title="Download these locations as a CSV file for Excel">{exporting ? <Loader2 className="size-3 animate-spin" /> : <Download className="size-3" />}Export{data.total > 5000 ? ' first 5,000' : ''}</button>}
        {groupBy === 'none' && filtered && data.total > 0 && <button onClick={openSaveAs} className="inline-flex items-center gap-1 text-brand hover:underline" title="Create a quote group from the locations shown that are not in a group yet"><FolderPlus className="size-3" />Save as quote group</button>}
        <span className="ml-auto">View Selected ({fmt(selectedCount)})</span>
        <button disabled={!selectedCount} onClick={() => onAddProducts({ groupIds, memberIds })} className={btn.brand}>Add Products</button>
      </div>
      {saveAs && (
        <div className="fixed inset-0 z-50 grid place-items-center bg-black/30 p-4" role="dialog" aria-modal="true">
          <div className="grid w-full max-w-lg gap-3 rounded-md bg-white p-5 text-sm shadow-xl">
            <div className="flex items-start justify-between"><h2 className="text-base font-bold">Save as quote group</h2><button onClick={() => setSaveAs(null)} title="Close"><X className="size-4 text-gray-500" /></button></div>
            {!saveAs.info ? <p className="flex items-center gap-2 text-gray-600"><Loader2 className="size-4 animate-spin" />Checking the {fmt(data.total)} locations…</p> : saveAs.done ? (
              <><p className="rounded bg-green-50 px-2 py-1.5 text-green-800">{saveAs.done}</p><p className="text-gray-600">Choose Group by → Group to select it and add products.</p>
                <div className="flex justify-end"><button onClick={() => setSaveAs(null)} className={btn.brand}>Done</button></div></>
            ) : (<>
              {saveAs.info.ungrouped > 0 && <label className="grid gap-1 text-xs font-medium text-gray-700">Group name
                <input autoFocus value={saveAs.name} onChange={(e) => setSaveAs({ ...saveAs, name: e.target.value })} className="rounded border border-gray-300 px-2 py-1.5 text-sm font-normal" placeholder="For example London copper sites" /></label>}
              {saveAs.info.ungrouped > 0
                ? <p className="text-gray-700">{fmt(saveAs.info.ungrouped)} of these {fmt(saveAs.info.total)} locations are not in a quote group yet and will go into the new group. The new group starts without products: select it and use Add Products.</p>
                : <p className="rounded bg-gray-50 px-2 py-1.5 text-gray-700">All {fmt(saveAs.info.total)} locations are already in a quote group, so there is nothing to save as a new group.</p>}
              {saveAs.info.inGroups.length > 0 && (
                <p className="rounded border border-gray-200 bg-gray-50 p-2 text-xs text-gray-600">Left out: {fmt(saveAs.info.total - saveAs.info.ungrouped)} already in a group ({saveAs.info.inGroups.map((g) => `${g.name}: ${fmt(g.count)}`).join(', ')}). A location belongs to one quote group only, and that group's lines apply to it, so it stays where it is. To move locations between groups, use the standard ESM group screens.</p>
              )}
              {saveAs.info.total >= 10000 && <p className="text-xs text-gray-500">Only the first 10,000 locations are included.</p>}
              {saveAs.error && <p className="rounded bg-red-50 px-2 py-1 text-red-800">{saveAs.error}</p>}
              <div className="flex justify-end gap-2">
                <button onClick={() => setSaveAs(null)} className={btn.neutral}>Cancel</button>
                {saveAs.info.ungrouped > 0 && <button disabled={!saveAs.name.trim() || saveAs.busy} onClick={doSaveAs} className={btn.brand}>{saveAs.busy && <Loader2 className="size-4 animate-spin" />}Create group with {fmt(saveAs.info.ungrouped)} location{saveAs.info.ungrouped === 1 ? '' : 's'}</button>}
              </div>
            </>)}
          </div>
        </div>
      )}
    </section>
  );
}
