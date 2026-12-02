import { useEffect, useMemo, useState, type ReactElement } from 'react';
import {
  AlertTriangle, Check, ChevronDown, ChevronRight, Copy, Link2, Loader2, MoreHorizontal, Pencil, Plus, Receipt, RefreshCw, SlidersHorizontal, Tag, Trash2, Unlink, Zap, LayoutTemplate,
} from 'lucide-react';
import { api, attributesOf, findLine, perfAction, type AppliedPromotion, type CartAttribute, type LineTree, type Product, type QuoteAdjustment, type QuoteLineProduct, type TrailStep, type TreeItem } from './esmCart';
import { btn } from './ui';
import { useConfirm } from './ConfirmDialog';
import { PriceImpact, WaterfallTable, money, netOf, r2 } from './Waterfall';
import { AttrSelect } from './AttrSelect';

type Variant = QuoteLineProduct['variants'][number];
export type RootLine = QuoteLineProduct & { copy?: number };
export type ApplyFn = (a: { charge: 'monthly' | 'oneTime'; method: 'Percent' | 'Absolute' | 'Override'; value: number; label: string }) => void;

/** Shared pieces passed in from the working cart page (kept there to avoid duplicating them). */
export type TreeDeps = {
  AdjustPanel: (p: { v: Variant; busy: boolean; onApply: ApplyFn }) => ReactElement;
  PromotionBands: (p: { steps: TrailStep[]; oneTime?: TrailStep[]; applied: AppliedPromotion[]; promotions: QuoteAdjustment[]; onRemove: (s: TrailStep) => void; busy: boolean }) => ReactElement | null;
};

const asVariant = (r: TrailStep[], o: TrailStep[]): Variant => ({ count: 1, recurringNet: netOf(r), oneTimeNet: netOf(o), recurringTrail: r, oneTimeTrail: o });
const listOf = (steps: TrailStep[]) => steps.find((s) => s.kind === 'list')?.amount;

/**
 * One root product in the working cart, as a level-based list: the root and its level-1 children are shown; deeper levels open on demand.
 * Every row has its own monthly and one-time charges, price steps, Adjust Price and promotions, as each child line is priced on its own.
 */
/** A group line opened for edit carries its share of the group (1 ÷ locations); per location that is one unit. */
const qtyOf = (q?: number | null) => (q && q >= 1 ? Math.round(q * 100) / 100 : 1);

export function RootBlock({ cartId, qp, products, promotions, otherRoots, template, expand, deps, onChanged, onIssues, locations, onDiscounts, rootQtyFixed }: {
  /** A line already on the quote: ESM keeps the product's quantity (its components can still change). */
  rootQtyFixed?: boolean;
  /** what each quote discount takes off this root product, all levels included (per location, monthly) */
  onDiscounts?: (rootLineId: string, byLabel: Record<string, number>) => void;
  locations?: number; cartId: string; qp: RootLine; products: Product[]; promotions: QuoteAdjustment[]; otherRoots: { lineId: string; productId: string; name: string }[];
  template?: string; expand: { n: number; open: boolean }; deps: TreeDeps; onChanged: () => Promise<void>; onIssues: (lineId: string, n: number) => void;
}) {
  const [confirmEl, confirm] = useConfirm();
  const v = qp.variants[0]; const rootLineId = v.lineId!;
  const [tree, setTree] = useState<LineTree | null>(null);
  useEffect(() => {
    if (!tree || !onDiscounts) return;
    const by: Record<string, number> = {};
    tree.items.forEach((i) => (i.recurringTrail ?? []).filter((s) => s.kind === 'discount').forEach((s) => { by[s.label] = (by[s.label] ?? 0) + s.amount * qtyOf(i.quantity); }));
    onDiscounts(rootLineId, by);
  }, [tree]);
  const [open, setOpen] = useState(true);
  const [branches, setBranches] = useState<Set<string>>(new Set());
  const [panel, setPanel] = useState<null | { lineId: string; kind: 'edit' | 'price' | 'adjust' }>(null);
  const [attrs, setAttrs] = useState<CartAttribute[] | null>(null);
  /* documented ESM pattern: values are staged; only options with rules call the cart (rules, no pricing); Save sends everything and prices once */
  const [staged, setStaged] = useState<Record<string, string>>({});
  const nStaged = Object.keys(staged).length;
  const [rulesRan, setRulesRan] = useState(false);
  const [original, setOriginal] = useState<Record<string, string>>({});
  const [effects, setEffects] = useState<string[]>([]);
  const [busy, setBusy] = useState(''); const [err, setErr] = useState('');
  const [showAddons, setShowAddons] = useState(false);
  const [menu, setMenu] = useState(false);
  const [applied, setApplied] = useState<AppliedPromotion[]>([]);
  const [linkTarget, setLinkTarget] = useState<Record<string, string>>({});

  const loadTree = async () => { const t = await api.lineTree(cartId, rootLineId); setTree(t); onIssues(rootLineId, t.items.filter((i) => i.message).length); return t; };
  useEffect(() => { loadTree().catch((e) => setErr(String(e.message ?? e))); }, [rootLineId, v.recurringNet, v.oneTimeNet]);
  useEffect(() => {
    if (!expand.n) return;
    setOpen(expand.open);
    setBranches(expand.open && tree ? new Set(tree.items.map((i) => i.ref)) : new Set());
  }, [expand.n]);
  const hasPromo = (tree?.items ?? []).some((i) => [...(i.recurringTrail ?? []), ...(i.oneTimeTrail ?? [])].some((s) => s.kind === 'promotion'));
  useEffect(() => { if (hasPromo) api.appliedPromotions(cartId).then((r) => setApplied(r.promotions)).catch(() => {}); }, [hasPromo, cartId, tree]);

  /** Runs an action, then refreshes this product and the cart. After removing the root product only the cart is refreshed. */
  const run = async (label: string, fn: () => Promise<unknown>, reloadThis = true) => {
    setBusy(label); setErr('');
    try { perfAction(label); await fn(); } catch (e: any) { setErr(String(e.message ?? e)); setBusy(''); return; }
    if (reloadThis) { try { await loadTree(); } catch { /* the line may no longer exist */ } }
    try { await onChanged(); } finally { setBusy(''); }
  };

  const view = useMemo(() => {
    if (!tree) return null;
    const root = tree.items.find((i) => i.lineId === tree.rootLineId) ?? tree.items[0];
    const kidsOf = (ref: string) => tree.items.filter((i) => i.parentRef === ref && i.lineId !== root?.lineId);
    const byRef = new Map(tree.items.map((i) => [i.ref, i]));
    const structOf = (productId: string, parentProductId?: string) => tree.structure.find((s) => s.productId === productId && (!parentProductId || s.parentProductId === parentProductId));
    const auto = new Map(tree.autoAdds.map((r) => [r.productId, r]));
    const excl = new Map(tree.excludes.map((r) => [r.productId, r]));
    const addons = tree.structure.filter((s) => s.min === 0 && !auto.has(s.productId)).map((s) => {
      const parents = tree.items.filter((i) => i.productId === s.parentProductId);
      return { s, parentName: parents[0]?.name ?? '', parent: parents[0], added: tree.items.filter((i) => i.productId === s.productId && parents.some((p) => p.ref === i.parentRef)) };
    }).filter((x) => x.parent);
    const total = tree.items.reduce((t, i) => ({ r: t.r + (i.recurring ?? 0) * qtyOf(i.quantity), o: t.o + (i.oneTime ?? 0) * qtyOf(i.quantity) }), { r: 0, o: 0 });
    return { root, kidsOf, byRef, structOf, auto, excl, addons, total };
  }, [tree]);

  /* ---------- actions on any line ---------- */
  const openEdit = async (lineId: string) => {
    if (panel?.lineId === lineId && panel.kind === 'edit') { if (!nStaged) setPanel(null); return; }
    if (panel?.kind === 'edit' && nStaged) await saveAttrs(panel.lineId);   // never lose changes when moving to another line
    setStaged({}); setRulesRan(false);
    setBusy('Loading options'); setErr('');
    try { const rec = await api.bundleRecord(cartId, rootLineId); const at = attributesOf(findLine(rec, lineId) ?? rec); setAttrs(at); setOriginal(Object.fromEntries(at.map((x) => [x.label, x.value]))); setPanel({ lineId, kind: 'edit' }); setEffects([]); }
    catch (e: any) { setErr(String(e.message ?? e)); } finally { setBusy(''); }
  };
  const changeAttr = async (item: TreeItem, a: CartAttribute, value: string) => {
    if (!tree) return;
    const all = { ...staged, [a.label]: value };
    setStaged(all); setAttrs((xs) => (xs ?? []).map((x) => (x.label === a.label ? { ...x, value } : x)));
    perfAction(`Changed ${item.name} · ${a.label}${a.hasRules ? ' (has rule, rules only)' : ' (staged, no call)'}`);
    if (!a.hasRules) return;                          // no call until Save
    setBusy(`Applying rules for ${a.label}`); setErr('');
    try {
      const before = tree.items;
      const { tree: next } = await api.applyBundleRules(cartId, rootLineId, item.lineId, all, 3, false); setRulesRan(true);
      const label = (c: string) => next.labels[c] ?? c;
      const fx: string[] = [];
      next.items.forEach((n) => {
        const b = before.find((x) => x.lineId === n.lineId);
        if (!b) { fx.push(`${n.name} included`); return; }
        Object.entries(n.values).forEach(([c, val]) => { if (b.values[c] !== val && !(n.lineId === item.lineId && label(c) in all)) fx.push(`${n.name} · ${label(c)}: ${b.values[c] ?? '–'} → ${val}`); });
      });
      before.forEach((b) => { if (!next.items.some((n) => n.lineId === b.lineId)) fx.push(`${b.name} removed`); });
      setEffects(fx.length ? [`Your change to ${a.label} (${value}) also updated:`, ...fx] : []);
      setTree(next); onIssues(rootLineId, next.items.filter((i) => i.message).length);
      const rec = await api.bundleRecord(cartId, rootLineId);
      setAttrs(attributesOf(findLine(rec, item.lineId) ?? rec).map((x) => (x.label in all ? { ...x, value: all[x.label] } : x)));
    } catch (e: any) { setErr(String(e.message ?? e)); } finally { setBusy(''); }
  };
  /** Save: every staged value in one cart update, priced once. */
  const saveAttrs = async (lineId: string) => {
    setBusy('Saving and pricing'); setErr('');
    try {
      perfAction(`Saved ${nStaged} attribute change${nStaged === 1 ? '' : 's'}`);
      const rec = await api.bundleRecord(cartId, rootLineId);
      await api.setAttributes(cartId, findLine(rec, lineId) ?? rec, staged);
      setStaged({}); setRulesRan(false); setPanel(null);
      await loadTree(); await onChanged();
    } catch (e: any) { setErr(String(e.message ?? e)); } finally { setBusy(''); }
  };
  /** Cancel: staged values are dropped; if rules already changed other lines, price once so the cart stays consistent. */
  const cancelAttrs = () => {
    setStaged({}); setPanel(null); setEffects([]);
    if (rulesRan && panel) {
      /* rules already applied the staged values in the cart: put the original values back through the rules, then price once */
      const back = Object.fromEntries(Object.keys(staged).map((l) => [l, original[l]]).filter(([, v]) => v !== undefined));
      const lineId = panel.lineId; setRulesRan(false);
      run('Restoring the previous values', () => api.applyBundleRules(cartId, rootLineId, lineId, back as Record<string, string>, 3, true));
    }
  };
  const removeStep = (lineId: string) => (s: TrailStep) => run(`Removing ${s.label.toLowerCase()}`, async () => {
    if (s.kind === 'adjustment' && s.adjustmentId) { await api.removeAdjustment(cartId, lineId, s.adjustmentId); return; }
    if (s.kind === 'promotion') {
      const list = (await api.appliedPromotions(cartId)).promotions;
      const k = (x?: string) => (x ?? '').slice(0, 15);
      const hit = list.find((x) => k(x.promotionId) === k(s.promotionId) && x.lineId === lineId) ?? list.find((x) => k(x.promotionId) === k(s.promotionId));
      if (!hit) throw new Error('This promotion is no longer applied to the line.');
      await api.removePromotion(cartId, hit.id);
    }
  });

  if (err && !tree) return <p className="flex items-center gap-1 p-3 text-xs text-red-700"><AlertTriangle className="size-3" />{err}</p>;
  if (!tree || !view?.root) return <p className="flex items-center gap-2 border-t border-gray-200 p-3 text-xs text-gray-500"><Loader2 className="size-3 animate-spin" />Loading {qp.name}…</p>;

  const root = view.root;
  const trailsOf = (i: TreeItem) => (i.lineId === rootLineId && !(i.recurringTrail?.length || i.oneTimeTrail?.length) ? { r: v.recurringTrail, o: v.oneTimeTrail } : { r: i.recurringTrail ?? [], o: i.oneTimeTrail ?? [] });
  const isBundle = tree.items.length > 1 || tree.structure.length > 0;
  const eligiblePromos = Array.from(new Map(promotions.filter((a) => a.kind === 'promotion' && a.productIds.includes(qp.productId) && !trailsOf(root).r.some((s) => s.kind === 'promotion' && s.label.includes(a.name))).map((a) => [a.id, a])).values());
  const relies = tree.reliesOn.filter((r) => r.sourceProductId === root.productId);
  const usedBy = tree.links.filter((l) => l.targetLineId === root.lineId);
  const issues = tree.items.filter((i) => i.message).length;

  const cols = 'grid grid-cols-[minmax(0,1fr)_88px_104px_104px_270px] items-center gap-2';
  const row = (item: TreeItem, depth: number): ReactElement => {
    const isRoot = item.lineId === root.lineId;
    const parent = item.parentRef ? view.byRef.get(item.parentRef) : undefined;
    const s = view.structOf(item.productId, parent?.productId);
    const isAuto = !isRoot && view.auto.has(item.productId) && (s?.min ?? 1) === 0;
    /* an automatically added line stays when its condition stops applying (cart behaviour); say so and offer Remove */
    const autoBecause = isAuto ? view.auto.get(item.productId)?.because : undefined;
    const autoStillTrue = !autoBecause || (() => { const m = /^(.*) is (.*)$/.exec(autoBecause); if (!m) return true; return tree.items.some((i) => Object.entries(i.values).some(([c, val]) => (tree.labels[c] ?? c) === m[1] && val === m[2])); })();
    const optional = !isRoot && (s?.min ?? 1) === 0 && !isAuto;
    const kids = view.kidsOf(item.ref);
    const showKids = isRoot ? open : depth === 0 || branches.has(item.ref);
    const { r, o } = trailsOf(item);
    const mNet = r.length ? netOf(r) : item.recurring ?? 0; const oNet = o.length ? netOf(o) : item.oneTime ?? 0;
    const mList = listOf(r); const oList = listOf(o);
    /* attribute summary with names, so the row says what each value is; all of them on hover */
    const named = Object.entries(item.values).filter(([, x]) => x != null && x !== '' && String(x) !== 'undefined' && String(x) !== 'null').map(([k, x]) => `${tree?.labels?.[k] ?? k}: ${x}`);
    const vals = named.slice(0, 3).join(' · ') + (named.length > 3 ? ` · +${named.length - 3} more` : '');
    const on = panel?.lineId === item.lineId ? panel.kind : null;
    const toggleBranch = () => setBranches((b) => { const n = new Set(b); if (n.has(item.ref)) n.delete(item.ref); else n.add(item.ref); return n; });
    return (
      <div key={item.lineId} className={'grid gap-1.5 border-t border-gray-100 py-2 ' + (isRoot ? 'bg-gray-50/60' : '')}>
        <div className={cols} style={{ paddingLeft: isRoot ? 0 : depth * 22 }}>
          <div className="flex min-w-0 items-start gap-1.5">
            {isRoot ? (
              <button onClick={() => setOpen((x) => !x)} title={open ? 'Collapse' : 'Expand'} className="mt-0.5 text-gray-500 hover:text-gray-900">{open ? <ChevronDown className="size-4" /> : <ChevronRight className="size-4" />}</button>
            ) : kids.length > 0 && depth >= 1 ? (
              <button onClick={toggleBranch} className="mt-0.5 text-gray-500 hover:text-gray-900">{branches.has(item.ref) ? <ChevronDown className="size-3.5" /> : <ChevronRight className="size-3.5" />}</button>
            ) : <span className="w-3.5 shrink-0 text-gray-300">{depth > 0 ? '└' : ''}</span>}
            <div className="min-w-0">
              <p className="flex flex-wrap items-center gap-1.5">
                {item.message && <span title={item.message}><AlertTriangle className="size-3.5 text-red-600" /></span>}
                <span className={isRoot ? 'text-sm font-bold' : 'font-medium'}>{item.name}</span>
                {isRoot && isBundle && <span className="text-xs text-gray-500">[Bundle]</span>}
                {isRoot && qp.copy ? <span className="rounded bg-gray-100 px-1.5 text-[11px] text-gray-600">Copy {qp.copy}</span> : null}
                {isRoot && template && <span title={`From template ${template}`} className="inline-flex items-center gap-0.5 rounded border border-blue-200 bg-blue-50 px-1 text-[11px] text-blue-900"><LayoutTemplate className="size-3" />Template</span>}
                {isAuto && <span title={view.auto.get(item.productId)?.because ? `Included automatically because ${view.auto.get(item.productId)!.because}` : 'Included automatically'} className="inline-flex items-center gap-0.5 rounded bg-amber-50 px-1 text-[11px] text-amber-900"><Zap className="size-3" />Included automatically</span>}
                {optional && <span className="rounded bg-gray-100 px-1 text-[11px] text-gray-600">Add-on</span>}
                {!isRoot && kids.length > 0 && depth >= 1 && !branches.has(item.ref) && <button onClick={toggleBranch} className="text-[11px] text-brand hover:underline">▸ {kids.length} more</button>}
              </p>
              {vals && <button onClick={() => openEdit(item.lineId)} title={named.join('\n') + '\n\nClick to configure'} className="block max-w-full truncate text-left text-xs text-gray-500 hover:text-brand">{vals}</button>}
              {isAuto && autoBecause && autoStillTrue && <p className="text-[11px] text-amber-900">Because {autoBecause}.</p>}
              {isAuto && autoBecause && !autoStillTrue && <p className="flex flex-wrap items-center gap-1.5 text-[11px] text-amber-900"><AlertTriangle className="size-3" />{autoBecause.replace(/ is /, ' is no longer ')}; this line was added for it.
                <button disabled={!!busy} onClick={() => run(`Removing ${item.name}`, () => api.removeLine(cartId, rootLineId, item.lineId))} className={btn.neutral + ' px-1.5 py-0 text-[11px]'}><Trash2 className="size-3" />Remove</button></p>}
              {item.message && <p className="text-[11px] text-red-700">{item.message}</p>}
            </div>
          </div>
          <div className="flex items-center gap-1 text-xs">
            <span className="rounded bg-green-700 px-1.5 py-0.5 text-[11px] font-medium text-white">{item.action || 'Add'}</span>
            {(() => {
              // Quantity, as in ESM's working cart: the product, and each component within the catalogue's limits (greyed where it is fixed)
              const min = isRoot ? 1 : Math.max(1, s?.min ?? 1), max = isRoot ? 9999 : Math.max(1, s?.max ?? 1);
              const fixed = max <= min || (isRoot && !!rootQtyFixed);
              return <QtyBox value={qtyOf(item.quantity)} min={min} max={max} fixed={fixed} busy={!!busy} name={item.name}
                onSet={(q) => run(`Quantity ${q} for ${item.name}`, () => api.setQuantity(cartId, rootLineId, item.lineId, q))} />;
            })()}
          </div>
          <div className="text-right tabular-nums">
            <span className={isRoot ? 'font-semibold' : ''}>{money(mNet)}</span>
            {mList != null && Math.abs(mList - mNet) > 0.004 && <span className="block text-[11px] text-gray-400 line-through">{money(mList)}</span>}
            {isRoot && isBundle && <span className="block text-[11px] text-gray-600">total {money(r2(view.total.r))}</span>}
          </div>
          <div className="text-right tabular-nums">
            <span className={isRoot ? 'font-semibold' : ''}>{money(oNet ?? 0)}</span>
            {oList != null && Math.abs(oList - oNet) > 0.004 && <span className="block text-[11px] text-gray-400 line-through">{money(oList)}</span>}
            {isRoot && isBundle && <span className="block text-[11px] text-gray-600">total {money(r2(view.total.o))}</span>}
          </div>
          <div className="flex flex-wrap justify-end gap-1">
            <button disabled={!!busy} onClick={() => openEdit(item.lineId)} title="Configure this line's attributes" className={(on === 'edit' ? btn.brand : btn.neutral) + ' px-1.5 py-0.5 text-[11px]'}><SlidersHorizontal className="size-3" />Configure</button>
            <button disabled={!!busy} onClick={() => setPanel(on === 'price' ? null : { lineId: item.lineId, kind: 'price' })} title="This line's price steps" className={(on === 'price' ? btn.brand : btn.neutral) + ' px-1.5 py-0.5 text-[11px]'}><Receipt className="size-3" />Price</button>
            <button disabled={!!busy} onClick={() => setPanel(on === 'adjust' ? null : { lineId: item.lineId, kind: 'adjust' })} title="Adjust this line's price" className={(on === 'adjust' ? btn.brand : btn.neutral) + ' px-1.5 py-0.5 text-[11px]'}><Pencil className="size-3" />Adjust</button>
            {optional && <button disabled={!!busy} onClick={() => run(`Removing ${item.name}`, () => api.removeLine(cartId, rootLineId, item.lineId))} title="Remove this add-on" className={btn.neutral + ' px-1.5 py-0.5 text-[11px]'}><Trash2 className="size-3" /></button>}
            {isRoot && (
              <span className="relative">
                <button onClick={() => setMenu((x) => !x)} title="More actions" className={btn.neutral + ' px-1.5 py-0.5 text-[11px]'}><MoreHorizontal className="size-3" /></button>
                {menu && (
                  <span className="absolute right-0 z-20 mt-1 grid w-44 rounded border border-gray-200 bg-white py-1 text-left text-xs shadow-lg" onMouseLeave={() => setMenu(false)}>
                    <button onClick={() => { setMenu(false); run('Cloning as configured', () => api.cloneLine(cartId, rootLineId)); }} className="flex items-center gap-1.5 px-3 py-1.5 text-left hover:bg-gray-50"><Copy className="size-3" />Clone</button>
                    <button onClick={() => { setMenu(false); const pbe = products.find((p) => p.id === qp.productId)?.pricebookEntryId; if (pbe) run('Cloning with defaults', () => api.addToCart(cartId, [pbe])); }} className="flex items-center gap-1.5 px-3 py-1.5 text-left hover:bg-gray-50"><Copy className="size-3" />Clone with defaults</button>
                    <button onClick={async () => { setMenu(false); if (await confirm(`Remove ${qp.name}?`, 'It is removed from this working cart with everything under it. Nothing on the quote changes.', 'Remove', 'Keep it')) run('Removing product', () => api.removeLine(cartId, rootLineId, rootLineId), false); }} className="flex items-center gap-1.5 px-3 py-1.5 text-left text-red-700 hover:bg-gray-50"><Trash2 className="size-3" />Remove</button>
                  </span>
                )}
              </span>
            )}
          </div>
        </div>
        <div style={{ paddingLeft: isRoot ? 22 : depth * 22 + 20 }} className="grid gap-1.5">
          {on === 'edit' && attrs && (
            <div className="grid gap-2 rounded border border-brand/40 bg-white p-2 text-xs">
              <div className="flex items-center gap-2"><SlidersHorizontal className="size-3.5 text-brand" /><span className="font-semibold text-gray-800">Configure · {item.name}</span><span className="text-gray-500">{attrs.length} attribute{attrs.length === 1 ? '' : 's'}</span>
                <span className="ml-auto flex items-center gap-1.5">
                  {nStaged > 0 && <span className="text-amber-700">{nStaged} unsaved change{nStaged === 1 ? '' : 's'}</span>}
                  <button disabled={!!busy} onClick={cancelAttrs} className={btn.neutral + ' px-2 py-0.5 text-[11px]'}>{nStaged ? 'Cancel' : 'Close'}</button>
                  <button disabled={!!busy || !nStaged} onClick={() => saveAttrs(item.lineId)} className={btn.brand + ' px-2 py-0.5 text-[11px]'}><Check className="size-3" />Save</button>
                </span></div>
              <div className="grid gap-2 md:grid-cols-2 xl:grid-cols-4">
                {attrs.map((a) => (
                  <label key={a.label} className="grid gap-0.5">
                    <span className="flex items-center gap-1 text-gray-600">{a.label}{a.required && <span className="text-red-600" title="Required">*</span>}{a.hasRules && <span title="Changing this updates related options"><RefreshCw className="size-3 text-gray-400" /></span>}</span>
                    <AttrSelect a={a} disabled={!!busy} onChange={(val) => changeAttr(item, a, val)} />
                  </label>
                ))}
                {!attrs.length && <p className="text-gray-500">This line has no options to set.</p>}
              </div>
              <p className="text-gray-500">Change as many options as you need, then Save: everything is saved and priced once. Options marked <RefreshCw className="inline size-3" /> apply their rules straight away and show what else changed; prices update on Save.</p>
            </div>
          )}
          <deps.PromotionBands steps={r} oneTime={o} applied={applied} promotions={promotions} onRemove={removeStep(item.lineId)} busy={!!busy} />
          {isRoot && open && <PriceImpact monthly={r} oneTime={o} locations={locations} />}
          {isRoot && eligiblePromos.length > 0 && <div className="flex flex-wrap gap-1">{eligiblePromos.map((a) => <button key={a.id} disabled={!!busy} onClick={() => run('Applying promotion', () => api.applyPromotion(cartId, a.id))} className={btn.neutral + ' px-2 py-0.5 text-[11px]'}><Tag className="size-3" />Apply Promotion: {a.name}</button>)}</div>}
          {on === 'price' && (
            <div className="grid gap-3 rounded bg-gray-50 p-2 lg:grid-cols-2">
              <WaterfallTable steps={r} title={`Monthly · ${item.name}`} where="in this working cart" onRemove={removeStep(item.lineId)} busy={!!busy} empty="No monthly charge on this line." />
              <WaterfallTable steps={o} title={`One-time · ${item.name}`} where="in this working cart" onRemove={removeStep(item.lineId)} busy={!!busy} empty="No one-time charge on this line." />
            </div>
          )}
          {on === 'adjust' && <deps.AdjustPanel v={asVariant(r, o)} busy={!!busy} onApply={(a) => run(a.label, () => api.adjustPrice(cartId, item.lineId, a))} />}
        </div>
        {showKids && kids.map((k) => row(k, depth + 1))}
      </div>
    );
  };

  return (
    <div className="grid border-t border-gray-200 text-sm">
      {confirmEl}
      {busy && <p className="flex items-center gap-1 px-2 pt-2 text-xs text-gray-600"><Loader2 className="size-3 animate-spin" />{busy}…</p>}
      {err && <p className="flex items-start gap-1 px-2 pt-2 text-xs text-red-700"><AlertTriangle className="mt-0.5 size-3 shrink-0" />{err}</p>}
      {row(root, 0)}
      {open && effects.length > 0 && <div className="mx-6 my-1 grid gap-0.5 rounded border border-blue-100 bg-blue-50 p-2 text-xs text-blue-900">{effects.map((e, i) => <p key={i}>{e}</p>)}</div>}
      {open && issues > 0 && <p className="mx-6 my-1 flex items-center gap-1 text-xs text-red-700"><AlertTriangle className="size-3" />{issues} line{issues === 1 ? '' : 's'} in {qp.name} need attention</p>}
      {open && view.addons.length > 0 && (
        <div className="grid gap-1 border-t border-gray-100 py-1.5 pl-6 text-xs">
          <button onClick={() => setShowAddons((x) => !x)} className="flex items-center gap-1 text-left font-medium text-brand">{showAddons ? <ChevronDown className="size-3" /> : <ChevronRight className="size-3" />}Add-ons ({view.addons.filter((a) => a.added.length).length} of {view.addons.length} added)</button>
          {showAddons && view.addons.map(({ s, parentName, added }) => {
            const exRule = view.excl.get(s.productId);
            const exActive = !!exRule?.because && (() => { const m = /^(.*) is (.*)$/.exec(exRule.because!); if (!m) return false; return tree.items.some((i) => Object.entries(i.values).some(([c, val]) => (tree.labels[c] ?? c) === m[1] && val === m[2])); })();
            const full = added.reduce((t, a) => t + (a.quantity || 1), 0) >= (s.max || 1);
            return (
              <div key={s.parentProductId + s.productId} className="flex flex-wrap items-center gap-2 pl-4">
                {added.length ? <Check className="size-3 text-green-700" /> : <Plus className="size-3 text-gray-400" />}
                <span className="font-medium">{s.name}</span>
                <span className="text-gray-500">{money(s.price?.recurring ?? 0)}/mo{s.price?.oneTime ? ` · ${money(s.price.oneTime)} one-time` : ''}{s.depth > 1 ? ` · under ${parentName}` : ''}{s.max > 1 ? ` · up to ${s.max}` : ''}{exActive && !added.length ? ` · not available when ${exRule!.because}` : ''}</span>
                {!full && <button disabled={!!busy || !s.pricebookEntryId || exActive} onClick={() => run(`Adding ${s.name}`, () => api.addChild(cartId, rootLineId, s.pricebookEntryId!))} className={btn.brand + ' ml-auto px-1.5 py-0 text-[11px]'}><Plus className="size-3" />{added.length ? 'Add another' : 'Add'}</button>}
              </div>
            );
          })}
        </div>
      )}
      {open && relies.map((r) => {
        const link = tree.links.find((l) => l.sourceLineId === root.lineId);
        const candidates = otherRoots.filter((o) => o.productId === r.targetProductId);
        return (
          <div key={r.id} className="mx-6 my-1 flex flex-wrap items-center gap-2 rounded border border-gray-200 bg-white p-2 text-xs">
            <Link2 className="size-3 text-gray-500" /><span className="font-medium">Relies on {r.targetName}</span>
            {link ? (<><span className="text-green-800">Linked to {link.targetName ?? r.targetName}</span><button disabled={!!busy} onClick={() => run('De-linking', () => api.delink(link.id))} className={btn.neutral + ' ml-auto px-2 py-0.5 text-xs'}><Unlink className="size-3" />De-link</button></>)
              : candidates.length ? (<>
                <select value={linkTarget[r.id] ?? candidates[0].lineId} onChange={(e) => setLinkTarget((x) => ({ ...x, [r.id]: e.target.value }))} className="rounded border border-gray-300 bg-white px-2 py-0.5">{candidates.map((c, i) => <option key={c.lineId} value={c.lineId}>{c.name}{i === 0 ? ' (suggested)' : ''}</option>)}</select>
                <button disabled={!!busy} onClick={() => run('Linking', () => api.linkProducts(cartId, root.lineId, r.id, linkTarget[r.id] ?? candidates[0].lineId))} className={btn.brand + ' ml-auto px-2 py-0.5 text-xs'}><Link2 className="size-3" />Link</button>
              </>) : <span className="text-amber-900">Add {r.targetName} to this working cart to link it.</span>}
          </div>
        );
      })}
      {open && usedBy.length > 0 && <p className="mx-6 my-1 flex items-center gap-1 text-xs text-gray-600"><Link2 className="size-3" />Used by: {usedBy.map((u) => u.sourceName).join(', ')}</p>}
    </div>
  );
}

/** Column headings for the level-based list. */
/** The quantity box: type a number and press Enter (or leave the box); ESM sets it and reprices. */
function QtyBox({ value, min, max, fixed, busy, name, onSet }: { value: number; min: number; max: number; fixed: boolean; busy: boolean; name: string; onSet: (q: number) => void }) {
  const [v, setV] = useState(String(value));
  useEffect(() => { setV(String(value)); }, [value]);
  const n = Number(v); const ok = Number.isInteger(n) && n >= min && n <= max;
  const commit = () => { if (ok && n !== value) onSet(n); else setV(String(value)); };
  return (
    <input aria-label={`Quantity of ${name}`} title={fixed ? (min === 1 && max === 9999 ? 'ESM keeps the quantity of a line already on the quote; add the product again for more' : `Quantity fixed by the catalogue (${value})`) : `Quantity ${min}–${max === 9999 ? 'any' : max}; press Enter to apply`}
      inputMode="numeric" disabled={fixed || busy} value={v} onChange={(e) => setV(e.target.value.replace(/[^0-9]/g, ''))}
      onBlur={commit} onKeyDown={(e) => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur(); if (e.key === 'Escape') setV(String(value)); }}
      className={'w-12 rounded border px-1.5 py-0.5 text-center text-xs tabular-nums ' + (fixed ? 'border-gray-200 bg-gray-100 text-gray-500' : ok ? 'border-gray-300 bg-white' : 'border-red-400 bg-red-50')} />
  );
}

export function TreeHeader() {
  return (
    <div className="grid grid-cols-[minmax(0,1fr)_88px_104px_104px_270px] gap-2 px-0 pb-1 text-[11px] font-semibold uppercase tracking-wide text-gray-500">
      <span className="pl-6">Product</span><span>Action · Qty</span><span className="text-right">Monthly</span><span className="text-right">One-time</span><span className="text-right">Actions</span>
    </div>
  );
}
