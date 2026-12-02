import { useEffect, useState } from 'react';
import { ArrowLeft, ArrowUp, Bookmark, ChevronDown, ChevronUp, Eye, Loader2, Pencil, PenTool, Share2, Sparkles, X } from 'lucide-react';
import HarnessCard from './HarnessCard';
import { btn } from './ui';
import type { Answer } from '@/api/harness';
import { harness } from '@/api/harness';

/** the list with one widget moved to another place (the order is saved with the artifact) */
const move = <T,>(list: T[], from: number, to: number) => { if (to < 0 || to >= list.length) return list; const out = [...list]; const [w] = out.splice(from, 1); out.splice(to, 0, w); return out; };

/**
 * The design canvas, as in the Revenue IDE: an artifact built from widgets (the harness's views), from a job, or from a description.
 * It keeps each widget's recipe, so a saved artifact is rebuilt from the live quote every time it is opened. Artifacts hold views only;
 * changes stay in the quote view, where they are previewed and applied.
 */
export type Design = { id?: string; name: string; widgets: Answer[]; mode: 'design' | 'preview'; shared?: boolean; /** opened from answers in the thread: they are still there, so leaving loses nothing */ fromThread?: number };

type Props = {
  quoteId: string; quoteName?: string; account?: string; me?: string;
  design: Design; onChange: (d: Design) => void; onExit: () => void; exitLabel?: string; starters?: { label: string; onClick: () => void }[]; adding?: boolean; onSaved: (id: string) => void; onShare: (id: string, name: string) => void;
};

export default function DesignCanvas({ quoteId, quoteName, account, me, design, onChange, onExit, exitLabel, starters, adding, onSaved, onShare }: Props) {
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false); const [note, setNote] = useState(''); const [saving, setSaving] = useState(false);
  const editing = design.mode === 'design';
  const describe = async () => {
    const q = text.trim(); if (!q) return;
    setBusy(true); setNote('');
    try {
      const a = await harness.ask(quoteId, q);
      if (a.kind === 'read' && a.result.capability && a.card) { onChange({ ...design, widgets: [...design.widgets, a] }); setText(''); }
      else if (a.kind === 'change') setNote('That would change the quote. Artifacts hold views; make changes in the quote view, where they are previewed and applied.');
      else setNote(a.reply ?? 'I could not find a widget for that. Try the widgets on the left.');
    } catch (e: any) { setNote(String(e.message ?? e)); } finally { setBusy(false); }
  };
  // the first save asks for the name (a suggestion from the quote and the first widget); later saves keep it (rename in the title)
  const [naming, setNaming] = useState<{ name: string; all: boolean } | null>(null);
  const untitled = !design.name.trim() || design.name.trim() === 'Untitled artifact';
  const suggested = () => [quoteName, design.widgets[0]?.card?.title].filter(Boolean).join(' – ') || 'My artifact';
  const save = async (name = design.name, allQuotes = false) => {
    setSaving(true); setNote('');
    try {
      const v = await harness.saveArtifact(quoteId, design.id, name.trim(), design.widgets.map((w) => ({ capability: w.result.capability!, inputs: (w.result.inputs ?? {}) as Record<string, unknown> })), allQuotes);
      onChange({ ...design, id: v.id, name: name.trim() }); onSaved(v.id); setNaming(null); setSavedShape(shape({ ...design, name: name.trim() }));
      setNote(`Saved as "${name.trim()}" under Your artifacts. It rebuilds from the live quote each time you open it.`);
    } catch (e: any) { setNote(String(e.message ?? e)); } finally { setSaving(false); }
  };
  // what was last saved, so leaving with unsaved work asks first (a new canvas with widgets, or changes since the last save)
  const shape = (d: Design) => JSON.stringify({ n: d.name, w: d.widgets.map((w) => [w.result.capability, w.result.inputs]) });
  const [savedShape, setSavedShape] = useState<string | null>(design.id ? shape(design) : null);
  useEffect(() => { if (design.id && savedShape === null) setSavedShape(shape(design)); }, [design.id]);
  const unsaved = design.mode !== 'preview' && design.widgets.length > 0 && !(design.fromThread && !design.id && design.widgets.length === design.fromThread) && (!design.id || (savedShape !== null && savedShape !== shape(design)));
  const leave = () => { if (unsaved && !window.confirm(design.id ? 'Leave without saving your changes to this artifact?' : 'Leave without saving this artifact? Its widgets will be lost.')) return; onExit(); };
  const onSave = () => (design.id && !untitled ? save() : setNaming({ name: untitled ? suggested() : design.name, all: false }));
  return (
    <div className="grid h-full min-h-[480px] grid-rows-[auto_minmax(0,1fr)_auto] gap-0">
      {/* the header row holds the naming form too, so the form is never squeezed out by the widgets below */}
      <div>
      <div className="flex flex-wrap items-center justify-between gap-2 pb-4">
        <span className="flex items-center gap-3">
          <button onClick={leave} className="inline-flex items-center gap-1 text-gray-600 hover:text-gray-900"><ArrowLeft className="size-4" />{exitLabel ?? 'Exit'}</button>
          {/* one canvas: editable while you build; once saved, see it as the people you share it with will (read-only), and go back to edit */}
          {editing && design.id && <button onClick={() => onChange({ ...design, mode: 'preview' })} className="inline-flex items-center gap-1 text-sm text-brand hover:underline"><Eye className="size-3.5" />View as others see it</button>}
          {!editing && !design.shared && design.id && <button onClick={() => onChange({ ...design, mode: 'design' })} className="inline-flex items-center gap-1 text-sm text-brand hover:underline"><PenTool className="size-3.5" />Edit</button>}
          {!editing && <span className="text-xs text-gray-500">{design.shared ? 'Shared with you · read-only' : 'As others see it'}</span>}
        </span>
        <span className="flex gap-2">
          {editing && <button className={btn.neutral} disabled={saving || design.widgets.length === 0} onClick={onSave}><Bookmark className="mr-1 inline size-4" />{saving ? 'Saving…' : design.id ? 'Save changes' : 'Save artifact'}</button>}
          <button className={btn.neutral} disabled={!design.id} title={design.id ? 'Share with people or groups' : 'Save it first'} onClick={() => design.id && onShare(design.id, design.name)}><Share2 className="mr-1 inline size-4" />Share</button>
        </span>
      </div>

      {naming && (
        <form className="mb-3 grid gap-2 rounded-lg border border-blue-200 bg-blue-50/60 p-3 text-sm" onSubmit={(e) => { e.preventDefault(); if (naming.name.trim()) save(naming.name, naming.all); }}>
          <label className="grid gap-1 text-xs font-medium text-gray-700">Name the artifact
            <input autoFocus value={naming.name} onChange={(e) => setNaming({ ...naming, name: e.target.value })} className="rounded border border-gray-300 bg-white px-2 py-1.5 text-sm font-normal text-gray-900" />
          </label>
          <div className="flex flex-wrap items-center gap-3 text-xs text-gray-700">
            <label className="flex items-center gap-1.5"><input type="checkbox" checked={naming.all} onChange={(e) => setNaming({ ...naming, all: e.target.checked })} />For all my quotes (it opens on whichever quote you are on)</label>
            <span className="ml-auto flex gap-2"><button type="button" className={btn.neutral} onClick={() => setNaming(null)}>Cancel</button><button type="submit" className={btn.brand} disabled={saving || !naming.name.trim()}>Save</button></span>
          </div>
        </form>
      )}
      </div>
      <div className="overflow-y-auto rounded-xl bg-canvas bg-[radial-gradient(var(--color-gray-200)_1px,transparent_1px)] bg-[size:22px_22px] px-4 py-10">
        <div className="mx-auto grid max-w-4xl content-start gap-6">
          <p className="text-xs text-gray-500">{editing ? 'Designing as' : 'Viewing as'} {me ?? 'you'}{account ? ` · ${account}` : ''}{quoteName ? ` · ${quoteName}` : ''}</p>
          {editing && <p className="text-[11px] text-gray-500">Built on this quote: every widget shows its live figures. For an artifact not tied to a quote, save a general answer instead (ask on My day, then Save to artifact).</p>}
          {editing ? (
            <label className="-mt-3 flex items-center gap-2 border-b border-dashed border-gray-300 focus-within:border-brand" title="Click to rename">
              <input value={design.name} onChange={(e) => onChange({ ...design, name: e.target.value })} className="w-full bg-transparent text-3xl font-light tracking-tight text-gray-900 outline-none" aria-label="Artifact name" />
              <Pencil className="size-4 shrink-0 text-gray-400" />
            </label>)
            : <h1 className="-mt-3 text-3xl font-light tracking-tight text-gray-900">{design.name}</h1>}
          {design.widgets.length === 0 ? (
            <div className="grid justify-items-center gap-3 rounded-2xl border border-dashed border-gray-300 bg-white/80 p-14 text-center">
              <span className="inline-flex size-9 items-center justify-center rounded-lg bg-brand text-white"><Sparkles className="size-4" /></span>
              <p className="text-gray-600">Start with one of these: each is a live widget, read from {quoteName ?? 'the quote'} every time the artifact opens.</p>
              {editing && starters && starters.length > 0 && (
                <div className="flex flex-wrap justify-center gap-2">
                  {starters.map((st) => <button key={st.label} disabled={adding} onClick={st.onClick} className="rounded-full border border-gray-300 bg-white px-3 py-1.5 font-medium text-brand hover:border-brand hover:bg-blue-50 disabled:opacity-50">+ {st.label}</button>)}
                </div>
              )}
              <p className="text-xs text-gray-500">Or add any widget from Widgets to add on the left, or describe one in the box below.</p>
            </div>
          ) : design.widgets.map((w, i) => (
            <div key={`${w.result.capability ?? ""}:${JSON.stringify(w.result.inputs ?? {})}:${design.widgets.slice(0, i).filter((x) => x === w).length}`} className="relative">
              {editing && (
                <span className="absolute right-2 top-2 z-10 flex gap-1">
                  {design.widgets.length > 1 && <>
                    <button aria-label="Move this widget up" title="Move up" disabled={i === 0} onClick={() => onChange({ ...design, widgets: move(design.widgets, i, i - 1) })}
                      className="inline-flex size-7 items-center justify-center rounded-full border border-gray-200 bg-white text-gray-500 shadow-sm hover:text-brand disabled:opacity-30"><ChevronUp className="size-3.5" /></button>
                    <button aria-label="Move this widget down" title="Move down" disabled={i === design.widgets.length - 1} onClick={() => onChange({ ...design, widgets: move(design.widgets, i, i + 1) })}
                      className="inline-flex size-7 items-center justify-center rounded-full border border-gray-200 bg-white text-gray-500 shadow-sm hover:text-brand disabled:opacity-30"><ChevronDown className="size-3.5" /></button>
                  </>}
                  <button aria-label="Remove this widget" title="Remove" onClick={() => onChange({ ...design, widgets: design.widgets.filter((_, j) => j !== i) })}
                    className="inline-flex size-7 items-center justify-center rounded-full border border-gray-200 bg-white text-gray-500 shadow-sm hover:text-red-700"><X className="size-3.5" /></button>
                </span>
              )}
              <HarnessCard answer={w} />
            </div>
          ))}
        </div>
      </div>

      {editing && (
        <div className="mx-auto grid w-full max-w-3xl gap-1.5 pt-3">
          <p className="flex items-center gap-1.5 text-sm text-gray-600"><Sparkles className="size-3.5" />{note || (design.widgets.length === 0 ? 'Blank canvas: add a widget above or from the left, or describe one here.' : `${design.widgets.length} widget${design.widgets.length === 1 ? '' : 's'} on the canvas.`)}</p>
          <form onSubmit={(e) => { e.preventDefault(); describe(); }} className="flex items-center gap-2 rounded-2xl border border-gray-300 bg-white px-4 py-3 shadow-sm focus-within:border-brand">
            <input value={text} onChange={(e) => setText(e.target.value)} placeholder='Describe a widget, e.g. "show the price build for BT Net Managed" or "which sites are on copper?"' className="w-full bg-transparent outline-none" />
            <button type="submit" disabled={busy || !text.trim()} className="inline-flex size-8 items-center justify-center rounded-full bg-brand text-white disabled:bg-gray-300">{busy ? <Loader2 className="size-4 animate-spin" /> : <ArrowUp className="size-4" />}</button>
          </form>
          <p className="text-center text-[11px] text-gray-500">Widgets come from the catalog. Numbers come from the live quote.</p>
        </div>
      )}
      {!editing && note && <p className="pt-2 text-center text-sm text-brand">{note}</p>}
    </div>
  );
}
