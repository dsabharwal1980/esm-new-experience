import { useState } from 'react';
import { ChevronDown, ChevronRight, ShieldCheck, Sparkles } from 'lucide-react';
import type { RunRow } from '@/api/harness';

/**
 * The assistant, on the right as in the Revenue IDE: what it is doing, the quote's path to order, what it may do (from the harness's real
 * rules), the thread of questions with one-line answers (the full answer is on the canvas), the activity record and suggestions. The one place to type is the box in the centre.
 */
export type ThreadEntry = { q: string; a: string; at: number; runId?: string };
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
  /** What can be done on the quote, as forms with pickers (the click-instead-of-type way to the same changes) */
  actions?: { title: string; items: { key: string; label: string; description?: string; onClick: () => void }[] }[];
};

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

export default function AssistantPanel({ status, path, policy, thread, activity, suggestions, busy, onAsk, onOpenRun, actions }: Props) {
  const [tab, setTab] = useState<'thread' | 'actions' | 'activity'>('thread');
  const tabs = (actions && actions.length ? ['thread', 'actions', 'activity'] : ['thread', 'activity']) as ('thread' | 'actions' | 'activity')[];
  const [showPolicy, setShowPolicy] = useState(false);
  const send = (q: string) => { if (q.trim()) onAsk(q.trim()); };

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
            <div className="flex items-center justify-between gap-2 text-xs"><span className="shrink-0 text-gray-600">Path to order</span><span className="font-semibold text-brand">{path.left === 0 ? 'Ready' : `${path.left} step${path.left === 1 ? '' : 's'} to order`}</span></div>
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
            {tabs.map((t) => <button key={t} onClick={() => setTab(t)} className={`rounded-full px-3 py-1 ${tab === t ? 'bg-white font-semibold shadow-sm' : 'text-gray-600'}`}>{t === 'thread' ? 'Thread' : t === 'actions' ? 'Actions' : 'Activity'}</button>)}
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
        {tab === 'actions' && actions ? (
          <div className="grid gap-4">
            <p className="text-xs text-gray-500">Click one to fill in a short form with choices. ESM prepares it and shows the price before and after; nothing changes until you apply it.</p>
            {actions.map((g) => (
              <div key={g.title} className="grid gap-1">
                <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">{g.title}</p>
                {g.items.map((it) => (
                  <button key={it.key} disabled={busy} onClick={it.onClick} title={it.description} className="rounded-lg px-2 py-1.5 text-left hover:bg-gray-50 disabled:opacity-50">
                    <span className="block text-sm font-medium text-gray-900">{it.label}</span>
                    {it.description && <span className="line-clamp-1 block text-xs text-gray-500">{it.description}</span>}
                  </button>
                ))}
              </div>
            ))}
          </div>
        ) : tab === 'thread' ? (
          thread.length === 0 ? (
            <p className="text-sm text-gray-500">Ask in the box in the centre. Your questions and short answers are kept here; nothing changes until you apply it.</p>
          ) : (
            <ul className="grid gap-3">
              {thread.map((t) => (
                <li key={t.at} className="grid gap-1.5">
                  <span className="justify-self-end rounded-lg bg-blue-50 px-3 py-2 text-sm text-gray-800">{t.q}</span>
                  <span className="flex gap-2 text-sm text-gray-800"><Sparkles className="mt-0.5 size-4 shrink-0 text-brand" />{t.a}</span>
                </li>
              ))}
            </ul>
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
        <div className="flex flex-wrap gap-1.5">
          {suggestions.slice(0, 3).map((s) => <button key={s} disabled={busy} onClick={() => send(s)} className="rounded-full border border-gray-200 px-2.5 py-1 text-xs text-gray-700 hover:border-brand hover:text-brand">{s}</button>)}
        </div>
      </div>
    </>
  );
}
