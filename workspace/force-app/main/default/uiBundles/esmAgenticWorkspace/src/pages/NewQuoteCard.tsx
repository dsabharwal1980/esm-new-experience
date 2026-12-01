import { useEffect, useRef, useState } from 'react';
import { FilePlus2, Loader2, X } from 'lucide-react';
import HarnessCard from './HarnessCard';
import { Card, btn } from './ui';
import type { Answer, Option } from '@/api/harness';
import { harness, WORKING } from '@/api/harness';

/** Words that ask for a new quote (or deal) rather than about an existing one. */
export const isNewQuoteRequest = (q: string) =>
  /\b(new|create|start|open|make|build|quick)\b[^.?!]{0,40}\b(quote|deal)\b/i.test(q) && !/\b(add|remove|discount|offer to|sites? to)\b/i.test(q);

/** Words that bring a customer document into it (an RFP, tender, site list, spreadsheet, PDF, Word file or email). */
export const isDocumentRequest = (q: string) =>
  /\b(rfps?|tenders?|excel|spreadsheets?|xlsx?|csv|pdfs?|word (?:file|document|doc)s?|docx?|site ?lists?|site schedules?|documents?|files?|attachments?|e-?mails?|sheets?)\b/i.test(q);

/** What the assistant says when a document is mentioned: where on the screen to give it the file, and what then happens. */
export const DOCUMENT_GUIDE_NEW = 'A file cannot come through the chat box. To build the quote from the customer\'s RFP, Excel or CSV site list, Word tender or PDF: in the middle, under New quote from a customer document, click Choose a file (or paste the email text). The workspace reads it into a plan: the customer, the sites by group and the services asked for. Then Prepare and Apply each step; nothing is created until you apply.';
export const DOCUMENT_GUIDE_ADD = 'A file cannot come through the chat box. To add sites and services to this quote from the customer\'s RFP, Excel or CSV site list, Word tender or PDF: in the middle, under Add from a customer document, click Choose a file (or paste the email text). It is read into steps for this quote; Prepare and Apply each one.';

/** A typed reply while the card waits on a question: what was typed, and a counter so the same words can be sent twice. */
export type Typed = { text: string; n: number };

/**
 * A new quote asked for in the assistant, in the middle of the screen: the question with its choices (or a typed answer, also from
 * the assistant's box), then what ESM will create, Apply or Discard. The quote that happens to be open is not involved. Once applied,
 * the new quote opens.
 */
export default function NewQuoteCard({ contextQuoteId, request, typed, onCreated, onClose, onLine }: {
  contextQuoteId: string; request: string; typed?: Typed; onCreated: (quoteId: string) => void; onClose: () => void;
  /** one line for the assistant's thread on each step (asked, prepared, created, not done) */
  onLine?: (line: string) => void;
}) {
  const [answer, setAnswer] = useState<Answer | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const started = useRef(false);

  const follow = async (a: Answer): Promise<Answer> => {
    // ESM builds the preview, and creates the quote, in the background: follow it until it is done
    for (let i = 0; i < 40 && a.result?.runId && WORKING.has(a.result.status ?? ''); i++) { await new Promise((r) => setTimeout(r, 3000)); a = await harness.run(a.result.runId); }
    return a;
  };
  const step = async (fn: () => Promise<Answer>) => {
    setBusy(true); setError('');
    try {
      const a = await follow(await fn());
      setAnswer(a);
      const st = a.result?.status ?? '';
      // the quote ESM created (the run itself stays on the quote that was open when it was asked)
      const created = ((a.result as any)?.result?.quoteId as string | undefined) ?? (a.result?.quoteId && a.result.quoteId !== contextQuoteId ? a.result.quoteId : undefined);
      if ((st === 'Verified' || st === 'Mismatch') && created) {
        // a quick quote (SOHO): the offer named is priced straight onto the new quote, waiting for Save to quote in the Simple view
        const ins = (a.result?.inputs ?? {}) as Record<string, unknown>;
        if (ins.offer) {
          onLine?.(`${a.card?.title ?? 'The new quote'} is created. Pricing ${String(ins.offer)} on it…`);
          try { await harness.prepare(created, 'Quick_Add_Offer', ins.settings ? { offer: ins.offer, settings: ins.settings } : { offer: ins.offer }); } catch { /* shown on the quote */ }
          onLine?.(`Opening it in the Simple view: check ${String(ins.offer)} and Save to quote.`);
        } else onLine?.(`${a.card?.title ?? 'The new quote'} is created. Opening it.`);
        onCreated(created);
      }
      else if (st === 'Question') onLine?.(a.result?.questions?.[0]?.prompt ?? 'One question first.');
      else if (st === 'Previewed') onLine?.(`${a.card?.title ?? 'The new quote'} is ready: review it in the middle and Apply.`);
      else if (st === 'Discarded') { onLine?.('Discarded: no quote was created.'); onClose(); }
      else if (!a.result && a.reply) onLine?.(a.reply);
      else if (st && !['Previewed', 'Question'].includes(st)) onLine?.(`Not done: ${a.result?.message ?? st}`);
    } catch (e: any) { const m = String(e.message ?? e); setError(m); onLine?.('Not done: ' + m); } finally { setBusy(false); }
  };
  useEffect(() => { if (started.current) return; started.current = true; step(() => harness.ask(contextQuoteId, request)); }, []);

  const runId = answer?.result?.runId;
  const reply = (input: string, o: Option, remember = false) => {
    const a = answer; if (!a?.result?.capability) return;
    const q = a.result.questions?.[0];
    const rem = remember && q?.learn ? [{ kind: q.learn.kind, phrase: q.learn.phrase, context: q.learn.context, means: o.value, label: o.label }] : undefined;
    step(() => harness.prepare(contextQuoteId, a.result!.capability!, (a.result!.inputs ?? {}) as Record<string, unknown>, { [input]: o.value }, rem, runId));
  };
  // a reply typed in the assistant's box answers the open question
  useEffect(() => {
    if (!typed?.text || !answer || answer.result?.status !== 'Question') return;
    const q = answer.result.questions?.[0]; if (!q) return;
    const t = typed.text.trim();
    const hit = (q.options ?? []).find((o) => o.value !== null && (o.label.toLowerCase() === t.toLowerCase() || String(o.value).toLowerCase() === t.toLowerCase()));
    reply(q.typed?.input ?? q.input, hit ?? ({ label: t, value: t } as Option));
  }, [typed?.n]);

  return (
    <Card icon={FilePlus2} title="New quote" subtitle={`From the assistant: "${request}"`}
      actions={<button className="inline-flex items-center gap-1 text-xs text-gray-500 hover:underline" onClick={() => { if (runId && answer?.result?.status !== 'Verified') harness.discard(contextQuoteId, runId).catch(() => undefined); onClose(); }}><X className="size-3.5" />Close</button>}>
      {busy && !answer && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Working on it…</p>}
      {error && <p className="rounded border border-red-200 bg-red-50 p-2 text-red-800">{error}</p>}
      {answer && !answer.result && answer.reply && (
        <div className="grid gap-2"><p>{answer.reply}</p><button className={btn.neutral} onClick={onClose}>Close</button></div>
      )}
      {answer?.result && (
        <>
          {answer.result.status === 'Question' && <p className="text-xs text-gray-600">Choose an answer here, or type it in the assistant.</p>}
          <HarnessCard answer={answer.card ? { ...answer, card: { ...answer.card, subtitle: 'A new quote; the quote that was open does not change' } } : answer} busy={busy}
            onAnswer={(input, o, remember) => reply(input, o, remember)}
            onApply={() => runId && step(() => harness.apply(contextQuoteId, runId))}
            onDiscard={() => runId && step(() => harness.discard(contextQuoteId, runId))} />
          {busy && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />{answer.result.status === 'Previewed' ? 'ESM is creating the quote…' : 'Working on it…'}</p>}
        </>
      )}
    </Card>
  );
}
