import { ArrowLeft, MessageSquareText } from 'lucide-react';
import type { Answer, Option } from '@/api/harness';
import HarnessCard from './HarnessCard';
import { Card } from './ui';

/**
 * An answer in the middle of the screen, whatever it is: a card (a list, a table, a comparison), a written answer, or a question
 * with its choices. The Thread keeps the conversation; the answer itself is here.
 */
export default function MiddleAnswer({ answer, q, busy, catalogue, backLabel, onAnswer, onNext, onClose, renderCard }: {
  answer: Answer; q: string; busy?: boolean;
  /** asked without a quote (My day): said as the catalogue, with no quote named or linked */
  catalogue?: boolean;
  backLabel: string;
  onAnswer: (input: string, option: Option) => void;
  onNext?: (n: { label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> }) => void;
  onClose: () => void;
  /** the quote's own card renderer (Save to artifact, Apply this, ...) when there is one */
  renderCard?: (a: Answer) => React.ReactNode;
}) {
  const head = (
    <div className="flex min-w-0 items-center justify-between gap-2 text-xs text-gray-500">
      <span className="min-w-0 truncate">You asked: "{q}"</span>
      <button className="inline-flex shrink-0 items-center gap-1 font-medium text-brand hover:underline" onClick={onClose}><ArrowLeft className="size-3.5" />{backLabel}</button>
    </div>
  );
  // a written answer (a question about your quotes, how to do something)
  if (!answer.result || !answer.card) {
    const text = (answer.reply ?? '').replace(/\*\*/g, '');
    return (
      <div className="grid min-w-0 grid-cols-[minmax(0,1fr)] gap-1">
        {head}
        <Card icon={MessageSquareText} title="Answer">
          <p className="whitespace-pre-line break-words text-sm leading-relaxed text-gray-800">{text || 'No answer.'}</p>
        </Card>
      </div>
    );
  }
  const shown: Answer = catalogue ? { ...answer, card: { ...answer.card, subtitle: 'From the catalogue', buttons: [] } } : answer;
  return (
    <div className="grid min-w-0 grid-cols-[minmax(0,1fr)] gap-1">
      {head}
      {renderCard && !catalogue ? renderCard(shown) : <HarnessCard answer={shown} busy={busy} onAnswer={(input, o) => onAnswer(input, o)} onNext={onNext} />}
      {answer.result.status === 'Question' && <p className="text-xs text-gray-600">Choose above, or type the answer in the assistant.</p>}
    </div>
  );
}
