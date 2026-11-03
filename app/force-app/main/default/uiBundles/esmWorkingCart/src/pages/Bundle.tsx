import { useEffect, useMemo, useState } from 'react';
import { AlertTriangle, Check, ChevronDown, ChevronRight, Link2, Loader2, Minus, Plus, RefreshCw, Settings2, Trash2, Unlink, Zap } from 'lucide-react';
import { api, attributesOf, findLine, perfAction, type CartAttribute, type LineTree, type StructNode, type TreeItem } from '@/api/esmCart';
import { btn } from './ui';
import { money } from './Waterfall';

/** Picklist with type-to-find for long lists (as in ESM: type to find the value instead of scrolling). */
export function AttrSelect({ a, disabled, onChange }: { a: CartAttribute; disabled?: boolean; onChange: (v: string) => void }) {
  const [q, setQ] = useState('');
  if (a.options.length <= 6) {
    return (
      <select disabled={disabled} className="rounded border border-gray-300 bg-white px-2 py-1" value={a.value} onChange={(e) => onChange(e.target.value)}>
        {a.options.map((o) => <option key={o} value={o}>{o}</option>)}
      </select>
    );
  }
  const shown = a.options.filter((o) => !q || o.toLowerCase().includes(q.toLowerCase()));
  return (
    <div className="grid gap-1">
      <input disabled={disabled} value={q} onChange={(e) => setQ(e.target.value)} placeholder={`Type to find (${a.options.length} values)`} className="rounded border border-gray-300 bg-white px-2 py-1" />
      <select disabled={disabled} size={Math.min(5, Math.max(2, shown.length))} className="rounded border border-gray-300 bg-white px-1 py-0.5" value={a.value} onChange={(e) => { onChange(e.target.value); setQ(''); }}>
        {shown.map((o) => <option key={o} value={o}>{o}</option>)}
      </select>
    </div>
  );
}

type Props = { cartId: string; rootLineId: string; otherRoots: { lineId: string; productId: string; name: string }[]; onChanged: () => Promise<void>; onTree?: (t: LineTree) => void; defaultOpen?: 'included' | 'addons';
  /** one level open at a time across the line: the parent is told when a level opens, and closes it via closeSignal */
  onActivate?: () => void; closeSignal?: number };

/** Bundle view of a working-cart line: included components (any depth), add-ons, rule effects and Relies On links. */
export default function Bundle({ cartId, rootLineId, otherRoots, onChanged, onTree, defaultOpen, onActivate, closeSignal }: Props) {
  const [tree, setTree] = useState<LineTree | null>(null);
  const [open, setOpen] = useState<'included' | 'addons' | null>(defaultOpen === 'addons' ? 'addons' : null);
  const [busy, setBusy] = useState('');
  const [err, setErr] = useState('');
  const [effects, setEffects] = useState<string[]>([]);
  const [cfg, setCfg] = useState<{ lineId: string; attrs: CartAttribute[] } | null>(null);
  const [linkTarget, setLinkTarget] = useState<Record<string, string>>({});
  useEffect(() => { if (closeSignal) setCfg(null); }, [closeSignal]);

  const load = async () => { const t = await api.lineTree(cartId, rootLineId); setTree(t); onTree?.(t); return t; };
  const [autoOpened, setAutoOpened] = useState(false);
  useEffect(() => { load().catch((e) => setErr(String(e.message ?? e))); }, [cartId, rootLineId]);

  const run = async (label: string, note: string, fn: () => Promise<unknown>) => {
    setBusy(label); setErr('');
    try { perfAction(note); await fn(); await load(); await onChanged(); } catch (e: any) { setErr(String(e.message ?? e)); } finally { setBusy(''); }
  };

  const view = useMemo(() => {
    if (!tree) return null;
    const root = tree.items.find((i) => i.lineId === tree.rootLineId) ?? tree.items[0];
    const byParent = new Map<string, TreeItem[]>();
    tree.items.forEach((i) => { if (i.lineId === root?.lineId) return; const k = i.parentRef ?? ''; byParent.set(k, [...(byParent.get(k) ?? []), i]); });
    const structOf = (productId: string, parentProductId?: string) => tree.structure.find((s) => s.productId === productId && (!parentProductId || s.parentProductId === parentProductId));
    const auto = new Map(tree.autoAdds.map((r) => [r.productId, r]));
    const excl = new Map(tree.excludes.map((r) => [r.productId, r]));
    const productOfRef = new Map(tree.items.map((i) => [i.ref, i]));
    // optional children (add-ons) per parent product, with what is already in the cart
    const addons = tree.structure.filter((s) => s.min === 0 && !auto.has(s.productId)).map((s) => {
      const parentLines = tree.items.filter((i) => i.productId === s.parentProductId);
      const added = tree.items.filter((i) => i.productId === s.productId && parentLines.some((p) => p.ref === i.parentRef));
      return { s, parentName: parentLines[0]?.name ?? '', parentLine: parentLines[0], added };
    }).filter((x) => x.parentLine);
    const total = tree.items.reduce((t, i) => ({ r: t.r + (i.recurring ?? 0) * (i.quantity || 1), o: t.o + (i.oneTime ?? 0) * (i.quantity || 1) }), { r: 0, o: 0 });
    const messages = tree.items.filter((i) => i.message);
    return { root, byParent, structOf, auto, excl, productOfRef, addons, total, messages };
  }, [tree]);

  if (err && !tree) return <p className="flex items-center gap-1 text-xs text-red-700"><AlertTriangle className="size-3" />{err}</p>;
  if (!tree || !view) return <p className="flex items-center gap-1 text-xs text-gray-500"><Loader2 className="size-3 animate-spin" />Loading bundle…</p>;
  const isBundle = tree.structure.length > 0;
  const relies = tree.reliesOn.filter((r) => r.sourceProductId === view.root?.productId);
  const usedBy = tree.links.filter((l) => l.targetLineId === view.root?.lineId);
  if (!isBundle && !relies.length && !usedBy.length) return null;
  if (isBundle && !autoOpened && !cfg && view.root && !busy) { setAutoOpened(true); setTimeout(() => openConfigure(view.root!.lineId), 0); }

  const openConfigure = async (lineId: string) => {
    if (cfg?.lineId === lineId) { setCfg(null); return; }
    onActivate?.();
    setBusy('Loading attributes'); setErr('');
    try { perfAction('Opened Configure (bundle component)'); const rec = await api.bundleRecord(cartId, rootLineId); setCfg({ lineId, attrs: attributesOf(findLine(rec, lineId)) }); setEffects([]); }
    catch (e: any) { setErr(String(e.message ?? e)); } finally { setBusy(''); }
  };
  const changeAttr = async (item: TreeItem, a: CartAttribute, value: string) => {
    setBusy(`Updating ${a.label}`); setErr('');
    try {
      perfAction(`Changed ${item.name} · ${a.label}${a.hasRules ? ' (has rule)' : ''}`);
      const before = tree.items;
      const { tree: next, passes } = await api.applyBundleRules(cartId, rootLineId, item.lineId, { [a.label]: value }, a.hasRules ? 3 : 1);
      const label = (c: string) => next.labels[c] ?? c;
      const fx: string[] = [];
      next.items.forEach((n) => {
        const b = before.find((x) => x.lineId === n.lineId);
        if (!b) { fx.push(`${n.name} included`); return; }
        Object.entries(n.values).forEach(([c, v]) => { if (b.values[c] !== v && !(n.lineId === item.lineId && label(c) === a.label)) fx.push(`${n.name} · ${label(c)}: ${b.values[c] ?? '–'} → ${v}`); });
      });
      before.forEach((b) => { if (!next.items.some((n) => n.lineId === b.lineId)) fx.push(`${b.name} removed`); });
      void passes;
      setEffects(fx.length ? [`Your change to ${a.label} (${value}) also updated:`, ...fx] : []);
      setTree(next); onTree?.(next);
      const rec = await api.bundleRecord(cartId, rootLineId); setCfg({ lineId: item.lineId, attrs: attributesOf(findLine(rec, item.lineId)) });
      await onChanged();
    } catch (e: any) { setErr(String(e.message ?? e)); } finally { setBusy(''); }
  };

  /* ---------- the active level (centre) and the bundle structure (right) ---------- */
  const active = cfg ? tree.items.find((i) => i.lineId === cfg.lineId) : undefined;
  const pathOf = (item: TreeItem) => { const out: TreeItem[] = [item]; let cur = item; while (cur.parentRef && view.productOfRef.get(cur.parentRef)) { cur = view.productOfRef.get(cur.parentRef)!; out.unshift(cur); } return out; };
  const kindOf = (item: TreeItem) => {
    const parent = item.parentRef ? view.productOfRef.get(item.parentRef) : undefined;
    const s = view.structOf(item.productId, parent?.productId);
    const isAuto = view.auto.has(item.productId) && (s?.min ?? 1) === 0;
    return { s, isAuto, optional: (s?.min ?? 1) === 0 && !isAuto };
  };
  const Node = ({ item, depth }: { item: TreeItem; depth: number }) => {
    const { isAuto, optional } = kindOf(item);
    const kids = view.byParent.get(item.ref) ?? [];
    const on = cfg?.lineId === item.lineId;
    const vals = Object.values(item.values).slice(0, 2).join(' · ');
    return (
      <>
        <button disabled={!!busy} onClick={() => { if (!on) openConfigure(item.lineId); }} title={`Show the options of ${item.name}`}
          className={'grid w-full gap-0.5 rounded px-1.5 py-1 text-left ' + (on ? 'bg-blue-50 ring-1 ring-brand' : 'hover:bg-gray-50')} style={{ paddingLeft: 6 + depth * 14 }}>
          <span className="flex items-center gap-1">
            {depth > 0 && <span className="text-gray-300">└</span>}
            <span className={'min-w-0 flex-1 truncate ' + (on ? 'font-semibold text-brand' : 'font-medium')}>{item.name}{item.quantity > 1 ? ` × ${item.quantity}` : ''}</span>
            {item.message && <AlertTriangle className="size-3 shrink-0 text-red-600" />}
            {isAuto && <span title="Included automatically"><Zap className="size-3 shrink-0 text-amber-600" /></span>}
            {optional && <span className="shrink-0 rounded bg-gray-100 px-1 text-[10px] text-gray-600">Add-on</span>}
            <span className="shrink-0 tabular-nums text-gray-600">{money(item.recurring ?? 0)}</span>
          </span>
          {vals && <span className="truncate text-[11px] text-gray-500" style={{ paddingLeft: depth > 0 ? 12 : 0 }}>{vals}</span>}
        </button>
        {kids.map((k) => <Node key={k.lineId} item={k} depth={depth + 1} />)}
      </>
    );
  };

  const addedAddons = view.addons.reduce((t, a) => t + (a.added.length ? 1 : 0), 0);
  const autoCount = tree.items.filter((i) => view.auto.has(i.productId)).length;
  const k = active ? kindOf(active) : null;
  return (
    <div className={'grid gap-3 text-xs ' + (isBundle ? 'xl:grid-cols-[minmax(0,1fr)_minmax(240px,300px)]' : '')}>
      {/* CENTRE: only the active level's options */}
      <div className="grid min-w-0 content-start gap-2">
        {isBundle && (
          <div className="flex flex-wrap items-center gap-3 text-gray-600">
            <span>Bundle total <span className="font-semibold tabular-nums text-gray-900">{money(view.total.r)}/mo</span>{view.total.o ? <> · <span className="font-semibold tabular-nums text-gray-900">{money(view.total.o)}</span> one-time</> : null}</span>
            {autoCount > 0 && <span className="inline-flex items-center gap-1 text-amber-900"><Zap className="size-3" />{autoCount} included automatically</span>}
            {view.messages.length > 0 && <span className="inline-flex items-center gap-1 text-red-700"><AlertTriangle className="size-3" />{view.messages.length} to fix</span>}
          </div>
        )}
        {busy && <p className="flex items-center gap-1 text-gray-600"><Loader2 className="size-3 animate-spin" />{busy}…</p>}
        {err && <p className="flex items-start gap-1 text-red-700"><AlertTriangle className="mt-0.5 size-3 shrink-0" />{err}</p>}
        {effects.length > 0 && <div className="grid gap-0.5 rounded border border-blue-100 bg-blue-50 p-2 text-blue-900">{effects.map((e, i) => <p key={i}>{e}</p>)}</div>}
        {isBundle && (active && cfg ? (
          <div className="grid gap-2 rounded-md border border-gray-200 bg-white p-3">
            <div className="flex flex-wrap items-baseline gap-x-2">
              <p className="flex flex-wrap items-center gap-1 text-gray-500">{pathOf(active).map((x, i, arr) => <span key={x.lineId} className={i === arr.length - 1 ? 'text-sm font-semibold text-gray-900' : ''}>{x.name}{i < arr.length - 1 ? ' ›' : ''}</span>)}</p>
              <span className="ml-auto tabular-nums text-gray-700">{money(active.recurring ?? 0)}/mo{active.oneTime ? ` · ${money(active.oneTime)} one-time` : ''}</span>
            </div>
            {active.message && <p className="flex items-center gap-1 text-red-700"><AlertTriangle className="size-3" />{active.message}</p>}
            {k?.isAuto && <p className="text-amber-900"><Zap className="mr-1 inline size-3" />Included automatically{view.auto.get(active.productId)!.because ? ` because ${view.auto.get(active.productId)!.because}` : ''}. It's removed if that changes.</p>}
            {k?.optional && (
              <div className="flex flex-wrap items-center gap-1.5">
                <span className="rounded bg-gray-100 px-1.5 text-[11px] text-gray-700">Add-on</span>
                {(k.s?.max ?? 1) > 1 && (
                  <span className="inline-flex items-center gap-1">
                    <button disabled={!!busy || active.quantity <= 1} onClick={() => run('Updating quantity', `Quantity ${active.name} ${active.quantity - 1}`, () => api.setQuantity(cartId, rootLineId, active.lineId, active.quantity - 1))} className={btn.neutral + ' px-1.5 py-0.5 text-xs'}><Minus className="size-3" /></button>
                    <span className="w-6 text-center tabular-nums">{active.quantity}</span>
                    <button disabled={!!busy || active.quantity >= (k.s?.max ?? 1)} onClick={() => run('Updating quantity', `Quantity ${active.name} ${active.quantity + 1}`, () => api.setQuantity(cartId, rootLineId, active.lineId, active.quantity + 1))} className={btn.neutral + ' px-1.5 py-0.5 text-xs'}><Plus className="size-3" /></button>
                    <span className="text-gray-500">max {k.s?.max}</span>
                  </span>
                )}
                <button disabled={!!busy} onClick={() => { const id = active.lineId; setCfg(null); run(`Removing ${active.name}`, `Removed add-on ${active.name}`, () => api.removeLine(cartId, rootLineId, id)); }} className={btn.neutral + ' px-2 py-0.5 text-xs'}><Trash2 className="size-3" />Remove</button>
              </div>
            )}
            <div className="grid gap-2 md:grid-cols-2">
              {cfg.attrs.map((a) => (
                <label key={a.label} className="grid gap-0.5">
                  <span className="flex items-center gap-1 text-gray-600">{a.label}{a.hasRules && <span title="Changing this updates related options"><RefreshCw className="size-3 text-gray-400" /></span>}</span>
                  <AttrSelect a={a} disabled={!!busy} onChange={(v) => changeAttr(active, a, v)} />
                </label>
              ))}
              {!cfg.attrs.length && <p className="text-gray-500">This level has no options to set.</p>}
            </div>
            <p className="text-gray-500">Changes are saved straight away. Options marked <RefreshCw className="inline size-3" /> also update related levels; what changed is shown above.</p>
          </div>
        ) : <p className="rounded-md border border-dashed border-gray-300 p-3 text-gray-500">Select a level in the bundle structure to see its options.</p>)}

        {relies.map((r) => {
          const link = tree.links.find((l) => l.sourceLineId === view.root?.lineId);
          const candidates = otherRoots.filter((o) => o.productId === r.targetProductId);
          return (
            <div key={r.id} className="flex flex-wrap items-center gap-2 rounded border border-gray-200 bg-white p-2">
              <Link2 className="size-3 text-gray-500" /><span className="font-medium">Relies on {r.targetName}</span>
              {link ? (
                <>
                  <span className="text-green-800">Linked to {link.targetName ?? r.targetName}</span>
                  <button disabled={!!busy} onClick={() => run('De-linking', 'De-linked Relies On', () => api.delink(link.id))} className={btn.neutral + ' ml-auto px-2 py-0.5 text-xs'}><Unlink className="size-3" />De-link</button>
                </>
              ) : candidates.length ? (
                <>
                  <select value={linkTarget[r.id] ?? candidates[0].lineId} onChange={(e) => setLinkTarget((x) => ({ ...x, [r.id]: e.target.value }))} className="rounded border border-gray-300 bg-white px-2 py-0.5">
                    {candidates.map((c, i) => <option key={c.lineId} value={c.lineId}>{c.name}{i === 0 ? ' (suggested)' : ''}</option>)}
                  </select>
                  <span className="text-gray-500">max {r.max ?? 1}</span>
                  <button disabled={!!busy} onClick={() => run('Linking', 'Linked Relies On', () => api.linkProducts(cartId, view.root!.lineId, r.id, linkTarget[r.id] ?? candidates[0].lineId))} className={btn.brand + ' ml-auto px-2 py-0.5 text-xs'}><Link2 className="size-3" />Link</button>
                </>
              ) : <span className="text-amber-900">Add {r.targetName} to this working cart to link it.</span>}
            </div>
          );
        })}
        {usedBy.length > 0 && <p className="flex items-center gap-1 text-gray-600"><Link2 className="size-3" />Used by: {usedBy.map((u) => u.sourceName).join(', ')}</p>}
      </div>

      {/* RIGHT: bundle structure, click a level to configure it */}
      {isBundle && (
        <aside className="grid content-start gap-2 rounded-md border border-gray-200 bg-white p-2 xl:sticky xl:top-2 xl:max-h-[calc(100vh-2rem)] xl:overflow-y-auto">
          <p className="px-1 text-[11px] font-semibold uppercase tracking-wide text-gray-500">Bundle structure</p>
          <div className="grid gap-0.5">{view.root && <Node item={view.root} depth={0} />}</div>
          <div className="border-t border-gray-100 pt-1.5">
            <button onClick={() => setOpen(open === 'addons' ? null : 'addons')} className="flex w-full items-center gap-1 px-1 text-left font-medium text-brand">{open === 'addons' ? <ChevronDown className="size-3" /> : <ChevronRight className="size-3" />}Add-ons ({addedAddons} of {view.addons.length} added)</button>
            {open === 'addons' && (
              <div className="mt-1 grid gap-1">
                {view.addons.map(({ s, parentName, added }) => {
                  const exRule = view.excl.get(s.productId);
                  const exActive = !!exRule?.because && (() => {
                    const m = /^(.*) is (.*)$/.exec(exRule.because!); if (!m) return false;
                    return tree.items.some((i) => Object.entries(i.values).some(([c, v]) => (tree.labels[c] ?? c) === m[1] && v === m[2]));
                  })();
                  const full = added.reduce((t, a) => t + (a.quantity || 1), 0) >= (s.max || 1);
                  return (
                    <div key={s.parentProductId + s.productId} className="grid gap-0.5 rounded px-1.5 py-1 hover:bg-gray-50">
                      <span className="flex items-center gap-1">
                        {added.length ? <Check className="size-3 text-green-700" /> : <Plus className="size-3 text-gray-400" />}
                        <span className="min-w-0 flex-1 truncate font-medium">{s.name}</span>
                        {!full && <button disabled={!!busy || !s.pricebookEntryId || exActive} onClick={() => run(`Adding ${s.name}`, `Added add-on ${s.name}`, () => api.addChild(cartId, rootLineId, s.pricebookEntryId!))} className={btn.brand + ' px-1.5 py-0 text-[11px]'}><Plus className="size-3" />{added.length ? 'Another' : 'Add'}</button>}
                        {added.length > 0 && <button disabled={!!busy} onClick={() => openConfigure(added[0].lineId)} className={btn.neutral + ' px-1.5 py-0 text-[11px]'}><Settings2 className="size-3" /></button>}
                      </span>
                      <span className="pl-4 text-[11px] text-gray-500">{money(s.price?.recurring ?? 0)}/mo{s.price?.oneTime ? ` · ${money(s.price.oneTime)} one-time` : ''}{s.depth > 1 ? ` · under ${parentName}` : ''}{s.max > 1 ? ` · up to ${s.max}` : ''}{exActive && !added.length ? ` · not available when ${exRule!.because}` : ''}</span>
                    </div>
                  );
                })}
                {!view.addons.length && <p className="px-1 text-gray-500">This offer has no add-ons.</p>}
              </div>
            )}
          </div>
        </aside>
      )}
    </div>
  );
}

export type { StructNode };
