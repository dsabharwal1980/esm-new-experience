import { useCallback, useEffect, useRef, useState } from 'react';
import { BUSY, coworker, type CoworkerContext, type CoworkerView, type Insight, type Proposal } from '@/api/coworker';
import { readFile } from './readFile';

/** note: an answer given by the screens themselves (no AI), with an optional follow-up question for the coworker */
export type Turn = { id: string; text: string; view?: CoworkerView; error?: string; note?: string; followUp?: string | null };

const key = (quoteId: string | null) => `esmCoworker:${quoteId ?? 'start'}`;
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
/* when a turn was added (its id is a letter and a timestamp) */
const tsOf = (t: Turn) => Number(t.id.slice(1)) || 0;
/* what is kept in this tab's storage for a quote; clearedAt marks New conversation, so no copy of the screens can bring older turns back */
type Saved = { v?: number; turns?: Turn[]; session?: { agentSessionId?: string | null; lastRequestId?: string | null }; clearedAt?: number };
/* conversations saved by an earlier version of the screens are not brought back, nor turns older than 8 hours */
const VERSION = 2;
const MAX_AGE = 8 * 3600e3;
const clearedKey = (q: string | null) => `esmCoworkerCleared:${q ?? 'start'}`;
/* when New conversation was last used for a quote: kept on its own, so no other copy of the screens can overwrite it */
const readCleared = (q: string | null) => { try { return Number(sessionStorage.getItem(clearedKey(q)) ?? 0) || 0; } catch { return 0; } };
const readSaved = (q: string | null): Saved | null => {
  try {
    const s = JSON.parse(sessionStorage.getItem(key(q)) ?? 'null') as Saved | null;
    const cleared = Math.max(readCleared(q), s?.clearedAt ?? 0, Date.now() - MAX_AGE);
    if (!s || s.v !== VERSION) return { turns: [], clearedAt: cleared };
    return { ...s, clearedAt: cleared };
  } catch { return null; }
};

/**
 * One conversation per quote: sends requests with what the user has open, follows the status line,
 * and keeps cards up to date while ESM applies, undoes or re-checks them in the background.
 */
export function useCoworker(quoteId: string | null, getContext: () => CoworkerContext | null, onQuoteChanged: () => void) {
  /* the conversation and the quote it belongs to: it is saved only under that quote, so switching quotes (or the start page) never copies it elsewhere */
  const [conv, setConv] = useState<{ q: string | null; turns: Turn[] }>({ q: quoteId, turns: [] });
  const turns = conv.q === quoteId ? conv.turns : [];
  const setTurns = useCallback((next: Turn[] | ((ts: Turn[]) => Turn[])) => setConv((c) => ({ q: c.q, turns: typeof next === 'function' ? next(c.turns) : next })), []);
  /* each New conversation starts a new generation; checks still running for an earlier one stop and never write back */
  const gen = useRef(0);
  const [busy, setBusy] = useState(false);
  const [insights, setInsights] = useState<Insight[]>([]);
  const session = useRef<{ agentSessionId?: string | null; lastRequestId?: string | null }>({});
  const alive = useRef(true);
  useEffect(() => () => { alive.current = false; }, []);

  const restored = useRef(false);
  /* New conversation for this quote: turns from before it are never shown or saved again (also when the screens are open twice in this tab) */
  const clearedAt = useRef(0);
  const afterClear = (ts: Turn[], at: number) => (at ? ts.filter((t) => tsOf(t) > at) : ts);
  /* restore the conversation for this quote (same browser tab) */
  useEffect(() => {
    try {
      let saved = readSaved(quoteId);
      /* the start page always starts fresh: an earlier conversation is kept only while one of its requests is still running */
      if (!quoteId && saved && !(saved.turns ?? []).some((t: Turn) => t.view && (t.view.status === 'Working' || !!t.view.statusText))) { sessionStorage.removeItem(key(null)); saved = null; }
      gen.current++;
      clearedAt.current = readCleared(quoteId);
      const kept = afterClear(saved?.turns ?? [], Math.max(clearedAt.current, saved?.clearedAt ?? 0));
      setConv({ q: quoteId, turns: kept }); session.current = kept.length ? saved?.session ?? {} : {}; restored.current = kept.length > 0;
    } catch { setConv({ q: quoteId, turns: [] }); session.current = {}; }
    if (quoteId) coworker.insights(quoteId).then((r) => setInsights(r.items)).catch(() => setInsights([])); else setInsights([]);
  }, [quoteId]);
  useEffect(() => {
    if (conv.q !== quoteId) return;
    try {
      /* another copy of the screens in this tab started a new conversation: follow it instead of writing the old turns back */
      const explicit = readCleared(conv.q);
      if (explicit > clearedAt.current) {
        clearedAt.current = explicit; gen.current++; session.current = {};
        const kept = afterClear(conv.turns, clearedAt.current);
        if (kept.length !== conv.turns.length) { setConv({ q: conv.q, turns: kept }); return; }
      }
      const turnsToKeep = afterClear(conv.turns, clearedAt.current).slice(-20);
      if (turnsToKeep.length) sessionStorage.setItem(key(conv.q), JSON.stringify({ v: VERSION, turns: turnsToKeep, session: session.current, clearedAt: clearedAt.current || undefined }));
      else sessionStorage.removeItem(key(conv.q));
    } catch { /* storage full: keep in memory */ }
  }, [conv, quoteId]);
  /* the same, straight away, when the other copy clears */
  useEffect(() => {
    const onStorage = (e: StorageEvent) => {
      if (e.storageArea !== sessionStorage || (e.key !== key(quoteId) && e.key !== clearedKey(quoteId))) return;
      const at = readCleared(quoteId);
      if (at > clearedAt.current) { clearedAt.current = at; gen.current++; session.current = {}; setBusy(false); setConv((c) => (c.q === quoteId ? { q: c.q, turns: afterClear(c.turns, at) } : c)); }
    };
    window.addEventListener('storage', onStorage);
    return () => window.removeEventListener('storage', onStorage);
  }, [quoteId]);

  /* after a refresh the restored cards fetch their latest state (and keep following work ESM is still doing) */
  useEffect(() => {
    if (!restored.current || !turns.length) return;
    restored.current = false;
    turns.filter((t) => t.view?.requestId).slice(-10).forEach((t) => { void follow(t.id, t.view!.requestId); });
  }, [quoteId, turns]);

  const patchTurn = (id: string, patch: Partial<Turn>, g = gen.current) => { if (g !== gen.current) return; setTurns((ts) => ts.map((t) => (t.id === id ? { ...t, ...patch } : t))); };

  const refreshInsights = useCallback(() => {
    if (quoteId) coworker.insights(quoteId).then((r) => setInsights(r.items)).catch(() => null);
  }, [quoteId]);
  /* a discount approved, rejected, applied or removed anywhere on the screens: To check is worked out again */
  useEffect(() => {
    window.addEventListener('esm:discounts-changed', refreshInsights);
    return () => window.removeEventListener('esm:discounts-changed', refreshInsights);
  }, [refreshInsights]);

  /** Polls one request until the reply is in and no card is still being worked on by ESM. */
  const follow = useCallback(async (turnId: string, requestId: string, notifyOnSettle = false) => {
    let changedQuote = false; let lastStates = '';
    const g = gen.current;
    for (let i = 0; i < 400 && alive.current && g === gen.current; i++) {
      let v: CoworkerView;
      try { v = await coworker.get(requestId); } catch (e: any) { patchTurn(turnId, { error: String(e.message ?? e) }, g); return; }
      if (g !== gen.current) return;
      patchTurn(turnId, { view: v }, g);
      const states = v.proposals.map((p) => p.state).join(',');
      if (states !== lastStates && /Applied|Undone/.test(states) && lastStates !== '') changedQuote = true;
      lastStates = states;
      const working = v.status === 'Working' || v.proposals.some((p) => BUSY.includes(p.state)) || !!v.statusText;
      if (!working) break;
      await sleep(i < 20 ? 900 : 2000);
    }
    if (changedQuote || notifyOnSettle) { onQuoteChanged(); refreshInsights(); }
  }, [onQuoteChanged, refreshInsights]);

  const ask = useCallback(async (text: string, extra?: Partial<CoworkerContext>) => {
    const base = getContext();
    const ctx = base && extra ? { ...base, ...extra } : base;
    if (!ctx || !text.trim()) return;
    const id = `t${Date.now()}`;
    const g0 = gen.current;
    setTurns((ts) => [...ts, { id, text: text.trim() }]);
    setBusy(true);
    try {
      const r = await coworker.ask(ctx, text.trim(), session.current.agentSessionId, session.current.lastRequestId);
      if (g0 !== gen.current) return;
      session.current.lastRequestId = r.requestId;
      patchTurn(id, { view: { requestId: r.requestId, name: '', status: 'Working', statusText: r.statusText ?? 'Reading your request…', proposals: [] } });
      await follow(id, r.requestId);
      const v = await coworker.get(r.requestId).catch(() => null);
      if (v?.agentSessionId && g0 === gen.current) session.current.agentSessionId = v.agentSessionId;
    } catch (e: any) {
      patchTurn(id, { error: String(e.message ?? e) });
    } finally { setBusy(false); }
  }, [getContext, follow]);

  /** On the start page: the file is read here and summarised for the coworker (who it is for, what it asks); its sites go to the quote once it exists. */
  const attachForStart = useCallback(async (file: File) => {
    try {
      const read = await readFile(file);
      const text = read.kind === 'text' ? read.text.slice(0, 6000)
        : `${read.rows.length} site rows. Columns: ${read.columns.join(', ')}. Sites: ` + read.rows.slice(0, 40).map((r) => [r.name, r.town, r.postcode, r.type, r.service].filter(Boolean).join(' / ')).join('; ');
      await ask(`Attached ${file.name}. Create the Enterprise Quote for it.`, { fileName: file.name, documentText: text });
    } catch (e: any) {
      setTurns((ts) => [...ts, { id: `t${Date.now()}`, text: `Attached ${file.name}`, error: String(e.message ?? e) }]);
    }
  }, [ask]);

  /** An attached file: read here (Excel/CSV rows, or PDF text), then the coworker sorts the sites and prepares one plan card. */
  const attach = useCallback(async (file: File) => {
    const ctx = getContext();
    if (!ctx) return;
    const id = `t${Date.now()}`;
    setTurns((ts) => [...ts, { id, text: `Attached ${file.name}` }]);
    setBusy(true);
    try {
      patchTurn(id, { view: { requestId: '', name: '', status: 'Working', statusText: `Reading ${file.name}…`, proposals: [] } });
      const read = await readFile(file);
      const r = await coworker.document(ctx.quoteId, file.name, read.kind === 'rows' ? { rows: read.rows } : { text: read.text });
      patchTurn(id, { view: { requestId: r.requestId, name: '', status: 'Working', statusText: r.statusText ?? 'Working on it…', proposals: [] } });
      await follow(id, r.requestId);
    } catch (e: any) {
      patchTurn(id, { view: undefined, error: String(e.message ?? e) });
    } finally { setBusy(false); }
  }, [getContext, follow]);

  /** The user's choices on a document plan card. */
  const answer = useCallback(async (turn: Turn, p: Proposal, answers: Record<string, string>) => {
    if (!turn.view) return;
    try { const v = await coworker.answers(turn.view.requestId, p.id, answers); patchTurn(turn.id, { view: v, error: undefined }); }
    catch (e: any) { patchTurn(turn.id, { error: String(e.message ?? e) }); }
  }, []);

  /** Apply / Undo / Discard / Re-check on a card; ESM works in the background and the card follows. */
  const act = useCallback(async (turn: Turn, p: Proposal, op: 'apply' | 'undo' | 'discard' | 'recheck', edits?: Record<string, string>) => {
    if (!turn.view) return;
    try {
      const v = await coworker.op(turn.view.requestId, p.id, op, edits);
      patchTurn(turn.id, { view: v, error: undefined });
      await follow(turn.id, turn.view.requestId, op === 'apply' || op === 'undo');
    } catch (e: any) { patchTurn(turn.id, { error: String(e.message ?? e) }); }
  }, [follow]);

  /** The user applied a reviewed cart from the working cart screen: record it on the card. */
  const markApplied = useCallback(async (requestId: string, pid: string) => {
    const v = await coworker.setState(requestId, pid, 'Applied', { fromScreen: true }).catch(() => null);
    if (v) setTurns((ts) => ts.map((t) => (t.view?.requestId === requestId ? { ...t, view: v } : t)));
  }, []);

  const recheck = useCallback(async (requestId: string, pid: string) => {
    const t = turns.find((x) => x.view?.requestId === requestId);
    const p = t?.view?.proposals.find((x) => x.id === pid);
    if (t && p && (p.state === 'Open' || p.state === 'Stale')) await act(t, p, 'recheck');
  }, [turns, act]);

  const clear = useCallback(() => {
    gen.current++; session.current = {}; restored.current = false; setBusy(false);
    clearedAt.current = Date.now();
    setConv({ q: quoteId, turns: [] });
    try { sessionStorage.setItem(clearedKey(quoteId), String(clearedAt.current)); sessionStorage.removeItem(key(quoteId)); } catch { /* ignore */ }
  }, [quoteId]);
  /* a check answered by the screens: shown in the conversation without calling the coworker */
  const note = useCallback((text: string, answer: string, followUp?: string | null) => { setTurns((ts) => [...ts, { id: 'n' + Date.now(), text, note: answer, followUp }]); }, []);

  const openProposals = turns.flatMap((t) => (t.view?.proposals ?? []).filter((p) => p.state === 'Open' && !p.stale).map((p) => ({ turn: t, p })));
  const working = busy || turns.some((t) => t.view && (t.view.status === 'Working' || !!t.view.statusText || t.view.proposals.some((p) => BUSY.includes(p.state))));
  const statusText = [...turns].reverse().find((t) => t.view?.statusText)?.view?.statusText ?? (busy ? 'Working on it…' : null);

  return { turns, ask, attach, attachForStart, answer, act, markApplied, recheck, clear, note, insights, refreshInsights, openProposals, working, statusText };
}
