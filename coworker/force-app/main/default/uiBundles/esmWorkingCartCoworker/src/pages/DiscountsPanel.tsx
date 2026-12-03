import { useEffect, useState } from 'react';
import { setDiscountSelection, useScreenBus } from '@/coworker/screenBus';
import { Percent, Plus, X, Loader2, Undo2, AlertTriangle, Clock, Check, ShieldCheck, Send } from 'lucide-react';
import { api, type DiscountDef, type DiscountList, type DiscountPreview, type DiscountPricing, type QuoteDiscountInfo } from '@/api/esmCart';
import { btn } from './ui';
import { money, r2 } from './Waterfall';

/** Discount changes made inside a working cart: saved to the Enterprise Quote with Apply, dropped with Cancel. */
export type PendingDiscounts = { add: DiscountDef[]; remove: DiscountDef[] };
export const noPending: PendingDiscounts = { add: [], remove: [] };
export const pendingCount = (p: PendingDiscounts) => p.add.length + p.remove.length;

const eur = (n: number) => '€' + money(Math.abs(n));
export const describePricing = (p: Pick<DiscountPricing, 'charge' | 'method' | 'value'>) =>
  `${p.method === 'percent' ? `${Math.abs(p.value)}%` : eur(p.value)} off ${p.charge === 'oneTime' ? 'one-time' : 'monthly'}`;
const appliesText = (d: { appliesToAll: boolean; productNames?: string[] }) => (d.appliesToAll ? 'All eligible lines' : `Only ${(d.productNames ?? []).join(', ') || 'the products it names'}`);

type Toast = { text: string; undo?: () => Promise<void> };

/**
 * One discounts panel for the whole experience. Opened from the quote header (Summary, Location) a change is saved on the Enterprise
 * Quote at once, with Undo. Opened inside a working cart the change goes into the cart: the cart reprices straight away, Apply saves it
 * to the quote together with the products, and Cancel drops it.
 */
export default function DiscountsPanel({ mode, quoteId, cartIds = [], locations = 0, pending = noPending, onPending, open, onClose, onChanged: changedProp }: {
  mode: 'quote' | 'cart'; quoteId: string; cartIds?: string[]; locations?: number;
  pending?: PendingDiscounts; onPending?: (p: PendingDiscounts) => void;
  open: boolean; onClose: () => void; onChanged: () => void;
}) {
  /* every change here (approve, reject, apply, add, remove) is announced, so the coworker's To check follows it wherever this window was opened */
  const onChanged = () => { changedProp(); window.dispatchEvent(new Event('esm:discounts-changed')); };
  const listCart = mode === 'quote' ? quoteId : cartIds[0];
  const bus = useScreenBus();
  const [picked, setPicked] = useState<string | null>(null);   // the discount the user clicked: the coworker sees it
  const [data, setData] = useState<DiscountList | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [toast, setToast] = useState<Toast | null>(null);
  const [form, setForm] = useState(false);
  const [source, setSource] = useState('custom');
  const [name, setName] = useState('');
  const [value, setValue] = useState('');
  const [method, setMethod] = useState<'percent' | 'amount'>('percent');
  const [charge, setCharge] = useState<'recurring' | 'oneTime'>('recurring');
  const [chosen, setChosen] = useState<string[] | null>(null);   // null = all eligible lines
  const [preview, setPreview] = useState<DiscountPreview | null>(null);
  const [reason, setReason] = useState('');
  /* an open decision box on one discount: approve / reject (approver), or send again (sales user) */
  const [act, setAct] = useState<{ id: string; kind: 'Approve' | 'Reject' | 'Resubmit'; text: string } | null>(null);

  /* custom discounts sent for approval from a working cart wait on the Enterprise Quote, not in the cart */
  const [quoteHeld, setQuoteHeld] = useState<QuoteDiscountInfo[]>([]);
  const load = () => {
    if (!listCart) return;
    api.discounts(listCart).then((d) => {
      setData(d); setError(null);
    }).catch((e) => setError(String(e.message ?? e)));
    if (mode === 'cart') api.discounts(quoteId).then((q) => setQuoteHeld(q.discounts.filter((x) => x.held))).catch(() => setQuoteHeld([]));
  };
  useEffect(() => { if (open) load(); }, [open, listCart]);
  useEffect(() => { if (!toast) return; const t = setTimeout(() => setToast(null), toast.undo ? 30000 : 12000); return () => clearTimeout(t); }, [toast]);

  const template = data?.templates.find((t) => t.id === source);
  const num = Number(value);
  const valid = template ? true : name.trim().length > 0 && num > 0 && !(method === 'percent' && num > 100) && (chosen == null || chosen.length > 0);
  /* live preview of what the discount takes off, before anything is saved */
  useEffect(() => {
    setPreview(null);
    if (!open || !form || !listCart) return;
    const p = template ? template.pricing[0] : { charge, method, value: num };
    if (!p || !(Math.abs(p.value) > 0) || (template && !template.appliesToAll) || (!template && !valid)) return;
    const t = setTimeout(() => {
      api.discountPreview(listCart, { charge: p.charge, method: p.method, value: Math.abs(p.value), productIds: template ? [] : chosen ?? [] }).then(setPreview).catch(() => setPreview(null));
    }, 350);
    return () => clearTimeout(t);
  }, [open, form, listCart, source, value, method, charge, JSON.stringify(chosen), name.length > 0]);

  /* tell the coworker what is open here: the selected discount, or the new one being drafted */
  useEffect(() => {
    if (!open) { setDiscountSelection(null); return; }
    const sel = data?.discounts.find((d) => d.id === picked);
    const t = data?.templates.find((x) => x.id === source);
    const tp = t?.pricing?.[0];
    const draft = !form ? undefined : t && tp ? { name: t.name, value: String(Math.abs(Number(tp.value ?? 0))), method: tp.method ?? 'percent', charge: tp.charge ?? 'recurring', productIds: [] }
      : value ? { name: name || undefined, value, method, charge, productIds: chosen ?? [] } : undefined;
    const n = data?.discounts.length ?? 0;
    setDiscountSelection({ source: 'discounts', groupIds: [], memberIds: [], discountIds: sel ? [sel.id] : [], discountDraft: draft,
      label: sel ? `selected: ${sel.name}` : draft ? `drafting ${draft.name ?? 'a new discount'}` : `${n} discount${n === 1 ? '' : 's'}${mode === 'cart' ? ' (working cart)' : ''}` });
  }, [open, picked, form, source, name, value, method, charge, JSON.stringify(chosen), data]);
  useEffect(() => () => setDiscountSelection(null), []);
  const resetForm = () => { setForm(false); setSource('custom'); setName(''); setValue(''); setMethod('percent'); setCharge('recurring'); setChosen(null); setPreview(null); setReason(''); };
  const isPendingAdd = (n: string) => pending.add.some((d) => d.name === n);

  /* the engine prices 20 lines per call, so a large quote is repriced in steps with progress */
  const reprice = async (cartId: string, what: string) => api.repriceAll(cartId, (d, t) => setBusy(`Repricing ${what}: ${d.toLocaleString()} of ${t.toLocaleString()} lines`));
  async function run(label: string, fn: () => Promise<void>) {
    setBusy(label); setError(null);
    try { await fn(); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(null); }
  }

  /* ---- add ---- */
  async function add(def: DiscountDef) {
    if (!def.templateId && data?.approval?.active) {
      /* a custom discount needs approval first: it is sent now and changes no price (quote or working cart) until it is approved */
      let createdId: string | undefined;
      await run('Sending the discount for approval', async () => {
        const r = await api.addDiscount(quoteId, def); createdId = r.createdId;
        if (mode === 'quote') setData(r); else load();
        onChanged();
        const sent = r.discounts.find((x) => x.id === createdId);
        setToast({ text: `${def.name} sent to ${sent?.approver ?? 'the deal desk'} for approval. It changes no price. Once it is approved, apply it to the quote from Discounts${mode === 'cart' ? '. This working cart is not changed' : ''}.`,
          undo: createdId && mode === 'quote' ? async () => { const x = await api.removeDiscount(quoteId, createdId!); setData(x); onChanged(); } : undefined });
      });
      return;
    }
    if (mode === 'quote') {
      let createdId: string | undefined;
      await run('Saving the discount and repricing the quote', async () => {
        const r = await api.addDiscount(quoteId, def); createdId = r.createdId; setData(r);
        await reprice(quoteId, 'the quote'); onChanged();
        const sent = r.discounts.find((x) => x.id === createdId);
        setToast({ text: `${def.name} added to the quote. Every eligible line is repriced.${sent?.approvalStatus === 'Pending' ? ` Sent to ${sent.approver ?? 'the deal desk'} for approval.` : ''}`, undo: createdId ? async () => { await api.removeDiscount(quoteId, createdId!); await reprice(quoteId, 'the quote'); load(); onChanged(); } : undefined });
      });
    } else {
      await run('Adding the discount to this working cart and repricing', async () => {
        for (const c of cartIds) { await api.addDiscount(c, def); await reprice(c, 'this working cart'); }
        const wasRemoved = pending.remove.some((d) => d.name === def.name);
        onPending?.(wasRemoved ? { ...pending, remove: pending.remove.filter((d) => d.name !== def.name) } : { ...pending, add: [...pending.add, def] });
        load(); onChanged();
        setToast({ text: `${def.name} added to this working cart. It is saved to the quote when you apply the cart${def.templateId ? '' : ' and then sent for approval'}.` });
      });
    }
  }
  function submit() {
    if (!valid) return;
    const def: DiscountDef = template ? { templateId: template.id, name: template.name } : { name: name.trim(), charge, method, value: num, productIds: chosen ?? [], reason: reason.trim() || undefined };
    add(def).then(resetForm);
  }

  /* ---- remove ---- */
  async function remove(d: QuoteDiscountInfo) {
    if (mode === 'quote') {
      // a discount that is not applied (waiting, approved but not applied, rejected) changes no price, so removing it needs no repricing
      const held = !!d.held;
      await run(held ? `Removing ${d.name}` : `Removing ${d.name} and repricing the quote`, async () => {
        const r = await api.removeDiscount(quoteId, d.id); setData(r);
        if (!held) await reprice(quoteId, 'the quote');
        onChanged();
        setToast({ text: held ? `${d.name} removed. It was not applied, so no prices changed.` : `${d.name} removed from the quote. Every line it covered is repriced.`,
          undo: async () => { await api.addDiscount(quoteId, r.removed); if (!held) await reprice(quoteId, 'the quote'); load(); onChanged(); } });
      });
    } else {
      await run(`Removing ${d.name} from this working cart`, async () => {
        let def: DiscountDef | undefined;
        for (const c of cartIds) {
          const l = c === listCart ? data : await api.discounts(c);
          const hit = l?.discounts.find((x) => x.name === d.name);
          if (hit) { const r = await api.removeDiscount(c, hit.id); def = def ?? r.removed; if (!hit.held) await reprice(c, 'this working cart'); }
        }
        onPending?.(isPendingAdd(d.name) ? { ...pending, add: pending.add.filter((x) => x.name !== d.name) } : { ...pending, remove: [...pending.remove, def ?? { name: d.name }] });
        load(); onChanged();
      });
    }
  }
  /* ---- approval ---- */
  /* onQuote: a quote discount awaiting approval shown in a working cart; the decision is made on the quote's discount */
  async function decide(d: QuoteDiscountInfo, kind: 'Approve' | 'Reject' | 'Resubmit', text: string, onQuote = false) {
    await run(kind === 'Resubmit' ? `Sending ${d.name} for approval` : `${kind === 'Approve' ? 'Approving' : 'Rejecting'} ${d.name}`, async () => {
      const target = onQuote ? quoteId : listCart!;
      const r = kind === 'Resubmit' ? await api.resubmitDiscount(target, d.id, text) : await api.decideDiscount(target, d.id, kind, text);
      if (onQuote) load(); else setData(r);
      setAct(null);
      onChanged();
      setToast({ text: kind === 'Approve' ? `${d.name} approved. It is not applied yet: use Apply to the quote when you are ready.` : kind === 'Reject' ? `${d.name} rejected. The sales user sees your reason.` : `${d.name} sent for approval again.` });
    });
  }
  /* applying an approved discount is a separate, explicit step: the quote is repriced only then */
  async function applyApproved(d: QuoteDiscountInfo) {
    await run(`Applying ${d.name} to the quote and repricing it`, async () => {
      const r = await api.applyDiscount(quoteId, d.id);
      if (mode === 'quote') setData(r);
      await reprice(quoteId, 'the quote');
      /* the open working cart's copy is released with it: the cart is repriced so its prices include the discount */
      const released = Number((r as any)?.cartCopiesReleased ?? 0) > 0;
      if (mode === 'cart' && listCart && released) await reprice(listCart, 'this working cart');
      if (mode === 'cart') load();
      onChanged();
      setToast({ text: `${d.name} applied to the quote${mode === 'cart' && released ? ' and to this working cart' : ''}. Every line it covers is repriced.` });
    });
  }
  async function undoRemove(def: DiscountDef) {
    await run(`Putting back ${def.name}`, async () => {
      for (const c of cartIds) { await api.addDiscount(c, def); await reprice(c, 'this working cart'); }
      onPending?.({ ...pending, remove: pending.remove.filter((d) => d.name !== def.name) });
      load(); onChanged();
    });
  }

  const toastEl = toast && (
    <div role="status" className="fixed bottom-4 left-4 z-[60] flex max-w-md items-start gap-3 rounded-md bg-gray-900 px-4 py-3 text-sm text-white shadow-xl">
      <Check className="mt-0.5 size-4 shrink-0 text-green-400" /><span className="flex-1">{toast.text}</span>
      {toast.undo && <button onClick={() => { const u = toast.undo!; setToast(null); run('Undoing', u); }} className="inline-flex items-center gap-1 font-semibold text-blue-300 hover:underline"><Undo2 className="size-3.5" />Undo</button>}
      <button onClick={() => setToast(null)} title="Close" className="text-gray-400 hover:text-white"><X className="size-4" /></button>
    </div>
  );
  const busyEl = !open && busy && (
    <div role="status" className="fixed bottom-4 left-4 z-[60] flex items-center gap-2 rounded-md bg-gray-900 px-4 py-3 text-sm text-white shadow-xl"><Loader2 className="size-4 animate-spin" />{busy}…</div>
  );
  if (!open) return busyEl || toastEl || null;

  const seg = (on: boolean) => 'px-2.5 py-1 text-xs font-medium ' + (on ? 'bg-brand text-white' : 'bg-white text-gray-700 hover:bg-gray-50');
  return (
    <>
      <div className={'fixed inset-x-0 bottom-0 top-9 z-50 flex justify-end bg-black/20' + (bus.coworkerOpen ? ' xl:right-[400px]' : '')} onClick={onClose}>
        <aside role="dialog" aria-label="Discounts" onClick={(e) => e.stopPropagation()} className="flex h-full w-full max-w-lg flex-col bg-white shadow-xl">
          <header className="flex items-start gap-3 border-b border-gray-200 p-4">
            <span className="inline-flex size-8 items-center justify-center rounded bg-blue-50 text-brand"><Percent className="size-4" /></span>
            <div className="min-w-0 flex-1">
              <h2 className="text-base font-bold">Discounts</h2>
              <p className="text-xs text-gray-500">{mode === 'quote'
                ? 'Quote discounts on the Enterprise Quote. They apply to every eligible line, or only to the products they name, including lines added later.'
                : `Changes here are part of this working cart: prices update now, Apply saves them to the quote with the products, Cancel drops them.`}</p>
            </div>
            <button onClick={onClose} title="Close" className="text-gray-500 hover:text-gray-800"><X className="size-5" /></button>
          </header>

          <div className="grid flex-1 content-start gap-4 overflow-auto p-4 text-sm">
            {mode === 'cart' && pendingCount(pending) > 0 && (
              <div className="flex items-start gap-2 rounded border border-amber-200 bg-amber-50 p-2 text-xs text-amber-900"><Clock className="mt-0.5 size-3.5 shrink-0" />
                <span>{pendingCount(pending)} discount change{pendingCount(pending) === 1 ? '' : 's'} in this working cart. {pending.add.length ? `Adding ${pending.add.map((d) => d.name).join(', ')}. ` : ''}{pending.remove.length ? `Removing ${pending.remove.map((d) => d.name).join(', ')}. ` : ''}Saved to the quote when you apply; lines already on the quote are repriced too.</span></div>
            )}
            {(() => {
              const waiting = (data?.discounts ?? []).filter((d) => d.approvalStatus === 'Pending').length;
              const rejected = (data?.discounts ?? []).filter((d) => d.approvalStatus === 'Rejected').length;
              if (mode !== 'quote' || !(waiting + rejected)) return null;
              return <div className="flex items-start gap-2 rounded border border-amber-200 bg-amber-50 p-2 text-xs text-amber-900"><ShieldCheck className="mt-0.5 size-3.5 shrink-0" />
                <span>{waiting ? `${waiting} discount${waiting === 1 ? '' : 's'} awaiting approval` : ''}{waiting && rejected ? ' and ' : ''}{rejected ? `${rejected} rejected` : ''}. {waiting + rejected === 1 ? 'It changes' : 'They change'} no price until approved and applied; the quote can't go to orders until every discount is approved{rejected ? ' (remove or send again the rejected one)' : ''}.</span></div>;
            })()}
            {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-2 text-xs text-red-800"><AlertTriangle className="mt-0.5 size-3.5 shrink-0" />{error}</div>}
            {busy && <div className="flex items-center gap-2 text-xs text-gray-600"><Loader2 className="size-3.5 animate-spin" />{busy}…</div>}

            <section className="grid gap-2">
              {!data ? <div className="flex items-center gap-2 text-xs text-gray-500"><Loader2 className="size-3.5 animate-spin" />Loading discounts…</div>
                : data.discounts.length === 0 && pending.remove.length === 0 ? <p className="text-xs text-gray-500">No discounts yet.</p> : null}
              {data?.discounts.map((d) => (
                <div key={d.id} onClick={(e) => { if ((e.target as HTMLElement).closest('button, input, textarea, select, a')) return; setPicked((p) => (p === d.id ? null : d.id)); }}
                  title={picked === d.id ? 'Selected: the coworker sees it. Click again to clear.' : 'Click to select it for the coworker'}
                  className={'grid cursor-pointer gap-1 rounded border p-3 ' + (picked === d.id ? 'border-brand bg-blue-50/60 ring-1 ring-brand' : 'border-gray-200 hover:border-gray-300')}>
                  <div className="flex items-start gap-2">
                    <div className="min-w-0 flex-1">
                      <p className="font-medium text-gray-900">{d.name}</p>
                      <p className="text-xs text-gray-700">{d.pricing.map(describePricing).join(' · ')} · {appliesText(d)}</p>
                    </div>
                    <button disabled={!!busy} onClick={() => remove(d)} title={mode === 'quote' ? 'Remove from the quote (you can undo)' : 'Remove in this working cart'} className="inline-flex items-center gap-1 rounded border border-gray-300 px-2 py-0.5 text-xs text-gray-700 hover:border-red-300 hover:text-red-700 disabled:opacity-40"><X className="size-3" />Remove</button>
                  </div>
                  <p className="flex flex-wrap gap-x-2 text-[11px] text-gray-500">
                    {mode === 'cart' && isPendingAdd(d.name)
                      ? <span className="rounded bg-amber-100 px-1.5 py-0.5 font-medium text-amber-900">Added in this cart · saved to the quote with Apply</span>
                      : <><ApprovalBadge d={d} />
                        {d.createdBy && <span>Added by {d.createdBy}{d.createdDate ? ` on ${new Date(d.createdDate).toLocaleDateString()}` : ''}</span>}</>}
                  </p>
                  {d.held && (d.approvalStatus === 'Approved'
                    ? <div className="flex flex-wrap items-center gap-2 text-[11px] text-gray-700"><span>Approved, not applied yet: prices change only when you apply it.</span>
                        {mode === 'quote' && <button disabled={!!busy} onClick={() => applyApproved(d)} className="inline-flex items-center gap-1 rounded border border-brand px-2 py-0.5 text-xs font-medium text-brand hover:bg-blue-50"><Check className="size-3" />Apply to the quote</button>}</div>
                    : <p className="text-[11px] text-amber-900">Not applied: once it is approved it can be applied to the quote.</p>)}
                  {d.approvalStatus === 'Rejected' && d.decisionComment && <p className="rounded bg-red-50 px-2 py-1 text-xs text-red-800">Rejected by {d.decisionBy ?? 'the approver'}: “{d.decisionComment}”</p>}
                  {mode === 'quote' && !d.templateId && (
                    <div className="flex flex-wrap gap-2 text-xs">
                      {d.approvalStatus === 'Pending' && d.canDecide && <>
                        <button disabled={!!busy} onClick={() => setAct({ id: d.id, kind: 'Approve', text: '' })} className="inline-flex items-center gap-1 rounded border border-green-300 bg-green-50 px-2 py-0.5 font-medium text-green-800 hover:bg-green-100"><Check className="size-3" />Approve</button>
                        <button disabled={!!busy} onClick={() => setAct({ id: d.id, kind: 'Reject', text: '' })} className="inline-flex items-center gap-1 rounded border border-red-300 bg-white px-2 py-0.5 font-medium text-red-700 hover:bg-red-50"><X className="size-3" />Reject</button>
                      </>}
                      {(d.approvalStatus === 'Rejected' || d.approvalStatus === 'Not Submitted') && (data?.approval?.active ?? false) &&
                        <button disabled={!!busy} onClick={() => setAct({ id: d.id, kind: 'Resubmit', text: '' })} className="inline-flex items-center gap-1 rounded border border-gray-300 px-2 py-0.5 font-medium text-brand hover:border-brand"><Send className="size-3" />{d.approvalStatus === 'Rejected' ? 'Send again' : 'Send for approval'}</button>}
                    </div>
                  )}
                  {/* in a working cart, this card can be the cart's copy of a quote discount awaiting approval: the decision is made on the quote's discount */}
                  {mode === 'cart' && (() => {
                    const qd = quoteHeld.find((h) => h.name === d.name);
                    if (!qd) return null;
                    if (qd.approvalStatus === 'Approved') return <div className="flex flex-wrap items-center gap-2 text-[11px] text-green-800"><span>Approved on the quote.</span>
                      <button disabled={!!busy} onClick={() => applyApproved(qd)} className="inline-flex items-center gap-1 rounded border border-brand px-2 py-0.5 text-xs font-medium text-brand hover:bg-blue-50"><Check className="size-3" />Apply to the quote</button></div>;
                    if (qd.approvalStatus !== 'Pending' || !qd.canDecide) return null;
                    return act?.id === qd.id ? (
                      <div className="grid gap-1.5 rounded border border-gray-200 bg-gray-50 p-2 text-xs">
                        <label className="grid gap-1 text-gray-600">{act.kind === 'Reject' ? 'Why is it rejected? The sales user sees this.' : 'Comment (optional)'}
                          <textarea value={act.text} onChange={(e) => setAct({ ...act, text: e.target.value })} rows={2} className="rounded border border-gray-300 bg-white px-2 py-1 text-sm text-gray-900" /></label>
                        <div className="flex gap-2">
                          <button disabled={!!busy || (act.kind === 'Reject' && !act.text.trim())} onClick={() => decide(qd, act.kind, act.text.trim(), true)} className={btn.brand + ' px-2 py-1 text-xs'}>{act.kind === 'Approve' ? 'Approve' : 'Reject'}</button>
                          <button onClick={() => setAct(null)} className={btn.neutral + ' px-2 py-1 text-xs'}>Cancel</button>
                        </div>
                      </div>
                    ) : (
                      <div className="flex flex-wrap gap-2 text-xs">
                        <button disabled={!!busy} onClick={() => setAct({ id: qd.id, kind: 'Approve', text: '' })} className="inline-flex items-center gap-1 rounded border border-green-300 bg-green-50 px-2 py-0.5 font-medium text-green-800 hover:bg-green-100"><Check className="size-3" />Approve</button>
                        <button disabled={!!busy} onClick={() => setAct({ id: qd.id, kind: 'Reject', text: '' })} className="inline-flex items-center gap-1 rounded border border-red-300 bg-white px-2 py-0.5 font-medium text-red-700 hover:bg-red-50"><X className="size-3" />Reject</button>
                      </div>
                    );
                  })()}
                  {act?.id === d.id && (
                    <div className="grid gap-1.5 rounded border border-gray-200 bg-gray-50 p-2 text-xs">
                      <label className="grid gap-1 text-gray-600">{act.kind === 'Reject' ? 'Why is it rejected? The sales user sees this.' : act.kind === 'Approve' ? 'Comment (optional)' : 'What changed, or why it is needed (for the approver)'}
                        <textarea value={act.text} onChange={(e) => setAct({ ...act, text: e.target.value })} rows={2} className="rounded border border-gray-300 bg-white px-2 py-1 text-sm text-gray-900" /></label>
                      <div className="flex gap-2">
                        <button disabled={!!busy || (act.kind === 'Reject' && !act.text.trim())} onClick={() => decide(d, act.kind, act.text.trim())} className={btn.brand + ' px-2 py-1 text-xs'}>{act.kind === 'Approve' ? 'Approve' : act.kind === 'Reject' ? 'Reject' : 'Send for approval'}</button>
                        <button onClick={() => setAct(null)} className={btn.neutral + ' px-2 py-1 text-xs'}>Cancel</button>
                      </div>
                    </div>
                  )}
                </div>
              ))}
              {mode === 'cart' && quoteHeld.filter((h) => !(data?.discounts ?? []).some((x) => x.name === h.name)).map((h) => (
                <div key={'qh' + h.id} className="grid gap-1 rounded border border-dashed border-amber-300 bg-amber-50/40 p-3 text-xs">
                  <p className="font-medium text-gray-900">{h.name}</p>
                  <p className="text-gray-700">{h.pricing.map(describePricing).join(' · ')} · {appliesText(h)}</p>
                  <p className="text-[11px] text-amber-900"><ApprovalBadge d={h} /> {h.approvalStatus === 'Approved' ? 'Approved on the quote, not applied yet.' : 'On the quote, waiting for approval.'} Not applied to this working cart or the quote.</p>
                  {h.approvalStatus === 'Approved' && <button disabled={!!busy} onClick={() => applyApproved(h)} className="inline-flex w-fit items-center gap-1 rounded border border-brand px-2 py-0.5 text-xs font-medium text-brand hover:bg-blue-50"><Check className="size-3" />Apply to the quote</button>}
                  {h.approvalStatus === 'Pending' && h.canDecide && act?.id !== h.id && (
                    <div className="flex flex-wrap gap-2">
                      <button disabled={!!busy} onClick={() => setAct({ id: h.id, kind: 'Approve', text: '' })} className="inline-flex items-center gap-1 rounded border border-green-300 bg-green-50 px-2 py-0.5 font-medium text-green-800 hover:bg-green-100"><Check className="size-3" />Approve</button>
                      <button disabled={!!busy} onClick={() => setAct({ id: h.id, kind: 'Reject', text: '' })} className="inline-flex items-center gap-1 rounded border border-red-300 bg-white px-2 py-0.5 font-medium text-red-700 hover:bg-red-50"><X className="size-3" />Reject</button>
                    </div>)}
                  {act?.id === h.id && (
                    <div className="grid gap-1.5 rounded border border-gray-200 bg-white p-2">
                      <label className="grid gap-1 text-gray-600">{act.kind === 'Reject' ? 'Why is it rejected? The sales user sees this.' : 'Comment (optional)'}
                        <textarea value={act.text} onChange={(e) => setAct({ ...act, text: e.target.value })} rows={2} className="rounded border border-gray-300 bg-white px-2 py-1 text-sm text-gray-900" /></label>
                      <div className="flex gap-2">
                        <button disabled={!!busy || (act.kind === 'Reject' && !act.text.trim())} onClick={() => decide(h, act.kind, act.text.trim(), true)} className={btn.brand + ' px-2 py-1 text-xs'}>{act.kind === 'Approve' ? 'Approve' : 'Reject'}</button>
                        <button onClick={() => setAct(null)} className={btn.neutral + ' px-2 py-1 text-xs'}>Cancel</button>
                      </div>
                    </div>)}
                </div>
              ))}
              {mode === 'cart' && pending.remove.map((d) => (
                <div key={'rm' + d.name} className="flex items-center gap-2 rounded border border-dashed border-gray-300 p-3 text-xs">
                  <span className="flex-1"><span className="font-medium text-gray-500 line-through">{d.name}</span> <span className="rounded bg-amber-100 px-1.5 py-0.5 font-medium text-amber-900">Removed in this cart</span></span>
                  <button disabled={!!busy} onClick={() => undoRemove(d)} className="inline-flex items-center gap-1 text-brand hover:underline"><Undo2 className="size-3" />Undo</button>
                </div>
              ))}
            </section>

            {!form ? (
              <button onClick={() => setForm(true)} disabled={!data || !!busy} className={btn.neutral + ' justify-self-start'}><Plus className="size-4" />New discount</button>
            ) : (
              <section className="grid gap-3 rounded border border-brand/40 bg-blue-50/40 p-3">
                <h3 className="font-semibold">New discount</h3>
                {(data?.templates.length ?? 0) > 0 && (
                  <label className="grid gap-1 text-xs text-gray-600">Start from
                    <select value={source} onChange={(e) => setSource(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900">
                      <option value="custom">A new discount</option>
                      {data!.templates.map((t) => <option key={t.id} value={t.id}>{t.name} ({t.pricing.map(describePricing).join(', ')})</option>)}
                    </select>
                  </label>
                )}
                {template ? (
                  <p className="text-xs text-gray-700">{template.description ?? ''} {template.pricing.map(describePricing).join(' · ')} · {template.appliesToAll ? 'all eligible lines' : 'the products the template names'}.</p>
                ) : (
                  <>
                    <label className="grid gap-1 text-xs text-gray-600">Name the customer sees
                      <input value={name} onChange={(e) => setName(e.target.value)} placeholder="For example Retail loyalty 5%" className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900" /></label>
                    <div className="flex flex-wrap items-end gap-3">
                      <label className="grid gap-1 text-xs text-gray-600">Takes off
                        <span className="flex items-center gap-1"><input inputMode="decimal" value={value} onChange={(e) => setValue(e.target.value.replace(/[^0-9.]/g, ''))} placeholder={method === 'percent' ? '5' : '10.00'} className="w-24 rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900" />
                          <span className="inline-flex overflow-hidden rounded border border-gray-300"><button type="button" onClick={() => setMethod('percent')} className={seg(method === 'percent')}>%</button><button type="button" onClick={() => setMethod('amount')} className={seg(method === 'amount')}>€</button></span></span></label>
                      <span className="grid gap-1 text-xs text-gray-600">Of
                        <span className="inline-flex overflow-hidden rounded border border-gray-300"><button type="button" onClick={() => setCharge('recurring')} className={seg(charge === 'recurring')}>Monthly charges</button><button type="button" onClick={() => setCharge('oneTime')} className={seg(charge === 'oneTime')}>One-time charges</button></span></span>
                    </div>
                    {method === 'percent' && num > 100 && <p className="text-xs text-red-700">A percentage discount can take off at most 100%.</p>}
                    <div className="grid gap-1 text-xs text-gray-600">Applies to
                      <span className="inline-flex w-fit overflow-hidden rounded border border-gray-300"><button type="button" onClick={() => setChosen(null)} className={seg(chosen == null)}>All eligible lines</button><button type="button" onClick={() => setChosen(chosen ?? [])} className={seg(chosen != null)}>Chosen products</button></span>
                      {chosen != null && (
                        <div className="grid max-h-40 gap-0.5 overflow-auto rounded border border-gray-200 bg-white p-2">
                          {(data?.products ?? []).map((p) => (
                            <label key={p.id} className="flex items-center gap-2 text-sm text-gray-800"><input type="checkbox" checked={chosen.includes(p.id)} onChange={(e) => setChosen(e.target.checked ? [...chosen, p.id] : chosen.filter((x) => x !== p.id))} />{p.name}</label>
                          ))}
                          {!data?.products.length && <span className="text-gray-500">No products on this {mode === 'quote' ? 'quote' : 'working cart'} yet.</span>}
                        </div>
                      )}
                    </div>
                  </>
                )}
                {!template && (
                  <label className="grid gap-1 text-xs text-gray-600">Why is it needed? (for the approver)
                    <textarea value={reason} onChange={(e) => setReason(e.target.value)} rows={2} placeholder="For example matching a competitor's offer for a 3-year term" className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900" /></label>
                )}
                <p className="flex items-start gap-1.5 text-[11px] text-gray-600"><ShieldCheck className="mt-0.5 size-3 shrink-0" />{template
                  ? 'Discount templates are pre-approved by the pricing team.'
                  : data?.approval?.active
                    ? `Needs approval by the deal desk (${data.approval.queue}${data.approval.approvers.length ? `: ${data.approval.approvers.join(', ')}` : ''}). It is sent for approval now and changes no price. Once it is approved, you apply it to the quote and its lines are repriced.`
                    : 'No approval process is active in this org, so it is not sent for approval.'}</p>
                {/* impact before saving */}
                <div className="rounded bg-white p-2 text-xs text-gray-700">
                  {preview ? (
                    mode === 'quote'
                      ? <>Takes about <b className="tabular-nums">{eur(preview.total)}</b> {preview.charge === 'oneTime' ? 'one-time' : 'a month'} off <b>{preview.rootLines.toLocaleString()}</b> line{preview.rootLines === 1 ? '' : 's'} at <b>{Number(preview.locations).toLocaleString()}</b> location{Number(preview.locations) === 1 ? '' : 's'}, from the list price.</>
                      : <>Takes about <b className="tabular-nums">{eur(preview.perLocation)}</b> {preview.charge === 'oneTime' ? 'one-time' : 'a month'} off per location in this cart, <b className="tabular-nums">{eur(r2(preview.perLocation * locations))}</b> across its {locations.toLocaleString()} locations. Lines already on the quote are repriced too when you apply.</>
                  ) : <span className="text-gray-500">{template && !template.appliesToAll ? 'Applies to the products the template names.' : valid ? 'Working out what it takes off…' : 'Fill in the discount to see what it takes off.'}</span>}
                </div>
                <div className="flex flex-wrap items-center gap-2">
                  <button disabled={!valid || !!busy} onClick={submit} className={btn.brand}>{!template && data?.approval?.active ? 'Send for approval' : mode === 'quote' ? 'Save discount' : 'Add to this working cart'}</button>
                  <button onClick={resetForm} className={btn.neutral}>Cancel</button>
                </div>
                <p className="text-[11px] text-gray-500">{!template && data?.approval?.active
                  ? `Saved on the Enterprise Quote as a request for approval${mode === 'cart' ? ' (this working cart is not changed)' : ''}. Once approved, you apply it to the quote and every eligible line is repriced.`
                  : mode === 'quote'
                  ? 'Saved on the Enterprise Quote straight away and every eligible line is repriced. You can undo it.'
                  : 'Part of this working cart: the cart reprices now, Apply saves the discount to the quote, Cancel drops it.'}</p>
              </section>
            )}
          </div>
        </aside>
      </div>
      {toastEl}
    </>
  );
}

/** Approval status of a quote discount, in plain words. */
export function ApprovalBadge({ d }: { d: Pick<QuoteDiscountInfo, 'approvalStatus' | 'templateId' | 'approver' | 'submittedDate' | 'decisionBy' | 'decisionDate'> }) {
  const day = (x?: string) => (x ? new Date(x).toLocaleDateString() : '');
  const st = d.approvalStatus;
  if (st === 'Pending') return <span className="rounded bg-amber-100 px-1.5 py-0.5 font-medium text-amber-900" title="It changes no price until it is approved">Awaiting approval{d.approver ? ` · with ${d.approver}` : ''}{d.submittedDate ? ` since ${day(d.submittedDate)}` : ''}</span>;
  if (st === 'Rejected') return <span className="rounded bg-red-100 px-1.5 py-0.5 font-medium text-red-800">Rejected{d.decisionBy ? ` by ${d.decisionBy}` : ''}</span>;
  if (st === 'Not Submitted') return <span className="rounded bg-gray-100 px-1.5 py-0.5 font-medium text-gray-700">Not sent for approval</span>;
  return <span className="rounded bg-green-50 px-1.5 py-0.5 font-medium text-green-800">{d.templateId && !d.decisionBy ? 'Pre-approved (template)' : `Approved${d.decisionBy ? ` by ${d.decisionBy}${d.decisionDate ? ` on ${day(d.decisionDate)}` : ''}` : ''}`}</span>;
}
