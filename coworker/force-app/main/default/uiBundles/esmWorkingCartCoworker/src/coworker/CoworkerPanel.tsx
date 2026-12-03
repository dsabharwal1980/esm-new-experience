import type { Insight } from '@/api/coworker';
import { useEffect, useRef, useState } from 'react';
import { Sparkles, Send, X, Undo2, Eye, Loader2, Check, AlertTriangle, RefreshCw, Layers, Percent, Users, MapPin, Trash2, Paperclip, Upload, ArrowRight, Rocket, Package, Plus } from 'lucide-react';
import DocumentPlanCard from './DocumentPlanCard';
import type { Proposal } from '@/api/coworker';
import { BUSY } from '@/api/coworker';
import type { Turn } from './useCoworker';
import { btn } from '@/pages/ui';

const KIND = { cart: Layers, discount: Percent, group: Users, document_plan: MapPin, screen: ArrowRight } as const;
const SCREEN_ICON: Record<string, typeof Layers> = { finalOrders: Rocket, orders: Package, addSites: MapPin, locations: MapPin, discounts: Percent, newDeal: Plus };
const SCREEN_BUTTON: Record<string, string> = { finalOrders: 'Open Create Final Orders', orders: 'Open the Orders tab', addSites: 'Open Add sites', locations: 'Show on the Location tab', discounts: 'Open Discounts', newDeal: 'Open Create Enterprise Quote' };

/** A card that takes the user to the screen where they do it: nothing changes until they act there. */
function ScreenCard({ p }: { p: Proposal }) {
  const s = String(p.payload?.screen ?? '');
  const Icon = SCREEN_ICON[s] ?? ArrowRight;
  return (
    <section className="grid gap-2 rounded-lg border border-brand/40 bg-blue-50/50 p-3">
      <p className="flex items-center gap-2 text-sm font-semibold"><Icon className="size-4 text-brand" />{p.title}</p>
      {p.facts?.length > 0 && <ul className="grid gap-0.5 text-xs text-gray-700">{p.facts.map((f, i) => <li key={i}>{f}</li>)}</ul>}
      <button onClick={() => window.dispatchEvent(new CustomEvent('esm:screen', { detail: p.payload }))} className={btn.brand + ' w-fit py-1 text-xs'}>{SCREEN_BUTTON[s] ?? 'Open'}<ArrowRight className="size-3.5" /></button>
    </section>
  );
}
const START_STARTERS = [
  'Attach what the customer sent (RFP, email, site list)',
  'Create a quote for a customer on a new opportunity',
];
const STARTERS = [
  'Attach a site list or RFP (Excel, CSV, PDF)',
  'Add products for sites from an email',
  'The customer is asking for a discount',
  'What needs attention on this quote?',
];

/** Coworker button in the quote header: opens the panel; a small count only when something needs checking. */
/** The Coworker button. When something on the quote may need attention it says so in words ("1 to check"); hovering lists what. */
export function CoworkerButton({ open, count, working, onClick, items = [] }: { open: boolean; count: number; working: boolean; onClick: () => void; items?: string[] }) {
  const tip = count > 0
    ? `${count} thing${count === 1 ? '' : 's'} on this quote to check: ${items.join('; ')}. Open the coworker to see ${count === 1 ? 'it' : 'them'} (shortcut /).`
    : 'Coworker: prepares work you review and apply (shortcut /)';
  return (
    <button onClick={onClick} aria-pressed={open} title={tip} aria-label={count > 0 ? `Coworker, ${count} to check` : 'Coworker'}
      className={'inline-flex items-center gap-1.5 rounded-full border px-3 py-1.5 font-medium ' + (open ? 'border-brand bg-brand text-white' : 'border-gray-300 bg-white text-brand hover:bg-gray-50')}>
      {working ? <Loader2 className="size-3.5 animate-spin" /> : <Sparkles className="size-3.5" />}Coworker
      {count > 0 && !open && <span className="rounded-full bg-amber-100 px-2 text-[11px] font-semibold text-amber-900">{count} to check</span>}
    </button>
  );
}

function ProposalCard({ turn, p, onAct, onReview, onShow, inCart }: {
  turn: Turn; p: Proposal;
  onAct: (op: 'apply' | 'undo' | 'discard' | 'recheck', edits?: Record<string, string>) => void;
  onReview: () => void; onShow?: () => void;
  /** a working cart is open on screen: Review shows the plan here, in the card, without leaving the cart */
  inCart?: boolean;
}) {
  const Icon = KIND[p.kind] ?? Layers;
  const busy = BUSY.includes(p.state);
  const stale = p.stale && p.state === 'Open';
  const [editing, setEditing] = useState(false);
  /* an offer the coworker added to the cart open on screen: it is applied with that cart, from the screen */
  const inOpen = p.kind === 'cart' && p.payload?.inOpenCart === true;
  const [details, setDetails] = useState(false);
  const draft = p.kind === 'discount' ? (p.payload?.def?.reason ?? '') : p.kind === 'group' ? (p.payload?.name ?? '') : '';
  const [text, setText] = useState<string>(draft);
  const edits: Record<string, string> | undefined = text === draft ? undefined : p.kind === 'discount' ? { reason: text } : p.kind === 'group' ? { name: text } : undefined;
  const reviewLabel = p.kind === 'cart' ? 'Review' : p.kind === 'discount' ? 'Edit reason' : 'Rename';
  /* a custom discount: its button saves it and sends it to the deal desk; prices change only once it is approved and applied */
  const sentForApproval = p.kind === 'discount' && p.payload?.needsApproval === true && p.state === 'Applied';
  const tone = sentForApproval ? 'border-amber-300' : p.state === 'Applied' ? 'border-green-300' : p.state === 'Failed' ? 'border-red-300' : stale ? 'border-amber-300' : 'border-gray-200';
  return (
    <div className={`grid gap-2 rounded-md border bg-white p-3 shadow-sm ${tone} ${['Discarded', 'Undone'].includes(p.state) ? 'opacity-60' : ''}`}>
      <p className="flex items-start gap-2 font-semibold"><Icon className="mt-0.5 size-4 shrink-0 text-brand" /><span className="flex-1">{p.title}</span></p>
      <ul className="grid gap-0.5 text-xs text-gray-700">{(p.facts ?? []).slice(0, 5).map((f, i) => <li key={i} className={i === 2 ? 'font-medium tabular-nums text-gray-900' : 'tabular-nums'}>{f}</li>)}</ul>
      {onShow && (p.kind === 'cart' || p.kind === 'group') && !['Discarded', 'Undone', 'Expired', 'Discarding', 'Undoing'].includes(p.state) && ((p.payload?.memberIds?.length ?? 0) + (p.payload?.groupIds?.length ?? 0) > 0) && (
        <button onClick={onShow} className="inline-flex w-fit items-center gap-1 text-xs font-medium text-brand hover:underline"><MapPin className="size-3.5" />{inOpen ? `Show the cart's ${Number(p.payload?.locations ?? 0).toLocaleString()} locations` : <>Show {p.payload?.locations ? `these ${Number(p.payload.locations).toLocaleString()} locations` : 'these locations'} in the Location tab</>}</button>
      )}
      {details && p.kind === 'cart' && (
        <dl className="grid gap-1 rounded border border-gray-200 bg-gray-50 p-2 text-xs text-gray-700">
          {(p.facts ?? []).slice(5).map((f, i) => <dd key={i}>{f}</dd>)}
          {p.payload?.priceSteps && <><dt className="font-semibold text-gray-900">ESM price steps (a month, per location)</dt><dd className="tabular-nums">{p.payload.priceSteps}</dd></>}
          {p.payload?.promotionName && <><dt className="font-semibold text-gray-900">Promotion</dt><dd>{p.payload.promotionName}</dd></>}
          <dt className="font-semibold text-gray-900">Next</dt>
          <dd>{inOpen ? 'It is in the working cart on screen, with the cart\'s rules and prices. Change it there with Configure, Price or Adjust, then apply the whole cart with Apply on the screen. Discard here takes it out of the cart again.'
            : 'Apply on this card adds it to the quote for these locations. Nothing is on the quote until then.'}</dd>
        </dl>
      )}
      {editing && (p.kind === 'discount' || p.kind === 'group') && (
        <label className="grid gap-1 text-xs text-gray-600">{p.kind === 'discount' ? 'Reason for the approver' : 'Group name'}
          {p.kind === 'discount'
            ? <textarea value={text} onChange={(e) => setText(e.target.value)} rows={3} className="rounded border border-gray-300 p-2 text-sm text-gray-900" />
            : <input value={text} onChange={(e) => setText(e.target.value)} className="rounded border border-gray-300 px-2 py-1 text-sm text-gray-900" />}
        </label>
      )}
      {p.error && <p className="flex items-start gap-1.5 text-xs text-red-700"><AlertTriangle className="mt-0.5 size-3.5 shrink-0" />{p.error}</p>}
      {stale && <p className="flex items-start gap-1.5 text-xs text-amber-800"><AlertTriangle className="mt-0.5 size-3.5 shrink-0" />The quote changed since this was prepared.</p>}
      <div className="flex flex-wrap items-center gap-2">
        {busy && <span className="inline-flex items-center gap-1.5 text-xs text-gray-600"><Loader2 className="size-3.5 animate-spin" />{p.state === 'Applying' ? 'Applying…' : p.state === 'Undoing' ? 'Undoing…' : p.state === 'Checking' ? 'ESM is pricing it again…' : 'Discarding…'}</span>}
        {p.state === 'Open' && !stale && <>
          {inOpen ? <span className="inline-flex items-center gap-1 rounded-full bg-brand-light px-2 py-0.5 text-xs font-medium text-brand"><Check className="size-3" />In the working cart · apply it with the cart</span>
            : <button onClick={() => onAct('apply', edits)} className={btn.brand + ' py-1 text-xs'}><Check className="size-3.5" />{p.primary ?? 'Apply'}</button>}
          <button onClick={() => { if (p.kind !== 'cart') setEditing((x) => !x); else if (inOpen || inCart) { setDetails((x) => !x); if (inOpen) onReview(); } else onReview(); }} aria-expanded={p.kind === 'cart' && (inOpen || inCart) ? details : undefined} className={btn.neutral + ' py-1 text-xs'}><Eye className="size-3.5" />{p.kind === 'cart' && (inOpen || inCart) ? (details ? 'Hide plan' : 'Review') : reviewLabel}</button>
        </>}
        {stale && <button onClick={() => onAct('recheck')} className={btn.brand + ' py-1 text-xs'}><RefreshCw className="size-3.5" />Re-check</button>}
        {(p.state === 'Open' || p.state === 'Failed' || stale) && <button onClick={() => onAct('discard')} title={inOpen ? 'Take it out of the working cart' : undefined} className="ml-auto inline-flex items-center gap-1 text-xs text-gray-500 hover:text-gray-800"><Trash2 className="size-3" />{inOpen ? 'Remove from cart' : 'Discard'}</button>}
        {p.state === 'Applied' && <>
          {sentForApproval
            ? <span className="inline-flex items-center gap-1 rounded-full bg-amber-100 px-2 py-0.5 text-xs font-medium text-amber-900"><Check className="size-3" />Sent for approval</span>
            : <span className="inline-flex items-center gap-1 rounded-full bg-green-100 px-2 py-0.5 text-xs font-medium text-green-800"><Check className="size-3" />Applied{p.result?.fromScreen ? ' from the working cart' : ''}</span>}
          {!p.result?.fromScreen && <button onClick={() => onAct('undo')} className={btn.neutral + ' py-1 text-xs'}><Undo2 className="size-3.5" />Undo</button>}
        </>}
        {sentForApproval && <p className="basis-full text-xs text-gray-600">No price has changed. Once the deal desk approves it, open Discounts and click Apply to the quote.</p>}
        {p.state === 'Undone' && <span className="text-xs text-gray-600">Undone · the quote is as before</span>}
        {p.state === 'Discarded' && <span className="text-xs text-gray-600">{inOpen ? (p.expired ? 'Expired · the cart is as you left it' : 'Taken out of the working cart') : `${p.expired ? 'Expired' : 'Discarded'} · nothing changed`}</span>}
        {p.state === 'Failed' && !inOpen && <span className="text-xs text-red-700">Not applied · nothing changed</span>}
      </div>
      {turn.error && <p className="text-xs text-red-700">{turn.error}</p>}
    </div>
  );
}

/**
 * The coworker, beside the quote. Short replies, one card per proposal, one status line; the screens show the detail.
 * It never changes the quote: Apply on a card does, through the standard ESM operations.
 */
export default function CoworkerPanel({ open, onClose, turns, statusText, working, context, insights, onAsk, onInsight, onAct, onReview, onShow, onClear, onAttach, onAnswer, startPage, inCart }: {
  /** a working cart is open on screen */
  inCart?: boolean;
  /** the start page: no quote yet, the coworker helps create the Enterprise Quote */
  startPage?: boolean;
  open: boolean; onClose: () => void; turns: Turn[]; statusText: string | null; working: boolean;
  context: string; insights: Insight[];
  onAsk: (text: string) => void;
  /** a check is clicked: the screens open what it found (no AI) */
  onInsight?: (i: Insight) => void;
  onAct: (turn: Turn, p: Proposal, op: 'apply' | 'undo' | 'discard' | 'recheck', edits?: Record<string, string>) => void;
  onReview: (turn: Turn, p: Proposal) => void; onShow?: (p: Proposal) => void; onClear: () => void;
  onAttach: (file: File) => void; onAnswer: (turn: Turn, p: Proposal, answers: Record<string, string>) => Promise<void> | void;
}) {
  const fileRef = useRef<HTMLInputElement>(null);
  const [dragging, setDragging] = useState(false);
  const [text, setText] = useState('');
  const endRef = useRef<HTMLDivElement>(null);
  const inputRef = useRef<HTMLTextAreaElement>(null);
  useEffect(() => { endRef.current?.scrollIntoView({ block: 'end' }); }, [turns.length, statusText]);
  useEffect(() => { if (open) inputRef.current?.focus(); }, [open]);
  if (!open) return null;
  const pick = (f?: File | null) => { if (f && !working) onAttach(f); };
  const send = () => { if (!text.trim() || working) return; onAsk(text); setText(''); };
  return (
    <aside className="fixed inset-y-0 right-0 z-40 flex w-full max-w-[400px] flex-col border-l border-gray-200 bg-white shadow-xl xl:sticky xl:top-0 xl:z-auto xl:h-screen xl:shadow-none" aria-label="Coworker"
      onDragOver={(e) => { e.preventDefault(); setDragging(true); }} onDragLeave={() => setDragging(false)} onDrop={(e) => { e.preventDefault(); setDragging(false); pick(e.dataTransfer.files?.[0]); }}>
      {dragging && <div className="pointer-events-none absolute inset-2 z-10 grid place-items-center rounded-md border-2 border-dashed border-brand bg-brand-light/80 text-sm font-medium text-brand"><span className="flex items-center gap-2"><Upload className="size-4" />Drop a site list or RFP (Excel, CSV, PDF)</span></div>}
      <header className="flex items-center gap-2 border-b border-gray-200 px-4 py-3">
        <Sparkles className="size-4 text-brand" />
        <div className="flex-1"><h2 className="text-sm font-bold">Coworker</h2><p className="text-xs text-gray-500">Prepares as you; you apply.</p></div>
        {turns.length > 0 && <button onClick={onClear} className="text-xs text-gray-500 hover:text-gray-800">New conversation</button>}
        <button onClick={onClose} aria-label="Close coworker" className="rounded p-1 text-gray-500 hover:bg-gray-100"><X className="size-4" /></button>
      </header>
      {working && <div className="h-0.5 w-full overflow-hidden bg-brand-light"><div className="h-full w-1/3 animate-pulse bg-brand" /></div>}

      {turns.length > 0 && insights.length > 0 && (
        <div className="flex flex-wrap items-center gap-1.5 border-b border-gray-200 bg-amber-50/60 px-4 py-2">
          <span className="text-[11px] font-semibold uppercase tracking-wide text-amber-900">To check</span>
          {insights.slice(0, 4).map((i) => <button key={i.key} onClick={() => (onInsight ? onInsight(i) : i.ask && onAsk(i.ask))} title="Opens the screen with the matching filter" className="rounded-full border border-amber-300 bg-white px-2 py-0.5 text-[11px] text-gray-800 hover:border-brand hover:text-brand">{i.title}</button>)}
        </div>
      )}
      <div className="grid flex-1 content-start gap-4 overflow-y-auto overflow-x-hidden px-4 py-4 [&>*]:min-w-0">
        {turns.length === 0 && (
          <div className="grid gap-3 text-sm text-gray-700">
            <p>{startPage ? 'Tell me who the quote is for, or attach what the customer sent: an RFP, an email or a site list. I prepare the Enterprise Quote; you create it, and its sites follow onto the quote.' : 'Ask me to find sites, prepare products for them, draft a discount or explain a price. I prepare it; you review and apply.'}</p>
            {insights.length > 0 && (
              <div className="grid gap-1.5">
                <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">To check</p>
                {insights.slice(0, 3).map((i) => <button key={i.key} onClick={() => (onInsight ? onInsight(i) : i.ask && onAsk(i.ask))} className="rounded border border-gray-200 px-3 py-2 text-left text-xs hover:border-brand hover:bg-brand-light">{i.title}</button>)}
              </div>
            )}
            <div className="flex flex-wrap gap-1.5">{(startPage ? START_STARTERS : STARTERS).map((s) => <button key={s} onClick={() => { if (s === STARTERS[0] || s === START_STARTERS[0]) { fileRef.current?.click(); return; } if (s === STARTERS[1]) { setText('Add products for these sites: '); inputRef.current?.focus(); return; } onAsk(s); }} className="rounded-full border border-gray-300 px-2.5 py-1 text-xs text-gray-700 hover:border-brand hover:text-brand">{s}</button>)}</div>
          </div>
        )}
        {turns.map((t) => (
          <div key={t.id} className="grid gap-2">
            <p className="ml-10 justify-self-end whitespace-pre-wrap rounded-lg bg-brand px-3 py-2 text-sm text-white">{t.text}</p>
            {t.note && <p className="whitespace-pre-wrap text-sm text-gray-900">{t.note}</p>}
            {t.followUp && <button onClick={() => onAsk(t.followUp!)} disabled={working} className="justify-self-start rounded-full border border-gray-300 px-2.5 py-1 text-xs text-brand hover:border-brand">{t.followUp}</button>}
            {t.view?.reply && <p className="whitespace-pre-wrap text-sm text-gray-900">{t.view.reply}</p>}
            {t.view?.status === 'Failed' && !t.view.reply && <p className="text-sm text-red-700">Something went wrong on my side. Nothing on the quote changed; try again.</p>}
            {t.error && !t.view?.proposals.length && <p className="flex items-start gap-1.5 text-sm text-red-700"><AlertTriangle className="mt-0.5 size-4 shrink-0" />{t.error}</p>}
            {(t.view?.proposals ?? []).map((p) => p.kind === 'screen' ? <ScreenCard key={p.id} p={p} /> : p.kind === 'document_plan'
              ? <DocumentPlanCard key={p.id} p={p} onAnswer={(a) => onAnswer(t, p, a)} onAct={(op) => onAct(t, p, op)} />
              : <ProposalCard key={p.id} turn={t} p={p} onAct={(op, edits) => onAct(t, p, op, edits)} onReview={() => onReview(t, p)} onShow={onShow ? () => onShow(p) : undefined} inCart={inCart} />
            )}
          </div>
        ))}
        {statusText && <p className="flex items-center gap-2 text-xs text-gray-600"><Loader2 className="size-3.5 animate-spin" />{statusText}</p>}
        <div ref={endRef} />
      </div>

      <footer className="grid gap-2 border-t border-gray-200 p-3">
        {context && <span className="max-w-full justify-self-start truncate rounded-full bg-gray-100 px-2.5 py-0.5 text-[11px] text-gray-700" title={`What the coworker sees from the screen: ${context}`}>{context}</span>}
        <div className="flex items-end gap-2">
          <textarea ref={inputRef} value={text} onChange={(e) => setText(e.target.value)} rows={Math.min(6, Math.max(1, text.split('\n').length))}
            onKeyDown={(e) => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); send(); } }}
            placeholder={context.startsWith('Discounts · selected') ? 'Ask about this discount…' : context.startsWith('Discounts · drafting') ? 'Ask what this discount would do…' : context.startsWith('Discounts') ? 'Ask about the discounts…' : context.startsWith('Selected: ') ? 'Ask about the selected line…' : context.endsWith(' selected') ? `Ask about the ${context.replace(' selected', '')} selected…` : context.startsWith('Working cart · ') && !context.includes('Reviewing') ? 'Ask about these locations…' : 'Ask, or paste a site list…'}
            aria-label="Message the coworker" className="max-h-40 flex-1 resize-none rounded border border-gray-300 px-3 py-2 text-sm focus:border-brand focus:outline-none" />
          <input ref={fileRef} type="file" accept=".xlsx,.xls,.csv,.pdf" className="hidden" onChange={(e) => { pick(e.target.files?.[0]); e.target.value = ''; }} />
          <button onClick={() => fileRef.current?.click()} disabled={working} aria-label="Attach a site list or RFP" title="Attach a site list or RFP (Excel, CSV, PDF)" className={btn.neutral + ' h-9 px-2.5'}><Paperclip className="size-4" /></button>
          <button onClick={send} disabled={!text.trim() || working} aria-label="Send" className={btn.brand + ' h-9 px-2.5'}><Send className="size-4" /></button>
        </div>
        <p className="text-[11px] text-gray-500">Prices come from ESM. Nothing changes until you apply. Drop Excel, CSV or PDF here.</p>
      </footer>
    </aside>
  );
}
