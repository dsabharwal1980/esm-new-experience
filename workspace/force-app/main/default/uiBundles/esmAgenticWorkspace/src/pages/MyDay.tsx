import { useEffect, useMemo, useState } from 'react';
import { AlertTriangle, ArrowRight, Bell, CheckCircle2, Clock, FileText, History, Loader2, MessageCircleQuestion, Percent, Search, Sparkles, type LucideIcon } from 'lucide-react';
import { Card, btn } from './ui';
import type { Inbox, InboxItem, QuoteRow } from '@/api/harness';
import { harness } from '@/api/harness';

/**
 * My day: what needs the salesperson before they open a quote. Across their recent quotes it shows, in one calm list grouped by quote,
 * the changes waiting for them, the work ESM is still doing, discounts waiting for approval and the quote checks that flag something,
 * each with one button that opens the quote at the right place. Then their quotes and recent changes.
 */
export type Open = { quoteId: string; runId?: string; ask?: string };

const KIND: Record<InboxItem['kind'], { icon: LucideIcon; tone: string; action: string }> = {
  waiting: { icon: MessageCircleQuestion, tone: 'border-blue-200 bg-blue-50 text-blue-900', action: 'Open' },
  working: { icon: Clock, tone: 'border-gray-200 bg-gray-50 text-gray-800', action: 'Follow' },
  approval: { icon: Percent, tone: 'border-amber-200 bg-amber-50 text-amber-900', action: 'See discounts' },
  attention: { icon: AlertTriangle, tone: 'border-amber-200 bg-amber-50 text-amber-900', action: 'Look into it' },
};

export default function MyDay({ onOpen }: { onOpen: (o: Open) => void }) {
  const [inbox, setInbox] = useState<Inbox | null>(null);
  const [error, setError] = useState('');
  const [search, setSearch] = useState('');
  const [found, setFound] = useState<QuoteRow[] | null>(null);
  useEffect(() => { harness.inbox().then(setInbox).catch((e) => setError(String(e.message ?? e))); }, []);
  useEffect(() => {
    if (!search.trim()) { setFound(null); return; }
    const t = setTimeout(() => harness.quotes(search).then(setFound).catch(() => undefined), 250);
    return () => clearTimeout(t);
  }, [search]);

  // one group per quote, the quotes with the most to do first; three items each at most
  const groups = useMemo(() => {
    const by = new Map<string, InboxItem[]>();
    (inbox?.items ?? []).forEach((i) => by.set(i.quoteId, [...(by.get(i.quoteId) ?? []), i]));
    return [...by.values()].sort((a, b) => b.length - a.length);
  }, [inbox]);

  return (
    <main className="mx-auto grid w-full max-w-6xl gap-4 p-6 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
      <section className="flex flex-wrap items-center gap-5 rounded-2xl border border-gray-200 bg-white p-6 shadow-sm lg:col-span-2">
        <span className="inline-flex size-12 items-center justify-center rounded-2xl bg-brand text-white"><Sparkles className="size-6" /></span>
        <div className="min-w-0 flex-1">
          <p className="text-xs text-gray-500">ESM Agentic Workspace · My day</p>
          <h1 className="text-xl font-bold">{inbox ? `${inbox.greeting}. ${inbox.lead}` : 'Getting your day ready…'}</h1>
          <p className="text-sm text-gray-600">Prepared from your recent quotes: changes waiting for you, work in progress, discount approvals and quote checks.</p>
        </div>
      </section>

      <div className="grid content-start gap-4">
        {error && <div className="flex items-start gap-2 rounded border border-red-200 bg-red-50 p-3 text-red-800"><AlertTriangle className="mt-0.5 size-4" /> {error}</div>}
        {!inbox && !error && <p className="flex items-center gap-2 text-gray-500"><Loader2 className="size-4 animate-spin" />Looking across your quotes…</p>}
        {inbox && groups.length === 0 && (
          <Card icon={CheckCircle2} title="Nothing needs you today" subtitle="Open a quote to keep working on it" />
        )}
        {groups.map((g) => (
          <Card key={g[0].quoteId} icon={FileText} title={g[0].quoteName} subtitle={`${g[0].account ?? ''} · ${g.length} ${g.length === 1 ? 'thing' : 'things'}`}
            actions={<button className={btn.neutral} onClick={() => onOpen({ quoteId: g[0].quoteId })}>Open quote</button>}>
            <ul className="grid gap-2">
              {g.slice(0, 3).map((i, n) => {
                const k = KIND[i.kind];
                return (
                  <li key={n} className={`flex items-center justify-between gap-3 rounded border px-3 py-2 ${k.tone}`}>
                    <span className="flex min-w-0 items-center gap-2"><k.icon className="size-4 shrink-0" />
                      <span className="truncate">{i.title}{i.detail && <span className="ml-2 rounded-full bg-white px-1.5 text-[11px] font-semibold">{i.detail}</span>}</span></span>
                    <button className={btn.neutral} onClick={() => onOpen({ quoteId: i.quoteId, runId: i.runId, ask: i.runId ? undefined : i.ask })}>{k.action}</button>
                  </li>
                );
              })}
            </ul>
            {g.length > 3 && <p className="text-xs text-gray-500">And {g.length - 3} more on this quote.</p>}
          </Card>
        ))}
      </div>

      <aside className="grid content-start gap-4">
        <Card icon={Search} title="Open a quote" subtitle="Your recent Enterprise Quotes">
          <label className="relative"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
            <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search quote" className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" /></label>
          <ul className="grid gap-1">
            {(found ?? inbox?.quotes ?? []).slice(0, 8).map((q) => (
              <li key={q.id}>
                <button onClick={() => onOpen({ quoteId: q.id })} className="flex w-full items-center gap-2 rounded-lg border border-gray-200 px-2.5 py-1.5 text-left hover:border-brand hover:bg-blue-50/40">
                  <FileText className="size-4 shrink-0 text-gray-400" />
                  <span className="min-w-0 flex-1"><span className="block truncate font-medium">{q.name}</span><span className="text-xs text-gray-500">{q.account} · {q.status}</span></span>
                  {'things' in q && (q as { things: number }).things > 0 && <span className="rounded-full bg-amber-100 px-1.5 text-[11px] font-semibold text-amber-900">{(q as { things: number }).things}</span>}
                  <ArrowRight className="size-4 shrink-0 text-brand" />
                </button>
              </li>
            ))}
          </ul>
        </Card>
        <Card icon={History} title="Recent changes" subtitle="Across your quotes">
          {(inbox?.recent ?? []).length === 0 ? <p className="text-xs text-gray-500">No changes yet.</p> : (
            <ul className="grid gap-1">
              {inbox!.recent.map((r) => (
                <li key={r.runId}>
                  <button className="w-full rounded-lg px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => onOpen({ quoteId: r.quoteId, runId: r.runId })}>
                    <span className="block truncate text-gray-900">{r.title}</span>
                    <span className="text-xs text-gray-500">{r.quoteName} · {r.statusWords}</span>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </Card>
        <Card icon={Bell} title="Prepared before you ask" subtitle="What My day looks for is defined as quote checks, so the business can add more without code" />
      </aside>
    </main>
  );
}
