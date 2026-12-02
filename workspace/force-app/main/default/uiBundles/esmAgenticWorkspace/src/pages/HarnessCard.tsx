import { useState } from 'react';
import { AlertTriangle, Bookmark, CheckCircle2, ChevronDown, ChevronRight, ExternalLink, Info, Loader2, Pencil, Search, type LucideIcon } from 'lucide-react';
import type { Answer, Option } from '@/api/harness';
import { WORKING } from '@/api/harness';
import { Card, btn } from './ui';

/** Answers about the catalogue, not this quote: always kept without a quote */
const GENERAL = new Set(['Price_Offer', 'Compare_Offers', 'Compare_Templates', 'Find_Offers', 'Find_Promotions', 'Find_Templates', 'What_If_Catalogue']);
import AnswerTable, { isAnswerData } from './AnswerTable';

/**
 * One harness result, in the same Lightning style as ESM New Experience: a card with an icon tile, the answer first, the money before
 * and after, at most three items, a question as choices, one main button, and the reasons only when asked ("Why?").
 */
type Props = {
  /** in the assistant's thread: the answer only (the quote it is about is already open) */
  compact?: boolean;
  /** the name offered when saving it as a view (the question that was asked) */
  saveAs?: string;
  answer: Answer;
  busy?: boolean;
  onAnswer?: (input: string, option: Option, remember: boolean) => void;
  onApply?: () => void;
  onDiscard?: () => void;
  onUndo?: () => void;
  /** On the discounts card: open the Discounts panel for the quote (add, remove, approvals). */
  onManageDiscounts?: () => void;
  /** On the offers card: open a line in the working cart. */
  onEditLine?: (lineId: string, row: { offer?: string; appliesTo?: string }) => void;
  /** saves the answer: into a new artifact (name, for all quotes), or added to one the person already has (into) */
  onSave?: (name: string, allQuotes: boolean, into?: string) => Promise<void> | void;
  /** the person's artifacts on this quote, to add the answer to */
  artifacts?: { id: string; name: string; widgets?: number }[];
  /** A row of a catalogue list that can be used on this quote (for example a cart template): prepares that change. */
  onUseRow?: (capability: string, inputs: Record<string, unknown>, label: string) => void;
  /** A prepared change: prepare it again from its record (when it is out of date) */
  onPrepareAgain?: () => void;
  /** A prepared change: change what was asked for (the same form, filled in) and prepare it again */
  onChange?: () => void;
  /** A prepared change that added an offer: open its working cart to change anything there */
  onOpenInCart?: () => void;
  /** A worked-out answer's next step (Add to this quote, Apply this): asked in the assistant, or prepared as a change */
  onNext?: (n: { label: string; ask?: string; capability?: string; inputs?: Record<string, unknown> }) => void;
};

// catalogue lists whose rows can be applied to the open quote, and the change each row prepares
const ROW_ACTION: Record<string, { capability: string; input: string; label: string }> = {
  Find_Templates: { capability: 'Apply_Template', input: 'template', label: 'Apply to this quote' },
};

const pill: Record<string, string> = {
  success: 'bg-green-100 text-green-800',
  warning: 'bg-amber-100 text-amber-900',
  error: 'bg-red-100 text-red-800',
  info: 'bg-blue-50 text-brand',
};
const box: Record<string, { cls: string; icon: LucideIcon }> = {
  success: { cls: 'border-green-200 bg-green-50 text-green-900', icon: CheckCircle2 },
  warning: { cls: 'border-amber-200 bg-amber-50 text-amber-900', icon: AlertTriangle },
  error: { cls: 'border-red-200 bg-red-50 text-red-800', icon: AlertTriangle },
  info: { cls: 'border-blue-200 bg-blue-50 text-blue-900', icon: Info },
};

export default function HarnessCard({ answer, busy, onAnswer, onApply, onDiscard, onUndo, onSave, onUseRow, onManageDiscounts, onEditLine, onPrepareAgain, onChange, onOpenInCart, onNext, compact, saveAs, artifacts }: Props) {
  const card = answer.card; const result = answer.result ?? ({} as Answer["result"]);
  const [why, setWhy] = useState(false);
  const [remember, setRemember] = useState(true);
  const [saving, setSaving] = useState(false);
  const [saveName, setSaveName] = useState(saveAs?.trim() || card.title);
  const [saveAll, setSaveAll] = useState(false);
  const [into, setInto] = useState('');   // '' = a new artifact
  const [savedTo, setSavedTo] = useState('');
  const [saved, setSaved] = useState(false);
  const [typed, setTyped] = useState('');
  const canSave = !!onSave && answer.kind === 'read' && !!result.capability && result.status !== 'Question';
  const status = result.status ?? '';
  const question = status === 'Question' ? result.questions?.[0] : undefined;
  const working = WORKING.has(status);
  // a link to the quote the person is already on is left out
  const here = typeof window !== 'undefined' ? new URLSearchParams(window.location.search).get('quoteId') : null;
  const link = compact ? undefined : card.buttons?.find((b) => b.isLink && !(here && (b.url ?? '').includes(here)));
  const isChange = answer.kind === 'change' || (answer.kind !== 'read' && !!result.runId);
  const worked = !['Preparing', 'Question', 'Failed'].includes(status) && isAnswerData(result.data) ? result.data : null;
  const rowAction = answer.kind === 'read' && result.capability ? ROW_ACTION[result.capability] : undefined;
  const callout = box[card.calloutVariant ?? 'info'] ?? box.info;

  const actions = (
    <span className="flex items-center gap-2">
      {onManageDiscounts && result.capability === 'Quote_Discounts' && <button className={btn.brand + ' px-2 py-1 text-xs'} onClick={onManageDiscounts}>Manage discounts</button>}
      {canSave && (saved
        ? <span className="inline-flex items-center gap-1 text-xs text-green-700"><CheckCircle2 className="size-3.5" />{savedTo || 'Saved'}</span>
        : <button className="inline-flex items-center gap-1 rounded border border-gray-300 bg-white px-2 py-1 text-xs font-medium text-brand hover:bg-gray-50" onClick={() => setSaving(!saving)} title="Keep this answer in an artifact (a new one, or one you have): it reads the live quote each time"><Bookmark className="size-3.5" />Save to artifact</button>)}
      {answer.understood && !compact && <span className="hidden text-xs text-gray-500 sm:inline">{answer.understood.label}</span>}
      {card.hasBadge && status === 'Previewed' && result.stale ? <span className="inline-flex items-center gap-1 rounded-full bg-amber-100 px-2 py-0.5 text-[11px] font-semibold text-amber-900">Out of date</span> : card.hasBadge && (
        <span className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[11px] font-semibold ${pill[card.badgeVariant ?? 'info'] ?? pill.info}`}>
          {working && <Loader2 className="size-3 animate-spin" />}{card.badgeLabel}
        </span>
      )}
    </span>
  );

  return (
    <Card icon={isChange ? Pencil : Search} title={card.title} subtitle={!compact && card.subtitle?.trim() ? card.subtitle : undefined} actions={actions}>
      {saving && canSave && (
        <form className="grid gap-2 rounded border border-blue-200 bg-blue-50/50 p-3" onSubmit={async (e) => {
          e.preventDefault();
          const target = (artifacts ?? []).find((a) => a.id === into);
          await onSave!(saveName, saveAll, into || undefined);
          setSaving(false); setSaved(true); setSavedTo(target ? `Added to ${target.name}` : `Saved as ${saveName.trim()}`);
        }}>
          {(artifacts ?? []).length > 0 && (
            <label className="grid gap-1 text-xs text-gray-600">Save to
              <select value={into} onChange={(e) => setInto(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900">
                <option value="">A new artifact</option>
                {(artifacts ?? []).map((a) => <option key={a.id} value={a.id}>{a.name}{a.widgets ? ` (${a.widgets} widget${a.widgets === 1 ? '' : 's'})` : ''}</option>)}
              </select>
            </label>
          )}
          {!into && <label className="grid gap-1 text-xs text-gray-600">Name<input value={saveName} onChange={(e) => setSaveName(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900" /></label>}
          <div className="flex flex-wrap items-center gap-4 text-xs text-gray-700">
            {!into && (GENERAL.has(answer.result?.capability ?? '')
              ? <span className="text-gray-600">Not tied to a quote: it is worked out again, with today's figures, each time you open it.</span>
              : <label className="flex items-start gap-1.5" title="Unticked, it stays with this quote"><input type="checkbox" className="mt-0.5" checked={saveAll} onChange={(e) => setSaveAll(e.target.checked)} /><span>For all my quotes <span className="text-gray-500">(it opens on whichever quote you are on; unticked, it stays with this quote)</span></span></label>)}
            <span className="ml-auto flex gap-2"><button type="button" className={btn.neutral} onClick={() => setSaving(false)}>Cancel</button><button type="submit" className={btn.brand} disabled={!into && !saveName.trim()}>{into ? 'Add' : 'Save'}</button></span>
          </div>
        </form>
      )}

      {card.hasComparison && (
        <dl className="flex flex-wrap items-end gap-x-8 gap-y-2 rounded-lg bg-gray-50/70 px-3 py-2.5">
          <div className="grid gap-0.5"><dt className="text-xs text-gray-500">Now</dt><dd className="font-bold tabular-nums">{card.nowRecurring}</dd><dd className="text-[11px] text-gray-500">{card.nowOneTime}</dd></div>
          <div className="grid gap-0.5"><dt className="text-xs text-gray-500">After</dt><dd className="font-bold tabular-nums">{card.afterRecurring}</dd><dd className="text-[11px] text-gray-500">{card.afterOneTime}</dd></div>
          {card.hasDelta && <span className={`ml-auto rounded-full px-2 py-0.5 text-[11px] font-semibold ${pill[card.deltaVariant ?? 'info']}`}>{card.deltaLabel}</span>}
        </dl>
      )}

      {card.hasStats && !(compact && card.hasItems && (card.stats ?? []).length === 1) && (
        <dl className="flex flex-wrap gap-x-8 gap-y-2">
          {card.stats!.map((s) => (
            <div key={s.label} className="grid gap-0.5"><dt className="text-xs text-gray-500">{s.label}</dt><dd className="font-bold tabular-nums">{s.value}</dd>{s.detail?.trim() && <dd className="text-[11px] text-gray-500">{s.detail}</dd>}</div>
          ))}
        </dl>
      )}

      {worked && <AnswerTable data={worked} compact={compact} busy={busy} onNext={onNext} />}

      {card.hasCallout && (
        <div className={`flex items-start gap-2 rounded border p-3 ${callout.cls}`}>
          <callout.icon className="mt-0.5 size-4 shrink-0" />
          <div><p className="font-semibold">{card.calloutTitle}</p><p>{card.calloutText}</p></div>
        </div>
      )}

      {question && result.stale && <p className="text-sm text-amber-900">{result.stale}</p>}
      {question && onAnswer && !result.stale && (
        <div className="grid gap-2">
          {((question.options ?? []).filter((o) => o.value !== null).length === 0 || question.typed) && (
            <form className="flex gap-2" onSubmit={(e) => { e.preventDefault(); if (typed.trim()) onAnswer(question.typed?.input ?? question.input, { label: typed.trim(), value: typed.trim() } as Option, false); }}>
              <input value={typed} onChange={(e) => setTyped(e.target.value)} placeholder={question.typed?.placeholder ?? 'Type your answer'} className="min-w-0 flex-1 rounded border border-gray-300 bg-white px-2 py-1.5" />
              <button type="submit" className={btn.brand} disabled={busy || !typed.trim()}>Answer</button>
            </form>
          )}
          <div className="flex flex-wrap gap-2">
            {(question.options ?? []).filter((o) => o.value !== null).map((o) => (
              <button key={String(o.value)} className={o.value === question.suggested ? btn.brand : btn.neutral} disabled={busy} onClick={() => onAnswer(question.input, o, remember && !!question.learn)}>
                {o.label}{o.detail ? <span className="opacity-75">({o.detail})</span> : null}
              </button>
            ))}
          </div>
          {question.learn && (
            <label className="flex items-center gap-2 text-xs text-gray-600">
              <input type="checkbox" checked={remember} onChange={(e) => setRemember(e.target.checked)} /> Remember what "{question.learn.phrase}" means next time
            </label>
          )}
        </div>
      )}

      {card.hasItems && (
        <div className="grid gap-1">
          {card.itemsTitle?.trim() && <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">{card.itemsTitle}</p>}
          <ul className="divide-y divide-gray-100 rounded-lg border border-gray-100">
            {card.items!.map((it, i) => (
              <li key={i} className="px-3 py-2">
                <div className="flex items-center justify-between gap-4">
                  <div className="min-w-0"><p className="font-medium break-words">{it.title}</p>{it.subtitle?.trim() && <p className="text-xs text-gray-500">{it.subtitle}</p>}</div>
                  <span className="flex shrink-0 items-center gap-3">
                    {it.value?.trim() && <span className="tabular-nums text-gray-700">{it.value}</span>}
                    {onEditLine && result.capability === 'Quote_Lines' && (() => { const row = ((result as any).data?.rows ?? [])[i]; const lid = row?.lineId; return lid ? <button className={btn.neutral} disabled={busy} onClick={() => onEditLine(lid, { offer: row.offer, appliesTo: row.appliesTo })}>Edit in working cart</button> : null; })()}
                    {rowAction && onUseRow && it.title?.trim() && <button className={btn.neutral} disabled={busy} onClick={() => onUseRow(rowAction.capability, { [rowAction.input]: it.title }, `${rowAction.label}: ${it.title}`)}>{rowAction.label}</button>}
                  </span>
                </div>
                {it.hasBar && <div className="mt-1.5 h-1 rounded-full bg-gray-100"><div className="h-1 rounded-full bg-brand/55" style={{ width: `${it.percent ?? 0}%` }} /></div>}
              </li>
            ))}
          </ul>
        </div>
      )}
      {card.hasNote && card.note?.trim() && <p className="text-xs text-gray-500">{card.note}</p>}

      {card.hasSections && (
        <div>
          <button className="inline-flex items-center gap-1 text-xs font-medium text-brand hover:underline" onClick={() => setWhy(!why)}>
            {why ? <ChevronDown className="size-3.5" /> : <ChevronRight className="size-3.5" />} Why?
          </button>
          {why && card.sections!.map((s) => (
            <div key={s.title} className="mt-2 rounded-lg bg-gray-50/70 p-3">
              <p className="text-xs font-semibold text-gray-700">{s.subtitle}</p>
              <ul className="mt-1 list-disc pl-5 text-xs text-gray-600">{s.body.split('\n').filter(Boolean).map((l, i) => <li key={i}>{l}</li>)}</ul>
            </div>
          ))}
        </div>
      )}

      {(status === 'Previewed' || status === 'Question' || status === 'Verified' || status === 'Mismatch' || link?.url) && (
        <footer className="flex flex-wrap items-center justify-end gap-2 border-t border-gray-100 pt-3">
          {link?.url && <a href={link.url} target="_blank" rel="noreferrer" className="mr-auto inline-flex items-center gap-1 text-xs text-brand hover:underline">Open quote <ExternalLink className="size-3.5" /></a>}
          {(status === 'Previewed' || status === 'Question') && onDiscard && <button className={btn.neutral} disabled={busy} onClick={onDiscard} title={status === 'Question' ? 'Not now: nothing is prepared or changed' : undefined}>Discard</button>}
          {/* out of date: it is prepared again from its record, never applied as it is */}
          {status === 'Previewed' && result.stale && result.canPrepareAgain && onPrepareAgain && <button className={btn.brand} disabled={busy} onClick={onPrepareAgain}>{busy && <Loader2 className="size-4 animate-spin" />}Prepare again</button>}
          {status === 'Previewed' && !result.stale && onOpenInCart && <button className={btn.neutral} disabled={busy} onClick={onOpenInCart} title="Open its working cart to change settings, components, quantity, prices or promotions">Open in working cart</button>}
          {/* Change works in both states: the same request with other values, prepared again on the quote as it is now */}
          {status === 'Previewed' && onChange && (!result.stale || result.canPrepareAgain) && <button className={btn.neutral} disabled={busy} onClick={onChange} title="Change what was asked for (for example a setting) and prepare it again">Change</button>}
          {status === 'Previewed' && !result.stale && onApply && <button className={btn.brand} disabled={busy} onClick={onApply}>{busy && <Loader2 className="size-4 animate-spin" />}Apply</button>}
          {(status === 'Verified' || status === 'Mismatch') && onUndo && (answer.result as any)?.canUndo !== false && ((answer.result as any)?.undoAfter
            ? <span className="text-xs text-gray-600">{(answer.result as any).undoAfter}</span>
            : <button className={btn.neutral} disabled={busy} onClick={onUndo}>Undo</button>)}
        </footer>
      )}
    </Card>
  );
}
