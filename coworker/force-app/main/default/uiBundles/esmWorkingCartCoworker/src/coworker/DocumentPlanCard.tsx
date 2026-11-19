import React, { useEffect, useState } from 'react';
import { MapPin, Check, Loader2, AlertTriangle, Eye, EyeOff, Undo2, Trash2, ListChecks, ChevronDown, ChevronRight, Ban } from 'lucide-react';
import type { Proposal } from '@/api/coworker';
import { BUSY } from '@/api/coworker';
import { btn } from '@/pages/ui';

/** A list that shows the first few entries and opens to all of them. */
function MoreList({ items, first = 8, render }: { items: any[]; first?: number; render: (x: any, i: number) => React.ReactNode }) {
  const [all, setAll] = useState(false);
  const shown = all ? items : items.slice(0, first);
  return (
    <>
      <ul className="ml-4 grid list-disc gap-0.5 marker:text-gray-400">{shown.map((x, i) => <li key={i}>{render(x, i)}</li>)}</ul>
      {items.length > first && <button onClick={() => setAll((a) => !a)} className="ml-4 justify-self-start text-[11px] font-medium text-brand hover:underline">{all ? 'Show fewer' : `Show all ${items.length}`}</button>}
    </>
  );
}

/** A heading that opens and closes its section. */
function Section({ title, tone = 'text-gray-800', icon, open: start = true, children }: { title: React.ReactNode; tone?: string; icon?: React.ReactNode; open?: boolean; children: React.ReactNode }) {
  const [open, setOpen] = useState(start);
  return (
    <div className="grid gap-1">
      <button onClick={() => setOpen((o) => !o)} className={`flex items-center gap-1 text-left font-semibold ${tone}`}>
        {open ? <ChevronDown className="size-3.5 shrink-0" /> : <ChevronRight className="size-3.5 shrink-0" />}{icon}{title}
      </button>
      {open && <div className="grid gap-1 pl-1">{children}</div>}
    </div>
  );
}

/** "Store 0006 Bristol (access not checked yet)" -> site and reason */
const siteAndReason = (x: string) => { const m = /^(.*?)\s*\(([^()]*)\)\s*$/.exec(String(x)); return m ? { site: m[1], why: m[2] } : { site: String(x), why: '' }; };

/** What Apply did, as sections: added, not added (by offer and reason), not created. */
function AppliedResult({ res }: { res: any }) {
  const lines = (res.rootIds ?? []).length, created = Object.keys(res.createdMembers ?? {}).length, replaced = (res.replacedIds ?? []).length;
  const notEligible: Record<string, string[]> = res.notEligible && typeof res.notEligible === 'object' ? res.notEligible : {};
  const notCreated: string[] = res.notCreated ?? [];
  const blocked = Object.values(notEligible).reduce((n, v) => n + (v?.length ?? 0), 0);
  return (
    <div className="grid gap-2 rounded border border-gray-200 bg-gray-50 p-2 text-xs text-gray-700">
      <div className="grid gap-0.5">
        <p className="flex items-center gap-1.5 font-semibold text-green-800"><Check className="size-3.5" />Added to the quote</p>
        <ul className="ml-4 grid list-disc gap-0.5 marker:text-gray-400">
          <li><span className="font-medium text-gray-900 tabular-nums">{lines.toLocaleString()}</span> line{lines === 1 ? '' : 's'}</li>
          {created > 0 && <li><span className="font-medium text-gray-900 tabular-nums">{created.toLocaleString()}</span> new location{created === 1 ? '' : 's'}</li>}
          {replaced > 0 && <li><span className="font-medium text-gray-900 tabular-nums">{replaced.toLocaleString()}</span> existing line{replaced === 1 ? '' : 's'} replaced (Undo does not bring {replaced === 1 ? 'it' : 'them'} back)</li>}
        </ul>
      </div>
      {blocked > 0 && (
        <Section tone="text-amber-900" icon={<Ban className="mr-1 size-3.5" />} title={<>Not added: {blocked} site{blocked === 1 ? '' : 's'} · ESM's eligibility rules do not allow {blocked === 1 ? 'it' : 'them'}</>}>
          {Object.entries(notEligible).map(([offer, sites]) => {
            const byWhy = new Map<string, string[]>();
            (sites ?? []).forEach((x) => { const { site, why } = siteAndReason(x); byWhy.set(why, [...(byWhy.get(why) ?? []), site]); });
            return (
              <div key={offer} className="grid gap-0.5">
                <p><span className="font-medium text-gray-900">{offer}</span> · {sites.length} site{sites.length === 1 ? '' : 's'}</p>
                {[...byWhy.entries()].map(([why, list]) => (
                  <div key={why} className="grid gap-0.5 pl-2">
                    {why && <p className="text-gray-600">Reason: {why} ({list.length})</p>}
                    <MoreList items={list} render={(x) => x} />
                  </div>
                ))}
              </div>
            );
          })}
          {Object.values(notEligible).some((v) => (v ?? []).some((x) => /not checked/i.test(x))) && (
            <p className="text-gray-600">These sites have no access check yet. Once their access is checked, apply the plan again or add the offer from the Location tab.</p>
          )}
        </Section>
      )}
      {notCreated.length > 0 && (
        <Section tone="text-amber-900" title={<>Not created by ESM: {notCreated.length} site{notCreated.length === 1 ? '' : 's'} (left out)</>}>
          <MoreList items={notCreated} render={(x) => x} />
        </Section>
      )}
    </div>
  );
}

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
          <div className="grid gap-2">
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
              <div key={g.key} className={'grid gap-0.5 ' + (g.l.leave ? 'text-gray-400' : 'text-gray-700')}>
                <p><span className={'font-medium ' + (g.l.leave ? 'line-through' : 'text-gray-900')}>{g.l.leave ? `"${g.l.wording}"` : g.l.productName ?? `"${g.l.wording}" (choose)`}</span>
                  {g.l.leave ? ' · left out' : g.values.length ? ' · ' + g.values.join(', ') : ''}</p>
                <ul className="ml-4 grid list-disc gap-0.5 marker:text-gray-400">
                  <li><span className="tabular-nums">{(g.on + g.nw).toLocaleString()}</span> site{g.on + g.nw === 1 ? '' : 's'}: {g.on.toLocaleString()} on the quote, {g.nw.toLocaleString()} new{g.l.leave ? ' (not added)' : ''}</li>
                  {g.l.productName && g.words.length > 0 && <li>Asked as {g.words.map((w) => `"${w}"`).join(', ')}</li>}
                  {g.rows.length > 0 && <li>From {g.rows.join('; ')}</li>}
                  {g.had > 0 && <li className={g.mode === 'choose' ? 'text-amber-800' : ''}>{g.had.toLocaleString()} already {g.had === 1 ? 'has' : 'have'} this kind of product: {g.mode === 'add' ? 'added alongside' : g.mode === 'skip' ? 'skipped' : g.mode === 'replace' ? 'their own lines are replaced' : 'choose above'}</li>}
                </ul>
              </div>
            ));
          })()}
          </div>
          {(pl.newSites ?? []).length > 0 && (() => {
            /* a new site is created only if at least one of its services goes ahead */
            const needed = new Set<number>(); lines.filter((l) => !l.leave).forEach((l) => (l.newRows ?? []).forEach((n: number) => needed.add(Number(n))));
            const make = pl.newSites.filter((s: any) => needed.has(Number(s.n))), skip = pl.newSites.filter((s: any) => !needed.has(Number(s.n)));
            return <>
              <Section open={false} title={<>New sites ({make.length}{skip.length ? ` of ${pl.newSites.length}` : ''}) · created on Apply, address checked by ESM</>}>
                <MoreList items={make} first={10} render={(s: any) => <><span className="text-gray-900">{s.name}</span>{s.postcode ? <span className="text-gray-500"> · {s.postcode}</span> : null}</>} />
              </Section>
              {skip.length > 0 && <Section open={false} tone="text-gray-600" title={<>Not created ({skip.length}) · {skip.length === 1 ? 'its only service is' : 'their only services are'} left out</>}>
                <MoreList items={skip} render={(s: any) => s.name} />
              </Section>}
            </>;
          })()}
          {(pl.needInput ?? []).length > 0 && <>
            <Section tone="text-amber-900" title={<>Need your input ({pl.needInput.length}) · left out</>}>
              <MoreList items={pl.needInput} render={(x: any) => <><span className="text-gray-900">{x.name}</span> · {x.why}<span className="text-gray-500"> · {x.source}</span></>} />
            </Section>
          </>}
        </div>
      )}

      {p.error && <p className="flex items-start gap-1.5 text-xs text-red-700"><AlertTriangle className="mt-0.5 size-3.5 shrink-0" />{p.error}</p>}
      {p.state === 'Applied' && p.result && <AppliedResult res={p.result} />}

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
