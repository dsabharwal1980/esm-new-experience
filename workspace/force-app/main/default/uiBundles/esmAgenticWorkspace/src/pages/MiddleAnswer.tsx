import { useEffect, useRef, useState } from 'react';
import { ArrowLeft, Bookmark, CheckCircle2, MessageSquareText, Sparkles } from 'lucide-react';
import type { Answer, Option } from '@/api/harness';
import HarnessCard from './HarnessCard';
import { Card, btn } from './ui';

/**
 * An answer in the middle of the screen, whatever it is: a card (a list, a table, a comparison), a written answer, or a question
 * with its choices. The Thread keeps the conversation; the answer itself is here.
 */
export default function MiddleAnswer({ answer, q, busy, catalogue, backLabel, onAnswer, onNext, onClose, renderCard, onSave, artifacts = [], bare }: {
  answer: Answer; q: string; busy?: boolean;
  /** asked without a quote (My day): said as the catalogue, with no quote named or linked */
  catalogue?: boolean;
  backLabel: string;
  onAnswer: (input: string, option: Option) => void;
  onNext?: (n: { label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> }) => void;
  onClose: () => void;
  /** the quote's own card renderer (Save to artifact, Apply this, ...) when there is one */
  renderCard?: (a: Answer) => React.ReactNode;
  /** keeps the answer in an artifact (a new one, or one you have), not tied to a quote; it is worked out again when opened */
  onSave?: (name: string, into?: string) => Promise<void>;
  artifacts?: { id: string; name: string }[];
  /** inside an opened artifact: no 'you asked' line */
  bare?: boolean;
}) {
  const frame = useRef<HTMLDivElement>(null);
  const [fresh, setFresh] = useState(true);
  const stamp = `${q}|${answer.result?.runId ?? ''}|${answer.result?.status ?? ''}|${answer.reply ?? ''}`.slice(0, 400);
  useEffect(() => {
    if (bare) return;
    setFresh(true);
    frame.current?.scrollIntoView({ behavior: 'smooth', block: 'start' });
    const t = setTimeout(() => setFresh(false), 2400);
    return () => clearTimeout(t);
  }, [stamp]);
  const canSave = !!onSave && answer.result?.status !== 'Question' && !(answer.result && ['Preparing', 'Failed'].includes(answer.result.status ?? ''));
  const save = canSave ? <SaveBar name={q} artifacts={artifacts} onSave={onSave!} /> : null;
  const head = bare ? <p className="text-xs font-semibold text-gray-600">{q}</p> : (
    <div className="flex min-w-0 items-center justify-between gap-2 text-xs">
      <span className="flex min-w-0 items-center gap-2">
        <span className="inline-flex shrink-0 items-center gap-1 rounded-full bg-brand px-2 py-0.5 font-semibold text-white"><Sparkles className="size-3" />New answer</span>
        <span className="min-w-0 truncate font-medium text-gray-800">"{q}"</span>
      </span>
      <button className="inline-flex shrink-0 items-center gap-1 font-medium text-brand hover:underline" onClick={onClose}><ArrowLeft className="size-3.5" />{backLabel}</button>
    </div>
  );
  /** the answer that just arrived: framed in the brand colour, scrolled into view, and pulsing for a moment so it is seen at once */
  const frameCls = bare ? 'grid min-w-0 grid-cols-[minmax(0,1fr)] gap-1'
    : `grid min-w-0 scroll-mt-4 grid-cols-[minmax(0,1fr)] gap-2 rounded-xl border-2 border-brand bg-blue-50/60 p-3 shadow-lg transition-shadow ${fresh ? 'animate-pulse ring-4 ring-brand/30' : ''}`;
  // a written answer (a question about your quotes, how to do something)
  if (!answer.result || !answer.card) {
    const text = (answer.reply ?? '').replace(/\*\*/g, '');
    return (
      <div ref={bare ? undefined : frame} className={frameCls}>
        {head}
        <Card icon={MessageSquareText} title="Answer">
          <p className="whitespace-pre-line break-words text-sm leading-relaxed text-gray-800">{text || 'No answer.'}</p>
        </Card>
        {save}
      </div>
    );
  }
  const shown: Answer = catalogue ? { ...answer, card: { ...answer.card, subtitle: 'From the catalogue', buttons: [] } } : answer;
  return (
    <div ref={bare ? undefined : frame} className={frameCls}>
      {head}
      {renderCard && !catalogue ? renderCard(shown) : <HarnessCard answer={shown} busy={busy} onAnswer={(input, o) => onAnswer(input, o)} onNext={onNext} />}
      {answer.result.status === 'Question' && <p className="text-xs text-gray-600">Choose above, or type the answer in the assistant.</p>}
      {(catalogue || !renderCard) && save}
    </div>
  );
}

/** Save to artifact: a name (the question by default), into a new artifact or one you already have. */
function SaveBar({ name: initial, artifacts, onSave }: { name: string; artifacts: { id: string; name: string }[]; onSave: (name: string, into?: string) => Promise<void> }) {
  const [open, setOpen] = useState(false);
  const [name, setName] = useState(initial);
  const [into, setInto] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState('');
  const [error, setError] = useState('');
  if (done) return <p className="flex items-center gap-1 text-xs text-green-700"><CheckCircle2 className="size-3.5" />{done}. Open it from Artifacts (left rail) at any time.</p>;
  if (!open) return <button className="inline-flex items-center gap-1 justify-self-start text-xs font-medium text-brand hover:underline" onClick={() => setOpen(true)}><Bookmark className="size-3.5" />Save to artifact</button>;
  return (
    <form className="grid gap-2 rounded border border-blue-200 bg-blue-50/50 p-3 text-xs" onSubmit={async (e) => {
      e.preventDefault(); setBusy(true); setError('');
      try { await onSave(name.trim() || initial, into || undefined); setDone(into ? `Added to ${artifacts.find((a) => a.id === into)?.name ?? 'the artifact'}` : `Saved as ${name.trim() || initial}`); }
      catch (err: any) { setError(String(err.message ?? err)); } finally { setBusy(false); }
    }}>
      {artifacts.length > 0 && (
        <label className="grid gap-1 text-gray-600">Save to
          <select value={into} onChange={(e) => setInto(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900">
            <option value="">A new artifact</option>
            {artifacts.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}
          </select>
        </label>
      )}
      {!into && <label className="grid gap-1 text-gray-600">Name<input value={name} onChange={(e) => setName(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900" /></label>}
      <p className="text-gray-600">Not tied to a quote: it is worked out again, with today's figures, each time you open it.</p>
      {error && <p className="text-red-700">{error}</p>}
      <span className="flex justify-end gap-2"><button type="button" className={btn.neutral + ' px-2 py-1 text-xs'} onClick={() => setOpen(false)}>Cancel</button><button type="submit" className={btn.brand + ' px-2 py-1 text-xs'} disabled={busy}>{into ? 'Add' : 'Save'}</button></span>
    </form>
  );
}
