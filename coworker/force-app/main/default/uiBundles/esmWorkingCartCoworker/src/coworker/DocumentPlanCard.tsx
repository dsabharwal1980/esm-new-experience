import { useEffect, useState } from 'react';
import { MapPin, Check, Loader2, AlertTriangle, Eye, EyeOff, Undo2, Trash2, ListChecks } from 'lucide-react';
import type { Proposal } from '@/api/coworker';
import { BUSY } from '@/api/coworker';
import { btn } from '@/pages/ui';

type Q = { id: string; kind: 'offer' | 'setting'; label: string; hint?: string; answer: string | null; choices: { value: string; label: string }[] };

/**
 * The plan from a document: one card. Facts first, then the choices it could not make (one per distinct wording, catalog values only),
 * then Apply. "Review plan" shows the sites and offers; nothing is created until Apply.
 */
export default function DocumentPlanCard({ p, onAnswer, onAct }: {
  p: Proposal;
  onAnswer: (answers: Record<string, string>) => Promise<void> | void;
  onAct: (op: 'apply' | 'undo' | 'discard') => void;
}) {
  const pl = p.payload ?? {};
  const questions: Q[] = pl.questions ?? [];
  const [draft, setDraft] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);
  const [review, setReview] = useState(false);
  useEffect(() => { setDraft({}); }, [p.payload]);
  const open = questions.filter((q) => !q.answer && !draft[q.id]);
  const pendingSave = Object.keys(draft).length > 0;
  const busy = BUSY.includes(p.state);
  const save = async () => { setSaving(true); try { await onAnswer(draft); } finally { setSaving(false); } };
  const lines: any[] = pl.lines ?? [];
  return (
    <div className={`grid gap-2 rounded-md border bg-white p-3 shadow-sm ${p.state === 'Applied' ? 'border-green-300' : p.state === 'Failed' ? 'border-red-300' : 'border-gray-200'} ${['Discarded', 'Undone'].includes(p.state) ? 'opacity-60' : ''}`}>
      <p className="flex items-start gap-2 font-semibold"><MapPin className="mt-0.5 size-4 shrink-0 text-brand" /><span className="flex-1">{p.title}</span></p>
      <ul className="grid gap-0.5 text-xs text-gray-700">{(p.facts ?? []).map((f, i) => <li key={i} className={i === 1 ? 'font-medium text-gray-900' : ''}>{f}</li>)}</ul>

      {p.state === 'Open' && questions.length > 0 && (
        <div className="grid gap-2 rounded bg-gray-50 p-2">
          <p className="flex items-center gap-1.5 text-xs font-semibold text-gray-700"><ListChecks className="size-3.5" />{open.length ? `${open.length} item${open.length === 1 ? '' : 's'} need${open.length === 1 ? 's' : ''} your choice` : 'All choices made'}</p>
          {questions.map((q) => {
            const value = draft[q.id] ?? q.answer ?? '';
            return (
              <label key={q.id} className="grid min-w-0 gap-1 text-xs">
                <span className="text-gray-800">{q.label}</span>
                <select value={value} onChange={(e) => setDraft((d) => ({ ...d, [q.id]: e.target.value }))}
                  className={'w-full min-w-0 max-w-full truncate rounded border px-2 py-1 text-sm ' + (value ? 'border-gray-300' : 'border-amber-400 bg-amber-50')}>
                  <option value="" disabled>Choose…</option>
                  {q.choices.map((c) => <option key={c.value} value={c.value}>{c.label}</option>)}
                </select>
                {q.hint && !value && <span className="text-[11px] text-gray-500">{q.hint}</span>}
              </label>
            );
          })}
          {pendingSave && <button onClick={save} disabled={saving} className={btn.neutral + ' justify-self-start py-1 text-xs'}>{saving ? <Loader2 className="size-3.5 animate-spin" /> : <Check className="size-3.5" />}Save choices</button>}
        </div>
      )}

      {review && (
        <div className="grid gap-2 rounded border border-gray-200 p-2 text-xs">
          <p className="font-semibold text-gray-800">Offers</p>
          {(() => {
            /* rows the customer worded differently but that end up as the same offer and settings are one line here */
            const groups = new Map<string, { key: string; l: any; values: string[]; on: number; nw: number; rows: string[]; words: string[]; had: number; mode?: string }>();
            for (const l of lines) {
              const set = Object.entries(l.settings ?? {}).sort(([a], [b]) => a.localeCompare(b));
              const k = l.productName ? `${l.productName}|${JSON.stringify(set)}|${l.leave ? 1 : 0}` : `w|${l.key}`;
              const g = groups.get(k) ?? { key: k, l, values: set.map(([, v]) => String(v)), on: 0, nw: 0, rows: [], words: [], had: 0, mode: undefined as string | undefined };
              g.had += (l.existing?.own?.length ?? 0) + (l.existing?.viaGroup?.length ?? 0); if (l.existing) g.mode = l.existingMode ?? 'choose';
              g.on += l.memberIds?.length ?? 0; g.nw += l.newRows?.length ?? 0;
              if (l.source) g.rows.push(String(l.source).replace(/^rows? /, ''));
              if (l.wording && !g.words.includes(l.wording)) g.words.push(l.wording);
              groups.set(k, g);
            }
            return [...groups.values()].map((g) => (
              <div key={g.key} className={'grid ' + (g.l.leave ? 'text-gray-400 line-through' : 'text-gray-700')}>
                <span><span className="font-medium text-gray-900">{g.l.leave ? `"${g.l.wording}" · left out` : g.l.productName ?? `"${g.l.wording}" (choose)`}</span>{g.values.length ? ' · ' + g.values.join(', ') : ''}</span>
                <span className="text-gray-500">{g.l.leave ? 'not added: ' : ''}{g.on.toLocaleString()} on the quote + {g.nw.toLocaleString()} new
                  {g.l.productName && g.words.length ? ` · asked as ${g.words.map((w) => `"${w}"`).join(', ')}` : ''} · from row{g.rows.length > 1 ? 's' : ''} {g.rows.join(', ')}</span>
                {g.had > 0 && <span className={g.mode === 'choose' ? 'text-amber-800' : 'text-gray-600'}>{g.had.toLocaleString()} already {g.had === 1 ? 'has' : 'have'} this kind of product: {g.mode === 'add' ? 'added alongside' : g.mode === 'skip' ? 'skipped' : g.mode === 'replace' ? 'their own lines are replaced' : 'choose above'}</span>}
              </div>
            ));
          })()}
          {(pl.newSites ?? []).length > 0 && (() => {
            /* a new site is created only if at least one of its services goes ahead */
            const needed = new Set<number>(); lines.filter((l) => !l.leave).forEach((l) => (l.newRows ?? []).forEach((n: number) => needed.add(Number(n))));
            const make = pl.newSites.filter((s: any) => needed.has(Number(s.n))), skip = pl.newSites.filter((s: any) => !needed.has(Number(s.n)));
            return <>
              <p className="font-semibold text-gray-800">New sites ({make.length}{skip.length ? ` of ${pl.newSites.length}` : ''}) · created on Apply, address checked by ESM</p>
              <p className="text-gray-600">{make.slice(0, 12).map((s: any) => s.name).join(', ')}{make.length > 12 ? ` and ${make.length - 12} more` : ''}</p>
              {skip.length > 0 && <p className="text-gray-500">Not created: {skip.map((s: any) => s.name).join(', ')} – {skip.length === 1 ? 'its only service is' : 'their only services are'} left out.</p>}
            </>;
          })()}
          {(pl.needInput ?? []).length > 0 && <>
            <p className="font-semibold text-gray-800">Need your input ({pl.needInput.length}) · left out</p>
            <ul className="grid gap-0.5">{pl.needInput.slice(0, 15).map((x: any) => <li key={x.n} className="text-gray-600"><span className="text-gray-900">{x.name}</span> · {x.why} · {x.source}</li>)}</ul>
          </>}
        </div>
      )}

      {p.error && <p className="flex items-start gap-1.5 text-xs text-red-700"><AlertTriangle className="mt-0.5 size-3.5 shrink-0" />{p.error}</p>}
      {p.result?.summary && p.state === 'Applied' && <p className="text-xs text-gray-700">{p.result.summary}</p>}

      <div className="flex flex-wrap items-center gap-2">
        {busy && <span className="inline-flex items-center gap-1.5 text-xs text-gray-600"><Loader2 className="size-3.5 animate-spin" />{p.state === 'Undoing' ? 'Undoing…' : 'Applying the plan…'}</span>}
        {p.state === 'Open' && <>
          <button onClick={() => onAct('apply')} disabled={open.length > 0 || pendingSave} title={open.length ? 'Make the open choices first' : pendingSave ? 'Save your choices first' : ''} className={btn.brand + ' py-1 text-xs'}>
            <Check className="size-3.5" />{open.length ? `Answer ${open.length} item${open.length === 1 ? '' : 's'} to apply` : pendingSave ? 'Save choices to apply' : 'Apply plan'}</button>
          <button onClick={() => setReview((r) => !r)} className={btn.neutral + ' py-1 text-xs'}>{review ? <EyeOff className="size-3.5" /> : <Eye className="size-3.5" />}{review ? 'Hide plan' : 'Review plan'}</button>
          <button onClick={() => onAct('discard')} className="ml-auto inline-flex items-center gap-1 text-xs text-gray-500 hover:text-gray-800"><Trash2 className="size-3" />Discard</button>
        </>}
        {p.state === 'Applied' && <>
          <span className="inline-flex items-center gap-1 rounded-full bg-green-100 px-2 py-0.5 text-xs font-medium text-green-800"><Check className="size-3" />Applied</span>
          <button onClick={() => onAct('undo')} className={btn.neutral + ' py-1 text-xs'}><Undo2 className="size-3.5" />Undo</button>
          <button onClick={() => setReview((r) => !r)} className="text-xs text-brand hover:underline">{review ? 'Hide plan' : 'Show plan'}</button>
        </>}
        {p.state === 'Undone' && <span className="text-xs text-gray-600">Undone · lines and new locations removed</span>}
        {p.state === 'Discarded' && <span className="text-xs text-gray-600">Discarded · nothing changed</span>}
        {p.state === 'Failed' && <>
          <span className="text-xs text-red-700">Not applied · nothing changed</span>
          <button onClick={() => onAct('apply')} className={btn.neutral + ' py-1 text-xs'}><Check className="size-3.5" />Try again</button>
          <button onClick={() => onAct('discard')} className="ml-auto inline-flex items-center gap-1 text-xs text-gray-500 hover:text-gray-800"><Trash2 className="size-3" />Discard</button>
        </>}
      </div>
    </div>
  );
}
