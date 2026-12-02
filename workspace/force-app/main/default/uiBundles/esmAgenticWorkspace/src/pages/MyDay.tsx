import { useEffect, useMemo, useRef, useState } from 'react';
import { AlertTriangle, ArrowRight, Bookmark, CalendarCheck, FilePlus2, FileText, Loader2, Search, Sparkles, Users, Wand2 } from 'lucide-react';
import { PlanFromDocument, PlanSteps, loadPlan, type SavedPlan } from './DocumentPlan';
import AskBox from './AskBox';
import AssistantPanel, { type ThreadEntry } from './AssistantPanel';
import { RailPanel, ThreePanels } from './Shell';
import ArtifactsPanel from './ArtifactsPanel';
import ProcessCard from './ProcessCard';
import NewQuoteCard, { DOCUMENT_GUIDE_NEW, isDocumentRequest, isNewQuoteRequest, type Typed } from './NewQuoteCard';
import type { Inbox, InboxItem, QuoteRow, SavedView } from '@/api/harness';
import { harness, WORKING } from '@/api/harness';
import type { Answer, Option } from '@/api/harness';
import MiddleAnswer from './MiddleAnswer';

/**
 * My day, before a quote is open, in the shape of the Revenue IDE home: a greeting with the one thing to start with, then one numbered row per
 * quote that needs the person (what needs doing, the monthly amount), and a box to ask about any quote. Built from the harness records,
 * ESM's discount approvals and the defined quote checks: a new check adds a new kind of item without code.
 */
export type Open = { quoteId: string; runId?: string; ask?: string; viewId?: string; design?: boolean; widget?: string; job?: string; compare?: boolean; form?: string; values?: Record<string, string> };

/** A question about offers rather than a quote: a price, a comparison, a what-if. */
const isOfferQuestion = (q: string) => /\b(compare|comparison|price of|prices? for|how much|cost of|what if|versus|vs\.?)\b/i.test(q);
const NOUN: Record<InboxItem['kind'], string> = { waiting: 'waiting for you', working: 'ESM is working on it', approval: 'discount approval', attention: 'needs a look' };

export default function MyDay({ onOpen, initialDoc }: { onOpen: (o: Open) => void; /** a new quote from a document asked for on a quote: My day opens on the document card with the guidance */ initialDoc?: string }) {
  const [inbox, setInbox] = useState<Inbox | null>(null);
  // a widget, job, new artifact or options chosen here first asks which quote it is for
  const [pickFor, setPickFor] = useState<{ widget?: string; job?: string; design?: boolean; compare?: boolean; form?: string; values?: Record<string, string>; label?: string } | null>(null);
  const [pickSearch, setPickSearch] = useState('');
  const [pickQuotes, setPickQuotes] = useState<QuoteRow[] | null>(null);
  useEffect(() => {
    if (!pickFor) return;
    const t = setTimeout(() => harness.quotes(pickSearch).then(setPickQuotes).catch(() => setPickQuotes([])), 200);
    return () => clearTimeout(t);
  }, [pickFor, pickSearch]);
  const [error, setError] = useState('');
  const [search, setSearch] = useState('');
  const [found, setFound] = useState<QuoteRow[] | null>(null);
  const [views, setViews] = useState<{ mine: SavedView[]; shared: SavedView[] }>({ mine: [], shared: [] });
  const [thread, setThread] = useState<ThreadEntry[]>(initialDoc ? [{ q: initialDoc, a: DOCUMENT_GUIDE_NEW, at: Date.now() }] : []);
  const threadRef = useRef<ThreadEntry[]>([]);
  useEffect(() => { threadRef.current = thread; }, [thread]);
  const [newQuote, setNewQuote] = useState(!!initialDoc);
  // the document view stands on its own; My day goes back (a plan in progress is kept)
  const [plan, setPlan] = useState<SavedPlan | null>(() => loadPlan(null));
  const [prepping, setPrepping] = useState(false);
  const load = () => harness.inbox().then(setInbox).catch((e) => setError(String(e.message ?? e)));
  /** Prepare work now, instead of waiting for tonight. */
  const prepNow = async () => {
    setPrepping(true);
    try {
      const r = await harness.prep();
      const n = r.prepared.length;
      setThread((t) => [...t.filter((x) => x.q !== 'Prepare my work now'), { q: 'Prepare my work now', at: Date.now(),
        a: n === 0 ? `Nothing new to prepare. I looked at ${r.quotes} quotes; ${r.alreadyWaiting} change${r.alreadyWaiting === 1 ? ' is' : 's are'} already waiting for you.`
          : `Prepared ${n} change${n === 1 ? '' : 's'} for you: ${r.prepared.slice(0, 3).map((p) => p.quoteName).join(', ')}${n > 3 ? ' and more' : ''}. Nothing is applied; each one waits for your review.` }]);
      await load();
    } catch (e: any) { setError(String(e.message ?? e)); } finally { setPrepping(false); }
  };
  useEffect(() => {
    load();
    harness.views().then(setViews).catch(() => undefined);
  }, []);
  useEffect(() => {
    if (!search.trim()) { setFound(null); return; }
    const t = setTimeout(() => harness.quotes(search).then(setFound).catch(() => undefined), 250);
    return () => clearTimeout(t);
  }, [search]);

  // one row per quote, the quotes with the most to do first
  const rows = useMemo(() => {
    const by = new Map<string, InboxItem[]>();
    (inbox?.items ?? []).forEach((i) => by.set(i.quoteId, [...(by.get(i.quoteId) ?? []), i]));
    const score = (g: InboxItem[]) => g.filter((i) => i.prepared).length * 10 + g.filter((i) => i.kind === 'waiting' || i.kind === 'approval').length * 3 + g.length;
    return [...by.values()].sort((a, b) => score(b) - score(a));
  }, [inbox]);
  const [allQuotes, setAllQuotes] = useState(false);
  const listed = useMemo(() => {
    const qs = [...(found ?? inbox?.quotes ?? [])] as (QuoteRow & { things?: number })[];
    if (found) return qs;
    // the same order as the list in the middle: the quote to start with first
    const rank = new Map(rows.map((g, i) => [g[0].quoteId, i] as [string, number]));
    return qs.sort((a, b) => (rank.get(a.id) ?? 999) - (rank.get(b.id) ?? 999));
  }, [found, inbox, rows]);
  const monthly = (quoteId: string) => {
    const q = inbox?.quotes.find((x) => x.id === quoteId) as (QuoteRow & { monthly?: number }) | undefined;
    return q?.monthly ? new Intl.NumberFormat(undefined, { style: 'currency', currency: (inbox as any)?.currency || 'EUR', maximumFractionDigits: 0 }).format(q.monthly) + '/mo' : '';
  };
  const first = (g: InboxItem[]): Open => ({ quoteId: g[0].quoteId, runId: g[0].runId, ask: g[0].runId ? undefined : g[0].ask });

  /** "What needs attention on Northgate?": find the quote named in the question and open it with the question. */
  // asking from the middle when the assistant is hidden opens it, so the answer is seen in the Thread
  const [openRight, setOpenRight] = useState(0);
  // a new quote asked for in the assistant: its own card in the middle (an existing quote is not opened for it)
  const [newAsk, setNewAsk] = useState<{ request: string; n: number } | null>(null);
  const [typedReply, setTypedReply] = useState<Typed | undefined>();
  /** an answer asked on My day (a price, a comparison, a question about your quotes): shown in the middle */
  const [centre, setCentre] = useState<{ answer: Answer; q: string } | null>(null);
  const say = (q: string, a: string) => setThread((t) => [...t, { q, a, at: Date.now() }]);
  /** Asked of ESM without a quote: the answer in the thread, followed while ESM works it out. */
  /** The thread line for an answer: where it is, or what is needed. */
  const lineFor = (a: Answer) => !a.result ? 'Answered in the middle.'
    : a.result.status === 'Question' ? 'One question first: answer it in the middle, or type the answer here.'
    : WORKING.has(a.result.status ?? '') ? 'ESM is working it out: it will show in the middle.'
    : `${(a.card?.title ?? 'The answer').replace(/[?:.]+$/, '')}: shown in the middle.`;
  /** Every answer is shown in the middle; the thread keeps the question and a line saying where the answer is. */
  const answerHere = async (q: string, run?: () => Promise<Answer>) => {
    const at = Date.now();
    const put = (a: Answer) => {
      if (!a.result && !a.reply) return;
      setCentre({ answer: a, q: centreQ.current ?? q }); setNewQuote(false); setArtifact(null); setTimeout(() => window.scrollTo({ top: 0, behavior: 'smooth' }), 50);
      setThread((t) => [...t.filter((x) => x.at !== at), { q, a: lineFor(a), at }]);
    };
    setThread((t) => [...t, { q, a: 'Working on it…', at }]);
    try {
      let a = await (run ? run() : harness.ask('', q)); put(a);
      for (let i = 0; i < 40 && a.kind === 'read' && a.result?.runId && WORKING.has(a.result.status ?? ''); i++) { await new Promise((r) => setTimeout(r, 3000)); a = await harness.run(a.result.runId); put(a); }
    } catch (e: any) { setThread((t) => [...t.filter((x) => x.at !== at), { q, a: 'Not done: ' + String(e.message ?? e), at }]); }
  };
  /** The question the answer in the middle is asking, answered (by a choice there, or typed in the assistant). */
  const centreQ = useRef<string | null>(null);
  /** The answer in the middle kept in an artifact, not tied to a quote (the question again for a written answer). */
  const saveAnswer = async (name: string, into?: string) => {
    const a = centre?.answer; if (!a) return;
    const w = (a.result?.capability ? { capability: a.result.capability, inputs: (a.result.inputs ?? {}) as Record<string, unknown> } : { question: centre!.q }) as { capability: string; inputs: Record<string, unknown> };
    if (into) await harness.addToArtifact(into, [w]); else await harness.saveArtifact('', undefined, name, [w], true);
    harness.views().then(setViews).catch(() => undefined);
  };
  /** An artifact that is not tied to a quote, opened in the middle: each answer worked out again, now. */
  const [artifact, setArtifact] = useState<{ id: string; name: string; items: { answer: Answer; q: string }[]; loading: boolean } | null>(null);
  const openArtifact = async (v: SavedView) => {
    setCentre(null); setNewQuote(false); setArtifact({ id: v.id, name: v.name, items: [], loading: true });
    try {
      const r = (await harness.openView('', v.id)) as any;
      const raw: any[] = r.kind === 'artifact' ? (r.widgets ?? []) : [r];
      const items = raw.map((w) => (w.question ? { answer: { reply: w.reply } as Answer, q: String(w.question) } : w.error ? { answer: { reply: 'Could not be worked out: ' + w.error } as Answer, q: String(w.capability ?? '') } : { answer: w as Answer, q: (w as Answer).card?.title ?? '' }));
      setArtifact({ id: v.id, name: v.name, items, loading: false });
      // answers ESM works out in the background: followed until ready
      items.forEach((it, i) => {
        const follow = async (a: Answer) => {
          for (let k = 0; k < 40 && a.result?.runId && WORKING.has(a.result.status ?? ''); k++) { await new Promise((res) => setTimeout(res, 3000)); a = await harness.run(a.result.runId); }
          setArtifact((x) => x && x.id === v.id ? { ...x, items: x.items.map((y, j) => (j === i ? { ...y, answer: a, q: a.card?.title ?? y.q } : y)) } : x);
        };
        if (it.answer.result?.runId && WORKING.has(it.answer.result.status ?? '')) follow(it.answer);
      });
    } catch (e: any) { setArtifact({ id: v.id, name: v.name, items: [{ answer: { reply: 'Could not open it: ' + String(e.message ?? e) } as Answer, q: v.name }], loading: false }); }
  };
  const answerCentre = (input: string, o: Option, typed?: string) => {
    const a = centre?.answer; const r = a?.result; if (!r?.capability) return;
    centreQ.current = centre!.q;
    const run = () => (a!.kind === 'read'
      ? harness.read('', r.capability!, { ...((r.inputs ?? {}) as Record<string, unknown>), [input]: o.value })
      : harness.prepare('', r.capability!, (r.inputs ?? {}) as Record<string, unknown>, { [input]: o.value }, undefined, r.runId));
    answerHere(typed ?? o.label, run).finally(() => { centreQ.current = null; });
  };
  const ask = async (q: string) => {
    if (!q.trim()) return;
    // a customer document: the document card opens in the middle, and the assistant says how to use it
    if (isDocumentRequest(q)) { setNewAsk(null); setNewQuote(true); say(q, DOCUMENT_GUIDE_NEW); return; }
    if (isNewQuoteRequest(q)) { setNewQuote(false); setNewAsk({ request: q, n: Date.now() }); say(q, 'Starting a new quote: it is in the middle.'); return; }
    // while the new quote waits on a question, what is typed is the answer
    if (newAsk) { setTypedReply({ text: q, n: Date.now() }); say(q, 'Answered in the new quote, in the middle.'); return; }
    // while the answer in the middle asks a question, what is typed is the answer
    const open = centre?.answer.result?.status === 'Question' ? centre.answer.result.questions?.[0] : undefined;
    if (open) {
      const hit = (open.options ?? []).find((o) => o.value !== null && (o.label.toLowerCase() === q.trim().toLowerCase() || String(o.value).toLowerCase() === q.trim().toLowerCase()));
      answerCentre(open.typed?.input ?? open.input, hit ?? ({ label: q.trim(), value: q.trim() } as Option), q.trim()); return;
    }
    const words = q.toLowerCase();
    const pool: QuoteRow[] = [...(inbox?.quotes ?? [])];
    // a quote named in full, or by a distinctive word of its name (not words every quote shares)
    const STOP = new Set(['quote', 'quotes', 'test', 'demo', 'site', 'sites', 'group', 'groups', 'retail', 'walkthrough', 'business', 'internet', 'offer', 'offers', 'with', 'from', 'what', 'which', 'show', 'have', 'need', 'needs']);
    const named = (x: QuoteRow) => words.includes(x.name.toLowerCase())
      || x.name.toLowerCase().split(/[\s\-–()]+/).map((w) => w.replace(/[^a-z0-9]/g, '')).filter((w) => w.length > 3 && !STOP.has(w)).some((w) => new RegExp(`\\b${w}\\b`).test(words));
    const hit: QuoteRow | undefined = isOfferQuestion(q) ? pool.find((x) => words.includes(x.name.toLowerCase())) : pool.find(named);
    if (hit) { setThread((t) => [...t, { q, a: `Opening ${hit.name}.`, at: Date.now() }]); onOpen({ quoteId: hit.id, ask: q }); return; }
    // what needs you today: the list in the middle, in a line
    if (/\b(need|needs|waiting|attention|today|my day|to do)\b/i.test(q) && !/\b(discount|approval|price|offer|template|promotion)s?\b/i.test(q)) {
      const top = rows.slice(0, 3).map((g) => `${g[0].quoteName} (${g.length})`).join(', ');
      const a = rows.length === 0 ? 'Nothing needs you today. Name a quote to ask about it.'
        : `${rows.reduce((n, g) => n + g.length, 0)} things need you across ${rows.length} quote${rows.length === 1 ? '' : 's'}: ${top}${rows.length > 3 ? ' and more' : ''}. They are listed in the middle; click one to open it, or name a quote to ask about it.`;
      setThread((t) => [...t.filter((x) => x.q !== q), { q, a, at: Date.now() }]);
      return;
    }
    // anything else: the assistant answers it (the catalogue, prices, comparisons, your quotes, how to)
    answerHere(q);
  };

  // My day always opens on My day; a plan in progress waits under New quote from a document
  const docView = newQuote;
  const left = (
    <nav className="grid min-w-0 grid-cols-[minmax(0,1fr)] content-start gap-4">
      <div className="grid gap-1">
        <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Today</p>
        <button onClick={() => setNewQuote(false)} className={`flex items-center gap-2 rounded-lg px-2 py-1.5 text-left ${!docView ? 'bg-blue-50/60 font-medium' : 'hover:bg-gray-50'}`}><CalendarCheck className={`size-4 ${!docView ? 'text-brand' : 'text-gray-500'}`} />My day</button>
        <button onClick={() => setNewQuote(true)} className={`flex items-center gap-2 rounded-lg px-2 py-1.5 text-left ${docView ? 'bg-blue-50/60 font-medium' : 'hover:bg-gray-50'}`}><FilePlus2 className={`size-4 shrink-0 ${docView ? 'text-brand' : 'text-gray-500'}`} /><span>New quote from a document{plan && !docView && <span className="block text-xs font-normal text-brand">Plan in progress</span>}</span></button>
      </div>
      <div className="grid gap-1">
        <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">Quotes</p>
        <label className="relative block"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
          <input aria-label="Search quote" value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search quote" className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" /></label>
        {listed.slice(0, allQuotes || found ? 25 : 8).map((q) => (
          <button key={q.id} onClick={() => onOpen({ quoteId: q.id })} title={q.name} className="flex items-center gap-2 rounded-lg px-2 py-1.5 text-left hover:bg-gray-50">
            <FileText className="size-4 shrink-0 text-gray-400" /><span className="min-w-0 flex-1 leading-snug">{q.name}</span>
            {'things' in q && (q as { things: number }).things > 0 && <span className="rounded-full bg-gray-100 px-1.5 text-[11px] font-medium text-gray-600" title="Things that need you">{(q as { things: number }).things}</span>}
          </button>
        ))}
        {!found && listed.length > 8 && <button className="justify-self-start px-2 text-xs text-brand hover:underline" onClick={() => setAllQuotes(!allQuotes)}>{allQuotes ? 'Show fewer' : `Show all (${listed.length})`}</button>}
      </div>
      <div className="grid gap-1">
        <p className="flex items-center gap-1.5 text-xs font-semibold uppercase tracking-wide text-gray-500"><Bookmark className="size-3.5" />Saved views</p>
        {views.mine.length === 0 ? <p className="px-2 text-xs text-gray-400">None yet. Use Save to artifact on an answer.</p> : views.mine.slice(0, 8).map((v) => (
          <button key={v.id} className="rounded-lg px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => (v.quoteId ? onOpen({ quoteId: v.quoteId, viewId: v.id }) : openArtifact(v))}>
            <span className="block leading-snug">{v.name}</span><span className="block truncate text-[11px] text-gray-500">{v.quoteId ? v.quoteName : 'Not tied to a quote'}{v.shared ? ' · shared' : ''}</span></button>
        ))}
      </div>
      {views.shared.filter((v) => v.quoteId).length > 0 && (<div className="grid gap-1">
        <p className="flex items-center gap-1.5 text-xs font-semibold uppercase tracking-wide text-gray-500"><Users className="size-3.5" />Shared with me</p>
        {views.shared.filter((v) => v.quoteId).slice(0, 6).map((v) => (
          <button key={v.id} className="rounded-lg px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => onOpen({ quoteId: v.quoteId!, viewId: v.id })}>
            <span className="block leading-snug">{v.name}</span><span className="text-[11px] text-gray-500">from {v.owner}</span></button>
        ))}
      </div>)}
    </nav>
  );

  const urgent = rows[0];
  const center = (
    <div className="mx-auto grid w-full max-w-3xl grid-cols-[minmax(0,1fr)] content-start gap-6 pb-28 pt-6 group-data-[full=true]/center:max-w-5xl">
      {centre && !newAsk && (
        <MiddleAnswer answer={centre.answer} q={centre.q} catalogue backLabel="Back to My day" onClose={() => setCentre(null)}
          onAnswer={(input, o) => answerCentre(input, o)} onNext={(n) => { if (n.ask) ask(n.ask); }}
          onSave={saveAnswer} artifacts={views.mine.filter((v) => !v.quoteId).map((v) => ({ id: v.id, name: v.name }))} />
      )}
      {artifact && !centre && !newAsk && (
        <section className="grid gap-3" aria-label="Artifact">
          <div className="flex items-center justify-between gap-2">
            <h2 className="text-lg font-bold">{artifact.name}</h2>
            <button className="inline-flex items-center gap-1 text-xs font-medium text-brand hover:underline" onClick={() => setArtifact(null)}>Back to My day</button>
          </div>
          <p className="text-xs text-gray-500">Not tied to a quote · worked out again now, with today's figures</p>
          {artifact.loading && <p className="text-sm text-gray-500">Working it out…</p>}
          {artifact.items.map((it, i) => (
            <MiddleAnswer key={i} bare answer={it.answer} q={it.q} catalogue backLabel="" onClose={() => undefined} onAnswer={() => undefined} />
          ))}
        </section>
      )}
      {newAsk && <NewQuoteCard key={newAsk.n} contextQuoteId="" request={newAsk.request} typed={typedReply}
        onLine={(line) => setThread((t) => [...t, { q: '', a: line, at: Date.now() }])}
        onCreated={(id) => {
          // the conversation that led to the quote goes with it: the new quote's Thread starts from it
          const since = newAsk?.n ?? 0;
          try { sessionStorage.setItem('esm.carry.' + id, JSON.stringify(threadRef.current.filter((t) => t.at >= since - 1000).map((t) => ({ q: t.q, a: t.a, at: t.at })))); } catch { /* no storage: the quote opens with an empty Thread */ }
          setNewAsk(null); onOpen({ quoteId: id });
        }} onClose={() => setNewAsk(null)} />}
      {newAsk || centre || artifact ? null : docView ? (<>
      {plan && <PlanSteps quoteId={null} saved={plan} onClose={() => { setPlan(null); setNewQuote(false); }} onQuoteCreated={(id) => { setPlan(null); onOpen({ quoteId: id }); }} />}
      {!plan && (
        <section className="grid gap-2">
          <div className="flex items-center justify-between"><h2 className="font-semibold">New quote from a customer document</h2><button className="text-xs text-gray-500 hover:underline" onClick={() => setNewQuote(false)}>Cancel</button></div>
          <PlanFromDocument quoteId={null} onPlan={(p) => { setPlan(p); }} />
        </section>
      )}
      </>) : (<>
      <div className="grid justify-items-center gap-4 text-center">
        <span className="inline-flex size-14 items-center justify-center rounded-2xl border border-gray-200 bg-white shadow-sm"><span className="inline-flex size-10 items-center justify-center rounded-xl bg-brand text-white"><Sparkles className="size-5" /></span></span>
        {!inbox && !error && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Looking across your quotes…</p>}
        {inbox && (
          <h1 className="text-2xl leading-snug text-gray-800">
            <span className="font-bold text-gray-900">{inbox.greeting},</span> {rows.length === 0 ? 'nothing needs you today.' : inbox.lead.replace(/\.$/, '') + '.'}
            {urgent && <><br />Start with <button className="font-bold text-gray-900 underline decoration-brand decoration-2 underline-offset-4" onClick={() => onOpen(first(urgent))}>{urgent[0].quoteName}</button>.</>}
          </h1>
        )}
        {inbox?.since && <p className="font-medium text-gray-700">{inbox.since}</p>}
        <p className="text-gray-600">Prepared from your recent quotes: changes waiting for you, work in progress, discount approvals and quote checks.</p>
        {(
          <span className="flex flex-wrap justify-center gap-2">
            <button className="inline-flex items-center gap-2 rounded-full border border-gray-300 bg-white px-4 py-1.5 text-sm hover:border-brand" onClick={() => setNewQuote(true)}><FilePlus2 className="size-4 text-brand" />New quote from a document</button>
            <button className="inline-flex items-center gap-2 rounded-full border border-gray-300 bg-white px-4 py-1.5 text-sm hover:border-brand disabled:opacity-60" disabled={prepping} onClick={prepNow}>
              {prepping ? <Loader2 className="size-4 animate-spin text-brand" /> : <Wand2 className="size-4 text-brand" />}{prepping ? 'Looking at your quotes…' : 'Prepare my work now'}</button>
          </span>
        )}
      </div>
      {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-3 text-red-800"><AlertTriangle className="mt-0.5 size-4" /> {error}</div>}
      <ol className="grid grid-cols-[minmax(0,1fr)] gap-2">
        {rows.map((g, n) => (
          <li key={g[0].quoteId}>
            <button onClick={() => onOpen(first(g))} className={`flex w-full items-center gap-4 rounded-xl border bg-white px-4 py-3 text-left shadow-sm hover:border-brand ${n === 0 ? 'border-brand/50 ring-2 ring-blue-100' : 'border-gray-200'}`}>
              <span className="w-4 text-gray-400">{n + 1}</span>
              <span className="min-w-0 flex-1">
                <span className="block truncate font-semibold text-gray-900">{g[0].quoteName}{g[0].account ? ` · ${g[0].account}` : ''}</span>
                <span className="block truncate text-gray-600">{g[0].prepared && g[0].why ? g[0].why : `${g[0].title}${g[0].detail ? ` (${g[0].detail})` : ` · ${NOUN[g[0].kind]}`}`}{g.length > 1 ? ` · and ${g.length - 1} more` : ''}</span>
                {g[0].prepared && <span className="mt-0.5 inline-flex items-center gap-1 rounded-full bg-blue-50 px-2 py-0.5 text-[11px] font-semibold text-brand"><Wand2 className="size-3" />Prepared for you: {g[0].title}</span>}
              </span>
              <span className="shrink-0 tabular-nums text-gray-700">{monthly(g[0].quoteId)}</span>
              <ArrowRight className="size-4 shrink-0 text-brand" />
            </button>
          </li>
        ))}
      </ol>
      <ProcessCard onOpenQuote={(id) => onOpen({ quoteId: id })} />
      </>)}
      <AskBox hideWhenPanelOpen placeholder={docView ? 'Ask about a quote' : 'Ask about a quote, for example "What needs attention on Northgate?"'} onAsk={(q) => { setOpenRight((n) => n + 1); ask(q); }}
        suggestions={urgent ? [`What needs attention on ${urgent[0].quoteName}?`, 'What is waiting for me?'] : []} />
    </div>
  );

  const right = (
    <AssistantPanel status={inbox ? `${rows.length} quote${rows.length === 1 ? '' : 's'} need you today` : 'Getting your day ready…'} thread={thread}
      activity={(inbox?.recent ?? []).map((r) => ({ runId: r.runId, title: `${r.title} · ${r.quoteName}`, status: '', statusWords: r.statusWords, by: 'you', via: 'IDE', when: r.when }))}
      suggestions={urgent ? [`What needs attention on ${urgent[0].quoteName}?`, 'What is waiting for me?'] : []}
      placeholder="Ask about a quote, or price and compare offers" onAsk={ask}
      onOpenRun={(id) => { const r = inbox?.recent.find((x) => x.runId === id); if (r) onOpen({ quoteId: r.quoteId, runId: r.runId }); }} />
  );

  const artifacts = (
    <ArtifactsPanel quoteId={null} mine={views.mine} shared={views.shared}
      onOpenView={(v) => (v.quoteId ? onOpen({ quoteId: v.quoteId, viewId: v.id }) : openArtifact(v))} onWidget={() => undefined}
      onJob={(j) => { if (j.steps.some((st) => st.step === 'document')) setNewQuote(true); }}
      onNew={(k) => { if (k === 'document') setNewQuote(true); }} onPickQuote={(then) => { setPickSearch(''); setPickQuotes(null); setPickFor(then); }} />
  );
  const picker = pickFor && (
    <div className="fixed inset-0 z-50 flex items-start justify-center bg-black/30 pt-24" onClick={() => setPickFor(null)}>
      <div className="grid w-96 gap-2 rounded-lg border border-gray-200 bg-white p-4 text-sm shadow-xl" onClick={(e) => e.stopPropagation()}>
        <p className="font-semibold">Which quote is it for?</p>
        <p className="text-xs text-gray-500">{pickFor.label ? `${pickFor.label}: the form opens on that quote, filled in.` : pickFor.widget ? 'The widget is added to a new canvas on that quote.' : pickFor.job ? 'The job starts on that quote.' : pickFor.compare ? 'The options are prepared on that quote.' : 'A new canvas opens on that quote.'}</p>
        <input autoFocus value={pickSearch} onChange={(e) => setPickSearch(e.target.value)} placeholder="Search quote" className="w-full rounded border border-gray-300 px-2 py-1.5" />
        <ul className="grid max-h-72 gap-0.5 overflow-y-auto">
          {pickQuotes === null && <li className="px-2 py-1 text-xs text-gray-500">Loading…</li>}
          {pickQuotes?.length === 0 && <li className="px-2 py-1 text-xs text-gray-500">No quote found.</li>}
          {(pickQuotes ?? []).slice(0, 15).map((q) => (
            <li key={q.id}><button className="w-full rounded px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => { const t = pickFor; setPickFor(null); onOpen({ quoteId: q.id, ...t }); }}>
              <span className="block truncate font-medium">{q.name}</span>{q.account && <span className="block truncate text-[11px] text-gray-500">{q.account}</span>}</button></li>
          ))}
        </ul>
        <button className="justify-self-end text-xs text-gray-500 hover:underline" onClick={() => setPickFor(null)}>Cancel</button>
      </div>
    </div>
  );
  return <>{picker}<ThreePanels left={<RailPanel firstLabel="My day" first={left} artifacts={artifacts} />} center={center} right={right} openRight={openRight} />
</>;
}
