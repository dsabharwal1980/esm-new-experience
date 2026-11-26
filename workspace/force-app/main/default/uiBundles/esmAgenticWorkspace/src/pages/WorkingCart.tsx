import { useEffect, useState } from 'react';
import { Loader2, ShoppingCart, Trash2, X } from 'lucide-react';
import { harness, type Answer, type Choices, type WorkingCartState } from '@/api/harness';
import { SitesPicker } from './FormPickers';
import { btn } from './ui';

/**
 * The working cart, as in ESM's own screens: the offer in a cart of its own, every setting to choose, the price waterfall after every
 * choice, promotions and price adjustments, then the sites. ESM configures and prices every step; nothing reaches the quote until
 * "Review and apply", which prepares the change for the chosen sites (with Apply, the check afterwards, and Undo, as for every change).
 */
const eur = (v: unknown) => new Intl.NumberFormat(undefined, { style: 'currency', currency: 'EUR' }).format(Number(v ?? 0));

export default function WorkingCart({ quoteId, offer, onClose, onReview }: { quoteId: string; offer: string; onClose: () => void; onReview: (answer: Answer, label: string) => void }) {
  const [st, setSt] = useState<WorkingCartState | null>(null);
  const [busy, setBusy] = useState('Opening a working cart and pricing ' + offer + '…');
  const [error, setError] = useState('');
  const [sites, setSites] = useState('');
  const [choices, setChoices] = useState<Choices | null>(null);
  const [adj, setAdj] = useState({ charge: 'monthly', method: 'percent', value: '' });

  useEffect(() => {
    let live = true;
    harness.wc({ op: 'start', quoteId, offer }).then((s) => { if (live) setSt(s); }).catch((e) => live && setError(String(e.message ?? e))).finally(() => live && setBusy(''));
    harness.choices(quoteId).then(setChoices).catch(() => undefined);
    return () => { live = false; };
  }, [quoteId, offer]);

  const step = async (label: string, body: Record<string, unknown>) => {
    if (!st) return;
    setBusy(label); setError('');
    try { setSt(await harness.wc({ quoteId, cartId: st.cartId, rootLineId: st.rootLineId, ...body })); }
    catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(''); }
  };
  const discard = async () => { if (st) await harness.wc({ op: 'discard', quoteId, cartId: st.cartId }).catch(() => undefined); onClose(); };
  // the change is prepared from this cart for the chosen sites; the card closes once it is ready to review, and stays (with the reason) if ESM refuses it
  const review = async () => {
    if (!st) return;
    setBusy('ESM is preparing the change for the sites…'); setError('');
    try {
      let a = await harness.prepare(quoteId, 'Add_Offer_To_Sites', { offer: st.offer, sites, workingCart: { cartId: st.cartId, rootLineId: st.rootLineId } });
      for (let i = 0; i < 40 && a.result?.runId && ['Preparing', 'Queued'].includes(a.result.status ?? ''); i++) { await new Promise((r) => setTimeout(r, 3000)); a = await harness.run(a.result.runId); }
      if (a.result?.status === 'Failed') { setError(a.result.message ?? 'ESM could not prepare it.'); return; }
      onReview(a, `Add ${st.offer} to ${sites}`);
    } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(''); }
  };

  const trail = (rows?: WorkingCartState['monthlyTrail']) => (rows ?? []).length === 0 ? null : (
    <ol className="grid gap-0.5">
      {(rows ?? []).map((t, i) => (
        <li key={i} className="flex items-baseline justify-between gap-3 text-xs">
          <span className={t.kind === 'list' ? 'text-gray-700' : 'text-gray-600'}>{t.label}{t.how && t.kind !== 'list' ? <span className="text-gray-400"> · {t.how}</span> : null}</span>
          <span className="shrink-0 whitespace-nowrap tabular-nums text-gray-700">{t.kind === 'list' ? eur(t.amount) : `${Number(t.amount) >= 0 ? '+' : '−'}${eur(Math.abs(Number(t.amount)))}`}</span>
        </li>
      ))}
    </ol>
  );

  return (
    <section className="grid gap-4 rounded-lg border border-brand/30 bg-white p-5 shadow-sm">
      <div className="flex items-start justify-between gap-3">
        <div className="flex items-start gap-3">
          <span className="inline-flex size-9 items-center justify-center rounded-md bg-blue-50 text-brand"><ShoppingCart className="size-4" /></span>
          <div><p className="text-base font-bold">{st?.offer ?? offer}</p><p className="text-xs text-gray-500">Working cart · ESM configures and prices every choice · nothing is on the quote yet</p></div>
        </div>
        <button aria-label="Close and discard the working cart" title="Close (the working cart is discarded)" onClick={discard} className="rounded p-1 text-gray-500 hover:bg-gray-100"><X className="size-5" /></button>
      </div>
      {busy && <p className="flex items-center gap-2 text-sm text-gray-600"><Loader2 className="size-4 animate-spin" />{busy}</p>}
      {error && <p className="rounded border border-red-200 bg-red-50 px-3 py-2 text-sm text-red-800">{error}</p>}
      {st && (
        <div className="grid gap-5 lg:grid-cols-[minmax(0,1fr)_minmax(0,0.9fr)]">
          <div className="grid content-start gap-5">
            <div className="grid gap-2">
              <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Configure</p>
              {st.settings.length === 0 ? <p className="text-sm text-gray-500">Nothing to configure on this offer.</p> : (
                <div className="grid gap-2 sm:grid-cols-2">
                  {st.settings.map((s) => (
                    <label key={s.code} className="grid gap-0.5 text-xs text-gray-600">
                      <span>{s.label}{s.changed && <span className="ml-1 rounded bg-blue-50 px-1 text-[10px] font-semibold text-brand">changed</span>}</span>
                      <select disabled={!!busy} value={s.value ?? ''} onChange={(e) => step(`ESM is repricing with ${s.label} ${e.target.value}…`, { op: 'set', code: s.code, value: e.target.value })}
                        className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900">
                        {s.values.map((v) => <option key={v} value={v}>{v}{v === s.default ? ' (default)' : ''}</option>)}
                      </select>
                    </label>
                  ))}
                </div>
              )}
              {st.message && <p className="text-xs text-amber-800">{st.message}</p>}
            </div>
            {st.components.length > 0 && (
              <div className="grid gap-1">
                <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Included</p>
                <ul className="grid gap-0.5 text-sm">{st.components.map((c) => <li key={c.lineId} className="flex justify-between gap-3"><span>{c.name}</span><span className="tabular-nums text-gray-600">{Number(c.monthly) ? eur(c.monthly) + '/mo' : ''}</span></li>)}</ul>
              </div>
            )}
            <div className="grid gap-2">
              <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Promotions</p>
              {st.promotions.length === 0 ? <p className="text-sm text-gray-500">No promotion applies to this offer.</p> : st.promotions.map((p) => (
                <label key={p.id} className="flex items-start gap-2 text-sm">
                  <input type="checkbox" className="mt-0.5" disabled={!!busy} checked={p.applied} onChange={(e) => step(e.target.checked ? `ESM is applying ${p.name}…` : `ESM is removing ${p.name}…`, { op: 'promotion', promotionId: p.id, on: e.target.checked })} />
                  <span><span className="block">{p.name}</span>{p.description && p.description !== p.name && <span className="block text-xs text-gray-500">{p.description}</span>}</span>
                </label>
              ))}
            </div>
            <div className="grid gap-2">
              <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Adjust the price</p>
              <div className="flex flex-wrap items-center gap-2">
                <select value={adj.charge} onChange={(e) => setAdj({ ...adj, charge: e.target.value })} className="rounded border border-gray-300 bg-white px-2 py-1.5"><option value="monthly">Monthly</option><option value="oneTime">One-time</option></select>
                <select value={adj.method} onChange={(e) => setAdj({ ...adj, method: e.target.value })} className="rounded border border-gray-300 bg-white px-2 py-1.5"><option value="percent">by %</option><option value="amount">by €</option><option value="override">new price €</option></select>
                <input value={adj.value} onChange={(e) => setAdj({ ...adj, value: e.target.value })} inputMode="decimal" placeholder={adj.method === 'override' ? '450' : '-10'} className="w-24 rounded border border-gray-300 px-2 py-1.5" />
                <button className={btn.neutral} disabled={!!busy || !adj.value.trim() || isNaN(Number(adj.value))} onClick={() => { step('ESM is applying the adjustment…', { op: 'adjust', charge: adj.charge, method: adj.method, value: Number(adj.value) }); setAdj({ ...adj, value: '' }); }}>Adjust</button>
              </div>
              <p className="text-[11px] text-gray-500">A minus figure is a discount. Adjustments above your authority go to approval when the change is applied.</p>
              {st.adjustments.map((a) => (
                <div key={a.id} className="flex items-center justify-between gap-2 text-sm"><span>{a.charge === 'oneTime' ? 'One-time' : 'Monthly'} adjustment {a.value}</span>
                  <button aria-label="Remove the adjustment" className="rounded p-1 text-gray-400 hover:bg-gray-100 hover:text-red-700" disabled={!!busy} onClick={() => step('ESM is removing the adjustment…', { op: 'unadjust', adjustmentId: a.id })}><Trash2 className="size-4" /></button></div>
              ))}
            </div>
          </div>
          <div className="grid content-start gap-4 rounded-lg bg-gray-50 p-4">
            <div className="grid gap-2">
              <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Price per site</p>
              {(() => {
                // per site: the offer's own charge plus everything included
                const inc = st.components.reduce((n, c) => n + Number(c.monthly ?? 0), 0), incOt = st.components.reduce((n, c) => n + Number(c.oneTime ?? 0), 0);
                return (<>
                  <div className="flex items-baseline justify-between"><span className="text-sm text-gray-600">Monthly</span><span className="text-xl font-bold tabular-nums">{eur(Number(st.monthly) + inc)}</span></div>
                  {inc > 0 && <p className="-mt-1 text-[11px] text-gray-500">{eur(st.monthly)} for {st.offer} + {eur(inc)} for what is included</p>}
                  {incOt > 0 && <p className="text-[11px] text-gray-500">One-time includes {eur(incOt)} for what is included</p>}
                </>);
              })()}
              <p className="mt-1 text-[11px] font-semibold uppercase tracking-wide text-gray-400">{st.offer}: how its price is built</p>
              {trail(st.monthlyTrail)}
              <div className="mt-2 flex items-baseline justify-between"><span className="text-sm text-gray-600">One-time</span><span className="text-base font-semibold tabular-nums">{eur(Number(st.oneTime) + st.components.reduce((n, c) => n + Number(c.oneTime ?? 0), 0))}</span></div>
              {trail(st.oneTimeTrail)}
            </div>
            <div className="grid gap-1 border-t border-gray-200 pt-3">
              <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Sites</p>
              <SitesPicker quoteId={quoteId} choices={choices} value={sites} onChange={setSites} />
            </div>
            <div className="flex justify-end gap-2 border-t border-gray-200 pt-3">
              <button className={btn.neutral} onClick={discard} disabled={!!busy}>Discard</button>
              <button className={btn.brand} onClick={review} disabled={!!busy || !sites}>Review and apply</button>
            </div>
            {!sites && <p className="-mt-2 text-right text-[11px] text-gray-500">Choose the sites first.</p>}
          </div>
        </div>
      )}
    </section>
  );
}
