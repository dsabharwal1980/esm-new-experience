import { useEffect, useRef, useState } from 'react';
import { CheckCircle2, Circle, FileText, Loader2, Paperclip, X } from 'lucide-react';
import HarnessCard from './HarnessCard';
import { Card, btn } from './ui';
import { readFile } from '@/api/readFile';
import type { Answer, Option, Plan } from '@/api/harness';
import { harness, WORKING } from '@/api/harness';

/**
 * A customer document as a plan of ordinary changes. Each step is prepared, previewed and applied by the person like any other change
 * (questions, money before and after, undo), one at a time. The plan and how far it got are kept on this device, per quote, so the
 * person can leave and come back. Starting a deal creates the quote; the plan then carries on inside that quote.
 */
export type SavedPlan = { plan: Plan; done: Record<number, string>; current?: number; tried?: Record<number, string> };
const KEY = (quoteId: string | null) => `esmPlan:${quoteId ?? 'new'}`;
export const loadPlan = (quoteId: string | null): SavedPlan | null => { try { return JSON.parse(sessionStorage.getItem(KEY(quoteId)) ?? 'null'); } catch { return null; } };
const savePlan = (quoteId: string | null, p: SavedPlan | null) => (p ? sessionStorage.setItem(KEY(quoteId), JSON.stringify(p)) : sessionStorage.removeItem(KEY(quoteId)));

/** Attach a file or paste the text: the harness reads it into a plan. */
export function PlanFromDocument({ quoteId, onPlan }: { quoteId: string | null; onPlan: (p: SavedPlan) => void }) {
  const [busy, setBusy] = useState(''); const [error, setError] = useState(''); const [text, setText] = useState(''); const [customer, setCustomer] = useState('');
  const input = useRef<HTMLInputElement>(null);
  const make = async (doc: { fileName?: string; text?: string; rows?: unknown[] }) => {
    setError(''); setBusy('Reading the document: sites, services and the customer…');
    try { const plan = await harness.plan(quoteId, { ...doc, customer: customer || undefined }); const p = { plan, done: {} }; savePlan(quoteId, p); onPlan(p); }
    catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(''); }
  };
  const pick = async (f?: File) => {
    if (!f) return;
    setError(''); setBusy(`Reading ${f.name}…`);
    try { const r = await readFile(f); await make(r.kind === 'rows' ? { fileName: f.name, rows: r.rows, text: r.title } : { fileName: f.name, text: r.text }); }
    catch (e: any) { setError(String(e.message ?? e)); setBusy(''); }
  };
  return (
    <div className="grid gap-3">
      <div onDragOver={(e) => e.preventDefault()} onDrop={(e) => { e.preventDefault(); pick(e.dataTransfer.files[0]); }}
        className="grid justify-items-center gap-2 rounded-xl border-2 border-dashed border-gray-300 bg-white p-6 text-center">
        <Paperclip className="size-6 text-brand" />
        <p className="font-semibold">Drop an RFP, tender, site list or email here</p>
        <p className="text-xs text-gray-500">PDF, Word, Excel or CSV. Spreadsheets and site tables in Word are read exactly; other text is read into sites and services. Nothing is created until you apply each step.</p>
        <input ref={input} type="file" accept=".pdf,.docx,.doc,.xlsx,.xls,.csv,.tsv,.ods" className="hidden" onChange={(e) => pick(e.target.files?.[0])} />
        <button className={btn.brand} disabled={!!busy} onClick={() => input.current?.click()}>Choose a file</button>
      </div>
      <details className="rounded-lg border border-gray-200 bg-white p-3">
        <summary className="cursor-pointer text-sm font-medium">Or paste the text of an email</summary>
        <textarea value={text} onChange={(e) => setText(e.target.value)} rows={6} className="mt-2 w-full rounded border border-gray-300 p-2" placeholder="Paste the customer's email or the RFP text" />
        <button className={btn.neutral} disabled={!!busy || text.trim().length < 40} onClick={() => make({ fileName: 'Pasted text', text })}>Read it</button>
      </details>
      {!quoteId && <label className="grid gap-1 text-xs text-gray-600">Customer (optional; found in the document when it names one)
        <input value={customer} onChange={(e) => setCustomer(e.target.value)} className="rounded border border-gray-300 px-2 py-1.5 text-sm text-gray-900" placeholder="As it is called in Salesforce" /></label>}
      {busy && <p className="flex items-center gap-2 text-gray-600"><Loader2 className="size-4 animate-spin" />{busy}</p>}
      {error && <p className="rounded border border-red-200 bg-red-50 p-2 text-red-800">{error}</p>}
    </div>
  );
}

/** The plan, step by step: prepare the next step, answer its questions, apply it; then the next. */
export function PlanSteps({ quoteId, saved, onQuoteCreated, onChanged, onClose, onShowing, seen, onChangeStep, onOpenInCart, onRemaining, waitingCaps }: { quoteId: string | null; saved: SavedPlan; onQuoteCreated?: (quoteId: string, p: SavedPlan) => void; onChanged?: () => void; onClose: () => void; /** the change this plan shows itself (so the quote does not show it twice) */ onShowing?: (runId: string | undefined) => void; /** changes whenever the quote is read again */ seen?: unknown;
  /** the step's prepared change, changed in its form or in the working cart: it leaves the plan and waits under Changes on the quote */
  onChangeStep?: (a: Answer) => void; onOpenInCart?: (a: Answer) => void; /** how many steps are still to do */ onRemaining?: (n: number) => void; /** the kinds of change still waiting on the quote */ waitingCaps?: string[] }) {
  // a step left half-way (page reloaded) is offered again; its earlier run stays in the activity
  // the latest state of the plan (it is kept per quote): coming back from the working cart it carries on where it was
  const [state, setState] = useState<SavedPlan>(() => ({ ...(loadPlan(quoteId) ?? saved), current: undefined }));
  const [answer, setAnswer] = useState<Answer | null>(null);
  const [busy, setBusy] = useState(false); const [error, setError] = useState('');
  // a step on the quote with other settings than the document asked for: said on the step
  const [diff, setDiff] = useState<Record<number, string>>({});
  useEffect(() => { onShowing?.(answer?.result?.runId); }, [answer?.result?.runId]);
  useEffect(() => () => onShowing?.(undefined), []);
  const steps = state.plan.steps;
  const next = steps.findIndex((_, i) => !state.done[i]);
  useEffect(() => { onRemaining?.(steps.filter((_, i) => !state.done[i]).length); }, [state.done]);
  const keep = (s: SavedPlan) => { setState(s); savePlan(quoteId, s); };

  // follow ESM's background work for the step in progress
  useEffect(() => {
    if (!answer?.result?.runId || !WORKING.has(answer.result?.status ?? '')) {
      if (answer?.result?.status === 'Verified' && state.current != null && state.done[state.current] == null) finished(answer);
      return;
    }
    const t = setTimeout(() => harness.run(answer.result?.runId!).then(setAnswer).catch(() => undefined), 3000);
    return () => clearTimeout(t);
  }, [answer]);

  // where every step stands, from the quote's own change record: a step applied anywhere (here, under Changes, after a reload,
  // in another session) is done; one waiting is shown here; one discarded is offered again
  useEffect(() => {
    if (!quoteId || answer || busy) return;
    harness.planStatus(quoteId, steps.map((st) => ({ capability: st.capability, inputs: st.inputs }))).then(async (found) => {
      const done = { ...state.done }; let changed = false; const differs: Record<number, string> = {}; let waitingAt: number | null = null; let waitingRun: string | null = null;
      found.forEach((f, i) => {
        if (!f) return;
        if ((f.status === 'Verified' || f.status === 'Mismatch') && done[i] !== f.runId) { done[i] = f.runId; changed = true; }
        else if ((f.status === 'Present' || f.status === 'No change') && !done[i]) { done[i] = 'present'; changed = true; }   // already on the quote, however it got there
        if (f.status === 'Present' && f.detail) differs[i] = f.detail;
        else if (!done[i] && waitingAt === null && ['Previewed', 'Question', 'Preparing', 'Applying'].includes(f.status)) { waitingAt = i; waitingRun = f.runId; }
      });
      setDiff(differs);
      if (changed) { keep({ ...state, done, current: undefined }); onChanged?.(); }
      const nextOpen = steps.findIndex((_, i) => !done[i]);
      if (waitingRun && waitingAt === nextOpen) { const a = await harness.run(waitingRun); setState((x) => ({ ...x, done, current: nextOpen })); setAnswer(a); }
    }).catch(() => undefined);
  }, [quoteId, seen]);

  // a step whose change turns out to be there already (nothing to do): done, and said so
  useEffect(() => {
    if (answer?.result?.status === 'No change' && state.current != null && !state.done[state.current]) { keep({ ...state, done: { ...state.done, [state.current]: 'present' }, current: undefined }); setAnswer(null); onChanged?.(); }
  }, [answer]);
  const finished = (a: Answer) => {
    const i = state.current!;
    const s = { ...state, done: { ...state.done, [i]: a.result.runId! }, current: undefined };
    if (steps[i].capability === 'Start_Deal' && a.result.quoteId) { savePlan(quoteId, null); savePlan(a.result.quoteId, s); onQuoteCreated?.(a.result.quoteId, s); return; }
    keep(s); setAnswer(null); onChanged?.();
  };
  const go = async (fn: () => Promise<Answer>) => { setBusy(true); setError(''); try { setAnswer(await fn()); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); } };
  // a step prepared again replaces its earlier attempt, so an unanswered question from it no longer waits on My day
  const prepare = (i: number) => {
    keep({ ...state, current: i });
    go(async () => { const a = await harness.prepare(quoteId ?? '', steps[i].capability, steps[i].inputs, undefined, undefined, state.tried?.[i]); remember(i, a); return a; });
  };
  const remember = (i: number, a: Answer) => { if (a.result.runId) keep({ ...state, current: i, tried: { ...(state.tried ?? {}), [i]: a.result.runId } }); };
  const reply = (input: string, o: Option, keepAnswer: boolean) => {
    const q = answer!.result.questions?.[0];
    const rem = keepAnswer && q?.learn ? [{ kind: q.learn.kind, phrase: q.learn.phrase, context: q.learn.context, means: o.value, label: o.label }] : undefined;
    const i = state.current!;
    go(async () => { const a = await harness.prepare(quoteId ?? '', steps[i].capability, (answer!.result.inputs as Record<string, unknown>) ?? steps[i].inputs, { [input]: o.value }, rem, answer!.result.runId); remember(i, a); return a; });
  };
  // changed outside the plan: the step is done here, and its change is finished under Changes on the quote
  const moved = () => { const i = state.current!; keep({ ...state, done: { ...state.done, [i]: 'moved' }, current: undefined }); setAnswer(null); };
  const skip = (i: number) => keep({ ...state, done: { ...state.done, [i]: 'skipped' }, current: undefined });

  return (
    <Card icon={FileText} title={`Plan from ${state.plan.fileName ?? 'the document'}`} subtitle={state.plan.lead}
      actions={<button className="text-gray-400 hover:text-gray-700" aria-label="Close the plan" title="Close the plan" onClick={() => { savePlan(quoteId, null); onClose(); }}><X className="size-4" /></button>}>
      <ol className="grid gap-1.5">
        {steps.map((s, i) => {
          const d = state.done[i]; const now = state.current === i;
          return (
            <li key={i} className={`flex items-start gap-3 rounded-lg border px-3 py-2 ${now ? 'border-brand bg-blue-50/40' : 'border-gray-200'}`}>
              {d ? <CheckCircle2 className={`mt-0.5 size-4 shrink-0 ${d === 'skipped' ? 'text-gray-400' : 'text-green-600'}`} /> : now && busy ? <Loader2 className="mt-0.5 size-4 shrink-0 animate-spin text-brand" /> : <Circle className="mt-0.5 size-4 shrink-0 text-gray-300" />}
              <span className="min-w-0 flex-1"><span className={`block font-medium ${d === 'skipped' ? 'text-gray-400 line-through' : ''}`}>{i + 1}. {s.label}</span>{d === 'present' ? <span className={`block text-xs ${diff[i] ? 'text-amber-800' : 'text-gray-500'}`}>{diff[i] ? `On the quote ${diff[i]}.` : 'Already on the quote.'}</span> : d === 'moved' && (waitingCaps ?? []).includes(s.capability) ? <span className="block text-xs text-gray-500">Being changed: finish it under Changes on the quote.</span> : s.why && <span className="block text-xs text-gray-500">{s.why}</span>}</span>
              {!d && i === next && !now && <span className="flex shrink-0 gap-1.5">{steps[i].capability !== 'Start_Deal' && <button className={btn.neutral} onClick={() => skip(i)}>Skip</button>}<button className={btn.brand} disabled={busy} onClick={() => prepare(i)}>Prepare</button></span>}
            </li>
          );
        })}
      </ol>
      {next === -1 && (steps.some((st, i) => state.done[i] === 'moved' && (waitingCaps ?? []).includes(st.capability))
        ? <p className="text-sm text-gray-700">Every step is prepared. Finish the step being changed under Changes on the quote.</p>
        : Object.keys(diff).length > 0
          ? <p className="text-sm text-amber-900">Every step is done, but {Object.keys(diff).length === 1 ? 'one is' : `${Object.keys(diff).length} are`} on the quote with other settings than the document asked for (see the step{Object.keys(diff).length === 1 ? '' : 's'} above).</p>
          : <p className="flex items-center gap-2 font-medium text-green-700"><CheckCircle2 className="size-4" />Every step is done: the sites and services from the document are on the quote.</p>)}
      {error && <p className="rounded border border-red-200 bg-red-50 p-2 text-red-800">{error}</p>}
      {answer && (
        <HarnessCard answer={answer} busy={busy} onAnswer={reply}
          onApply={() => answer.result?.runId && go(() => harness.apply(quoteId ?? answer.result.quoteId ?? '', answer.result?.runId!))}
          onDiscard={() => { answer.result?.runId && harness.discard(quoteId ?? '', answer.result?.runId!).catch(() => undefined); keep({ ...state, current: undefined }); setAnswer(null); setTimeout(() => onChanged?.(), 800); }}
          compact
          onPrepareAgain={answer.result?.stale && answer.result?.canPrepareAgain ? () => prepare(state.current!) : undefined}
          onChange={onChangeStep && answer.result?.canPrepareAgain && answer.result?.status === 'Previewed' ? () => { const a = answer; moved(); onChangeStep(a); } : undefined}
          onOpenInCart={onOpenInCart && answer.result?.capability === 'Add_Offer_To_Sites' && (answer.result?.summary as any)?.cartId ? () => { const a = answer; moved(); onOpenInCart(a); } : undefined} />
      )}
    </Card>
  );
}
