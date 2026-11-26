import { useEffect, useRef, useState } from 'react';
import { AlertTriangle, Loader2, X } from 'lucide-react';
import { api, type Context, type Product, type QuoteLineProduct } from './esmCart';
import WorkingCart from './WorkingCart';
import HarnessCard from '@/pages/HarnessCard';
import { harness, type Answer } from '@/api/harness';
import { registerDiscounts } from './Waterfall';
import { btn } from './ui';

/**
 * A line already on the quote, opened in the working cart as in ESM: its settings, quantity, adjustments and promotions can be changed,
 * with the price waterfall. Saving goes to one review (save, check, undo), like everything else in the workspace.
 */
export default function EditLine({ quoteId, lineId, offer, appliesTo, onClose, onChanged }: { quoteId: string; lineId: string; offer?: string; appliesTo?: string; onClose: () => void; onChanged: () => void }) {
  const [ctx, setCtx] = useState<Context | null>(null);
  const [products, setProducts] = useState<Product[]>([]);
  const [edit, setEdit] = useState<QuoteLineProduct | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [review, setReview] = useState<Answer | null>(null);
  const [busy, setBusy] = useState('');
  const leaveRef = useRef<(() => Promise<boolean>) | null>(null);
  useEffect(() => {
    Promise.all([api.context(quoteId), api.catalog(quoteId), api.quoteLines(quoteId)]).then(([c, p, q]) => {
      registerDiscounts((c.quoteAdjustments ?? []).filter((a) => a.kind === 'discount'));
      setCtx(c); setProducts(p.products);
      // the line opened: one site, or a group's sites
      // ESM lists identical lines together (one line id per group): find the line itself, or the group that has its site
      const site = (appliesTo ?? '').toLowerCase();
      for (const qp of q.products) {
        const v = qp.variants.find((x) => x.lineId === lineId)
          ?? (offer && qp.name === offer ? qp.variants.find((x) => [x.member, x.site].some((m) => (m ?? '').toLowerCase() === site)) ?? qp.variants.find((x) => !x.groupId && (x.count ?? 1) > 1) : undefined);
        if (v) { const n = v.groupId ? (v.count ?? 1) : 1; setEdit({ ...qp, lines: n, variants: [{ ...v, lineId, count: n, member: appliesTo ?? v.member, site: appliesTo ?? v.site }] }); return; }
      }
      setError('That line is no longer on the quote.');
    }).catch((e) => setError(String(e.message ?? e)));
  }, [quoteId, lineId]);
  const WAIT = ['Preparing', 'Queued', 'Applying', 'Undoing'];
  const step = async (label: string, fn: () => Promise<Answer>) => {
    setBusy(label); setError(null);
    try { let a = await fn(); setReview(a); for (let i = 0; i < 100 && a.result?.runId && WAIT.includes(a.result.status ?? ''); i++) { await new Promise((r) => setTimeout(r, 3000)); a = await harness.run(a.result.runId); setReview(a); } return a; }
    catch (e: any) { setError(String(e.message ?? e)); return null; } finally { setBusy(''); }
  };
  const status = review?.result?.status ?? '';
  // once applied, back to the quote: the change is under Changes there, with Undo (the edited cart is gone)
  useEffect(() => { if (status === 'Verified' || status === 'Mismatch') onClose(); }, [status]);
  const close = async () => {
    if (status === 'Previewed' && review?.result?.runId) await harness.discard(quoteId, review.result.runId).catch(() => undefined);
    else if (!review && leaveRef.current && !(await leaveRef.current())) return;
    onClose();
  };
  return (
    <section className="grid gap-4 text-sm">
      <div className="flex items-center justify-between gap-3">
        <div><h2 className="text-lg font-bold">Edit in working cart</h2><p className="text-gray-600">Change the settings, quantity, adjustments or promotions; ESM prices every change. Nothing changes on the quote until you save and apply it.</p></div>
        <button onClick={close} aria-label="Close" title="Back to the quote" className="rounded p-1.5 text-gray-500 hover:bg-gray-100"><X className="size-5" /></button>
      </div>
      {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-3 text-red-800"><AlertTriangle className="mt-0.5 size-4" /> {error}</div>}
      {!ctx || !edit ? (!error && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Opening the line in a working cart…</p>) : (
        <WorkingCart ctx={ctx} scope={{}} products={products} configs={[]} edit={edit} onBack={() => onClose()} registerLeave={(fn) => { leaveRef.current = fn; }}
          onReviewEdit={(r) => step('ESM is preparing the change…', () => harness.prepare(quoteId, 'Save_Edited_Lines', { cart: r }))} />
      )}
      {busy && <p className="flex items-center gap-2 text-gray-600"><Loader2 className="size-4 animate-spin" />{busy}</p>}
      {review && <HarnessCard answer={review} busy={!!busy}
        onApply={async () => { const a = await step('Saving through ESM…', () => harness.apply(quoteId, review.result!.runId!)); if (a?.result?.status === 'Verified' || a?.result?.status === 'Mismatch') { leaveRef.current = null; onChanged(); } }}
        onDiscard={async () => { await step('Discarding…', () => harness.discard(quoteId, review.result!.runId!)); onClose(); }}
        onUndo={async () => { await step('Undoing through ESM…', () => harness.undo(quoteId, review.result!.runId!)); onChanged(); }} />}
      {(status === 'Verified' || status === 'Mismatch' || status === 'Undone') && <button className={btn.brand + ' justify-self-start'} onClick={onClose}>Back to the quote</button>}
    </section>
  );
}
