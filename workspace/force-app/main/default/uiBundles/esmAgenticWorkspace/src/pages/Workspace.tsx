import { useCallback, useEffect, useState } from 'react';
import { useSearchParams } from 'react-router';
import { AlertTriangle, Bell, FileText, History, LayoutGrid, Loader2, Sparkles } from 'lucide-react';
import HarnessCard from './HarnessCard';
import CapabilityForm from './CapabilityForm';
import MyDay, { type Open } from './MyDay';
import { Card, IconTile, btn } from './ui';
import type { Answer, Briefing, Capability, Option, RunRow } from '@/api/harness';
import { harness, WORKING } from '@/api/harness';

/**
 * ESM Agentic Workspace, in the same look as ESM New Experience. The page leads with the answer ("1,240 sites; one thing needs you
 * today"), shows what needs the person, and puts every answer on the page rather than in a long chat. Every action goes through the
 * harness: questions instead of guesses, a preview with the money before and after, the person applies, and every change can be undone.
 */
export default function Workspace() {
  const [params, setParams] = useSearchParams();
  const quoteId = params.get('quoteId') ?? params.get('c__quoteId') ?? '';
  const open = (o: Open) => setParams(Object.fromEntries(Object.entries({ quoteId: o.quoteId, run: o.runId, ask: o.ask }).filter(([, v]) => !!v)) as Record<string, string>);
  return (
    <div className="min-h-screen bg-gray-50 text-sm text-gray-900">
      {quoteId
        ? <QuoteWorkspace key={quoteId} quoteId={quoteId} initialRun={params.get('run') ?? undefined} initialAsk={params.get('ask') ?? undefined} onChangeQuote={() => setParams({})} />
        : <MyDay onOpen={open} />}
    </div>
  );
}

/* ------------------------------------------------------------------ the workspace for one quote */
const SUGGESTIONS = ['What needs attention?', 'Give me an overview of the quote', 'Which sites are on copper?', 'Which cart templates can I use?'];

function QuoteWorkspace({ quoteId, initialRun, initialAsk, onChangeQuote }: { quoteId: string; initialRun?: string; initialAsk?: string; onChangeQuote: () => void }) {
  const [briefing, setBriefing] = useState<Briefing | null>(null);
  const [catalog, setCatalog] = useState<Capability[]>([]);
  const [answers, setAnswers] = useState<Answer[]>([]);
  const [runs, setRuns] = useState<RunRow[]>([]);
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [reply, setReply] = useState('');
  const [form, setForm] = useState<Capability | null>(null);
  const [showAll, setShowAll] = useState(false);

  const refreshRuns = useCallback(() => harness.runs(quoteId).then(setRuns).catch(() => undefined), [quoteId]);
  useEffect(() => {
    harness.briefing(quoteId).then((b) => { setBriefing(b); setRuns(b.runs); }).catch((e) => setError(String(e.message ?? e)));
    harness.catalog().then(setCatalog).catch(() => undefined);
    // opened from My day: go straight to the change, or ask the question behind the check
    if (initialRun) run(() => harness.run(initialRun));
    else if (initialAsk) run(() => harness.ask(quoteId, initialAsk));
  }, [quoteId]);

  /** A new answer goes to the top of the answer area; the page itself does not jump. */
  const show = (a: Answer) => {
    // an answered question is replaced by the change it led to, so the page shows one card per piece of work
    setAnswers((prev) => [a, ...prev.filter((p) => !(a.result.runId && p.result.runId === a.result.runId) && !(p.result.status === 'Question' && p.result.capability === a.result.capability && a.kind === 'change'))].slice(0, 4));
    if (a.result.runId) refreshRuns();
  };
  const run = async (fn: () => Promise<Answer>) => {
    setBusy(true); setError(''); setReply('');
    try {
      const a = await fn();
      if (a.reply && !a.card) setReply(a.reply); else show(a);
    } catch (e: any) { setError(String(e.message ?? e)); }
    finally { setBusy(false); }
  };

  // follow ESM's background work (preparing, applying, undoing)
  useEffect(() => {
    const pending = answers.filter((a) => a.result.runId && WORKING.has(a.result.status ?? ''));
    if (!pending.length) return;
    const t = setTimeout(() => pending.forEach((a) => harness.run(a.result.runId!).then((n) => show({ ...n, understood: a.understood })).catch(() => undefined)), 3000);
    return () => clearTimeout(t);
  }, [answers]);

  const ask = (q: string) => { if (q.trim()) run(() => harness.ask(quoteId, q.trim())); setText(''); };
  const answerQuestion = (a: Answer, input: string, o: Option, remember: boolean) => {
    const q = a.result.questions?.[0];
    const rem = remember && q?.learn ? [{ kind: q.learn.kind, phrase: q.learn.phrase, context: q.learn.context, means: o.value, label: o.label }] : undefined;
    run(() => (a.kind === 'read'
      ? harness.read(quoteId, a.result.capability!, { ...(a.result.inputs ?? {}), [input]: o.value })
      : harness.prepare(quoteId, a.result.capability!, (a.result.inputs ?? {}) as Record<string, unknown>, { [input]: o.value }, rem, a.result.runId)));
  };
  const changes = catalog.filter((c) => c.kind !== 'Read');
  const views = catalog.filter((c) => c.kind === 'Read');
  const waiting = runs.filter((r) => r.status === 'Previewed' || r.status === 'Question').slice(0, 3);
  const totals = briefing?.overview?.data;
  const money = (n?: number) => (n == null ? '—' : new Intl.NumberFormat(undefined, { style: 'currency', currency: briefing?.currency || 'EUR' }).format(Number(n)));

  return (
    <>
      {/* the Enterprise Quote header, as in ESM New Experience */}
      <header className="mx-4 mt-4 rounded-md border border-gray-200 bg-white shadow-sm">
        <div className="flex flex-wrap items-start gap-3 px-4 pt-4 pb-3">
          <IconTile icon={FileText} color="bg-[#88c651]" size="lg" solid />
          <div className="grid gap-0.5">
            <span className="text-xs text-brand"><button onClick={onChangeQuote} className="hover:underline">My day</button>{briefing ? ` > ${briefing.quote.account ?? ''} > ${briefing.quote.name}` : ''}</span>
            <h1 className="text-lg font-bold">{briefing ? briefing.quote.name : 'Loading quote…'}</h1>
            <span className="text-xs text-gray-500">Enterprise Quote · {briefing?.quote.status ?? ''}</span>
          </div>
          <div className="ml-auto flex items-center gap-2">
            <span className="inline-flex items-center gap-1 rounded-full bg-blue-50 px-2 py-0.5 text-[11px] font-semibold text-brand"><Sparkles className="size-3" />Agentic Workspace (Preview)</span>
          </div>
        </div>
        {totals && (
          <dl className="flex flex-wrap gap-x-8 gap-y-2 border-t border-gray-100 px-4 py-3">
            {([['Sites', totals.sites == null ? '—' : Number(totals.sites).toLocaleString()], ['Monthly Total', money(totals.recurringTotal as number)], ['One Time Total', money(totals.oneTimeTotal as number)], ['Discounts', totals.discounts == null ? '—' : String(totals.discounts)]] as [string, string][]).map(([l, v]) => (
              <div key={l} className="grid gap-0.5"><dt className="text-xs text-gray-500">{l}</dt><dd className="font-bold tabular-nums">{v}</dd></div>
            ))}
          </dl>
        )}
      </header>

      <main className="grid gap-4 p-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
        <div className="grid content-start gap-4">
          {/* the answer first */}
          <Card icon={Bell} title={briefing?.lead ?? 'Reading the quote…'} subtitle="Today">
            {!briefing && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Reading the quote, what needs attention and recent changes…</p>}
            {(waiting.length > 0 || (briefing?.attention?.length ?? 0) > 0) && (
              <ul className="grid gap-2">
                {waiting.map((r) => (
                  <li key={r.runId} className="flex items-center justify-between gap-3 rounded border border-blue-200 bg-blue-50 px-3 py-2">
                    <span className="text-blue-900"><span className="font-semibold">Waiting for you:</span> {r.title} <span className="rounded-full bg-white px-1.5 text-[11px] font-semibold text-brand">{r.statusWords}</span></span>
                    <button className={btn.neutral} disabled={busy} onClick={() => run(() => harness.run(r.runId))}>Open</button>
                  </li>
                ))}
                {(briefing?.attention ?? []).slice(0, 3).map((t) => (
                  <li key={t.key} className="flex items-center justify-between gap-3 rounded border border-amber-200 bg-amber-50 px-3 py-2">
                    <span className="flex items-center gap-2 text-amber-900"><AlertTriangle className="size-4" />{t.title}</span>
                    {t.ask && <button className={btn.neutral} disabled={busy} onClick={() => ask(t.ask!)}>Look into it</button>}
                  </li>
                ))}
              </ul>
            )}
          </Card>

          {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-3 text-red-800"><AlertTriangle className="mt-0.5 size-4" /> {error}</div>}
          {reply && <div className="rounded border border-blue-200 bg-blue-50 p-3 text-blue-900">{reply}</div>}
          {busy && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Working on it…</p>}

          {answers.map((a, i) => (
            <HarnessCard key={(a.result.runId ?? a.result.capability ?? '') + i} answer={a} busy={busy}
              onAnswer={(input, o, remember) => answerQuestion(a, input, o, remember)}
              onApply={() => a.result.runId && run(() => harness.apply(quoteId, a.result.runId!))}
              onDiscard={() => a.result.runId && run(() => harness.discard(quoteId, a.result.runId!))}
              onUndo={() => a.result.runId && run(() => harness.undo(quoteId, a.result.runId!))} />
          ))}
          {answers.length === 0 && briefing?.overviewCard && (
            <HarnessCard answer={{ kind: 'read', result: { status: '' }, card: briefing.overviewCard }} />
          )}
        </div>

        <aside className="grid content-start gap-4">
          {/* the assistant stays out of the way: one box and suggestions; answers appear on the page */}
          <Card icon={Sparkles} title="Ask" subtitle="About this quote, or what to change">
            <form onSubmit={(e) => { e.preventDefault(); ask(text); }} className="flex items-center gap-2">
              <input value={text} onChange={(e) => setText(e.target.value)} placeholder="For example: add BT Net 1G to the Leeds stores" className="w-full rounded border border-gray-300 px-2 py-1.5" />
              <button type="submit" className={btn.brand} disabled={busy || !text.trim()}>Ask</button>
            </form>
            <div className="flex flex-wrap gap-1.5">
              {SUGGESTIONS.map((s) => <button key={s} disabled={busy} onClick={() => ask(s)} className="rounded-full border border-gray-200 bg-white px-2.5 py-1 text-xs text-brand hover:border-brand hover:bg-blue-50/40">{s}</button>)}
            </div>
          </Card>

          <Card icon={LayoutGrid} title="What I can do" subtitle={`${changes.length} changes · ${views.length} views`}>
            <ul className="grid gap-1">
              {(showAll ? [...changes, ...views] : changes.slice(0, 3)).map((c) => (
                <li key={c.name}>
                  <button className="w-full rounded-lg border border-transparent px-2 py-1.5 text-left hover:border-gray-200 hover:bg-gray-50" onClick={() => setForm(c)}>
                    <span className="block font-medium text-gray-900">{c.label}</span>
                    <span className="line-clamp-2 text-xs text-gray-500">{c.description}</span>
                  </button>
                </li>
              ))}
            </ul>
            <button className="justify-self-start text-xs text-brand hover:underline" onClick={() => setShowAll(!showAll)}>{showAll ? 'Show less' : `Show all (${catalog.length})`}</button>
          </Card>

          <Card icon={History} title="Recent changes" subtitle="Every change is recorded and can be undone">
            {runs.length === 0 ? <p className="text-xs text-gray-500">No changes yet.</p> : (
              <ul className="grid gap-1">
                {runs.slice(0, 5).map((r) => (
                  <li key={r.runId}>
                    <button className="w-full rounded-lg px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => run(() => harness.run(r.runId))}>
                      <span className="block truncate text-gray-900">{r.title}</span>
                      <span className="text-xs text-gray-500">{r.statusWords} · {r.by}{r.via !== 'IDE' ? ` via ${r.via}` : ''}</span>
                    </button>
                  </li>
                ))}
              </ul>
            )}
          </Card>
        </aside>
      </main>

      {form && (
        <CapabilityForm capability={form} busy={busy} onClose={() => setForm(null)}
          onRun={(inputs) => { const c = form; setForm(null); run(() => (c.kind === 'Read' ? harness.read(quoteId, c.name, inputs) : harness.prepare(quoteId, c.name, inputs))); }} />
      )}
    </>
  );
}
