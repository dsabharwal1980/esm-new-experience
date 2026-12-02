import React, { useEffect, useRef, useState } from 'react';
import { ArrowUp, ChevronDown, ChevronRight, ShieldCheck, Sparkles } from 'lucide-react';
import type { Answer, RunRow } from '@/api/harness';

/**
 * The assistant, on the right as in the Revenue IDE: what it is doing, the quote's path to order, what it may do (from the harness's real
 * rules), the thread of questions with their answers, the activity record, and the one place to type. A change asked for here is prepared
 * and waits on the quote, under Changes waiting; an answer to a question is shown here in full.
 */
export type ThreadEntry = { q: string; a: string; at: number; runId?: string; answer?: Answer; /** a job's parts together (Get ready): one briefing */ group?: Answer[] };
export type PathStep = { label: string; state: 'done' | 'current' | 'todo'; detail: string };
export type Policy = { mode: string; agentMay: boolean; limits: string[]; always: string[]; authorityPercent?: number };

type Props = {
  status: string;
  path?: { steps: PathStep[]; left: number };
  policy?: Policy;
  thread: ThreadEntry[];
  activity: RunRow[];
  suggestions: string[];
  busy?: boolean;
  placeholder?: string;
  onAsk: (q: string) => void;
  onOpenRun?: (runId: string) => void;
  /** an answer shown in full in the thread (the same card the quote uses) */
  renderAnswer?: (a: Answer, question?: string) => React.ReactNode;
  /** keeps the answers of the thread together, as one artifact (each answer a widget, read live) */
  onSaveAll?: (answers: Answer[], name: string, allQuotes: boolean) => Promise<void>;
  /** opens answers in full, as cards on the canvas (where they can be saved as an artifact) */
  onOpenFull?: (answers: Answer[], name?: string) => void;
};

/** An answer in a few lines for the narrow panel: what it is, its key figures, the first items; in full on the canvas. */
function summaryOf(a: Answer): { title: string; lines: string[] } {
  const c = a.card; const lines: string[] = [];
  // a worked-out answer (price, what-if, compare): its facts, or ESM still working it out
  const d = a.result?.data as { title?: string; facts?: string[]; rows?: { option?: string; monthly?: number; differs?: boolean }[] } | undefined;
  if (a.result?.status === 'Preparing') return { title: c.title, lines: ['ESM is working it out…'] };
  if (!['Question', 'Failed'].includes(a.result?.status ?? '') && d && Array.isArray(d.rows) && Array.isArray(d.facts)) {
    const eur = (v?: number) => (typeof v === 'number' ? new Intl.NumberFormat('en-IE', { style: 'currency', currency: 'EUR' }).format(v) : '');
    const priced = d.rows.filter((r) => typeof r.monthly === 'number').slice(0, 4).map((r) => `${r.option}: ${eur(r.monthly)} a month`);
    const diffs = d.rows.filter((r) => r.differs === true).slice(0, 4).map((r) => { const x = r as Record<string, unknown>; return `${x.option}: ${[x.offer1, x.offer2, x.offer3].filter(Boolean).join(' vs ')}`; });
    return { title: d.title ?? c.title, lines: [...(priced.length ? priced : diffs), ...d.facts.slice(0, 2)] };
  }
  if (c.hasComparison) lines.push(`Now ${c.nowRecurring} → after ${c.afterRecurring}`);
  if (c.hasStats) lines.push((c.stats ?? []).slice(0, 3).map((x) => `${x.label} ${x.value}`).join(' · '));
  if (c.hasItems && (c.items ?? []).length) {
    const items = c.items ?? [];
    lines.push(...items.slice(0, 3).map((it) => `${it.title}${it.value?.trim() ? `: ${it.value}` : it.subtitle?.trim() ? ` (${it.subtitle})` : ''}`));
    if (items.length > 3) lines.push(`and ${items.length - 3} more`);
  }
  if (lines.length === 0 && c.hasNote && c.note) lines.push(c.note);
  if (lines.length === 0 && c.hasCallout && c.calloutText) lines.push(c.calloutText);
  return { title: c.title, lines: lines.filter(Boolean) };
}
/** A Get ready job as one briefing: each part in a few lines, and the whole of it in full or kept as one artifact. */
function Briefing({ title, parts, onOpen, onSave }: { title: string; parts: Answer[]; onOpen?: () => void; onSave?: (name: string) => Promise<void> }) {
  const [saved, setSaved] = useState('');
  return (
    <div className="grid gap-2 rounded-lg border border-gray-200 bg-white p-3 text-sm">
      <p className="font-semibold text-gray-900">{title}</p>
      {parts.map((a, i) => { const { title: t, lines } = summaryOf(a); return (
        <div key={i} className="grid gap-0.5 border-t border-gray-100 pt-1.5">
          <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">{t}</p>
          {lines.length ? lines.slice(0, 4).map((l, k) => <p key={k} className="break-words text-gray-700">{l}</p>) : <p className="text-gray-500">Nothing found.</p>}
        </div>
      ); })}
      <span className="flex flex-wrap gap-3 border-t border-gray-100 pt-1.5 text-xs">
        {onOpen && <button className="font-medium text-brand hover:underline" onClick={onOpen}>Open in full</button>}
        {onSave && (saved ? <span className="text-green-800">{saved}</span> : <button className="font-medium text-brand hover:underline" onClick={async () => { await onSave(title); setSaved(`Saved as "${title}" under Your artifacts`); }}>Save as one artifact</button>)}
      </span>
    </div>
  );
}

function AnswerSummary({ a, onOpen, save }: { a: Answer; onOpen: () => void; save?: () => React.ReactNode }) {
  const [saving, setSaving] = useState(false);
  const { title, lines } = summaryOf(a);
  if (saving && save) return <div className="grid gap-1">{save()}<button className="justify-self-end text-xs text-gray-500 hover:underline" onClick={() => setSaving(false)}>Back to the summary</button></div>;
  return (
    <div className="grid gap-1 rounded-lg border border-gray-200 bg-white p-3 text-sm">
      <p className="font-semibold text-gray-900">{title}</p>
      {lines.length > 0 ? <ul className="grid gap-0.5 text-gray-700">{lines.map((l, i) => <li key={i} className="break-words">{l}</li>)}</ul> : <p className="text-gray-500">Nothing found.</p>}
      <span className="mt-1 flex flex-wrap gap-3 text-xs">
        <button className="font-medium text-brand hover:underline" onClick={onOpen}>Open in full</button>
        {save && <button className="font-medium text-brand hover:underline" onClick={() => setSaving(true)}>Save to artifact</button>}
      </span>
    </div>
  );
}

/** Activity without the noise: an attempt that was discarded or answered and then done again (same title, later) is left out. */
function shown(rows: RunRow[]) {
  const later = new Set<string>();
  return rows.filter((r) => {
    const superseded = ['Discarded', 'Answered', 'Superseded'].includes(r.status) && later.has(r.title);
    later.add(r.title);
    return !superseded;
  });
}
function when(iso?: string) {
  if (!iso) return '';
  const d = new Date(iso), now = new Date();
  const t = d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
  return d.toDateString() === now.toDateString() ? t : d.toLocaleDateString([], { day: 'numeric', month: 'short' }) + ' ' + t;
}

export default function AssistantPanel({ status, path, policy, thread, activity, suggestions, busy, placeholder, onAsk, onOpenRun, renderAnswer, onSaveAll, onOpenFull }: Props) {
  const [tab, setTab] = useState<'thread' | 'activity'>('thread');
  const tabs = ['thread', 'activity'] as const;
  const [showPolicy, setShowPolicy] = useState(false);
  const [text, setText] = useState('');
  const inputRef = useRef<HTMLInputElement>(null);
  const [generalHint, setGeneralHint] = useState(false);
  useEffect(() => {
    const f = () => { setGeneralHint(true); setText((t) => t || 'Compare Business Internet Essential and Business Internet Pro'); setTimeout(() => { inputRef.current?.focus(); inputRef.current?.select(); }, 50); };
    window.addEventListener('esm-ask-general-focus', f); return () => window.removeEventListener('esm-ask-general-focus', f);
  }, []);
  // the answers in the thread that can be kept (views of the quote), each once
  const keepable = thread.map((t) => t.answer).filter((a): a is Answer => !!a && a.kind === 'read' && !!a.result?.capability && a.result.status !== 'Question')
    .filter((a, i, all) => all.findIndex((b) => b.result.capability === a.result.capability && JSON.stringify(b.result.inputs ?? {}) === JSON.stringify(a.result.inputs ?? {})) === i);
  const [group, setGroup] = useState<{ name: string; all: boolean } | null>(null);
  const [groupNote, setGroupNote] = useState('');
  const send = (q: string) => { if (q.trim() && !busy) { setTab('thread'); onAsk(q.trim()); setText(''); } };
  // the newest exchange in view
  const end = useRef<HTMLDivElement>(null);
  useEffect(() => { if (tab === 'thread') end.current?.scrollIntoView({ block: 'end' }); }, [thread.length, tab]);

  return (
    <>
      <div className="grid gap-3 border-b border-gray-100 p-4">
        <div className="flex items-center gap-3 pr-14">
          <span className="inline-flex size-10 items-center justify-center rounded-md bg-brand text-white"><Sparkles className="size-5" /></span>
          <div className="min-w-0">
            <p className="flex items-center gap-2 font-bold">Assistant <span className="rounded bg-blue-50 px-1.5 py-0.5 text-[10px] font-semibold uppercase tracking-wide text-brand">ESM harness</span></p>
            <p className="flex items-start gap-1.5 text-xs leading-snug text-gray-600"><span className="mt-1 size-2 shrink-0 rounded-full bg-green-500" /><span className="line-clamp-2" title={status}>{status}</span></p>
          </div>
        </div>

        {path && (
          <div className="rounded-md border border-gray-200 p-3">
            <div className="flex items-center justify-between gap-2 text-xs"><span className="shrink-0 text-gray-600">Path to order</span><span className="font-semibold text-brand">{path.left === 0 ? 'Orders submitted' : `${path.left} step${path.left === 1 ? '' : 's'} to order`}</span></div>
            <div className="mt-2 grid grid-cols-5 gap-1">
              {path.steps.map((s) => <span key={s.label} className={`h-1.5 rounded-full ${s.state === 'done' ? 'bg-brand' : s.state === 'current' ? 'bg-amber-400' : 'bg-gray-200'}`} />)}
            </div>
            <div className="mt-1 grid grid-cols-5 gap-1 text-[10px] text-gray-500 [&>span]:truncate">
              {path.steps.map((s) => <span key={s.label} className={s.state === 'current' ? 'font-semibold text-gray-900' : ''} title={s.detail}>{s.label}</span>)}
            </div>
            {path.steps.find((s) => s.state === 'current') && <p className="mt-2 text-xs text-gray-700">Next: {path.steps.find((s) => s.state === 'current')!.detail}</p>}
          </div>
        )}

        <div className="flex items-center justify-between">
          {policy ? (
            <button className="inline-flex items-center gap-1 rounded border border-gray-200 px-2 py-1 text-xs text-gray-700 hover:bg-gray-50" onClick={() => setShowPolicy(!showPolicy)}>
              <ShieldCheck className="size-3.5 text-green-600" />{policy.mode}{showPolicy ? <ChevronDown className="size-3.5" /> : <ChevronRight className="size-3.5" />}
            </button>
          ) : <span />}
          <div className="flex rounded-full bg-gray-100 p-0.5 text-xs">
            {tabs.map((t) => <button key={t} onClick={() => setTab(t)} className={`rounded-full px-3 py-1 ${tab === t ? 'bg-white font-semibold shadow-sm' : 'text-gray-600'}`}>{t === 'thread' ? 'Thread' : 'Activity'}</button>)}
          </div>
        </div>

        {showPolicy && policy && (
          <div className="grid gap-2 rounded-md border border-gray-200 bg-gray-50 p-3 text-xs">
            <p className="font-semibold uppercase tracking-wide text-gray-500">What the assistant may do</p>
            <div className={`rounded border p-2 ${!policy.agentMay ? 'border-brand bg-white' : 'border-gray-200'}`}><p className="font-semibold">Suggest</p><p className="text-gray-600">It prepares every change; you apply it.</p></div>
            <div className={`rounded border p-2 ${policy.agentMay ? 'border-brand bg-white' : 'border-gray-200 opacity-70'}`}><p className="font-semibold">Act within limits</p>
              <p className="text-gray-600">{policy.agentMay ? 'It may apply small changes itself: ' : 'Needs your agent permission. Limits: '}{policy.limits.join('; ') || 'none defined'}.</p></div>
            <p className="font-semibold uppercase tracking-wide text-gray-500">Always yours</p>
            <ul className="list-disc pl-4 text-gray-700">{policy.always.map((a) => <li key={a}>{a}</li>)}{policy.authorityPercent != null && <li>Discounts above your {policy.authorityPercent}% authority go to approval</li>}</ul>
          </div>
        )}
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto p-4">
        {tab === 'thread' ? (
          thread.length === 0 ? (
            <p className="text-sm text-gray-500">Ask about the quote, or say what to change. Answers appear here; a change is prepared and waits on the quote until you apply it.</p>
          ) : (
            <>
            {onSaveAll && keepable.length >= 2 && (group ? (
              <form className="mb-3 grid gap-2 rounded border border-blue-200 bg-blue-50/50 p-3 text-xs" onSubmit={async (e) => { e.preventDefault(); if (!group.name.trim()) return; await onSaveAll(keepable, group.name.trim(), group.all); setGroupNote(`Saved ${keepable.length} answers as "${group.name.trim()}" under Your artifacts.`); setGroup(null); }}>
                <label className="grid gap-1 text-gray-600">Name the artifact<input autoFocus value={group.name} onChange={(e) => setGroup({ ...group, name: e.target.value })} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm text-gray-900" /></label>
                <div className="flex flex-wrap items-center gap-3 text-gray-700">
                  <label className="flex items-center gap-1.5"><input type="checkbox" checked={group.all} onChange={(e) => setGroup({ ...group, all: e.target.checked })} />For all my quotes</label>
                  <span className="ml-auto flex gap-2"><button type="button" className="rounded border border-gray-300 bg-white px-2 py-1" onClick={() => setGroup(null)}>Cancel</button><button type="submit" disabled={!group.name.trim()} className="rounded bg-brand px-2 py-1 font-semibold text-white disabled:opacity-50">Save {keepable.length} answers</button></span>
                </div>
              </form>
            ) : (
              <span className="mb-3 grid grid-cols-2 gap-2">
                {onOpenFull && <button className="rounded border border-brand px-2 py-1.5 text-xs font-medium text-brand hover:bg-blue-50" onClick={() => onOpenFull(keepable, `${keepable[0].card?.title ?? 'Answers'} and ${keepable.length - 1} more`)}>Open these {keepable.length} together</button>}
                <button className={`rounded border border-dashed border-brand px-2 py-1.5 text-xs font-medium text-brand hover:bg-blue-50 ${onOpenFull ? '' : 'col-span-2'}`} onClick={() => { setGroupNote(''); setGroup({ name: `${keepable[0].card?.title ?? 'Answers'} and ${keepable.length - 1} more`, all: false }); }}>Save them as one artifact</button>
              </span>
            ))}
            {groupNote && <p className="mb-3 text-xs text-green-800">{groupNote}</p>}
            <ul className="grid gap-3">
              {thread.map((t) => (
                <li key={t.at} className="grid gap-1.5">
                  {t.q && <span className="justify-self-end rounded-lg bg-blue-50 px-3 py-2 text-sm text-gray-800">{t.q}</span>}
                  {t.group && t.group.length ? <Briefing title={t.q} parts={t.group} onOpen={onOpenFull ? () => onOpenFull(t.group!, t.q) : undefined} onSave={onSaveAll ? (name) => onSaveAll(t.group!, name, false) : undefined} /> : t.answer && t.answer.kind === 'read' && onOpenFull ? <AnswerSummary a={t.answer} onOpen={() => onOpenFull([t.answer!], t.q)} save={renderAnswer ? () => renderAnswer(t.answer!, t.q) : undefined} /> : t.answer && renderAnswer ? renderAnswer(t.answer, t.q) : <span className="flex gap-2 text-sm text-gray-800"><Sparkles className="mt-0.5 size-4 shrink-0 text-brand" /><span className="min-w-0 break-words">{t.a}</span></span>}
                </li>
              ))}
              <div ref={end} />
            </ul>
            </>
          )
        ) : (
          activity.length === 0 ? <p className="text-xs text-gray-500">No changes yet.</p> : (
            <ul className="grid gap-1">
              {shown(activity).map((r) => (
                <li key={r.runId}><button className="w-full rounded-lg px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => onOpenRun?.(r.runId)}>
                  <span className="block truncate text-sm">{r.title}</span><span className="text-xs text-gray-500">{r.statusWords} · {when(r.when)} · {r.by}{r.via !== 'IDE' ? ` via ${r.via}` : ''}</span></button></li>
              ))}
            </ul>
          )
        )}
      </div>

      <div className="grid gap-2 border-t border-gray-100 p-3">
        {thread.length === 0 && <div className="flex flex-wrap gap-1.5">
          {suggestions.slice(0, 3).map((s) => <button key={s} disabled={busy} onClick={() => send(s)} className="rounded-full border border-gray-200 px-2.5 py-1 text-xs text-gray-700 hover:border-brand hover:text-brand">{s}</button>)}
        </div>}
        {generalHint && <p className="flex items-start justify-between gap-2 rounded-lg bg-blue-50 px-2.5 py-2 text-xs text-blue-900">
          <span><b>Save a general answer:</b> ask about offers, a price or a comparison (an example is in the box, change it as you like). When the answer shows in the middle, click <b>Save to artifact</b> under it.</span>
          <button aria-label="Close" className="shrink-0 text-blue-700 hover:underline" onClick={() => setGeneralHint(false)}>Close</button></p>}
        <form onSubmit={(e) => { e.preventDefault(); send(text); }} className="flex items-center gap-2 rounded-xl border border-gray-300 bg-white px-3 py-2 focus-within:border-brand">
          <input ref={inputRef} aria-label="Ask the assistant" value={text} onChange={(e) => setText(e.target.value)} placeholder={placeholder ?? 'Ask about this quote, or say what to change'} className="w-full bg-transparent text-sm outline-none" />
          <button type="submit" aria-label="Send" disabled={busy || !text.trim()} className="inline-flex size-7 shrink-0 items-center justify-center rounded-full bg-brand text-white disabled:bg-gray-300"><ArrowUp className="size-4" /></button>
        </form>
      </div>
    </>
  );
}
