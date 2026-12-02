import { useEffect, useMemo, useRef, useState } from 'react';
import { Bookmark, Briefcase, ChevronDown, ChevronRight, FilePlus2, GitCompare, LayoutGrid, ListChecks, Lock, Plus, Search, Share2, ShieldCheck, SlidersHorizontal, Trash2, Users } from 'lucide-react';
import type { Capability, Job, SavedView } from '@/api/harness';
import { harness } from '@/api/harness';

/**
 * The Artifacts panel: your artifacts and those shared with you, and "Get ready", the moments a seller prepares for (a customer call,
 * sending the quote, ordering). The widgets appear only while an artifact is being designed, as the pieces to add to it.
 * Jobs come from their definitions, so a new one appears here without code.
 */
const JOB_ICON: Record<string, typeof FilePlus2> = { 'file-plus': FilePlus2, sliders: SlidersHorizontal, shield: ShieldCheck, check: ListChecks, 'list-checks': ListChecks, 'git-compare': GitCompare };

type Props = {
  quoteId: string | null;
  mine: SavedView[]; shared: SavedView[];
  onOpenView: (v: SavedView) => void; onShare?: (v: SavedView) => void; onRemove?: (v: SavedView) => void;
  onWidget: (c: Capability) => void; onJob: (j: Job) => void; onNew: (kind: 'view' | 'document' | 'options') => void;
  /** On My day: choose the quote first, then carry on there. */
  onPickQuote?: (then: { widget?: string; job?: string; design?: boolean; compare?: boolean }) => void;
  /** An artifact is being designed: show the widgets to add to it. */
  designing?: boolean;
};

export default function ArtifactsPanel({ quoteId, mine, shared, onOpenView, onShare, onRemove, onWidget, onJob, onNew, onPickQuote, designing }: Props) {
  const [jobs, setJobs] = useState<Job[]>([]);
  const [widgets, setWidgets] = useState<Capability[]>([]);
  const [esm, setEsm] = useState(true);
  const [q, setQ] = useState('');
  const [menu, setMenu] = useState(false);
  const [open, setOpen] = useState<Record<string, boolean>>({ mine: true, jobs: true, widgets: true });
  const widgetsRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    harness.jobs().then(setJobs).catch(() => undefined);
    harness.catalogInfo().then((r) => { setWidgets(r.capabilities.filter((c) => c.kind === 'Read').sort((a, b) => (a.sort ?? 99) - (b.sort ?? 99))); setEsm(r.esmAccess); }).catch(() => undefined);
  }, []);
  const match = (t?: string) => !q.trim() || (t ?? '').toLowerCase().includes(q.trim().toLowerCase());
  const views = useMemo(() => mine.filter((v) => match(v.name)), [mine, q]);
  const fromOthers = useMemo(() => shared.filter((v) => match(v.name)), [shared, q]);
  const jobList = jobs.filter((j) => match(j.label) || match(j.description));
  const widgetList = widgets.filter((w) => match(w.label) || match(w.description));
  const lockOf = (needsQuote: boolean) => (needsQuote && !quoteId && !onPickQuote ? 'Open a quote first' : !esm ? 'Needs ESM access' : null);
  const pick = !quoteId && !!onPickQuote;
  const Section = ({ id, icon: Icon, title, count, children }: { id: string; icon: typeof Bookmark; title: string; count?: number; children: React.ReactNode }) => (
    <div className="grid gap-1">
      <button className="flex items-center gap-1.5 text-left text-sm font-semibold" onClick={() => setOpen((o) => ({ ...o, [id]: !o[id] }))}>
        {open[id] ? <ChevronDown className="size-3.5 text-gray-500" /> : <ChevronRight className="size-3.5 text-gray-500" />}<Icon className="size-4 text-gray-500" />
        <span className="flex-1">{title}</span>{count != null && <span className="text-xs font-normal text-gray-500">{count}</span>}
      </button>
      {open[id] && <div className="grid gap-0.5 border-l border-gray-200 pl-3 ml-1.5">{children}</div>}
    </div>
  );
  return (
    <div className="grid min-w-0 grid-cols-[minmax(0,1fr)] content-start gap-3">
      <p className="text-base font-bold">Artifacts</p>
      <div className="relative">
        <button className="flex w-full items-center justify-center gap-2 rounded-lg bg-gray-100 py-2 font-medium hover:bg-gray-200" onClick={() => setMenu(!menu)}><Plus className="size-4" />New artifact</button>
        {menu && (
          <div className="absolute left-0 right-0 top-full z-20 mt-1 grid gap-0.5 rounded-lg border border-gray-200 bg-white p-1 shadow-lg">
            <button disabled={!quoteId && !pick} className="rounded px-2 py-1.5 text-left hover:bg-gray-50 disabled:opacity-50" onClick={() => { setMenu(false); if (pick) { onPickQuote!({ design: true }); return; } setOpen((o) => ({ ...o, widgets: true })); widgetsRef.current?.scrollIntoView({ behavior: 'smooth' }); onNew('view'); }}>
              <span className="block font-medium">Design an artifact</span><span className="text-[11px] text-gray-500">{quoteId ? 'A page of widgets for this quote, with its live figures, to keep or share' : 'Built on one quote: choose the quote, then add widgets'}</span></button>
            <button className="rounded px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => { setMenu(false); window.dispatchEvent(new Event('esm-ask-general')); }}>
              <span className="block font-medium">Save a general answer</span>
              <span className="block text-[11px] leading-snug text-gray-500">Not about one quote (offers, a price, a comparison): ask the assistant, then click <b>Save to artifact</b> under the answer. It is kept without a quote and worked out again with today's figures each time you open it.</span>
            </button>
          </div>
        )}
      </div>
      <label className="relative block"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search" className="w-full rounded-lg border border-gray-300 py-1.5 pl-8 pr-2" /></label>

      {designing && (
      <div ref={widgetsRef}>
        <Section id="widgets" icon={LayoutGrid} title="Widgets to add" count={widgetList.length}>
          {widgetList.map((w) => {
            const lock = lockOf(true);
            return (
              <div key={w.name} className={`flex items-start gap-2 rounded px-1 py-1.5 ${lock ? 'opacity-60' : 'hover:bg-gray-50'}`}>
                <LayoutGrid className="mt-0.5 size-4 shrink-0 text-gray-500" />
                <span className="min-w-0 flex-1"><span className="block">{w.label}</span><span className="line-clamp-2 text-[11px] leading-snug text-gray-500" title={w.description}>{lock ?? w.description}</span></span>
                {lock ? <Lock className="mt-0.5 size-3.5 shrink-0 text-gray-400" /> : <button aria-label={`Add ${w.label}`} title={pick ? 'Choose the quote, then it is added to a new canvas' : 'Add to the canvas'} className="rounded p-0.5 text-brand hover:bg-blue-50" onClick={() => (pick ? onPickQuote!({ widget: w.name }) : onWidget(w))}><Plus className="size-4" /></button>}
              </div>
            );
          })}
        </Section>
      </div>
      )}
      <Section id="mine" icon={Bookmark} title="Your artifacts" count={views.length}>
        {views.length === 0 ? <p className="py-1 text-xs text-gray-500">{mine.length > 0 && q.trim() ? `None of your ${mine.length} artifacts matches "${q.trim()}".` : 'Nothing saved yet. Build one and save it here.'}</p> : views.map((v) => (
          <div key={v.id} className="group flex items-center gap-1 rounded px-1 py-1 hover:bg-gray-50">
            <button className="min-w-0 flex-1 text-left" onClick={() => onOpenView(v)}><span className="block truncate">{v.name}</span>
              <span className="text-[11px] text-gray-500">{v.allQuotes ? 'Not tied to a quote' : v.quoteName}{v.shared ? ' · shared' : ''}</span></button>
            {onShare && <button title="Share with people or groups" className={`rounded p-1 ${v.shared ? 'text-brand' : 'text-gray-400 opacity-0 group-hover:opacity-100'}`} onClick={() => onShare(v)}><Share2 className="size-3.5" /></button>}
            {onRemove && <button title="Remove" className="rounded p-1 text-gray-400 opacity-0 hover:text-red-700 group-hover:opacity-100" onClick={() => onRemove(v)}><Trash2 className="size-3.5" /></button>}
          </div>
        ))}
      </Section>
      <Section id="shared" icon={Users} title="Shared with me" count={fromOthers.length}>
        {fromOthers.length === 0 ? <p className="py-1 text-xs text-gray-500">Nothing yet.</p> : fromOthers.map((v) => (
          <button key={v.id} className="rounded px-1 py-1 text-left hover:bg-gray-50" onClick={() => onOpenView(v)}><span className="block truncate">{v.name}</span><span className="text-[11px] text-gray-500">from {v.owner}</span></button>
        ))}
      </Section>
      <Section id="jobs" icon={Briefcase} title="Get ready" count={jobList.length}>
        {jobList.map((j) => {
          const Icon = JOB_ICON[j.icon ?? ''] ?? ListChecks; const lock = lockOf(j.needsQuote);
          return (
            <button key={j.name} disabled={!!lock} className="flex gap-2 rounded px-1 py-1.5 text-left hover:bg-gray-50 disabled:opacity-60" onClick={() => (pick && j.needsQuote ? onPickQuote!({ job: j.name }) : onJob(j))} title={lock ?? (pick && j.needsQuote ? 'Choose the quote, then the job starts there' : undefined)}>
              <Icon className="mt-0.5 size-4 shrink-0 text-gray-500" />
              <span className="min-w-0"><span className="block">{j.label}</span><span className="block text-[11px] leading-snug text-gray-500" title={j.description}>{lock ?? j.description}</span></span>
            </button>
          );
        })}
      </Section>
    </div>
  );
}
