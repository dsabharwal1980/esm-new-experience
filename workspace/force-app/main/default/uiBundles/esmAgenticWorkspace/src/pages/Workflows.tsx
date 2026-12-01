import { useState } from 'react';
import { CheckCircle2, Clock, GitBranch, Loader2, XCircle } from 'lucide-react';
import type { QuoteView, WorkflowRow, WorkflowTask } from '@/api/harness';
import { harness } from '@/api/harness';
import { btn } from './ui';

/**
 * The workflows around the quote (Agentforce Operations): who has each, the steps done, and the result coming back as a change to
 * apply. Until the tenant is connected the stand-in runs them, and the participants' answers are entered here.
 */
export default function Workflows({ view, busy, onStart, onCancel, onPrepareResult, onChanged }: {
  view: QuoteView; busy: boolean; onStart: () => void; onCancel: (w: WorkflowRow) => void; onPrepareResult: (w: WorkflowRow) => void; onChanged: () => void;
}) {
  const wf = view.workflows;
  const items = wf?.items ?? [];
  const gov = wf?.governance;
  const ordered = view.stage === 'ordered';
  return (
    <section id="q-workflows" className="grid scroll-mt-4 gap-2" aria-label="Workflows">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-base font-bold">Workflows <span className="font-normal text-gray-500">({items.length})</span></h2>
        <button className="text-xs text-brand hover:underline" onClick={onStart}>+ Start a workflow</button>
      </div>
      {gov?.required && !ordered && (
        <p className={`text-xs ${gov.ok ? 'text-green-800' : 'text-amber-900'}`}><span className="font-semibold">Bid governance:</span> {gov.message}</p>
      )}
      {wf?.channel === 'Stand-in' && items.some((w) => w.open) && (
        <p className="text-xs text-gray-500">Running in the stand-in until Agentforce Operations is connected: enter each participant's answer below.</p>
      )}
      {items.length === 0 ? <p className="text-sm text-gray-600">No workflows on this quote. Workflows chase the work around the quote: missing site details, site surveys, bid governance, approval escalations and Mismatch follow-ups.</p> : (
        <ul className="grid gap-2">
          {items.map((w) => <WorkflowCard key={w.id} w={w} busy={busy} onCancel={onCancel} onPrepareResult={onPrepareResult} onChanged={onChanged} />)}
        </ul>
      )}
    </section>
  );
}

function WorkflowCard({ w, busy, onCancel, onPrepareResult, onChanged }: { w: WorkflowRow; busy: boolean; onCancel: (w: WorkflowRow) => void; onPrepareResult: (w: WorkflowRow) => void; onChanged: () => void }) {
  const [open, setOpen] = useState(w.open);
  const done = w.status === 'Completed';
  const tone = done ? 'border-green-200 bg-green-50 text-green-800' : w.status === 'Declined' || w.status === 'Failed' ? 'border-red-200 bg-red-50 text-red-800'
    : w.status === 'Cancelled' ? 'border-gray-200 bg-gray-50 text-gray-600' : w.overdue ? 'border-amber-300 bg-amber-50 text-amber-900' : 'border-blue-200 bg-blue-50 text-blue-900';
  return (
    <li className="grid gap-2 rounded-lg border border-gray-200 bg-white px-3 py-2">
      <div className="flex flex-wrap items-start justify-between gap-x-4 gap-y-1">
        <button className="min-w-0 flex-1 basis-60 text-left" onClick={() => setOpen(!open)}>
          <span className="flex items-center gap-2 font-medium"><GitBranch className="size-4 shrink-0 text-brand" />{w.title}</span>
          <span className="block text-xs text-gray-500">{w.name} · {w.blueprintLabel} · {w.done} of {w.total} done{w.open && w.due ? ` · due ${new Date(w.due).toLocaleDateString(undefined, { day: 'numeric', month: 'short' })}` : ''}{w.standIn ? ' · stand-in' : ` · ${w.channel}`}</span>
        </button>
        <span className={`shrink-0 rounded-full border px-2 py-0.5 text-xs font-medium ${tone}`}>{w.overdue && w.open ? 'Overdue · ' : ''}{w.status}</span>
      </div>
      {w.next && <div className="flex flex-wrap items-center justify-between gap-2 rounded-md border border-blue-200 bg-blue-50 px-3 py-2 text-sm">
        <span className="text-blue-900"><span className="font-semibold">Results back.</span> {w.next.why}</span>
        <button className={btn.brand} disabled={busy} onClick={() => onPrepareResult(w)}>Prepare: {w.next.label}</button>
      </div>}
      {done && w.resultRunId && <p className="text-xs text-gray-600">Its result became a change on the quote: see Activity, or Changes on this quote.</p>}
      {open && (
        <ul className="grid gap-1.5 border-t border-gray-100 pt-2">
          {w.tasks.map((t) => <TaskRow key={t.id} w={w} t={t} onChanged={onChanged} />)}
        </ul>
      )}
      {w.open && <div className="flex justify-end"><button className="text-xs text-red-700 hover:underline" disabled={busy} onClick={() => onCancel(w)}>Cancel workflow</button></div>}
    </li>
  );
}

function TaskRow({ w, t, onChanged }: { w: WorkflowRow; t: WorkflowTask; onChanged: () => void }) {
  const [answering, setAnswering] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [note, setNote] = useState('');
  const [access, setAccess] = useState('Fiber');
  const rows0: any[] = t.item?.items ? t.item.items.map((i: any) => i.row ?? {}) : t.item?.row ? [t.item.row] : [];
  const [rows, setRows] = useState<any[]>(rows0.map((r) => ({ ...r })));
  const send = async (status: 'Done' | 'Declined', answer: unknown) => {
    setSaving(true); setError('');
    try { await harness.workflowUpdate({ workflowId: w.id, tasks: [{ taskId: t.id, status, answer, by: `${t.role} (stand-in)` }] }); setAnswering(false); onChanged(); }
    catch (e: any) { setError(String(e.message ?? e)); } finally { setSaving(false); }
  };
  const icon = t.status === 'Done' ? <CheckCircle2 className="size-4 shrink-0 text-green-700" /> : t.status === 'Declined' ? <XCircle className="size-4 shrink-0 text-red-700" /> : <Clock className="size-4 shrink-0 text-gray-400" />;
  const answerText = t.answer ? (t.answer.rows ? `${t.answer.rows.length} site${t.answer.rows.length === 1 ? '' : 's'} completed` : [t.answer.decision, t.answer.access, t.answer.comment, t.answer.note].filter(Boolean).join(' · ')) : '';
  const kind = w.kind;
  const complete = (r: any) => !!(r.postcode && r.street && r.city);
  return (
    <li className="grid gap-1 text-sm">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <span className="flex min-w-0 items-center gap-2">{icon}<span className="min-w-0"><span className="font-medium">{t.title}</span> <span className="text-xs text-gray-500">· {t.role}{t.item?.detail ? ` · ${t.item.detail}` : ''}{answerText ? ` · ${answerText}` : ''}</span></span></span>
        {t.status === 'Open' && w.open && w.standIn && !answering && <button className="text-xs text-brand hover:underline" onClick={() => setAnswering(true)}>Answer as {t.role.toLowerCase()}</button>}
      </div>
      {answering && (
        <div className="grid gap-2 rounded-md border border-dashed border-gray-300 bg-gray-50 p-2 text-xs">
          <p className="font-semibold text-gray-700">Simulated participant: {t.role} (until Agentforce Operations is connected)</p>
          {kind === 'missingSiteDetails' && rows.map((r, i) => (
            <div key={i} className="grid items-center gap-1 sm:grid-cols-4">
              <span className="font-medium">{r.site || r.street || 'Site'}</span>
              {(['street', 'city', 'postcode'] as const).map((k) => (
                <input key={k} aria-label={`${k} of ${r.site ?? 'site'}`} placeholder={k} value={r[k] ?? ''} onChange={(e) => setRows((rs) => rs.map((x, j) => (j === i ? { ...x, [k]: e.target.value } : x)))} className="rounded border border-gray-300 bg-white px-2 py-1" />
              ))}
            </div>
          ))}
          {kind === 'siteSurvey' && (
            <label className="flex items-center gap-2">Access found
              <select aria-label="Access found" value={access} onChange={(e) => setAccess(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1"><option>Fiber</option><option>Copper</option><option>None</option></select></label>
          )}
          <input aria-label="Note" placeholder={kind === 'bidGovernance' ? 'Comment (needed to decline)' : kind === 'specialistHandover' ? 'What the specialist did (optional)' : 'Note (optional)'} value={note} onChange={(e) => setNote(e.target.value)} className="rounded border border-gray-300 bg-white px-2 py-1" />
          {error && <p className="text-red-700">{error}</p>}
          <div className="flex flex-wrap gap-2">
            {kind === 'bidGovernance' ? (<>
              <button className={btn.brand} disabled={saving} onClick={() => send('Done', { decision: 'Signed off', comment: note || undefined })}>{saving && <Loader2 className="size-3.5 animate-spin" />}Sign off</button>
              <button className={btn.neutral} disabled={saving || !note.trim()} onClick={() => send('Declined', { decision: 'Declined', comment: note })}>Decline</button></>)
              : <button className={btn.brand} disabled={saving || (kind === 'missingSiteDetails' && !rows.every(complete))}
                  onClick={() => send('Done', kind === 'missingSiteDetails' ? { rows } : kind === 'siteSurvey' ? { access, note: note || undefined } : { note: note || (kind === 'approvalEscalation' ? 'Approver reminded' : kind === 'specialistHandover' ? 'Configured and handed back' : 'Looked into') })}>
                  {saving && <Loader2 className="size-3.5 animate-spin" />}{kind === 'missingSiteDetails' ? 'Send the details' : kind === 'siteSurvey' ? 'Record the survey' : kind === 'approvalEscalation' ? 'Reminded' : kind === 'specialistHandover' ? 'Hand back' : 'Done'}</button>}
            <button className={btn.neutral} disabled={saving} onClick={() => setAnswering(false)}>Cancel</button>
          </div>
        </div>
      )}
    </li>
  );
}
