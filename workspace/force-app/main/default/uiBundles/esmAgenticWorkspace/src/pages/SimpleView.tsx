import { useEffect, useMemo, useState } from 'react';
import { ArrowLeft, Check, Loader2, Package, Plus, RotateCcw } from 'lucide-react';
import type { Answer, QuoteLineRow } from '@/api/harness';
import { harness, WORKING } from '@/api/harness';
import { api } from '@/cart/esmCart';
import { btn } from './ui';

type Setting = { code: string; label: string; values: string[]; value?: string; product: string; onRoot: boolean };
type Simple = { lineId: string; offer: string; description?: string; sites?: string; groupId?: string | null; structure: { name: string; root: boolean; monthly: number; oneTime: number; quantity?: number }[]; settings: Setting[]; monthly: number; oneTime: number };

/**
 * The Simple view (Ivelin's "products on the left, settings on the right", as Ankit's configuration panel): the quote's offers and
 * their products on the left, the settings as buttons in the middle, the totals on the right. No working cart to open: Apply
 * configuration has ESM price the change out of sight (Before / After), Save to quote applies it; nothing changes before that.
 */
export default function SimpleView({ quoteId, lines, money, oneSite, waiting = [], onClose, onSaved, onAddOffer }: {
  quoteId: string; lines: QuoteLineRow[]; money: (n?: number) => string; oneSite: boolean;
  /** changes waiting on the quote: a quick add prepared for it (a quick quote) is shown here, ready to save */
  waiting?: Answer[];
  onClose: () => void; onSaved: () => void;
  /** add an offer: quick add on a simple quote, Add products when there are several sites */
  onAddOffer: () => void;
}) {
  const [lineId, setLineId] = useState(lines[0]?.lineId ?? '');
  const [data, setData] = useState<Simple | null>(null);
  const [picked, setPicked] = useState<Record<string, string>>({});
  const [answer, setAnswer] = useState<Answer | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [saved, setSaved] = useState('');
  const [newOffer, setNewOffer] = useState<string | null>(null);
  const [reply, setReply] = useState('');

  const load = (id: string) => {
    if (!id) return;
    setData(null); setPicked({}); setAnswer(null); setError('');
    harness.simple(quoteId, id).then((d) => setData(d as Simple)).catch((e) => setError(String(e.message ?? e)));
  };
  useEffect(() => { load(lineId); }, [lineId]);
  useEffect(() => {
    const w = waiting.find((a) => a.result?.capability === 'Quick_Add_Offer' && ['Previewed', 'Question', 'Preparing'].includes(a.result?.status ?? ''));
    if (w && !answer) { if (w.result?.status === 'Preparing') follow(w).then(setAnswer); else setAnswer(w); }
  }, [waiting]);
  useEffect(() => { if (!lines.some((l) => l.lineId === lineId) && lines[0]) setLineId(lines[0].lineId); }, [lines]);

  const changed = useMemo(() => (data?.settings ?? []).filter((s) => picked[s.code] && picked[s.code] !== s.value), [data, picked]);
  const follow = async (a: Answer) => {
    for (let i = 0; i < 40 && a.result?.runId && WORKING.has(a.result.status ?? ''); i++) { await new Promise((r) => setTimeout(r, 3000)); a = await harness.run(a.result.runId); }
    return a;
  };
  /** a product (the offer or one inside it) in the bundle as ESM holds it, by name */
  const byName = (node: any, name: string): any => {
    if (!node) return null;
    const n = typeof node?.Name === 'object' ? node?.Name?.value : node?.Name;
    if (n === name) return node;
    for (const k of ['lineItems', 'childProducts', 'productGroups']) for (const x of node?.[k]?.records ?? []) { const f = byName(x, name); if (f) return f; }
    return null;
  };
  /**
   * Apply configuration: every value chosen is set at once, the way the working cart saves them (the line opened in a working cart
   * nobody has to see, all values in one update, priced once by ESM); ESM then prepares it as a change with the price before and after,
   * which Save to quote applies (and Undo takes back). Nothing changes on the quote before Save to quote.
   */
  const applyConfiguration = async () => {
    if (!data || changed.length === 0) return;
    setBusy(true); setError(''); setSaved('');
    try {
      if (answer?.result?.runId && answer.result.status === 'Previewed') await harness.discard(quoteId, answer.result.runId).catch(() => undefined);
      const { WorkingCartId: cartId } = await api.openForEdit(quoteId, [data.lineId]);
      if (!cartId) throw new Error('ESM did not open the line for the change.');
      const lines = await api.quoteLines(cartId);
      const rootId = lines.products?.[0]?.variants?.[0]?.lineId;
      if (!rootId) throw new Error('ESM did not open the line for the change.');
      const rec = await api.bundleRecord(cartId, rootId);
      const missing: string[] = [];
      for (const st of changed) {
        const node = st.onRoot ? rec : (byName(rec, st.product) ?? null);
        let hit = false;
        for (const c of node?.attributeCategories?.records ?? []) for (const a of c.productAttributes?.records ?? []) if (a.code === st.code || a.label === st.label) { a.userValues = picked[st.code]; hit = true; }
        if (!hit) missing.push(st.label);
      }
      if (missing.length === changed.length) throw new Error('ESM did not find ' + missing.join(', ') + ' on this offer.');
      await api.saveAttributes(cartId, rec);
      const a = await follow(await harness.prepare(quoteId, 'Save_Edited_Lines', { cart: { cartId, rootIds: [data.lineId] } }));
      setAnswer(a);
      if (a.result?.status !== 'Previewed') setError(a.result?.status === 'Question' ? (a.result.questions?.[0]?.prompt ?? 'ESM needs an answer') : (a.result?.message ?? 'Not prepared'));
      else if (missing.length) setError('Not changed (ESM did not find it on this offer): ' + missing.join(', '));
    } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  /** a simple quote: the offer is added straight on (quick add), priced first; several sites go to Add products */
  const quickAdd = async (offer: string) => {
    setBusy(true); setError(''); setSaved('');
    try { const a = await follow(await harness.prepare(quoteId, 'Quick_Add_Offer', { offer })); setAnswer(a); setNewOffer(null); if (!['Previewed', 'Question'].includes(a.result?.status ?? '')) setError(a.result?.message ?? 'Not prepared'); }
    catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  const answerQuestion = async () => {
    const r = answer?.result; const q = r?.questions?.[0]; if (!r?.capability || !q || !reply.trim()) return;
    setBusy(true); setError('');
    try { const a = await follow(await harness.prepare(quoteId, r.capability, (r.inputs ?? {}) as Record<string, unknown>, { [q.input]: reply.trim() }, undefined, r.runId)); setAnswer(a); setReply(''); }
    catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  const save = async () => {
    const id = answer?.result?.runId; if (!id) return;
    setBusy(true); setError('');
    try {
      const a = await follow(await harness.apply(quoteId, id));
      if (['Verified', 'Mismatch'].includes(a.result?.status ?? '')) { setSaved('Saved to the quote.'); setAnswer(null); onSaved(); if (a.result?.capability !== 'Quick_Add_Offer') load(lineId); }
      else setError(a.result?.message ?? 'Not saved');
    } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  const reset = () => { if (answer?.result?.runId && answer.result.status === 'Previewed') harness.discard(quoteId, answer.result.runId).catch(() => undefined); setPicked({}); setAnswer(null); setError(''); };

  const card = answer?.card;
  const preview = answer?.result?.status === 'Previewed' && !!card?.hasComparison;
  const question = answer?.result?.status === 'Question' ? answer.result.questions?.[0] : undefined;
  const adding = answer?.result?.capability === 'Quick_Add_Offer';
  const bySection = useMemo(() => {
    const m = new Map<string, Setting[]>();
    for (const s of data?.settings ?? []) { const k = s.onRoot ? data!.offer : s.product; m.set(k, [...(m.get(k) ?? []), s]); }
    return [...m.entries()];
  }, [data]);

  return (
    <section className="@container grid gap-3" aria-label="Simple view">
      <div className="flex items-center justify-between gap-3">
        <button className="inline-flex items-center gap-1 text-sm text-brand hover:underline" onClick={() => { reset(); onClose(); }}><ArrowLeft className="size-4" />Full view</button>
        <p className="text-xs text-gray-500">Simple view · no working cart to open: ESM prices each change out of sight</p>
      </div>
      <div className="grid gap-3 @xl:grid-cols-[minmax(0,13rem)_minmax(0,1fr)] @5xl:grid-cols-[minmax(0,15rem)_minmax(0,1fr)_minmax(0,16rem)]">
        {/* left: the offers on the quote, and the products of the one chosen */}
        <div className="grid content-start gap-3 rounded-lg border border-gray-200 bg-white p-3">
          <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Products</p>
          <ul className="grid gap-1">
            {lines.map((l) => (
              <li key={l.lineId}><button onClick={() => setLineId(l.lineId)} className={`w-full rounded-md px-2 py-1.5 text-left text-sm ${l.lineId === lineId ? 'bg-blue-50 font-medium text-brand' : 'hover:bg-gray-50'}`}>
                <span className="block">{l.offer}</span><span className="block text-xs text-gray-500">{l.appliesTo}</span></button></li>
            ))}
          </ul>
          {newOffer === null
            ? <button className={btn.neutral + ' justify-self-start px-2 py-1 text-xs'} disabled={busy} onClick={() => (oneSite ? setNewOffer('') : onAddOffer())}><Plus className="size-3.5" />{oneSite ? 'Add an offer' : 'Add products'}</button>
            : <form className="grid gap-1.5" onSubmit={(e) => { e.preventDefault(); if (newOffer.trim()) quickAdd(newOffer.trim()); }}>
                <input autoFocus aria-label="Offer to add" value={newOffer} onChange={(e) => setNewOffer(e.target.value)} placeholder="Offer, e.g. Business Internet Pro" className="rounded border border-gray-300 px-2 py-1 text-sm" />
                <span className="flex gap-2"><button type="submit" className={btn.brand + ' px-2 py-1 text-xs'} disabled={busy || !newOffer.trim()}>Price it</button><button type="button" className={btn.neutral + ' px-2 py-1 text-xs'} onClick={() => setNewOffer(null)}>Cancel</button></span>
                <span className="text-[11px] text-gray-500">Added with its defaults; you see the price before it is saved.</span>
              </form>}
          {data && (
            <div className="grid gap-1 border-t border-gray-100 pt-2">
              <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Product structure</p>
              {data.structure.map((p, i) => (
                <p key={i} className={`flex justify-between gap-2 text-xs ${p.root ? 'font-semibold text-gray-900' : 'pl-3 text-gray-700'}`}>
                  <span className="flex items-center gap-1">{p.root && <Package className="size-3.5 text-brand" />}{p.name}{p.quantity && p.quantity > 1 ? ` ×${p.quantity}` : ''}</span>
                  <span className="tabular-nums text-gray-500">{p.root ? money(p.monthly) : p.monthly ? money(p.monthly) : 'Included'}</span>
                </p>
              ))}
            </div>
          )}
        </div>

        {/* middle: the settings as buttons */}
        <div className="grid content-start gap-4 rounded-lg border border-gray-200 bg-white p-4">
          {lines.length === 0 && !answer && <p className="text-sm text-gray-600">No offers on this quote yet. Use {oneSite ? 'Add an offer' : 'Add products'} on the left, or ask the assistant ("add Business Internet Pro").</p>}
          {lines.length > 0 && !data && !error && <p className="flex items-center gap-2 text-sm text-gray-500"><Loader2 className="size-4 animate-spin" />Reading the offer…</p>}
          {data && (
            <>
              <div><h3 className="text-base font-bold">{data.offer}</h3><p className="text-xs text-gray-500">{[data.sites ? `On ${data.sites}` : 'On the quote itself (no site)', data.description].filter(Boolean).join(' · ')}</p></div>
              {data.settings.length === 0 && <p className="text-sm text-gray-500">This offer has no settings to choose.</p>}
              {bySection.map(([section, ss]) => (
                <div key={section} className="grid gap-3">
                  {bySection.length > 1 && <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">{section}</p>}
                  {ss.map((s) => {
                    const now = picked[s.code] ?? s.value;
                    return (
                      <div key={s.code} className="grid gap-1.5">
                        <p className="text-sm font-medium text-gray-800">{s.label}</p>
                        <div className="flex flex-wrap gap-1.5" role="radiogroup" aria-label={s.label}>
                          {s.values.map((v) => (
                            <button key={v} role="radio" aria-checked={now === v} disabled={busy} onClick={() => setPicked((p) => ({ ...p, [s.code]: v }))}
                              className={`rounded-full border px-3 py-1 text-xs ${now === v ? 'border-brand bg-brand text-white' : 'border-gray-300 bg-white text-gray-800 hover:border-brand'} ${v === s.value && now !== v ? 'border-dashed' : ''}`}>{v}</button>
                          ))}
                        </div>
                      </div>
                    );
                  })}
                </div>
              ))}
              <div className="flex flex-wrap items-center gap-2 border-t border-gray-100 pt-3">
                <button className={btn.brand} disabled={busy || changed.length === 0} onClick={applyConfiguration}>{busy && !preview ? <Loader2 className="size-4 animate-spin" /> : null}Apply configuration</button>
                {(changed.length > 0 || answer) && <button className={btn.neutral} disabled={busy} onClick={reset}><RotateCcw className="size-3.5" />Reset</button>}
                <span className="text-xs text-gray-500">{changed.length ? `${changed.length} change${changed.length === 1 ? '' : 's'}: ${changed.map((s) => `${s.label} ${picked[s.code]}`).join(', ')}` : 'Choose a setting to change it'}</span>
              </div>
            </>
          )}
          {question && (
            <form className="grid gap-2 rounded border border-blue-200 bg-blue-50/60 p-3" onSubmit={(e) => { e.preventDefault(); answerQuestion(); }}>
              <p className="text-sm text-gray-900">{question.prompt}</p>
              {(question.options ?? []).length > 0
                ? <div className="flex flex-wrap gap-1.5">{(question.options ?? []).filter((o) => o.value !== null).map((o) => <button type="button" key={String(o.value)} className={btn.neutral + ' px-2 py-1 text-xs'} onClick={() => { setReply(String(o.value)); }}>{o.label}</button>)}</div> : null}
              <span className="flex gap-2"><input aria-label="Answer" value={reply} onChange={(e) => setReply(e.target.value)} className="min-w-0 flex-1 rounded border border-gray-300 px-2 py-1 text-sm" /><button type="submit" className={btn.brand + ' px-2 py-1 text-xs'} disabled={busy || !reply.trim()}>Answer</button></span>
            </form>
          )}
          {adding && answer?.result?.status === 'Previewed' && (
            <div className="grid gap-1 rounded border border-blue-200 bg-blue-50/60 p-3 text-sm">
              <p className="font-semibold">{card?.title}</p>
              {((answer.result.summary as { facts?: string[] } | undefined)?.facts ?? []).map((f, i) => <p key={i} className="text-xs text-gray-700">{f}</p>)}
              <p className="text-xs text-gray-600">Save to quote on the right adds it; Reset discards it.</p>
            </div>
          )}
          {error && <p className="rounded border border-amber-200 bg-amber-50 p-2 text-sm text-amber-900">{error}</p>}
        </div>

        {/* right: the totals, before and after */}
        <div className="grid content-start gap-3 rounded-lg border border-gray-200 bg-white p-3 @xl:col-span-2 @5xl:col-span-1">
          <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Summary</p>
          {!data && adding && answer?.result?.status === 'Previewed' && (
            <div className="grid gap-2"><p className="text-xs text-gray-700">Adding {String((answer.result.summary as any)?.offer ?? '')}: <span className="font-semibold tabular-nums">{money(Number((answer.result.summary as any)?.recurringTotal ?? 0))}</span> a month, <span className="font-semibold tabular-nums">{money(Number((answer.result.summary as any)?.oneTimeTotal ?? 0))}</span> one-time</p>
              <button className={btn.brand} disabled={busy} onClick={save}>{busy ? <Loader2 className="size-4 animate-spin" /> : null}Save to quote</button></div>
          )}
          {saved && !data && <p className="flex items-center gap-1 text-xs text-green-700"><Check className="size-3.5" />{saved}</p>}
          {data && (
            <>
              <ul className="grid gap-1 text-xs text-gray-700">{data.structure.map((p, i) => <li key={i} className="flex items-center gap-1.5"><Check className="size-3.5 text-green-700" />{p.name}</li>)}</ul>
              <dl className="grid gap-2 border-t border-gray-100 pt-2">
                <div className="flex justify-between"><dt className="text-sm text-gray-600">Monthly</dt><dd className="text-right"><span className={`font-bold tabular-nums ${preview ? 'text-gray-400 line-through' : ''}`}>{money(data.monthly)}</span>{preview && <span className="block font-bold tabular-nums">{card!.afterRecurring}</span>}</dd></div>
                <div className="flex justify-between"><dt className="text-sm text-gray-600">One-time</dt><dd className="font-bold tabular-nums">{money(data.oneTime)}</dd></div>
                {preview && card!.hasDelta && <p className="text-right text-xs font-semibold text-gray-700">{card!.deltaLabel}</p>}
                <p className="text-[11px] text-gray-500">Prices excl. VAT{data.sites ? `, for ${data.sites}` : ''}. {preview ? 'Priced by ESM; nothing is saved yet.' : ''}</p>
              </dl>
              {adding && answer?.result?.status === 'Previewed' && <p className="text-xs text-gray-700">Adding {String((answer.result.summary as any)?.offer ?? '')}: <span className="font-semibold tabular-nums">{money(Number((answer.result.summary as any)?.recurringTotal ?? 0))}</span> a month, <span className="font-semibold tabular-nums">{money(Number((answer.result.summary as any)?.oneTimeTotal ?? 0))}</span> one-time</p>}
              <button className={btn.brand} disabled={busy || !(preview || (adding && answer?.result?.status === 'Previewed'))} onClick={save}>{busy && (preview || adding) ? <Loader2 className="size-4 animate-spin" /> : null}Save to quote</button>
              {saved && <p className="flex items-center gap-1 text-xs text-green-700"><Check className="size-3.5" />{saved}</p>}
            </>
          )}
        </div>
      </div>
    </section>
  );
}
