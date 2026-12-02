import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Boxes, ChevronDown, ChevronRight, ExternalLink, PanelRightClose, PanelRightOpen, Layers, LogOut, Moon, Settings, ShieldCheck, Sparkles, Sun } from 'lucide-react';
import type { Me } from '@/api/harness';
import { harness } from '@/api/harness';

/** The workspace frame, as in the Revenue IDE: a top bar, a left panel with the person at the bottom, the canvas, and the assistant on the right. */

// the signed-in person, read once per page load
let mePromise: Promise<Me> | null = null;
function useMe() {
  const [me, setMe] = useState<Me | null>(null);
  useEffect(() => { (mePromise ??= harness.me()).then(setMe).catch(() => undefined); }, []);
  return me;
}

/** Light or dark, remembered on this device; follows the device setting until the person chooses. */
type Look = 'light' | 'dark';
function initialLook(): Look {
  const saved = localStorage.getItem('esmWorkspaceLook');
  return saved === 'dark' || saved === 'light' ? saved : window.matchMedia?.('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
}
function useLook(): [Look, (l: Look) => void] {
  const [look, setLook] = useState<Look>(initialLook);
  useEffect(() => { document.documentElement.classList.toggle('dark', look === 'dark'); }, [look]);
  return [look, (l) => { localStorage.setItem('esmWorkspaceLook', l); setLook(l); }];
}

/** The app runs on the org's app domain; settings and sign out live on the org's own domain. */
function orgUrl(path: string) {
  const h = window.location.hostname.replace(/--c\.(.*)my\.salesforce\.app$/, '.$1my.salesforce.com');
  return `https://${h}${path}`;
}

function Avatar({ me, size = 'size-9' }: { me: Me | null; size?: string }) {
  return <span className={`inline-flex ${size} shrink-0 items-center justify-center rounded-full bg-green-600 text-xs font-semibold text-white`}>{me?.initials ?? ''}</span>;
}

/** Top bar: show or hide the assistant panel (the quote takes the full width when it is hidden). */
function AssistantToggle() {
  const [open, setOpenState] = useState<boolean | null>(null);
  useEffect(() => { const h = (e: Event) => setOpenState((e as CustomEvent<boolean>).detail); window.addEventListener('esm-assistant-state', h); return () => window.removeEventListener('esm-assistant-state', h); }, []);
  if (open === null) return null;
  return (
    <button onClick={() => window.dispatchEvent(new Event('esm-assistant-toggle'))} title={open ? 'Hide the assistant: the quote gets the full width' : 'Show the assistant'}
      className={`hidden items-center gap-2 rounded-full border px-3 py-1 text-xs font-medium lg:inline-flex ${open ? 'border-gray-300 bg-white text-gray-700 hover:border-brand hover:text-brand' : 'border-brand bg-brand text-white hover:bg-brand-dark'}`}>
      {open ? <PanelRightClose className="size-3.5" /> : <PanelRightOpen className="size-3.5" />}{open ? 'Hide assistant' : 'Show assistant'}
    </button>
  );
}

export function TopBar({ onAssistant, onPickQuote }: { status?: string; onAssistant?: () => void; onPickQuote?: (quoteId: string) => void }) {
  // on a quote the chip opens the design canvas; elsewhere it first asks which quote the artifact is for
  const [picking, setPicking] = useState(false);
  const [search, setSearch] = useState('');
  const [quotes, setQuotes] = useState<{ id: string; name: string; account?: string }[] | null>(null);
  const box = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!picking) return;
    const t = setTimeout(() => harness.quotes(search).then(setQuotes).catch(() => setQuotes([])), 200);
    return () => clearTimeout(t);
  }, [picking, search]);
  useEffect(() => {
    if (!picking) return;
    const close = (e: MouseEvent) => { if (box.current && !box.current.contains(e.target as Node)) setPicking(false); };
    document.addEventListener('mousedown', close);
    return () => document.removeEventListener('mousedown', close);
  }, [picking]);
  // buttons that cannot do anything are not shown: on the design canvas (already designing; it has its own box) and on full-width
  // screens such as Add products, where the assistant panel stays closed
  const [layout, setLayout] = useState<{ wide: boolean; designing: boolean }>({ wide: false, designing: false });
  useEffect(() => { const h = (e: Event) => setLayout((e as CustomEvent<{ wide: boolean; designing: boolean }>).detail); window.addEventListener('esm-layout', h); return () => window.removeEventListener('esm-layout', h); }, []);
  const click = () => { if (onAssistant) onAssistant(); else if (onPickQuote) setPicking(!picking); };
  return (
    <header className="flex items-center justify-between border-b border-gray-200 bg-white px-4 py-2.5">
      <div className="flex items-center gap-2.5">
        <span className="inline-flex size-8 items-center justify-center rounded-md bg-brand text-white"><Sparkles className="size-4" /></span>
        <span className="text-base font-bold">ESM Agentic Workspace</span>
        <span className="rounded-full bg-blue-50 px-2 py-0.5 text-[11px] font-semibold text-brand">Preview</span>
      </div>
      <div ref={box} className="relative flex items-center gap-2">
        {!layout.wide && <AssistantToggle />}
        {!layout.designing && <button onClick={click} disabled={!onAssistant && !onPickQuote} title={onAssistant ? 'Open the design canvas' : 'Design an artifact: choose the quote first'}
          className="hidden cursor-pointer items-center gap-2 rounded-full border border-gray-200 bg-white px-3 py-1 text-xs text-gray-700 hover:border-brand sm:inline-flex">
          <Sparkles className="size-3.5 text-brand" />Design an artifact
        </button>}
        {picking && (
          <div className="absolute right-0 top-9 z-50 grid w-80 gap-2 rounded-lg border border-gray-200 bg-white p-3 text-sm shadow-lg">
            <p className="font-semibold">Design an artifact</p>
            <p className="text-xs text-gray-500">A page of widgets built on one quote, with its live figures. Which quote is it for?</p>
            <p className="rounded bg-blue-50 px-2 py-1.5 text-[11px] leading-snug text-blue-900"><b>Not about a quote?</b> For a general answer (offers, a price, a comparison), ask the assistant on My day, then click <b>Save to artifact</b> under the answer. It is kept without a quote and worked out again each time you open it.</p>
            <input autoFocus value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search quote" className="w-full rounded border border-gray-300 px-2 py-1.5" />
            <ul className="grid max-h-64 grid-cols-[minmax(0,1fr)] gap-0.5 overflow-y-auto overflow-x-hidden">
              {quotes === null && <li className="px-2 py-1 text-xs text-gray-500">Loading…</li>}
              {quotes?.length === 0 && <li className="px-2 py-1 text-xs text-gray-500">No quote found.</li>}
              {(quotes ?? []).slice(0, 12).map((q) => (
                <li key={q.id}><button className="w-full rounded px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => { setPicking(false); onPickQuote?.(q.id); }}>
                  <span className="block truncate font-medium">{q.name}</span>{q.account && <span className="block truncate text-[11px] text-gray-500">{q.account}</span>}</button></li>
              ))}
            </ul>
          </div>
        )}
      </div>
    </header>
  );
}

/** The person at the bottom of the left panel, with the gear: what the assistant may do, Salesforce settings, sign out. */
function UserCard() {
  const me = useMe();
  const [open, setOpen] = useState(false);
  const [modeOpen, setModeOpen] = useState(false);
  const [look, setLook] = useLook();
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!open) return;
    const close = (e: MouseEvent) => { if (!ref.current?.contains(e.target as Node)) setOpen(false); };
    document.addEventListener('mousedown', close);
    return () => document.removeEventListener('mousedown', close);
  }, [open]);
  if (!me) return null;
  return (
    <div ref={ref} className="relative border-t border-gray-200 p-3">
      {open && (
        <div className="absolute bottom-full left-3 right-3 mb-2 grid grid-cols-[minmax(0,1fr)] gap-1 [&_*]:min-w-0 rounded-lg border border-gray-200 bg-white p-1.5 text-sm shadow-lg">
          <p className="px-2 pt-1.5 text-[11px] font-semibold uppercase tracking-wide text-gray-500">Appearance</p>
          <div className="grid grid-cols-2 gap-1 rounded-lg bg-gray-100 p-1">
            {(['light', 'dark'] as const).map((l) => (
              <button key={l} onClick={() => setLook(l)} className={`inline-flex items-center justify-center gap-1.5 rounded-md py-1.5 ${look === l ? 'bg-white font-semibold shadow-sm' : 'text-gray-600'}`}>
                {l === 'light' ? <Sun className="size-4" /> : <Moon className="size-4" />}{l === 'light' ? 'Light' : 'Dark'}</button>
            ))}
          </div>
          <div className="mt-1 border-t border-gray-100 px-2 pb-1.5 pt-2"><p className="truncate font-semibold">{me.name}</p><p className="truncate text-xs text-gray-500">{me.email}</p></div>
          <button onClick={() => setModeOpen(!modeOpen)} className="flex items-center gap-2 rounded px-2 py-1.5 text-left text-xs text-gray-700 hover:bg-gray-50">
            <ShieldCheck className="size-4 shrink-0 text-green-600" /><span className="flex-1">Assistant: {me.mode}</span>{modeOpen ? <ChevronDown className="size-3.5" /> : <ChevronRight className="size-3.5" />}</button>
          {modeOpen && (
            <div className="grid gap-1 px-2 pb-1 text-xs" title="Your admin sets this">
              <p className={me.mode === 'Suggest' ? 'font-semibold text-brand' : 'text-gray-400'}>{me.mode === 'Suggest' ? '● ' : '○ '}Suggest: you apply every change</p>
              <p className={me.mode !== 'Suggest' ? 'font-semibold text-brand' : 'text-gray-400'}>{me.mode !== 'Suggest' ? '● ' : '○ '}Act within limits: small changes applied for you</p>
            </div>
          )}
          <a href={orgUrl('/lightning/settings/personal/PersonalInformation/home')} target="_blank" rel="noreferrer" className="flex items-center gap-2 rounded px-2 py-1.5 hover:bg-gray-50">
            <Settings className="size-4 shrink-0 text-gray-500" /><span className="flex-1">My settings</span><ExternalLink className="size-3.5 text-gray-400" /></a>
          <a href={orgUrl('/secur/logout.jsp')} target="_top" className="flex items-center gap-2 rounded px-2 py-1.5 text-red-700 hover:bg-red-50"><LogOut className="size-4 shrink-0" />Sign out</a>
        </div>
      )}
      <div className="flex items-center gap-3">
        <Avatar me={me} />
        <span className="grid min-w-0 flex-1 leading-tight"><span className="truncate font-semibold">{me.name}</span><span className="truncate text-xs text-gray-500">{me.title}</span></span>
        <button aria-label="Settings" onClick={() => setOpen(!open)} className={`inline-flex size-8 items-center justify-center rounded-md text-gray-500 hover:bg-gray-100 ${open ? 'bg-gray-100' : ''}`}>
          {open ? <ChevronDown className="size-4" /> : <Settings className="size-4" />}
        </button>
      </div>
    </div>
  );
}

export function ThreePanels({ left, center, right, wide, openRight, ownScroll }: { left: ReactNode; center: ReactNode; right: ReactNode; wide?: boolean; openRight?: number; /** the middle scrolls itself (the design canvas); otherwise the middle scrolls */ ownScroll?: boolean }) {
  // the assistant panel can be folded away so the centre has the room; the choice is kept, and it starts folded on a smaller screen
  const [rightOpen, setRightOpen] = useState<boolean>(() => {
    const saved = typeof localStorage !== 'undefined' ? localStorage.getItem('esm.assistantOpen') : null;
    return saved != null ? saved === '1' : typeof window === 'undefined' || window.innerWidth >= 1280;
  });
  const setOpen = (v: boolean) => { setRightOpen(v); try { localStorage.setItem('esm.assistantOpen', v ? '1' : '0'); } catch { /* private mode */ } };
  // the top bar's Show / Hide assistant button
  const rightOpenRef = useRef(rightOpen); rightOpenRef.current = rightOpen;
  useEffect(() => { const t = () => setOpen(!rightOpenRef.current); window.addEventListener('esm-assistant-toggle', t); return () => window.removeEventListener('esm-assistant-toggle', t); }, []);
  // "Save a general answer": the assistant opens (if it was hidden) and its box is ready for a general question
  useEffect(() => {
    const g = () => { const was = rightOpenRef.current; setOpen(true); setTimeout(() => window.dispatchEvent(new Event('esm-ask-general-focus')), was ? 0 : 350); };
    window.addEventListener('esm-ask-general', g); return () => window.removeEventListener('esm-ask-general', g);
  }, []);
  useEffect(() => { window.dispatchEvent(new CustomEvent('esm-assistant-state', { detail: !wide && rightOpen })); }, [rightOpen, wide]);
  useEffect(() => { window.dispatchEvent(new CustomEvent('esm-layout', { detail: { wide: !!wide, designing: !!ownScroll } })); return () => { window.dispatchEvent(new CustomEvent('esm-layout', { detail: { wide: false, designing: false } })); }; }, [wide, ownScroll]);
  // it opens again only when the person asks for it (openRight changes when they choose to ask the assistant)
  useEffect(() => { if (openRight) setRightOpen(true); }, [openRight]);
  const cols = wide || !rightOpen ? 'lg:grid-cols-[270px_minmax(0,1fr)]' : 'lg:grid-cols-[270px_minmax(0,1fr)_340px]';
  return (
    <div className={`grid min-h-0 flex-1 grid-cols-1 overflow-x-hidden ${cols} lg:overflow-hidden`}>
      <aside className="flex min-h-0 min-w-0 flex-col overflow-hidden border-r border-gray-200 bg-white">
        <div className="min-h-0 flex-1 overflow-y-auto p-3 [&_*]:min-w-0">{left}</div>
        <UserCard />
      </aside>
      <section data-full={!wide && !rightOpen ? 'true' : 'false'} className={`group/center min-h-0 min-w-0 bg-canvas p-5 ${ownScroll ? 'lg:overflow-hidden' : 'lg:overflow-y-auto'}`}>{center}</section>
      {!wide && rightOpen && (
        <aside className="relative flex min-h-0 min-w-0 flex-col overflow-hidden border-l border-gray-200 bg-white [&_*]:min-w-0">
          <button aria-label="Hide the assistant" title="Hide the assistant: the quote gets the full width" onClick={() => setOpen(false)}
            className="absolute right-3 top-3 z-10 hidden items-center gap-1.5 rounded-md border border-brand bg-white px-2 py-1 text-xs font-medium text-brand hover:bg-blue-50 lg:inline-flex"><PanelRightClose className="size-4" />Hide</button>
          {right}
        </aside>
      )}
    </div>
  );
}

/** The left rail, as in the Revenue IDE: the quote (or My day) panel, and the Artifacts panel. */
export function RailPanel({ first, artifacts, firstLabel, focusArtifacts }: { first: ReactNode; artifacts: ReactNode; firstLabel: string; focusArtifacts?: boolean }) {
  const [tab, setTab] = useState<'first' | 'artifacts'>('first');
  // while an artifact is designed, the panel shows the widgets to add to it
  useEffect(() => { if (focusArtifacts) setTab('artifacts'); }, [focusArtifacts]);
  const rail = (t: 'first' | 'artifacts', Icon: typeof Layers, label: string) => (
    <button aria-label={label} title={label} onClick={() => setTab(t)}
      className={`inline-flex size-9 items-center justify-center rounded-lg ${tab === t ? 'bg-blue-50 text-brand ring-1 ring-brand' : 'text-gray-500 hover:bg-gray-100'}`}><Icon className="size-4" /></button>
  );
  return (
    <div className="flex min-w-0 gap-2">
      <div className="grid content-start gap-2 border-r border-gray-100 pr-2">{rail('first', Layers, firstLabel)}{rail('artifacts', Boxes, 'Artifacts')}</div>
      <div className="min-w-0 flex-1">{tab === 'first' ? first : artifacts}</div>
    </div>
  );
}
