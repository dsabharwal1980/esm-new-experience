import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Boxes, ChevronDown, ExternalLink, Layers, LogOut, Moon, Settings, ShieldCheck, Sparkles, Sun } from 'lucide-react';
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

export function TopBar({ status, onAssistant }: { status?: string; onAssistant?: () => void }) {
  return (
    <header className="flex items-center justify-between border-b border-gray-200 bg-white px-4 py-2.5">
      <div className="flex items-center gap-2.5">
        <span className="inline-flex size-8 items-center justify-center rounded-md bg-brand text-white"><Sparkles className="size-4" /></span>
        <span className="text-base font-bold">ESM Agentic Workspace</span>
        <span className="rounded-full bg-blue-50 px-2 py-0.5 text-[11px] font-semibold text-brand">Preview</span>
      </div>
      <div className="flex items-center gap-2">
        <button onClick={onAssistant} disabled={!onAssistant} title={onAssistant ? 'Open the design canvas' : 'Open a quote to design an artifact'}
          className="hidden items-center gap-2 rounded-full border border-gray-200 bg-white px-3 py-1 text-xs text-gray-700 hover:border-brand enabled:cursor-pointer sm:inline-flex">
          <Sparkles className="size-3.5 text-brand" />Assistant · ESM harness<span className="size-2 rounded-full bg-green-500" title={status ?? 'Ready'} />
        </button>
      </div>
    </header>
  );
}

/** The person at the bottom of the left panel, with the gear: what the assistant may do, Salesforce settings, sign out. */
function UserCard() {
  const me = useMe();
  const [open, setOpen] = useState(false);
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
          <p className="flex items-center gap-2 rounded px-2 py-1.5 text-xs text-gray-700"><ShieldCheck className="size-4 shrink-0 text-green-600" />Assistant: {me.mode}</p>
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

export function ThreePanels({ left, center, right, wide }: { left: ReactNode; center: ReactNode; right: ReactNode; wide?: boolean }) {
  return (
    <div className={`grid min-h-0 flex-1 grid-cols-1 overflow-x-hidden ${wide ? 'lg:grid-cols-[270px_minmax(0,1fr)]' : 'lg:grid-cols-[270px_minmax(0,1fr)_340px]'} lg:overflow-hidden`}>
      <aside className="flex min-h-0 min-w-0 flex-col overflow-hidden border-r border-gray-200 bg-white">
        <div className="min-h-0 flex-1 overflow-y-auto p-3 [&_*]:min-w-0">{left}</div>
        <UserCard />
      </aside>
      <section className={`min-h-0 min-w-0 bg-canvas p-5 ${wide ? 'lg:overflow-hidden' : 'lg:overflow-y-auto'}`}>{center}</section>
      {!wide && <aside className="flex min-h-0 min-w-0 flex-col overflow-hidden border-l border-gray-200 bg-white [&_*]:min-w-0">{right}</aside>}
    </div>
  );
}

/** The left rail, as in the Revenue IDE: the quote (or My day) panel, and the Artifacts panel. */
export function RailPanel({ first, artifacts, firstLabel }: { first: ReactNode; artifacts: ReactNode; firstLabel: string }) {
  const [tab, setTab] = useState<'first' | 'artifacts'>('first');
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
