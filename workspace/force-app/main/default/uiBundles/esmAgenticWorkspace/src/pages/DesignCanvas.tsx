import { useState } from 'react';
import { ArrowLeft, ArrowUp, Bookmark, Eye, Loader2, PenTool, Share2, Sparkles, X } from 'lucide-react';
import HarnessCard from './HarnessCard';
import { btn } from './ui';
import type { Answer } from '@/api/harness';
import { harness } from '@/api/harness';

/**
 * The design canvas, as in the Revenue IDE: an artifact built from widgets (the harness's views), from a job, or from a description.
 * It keeps each widget's recipe, so a saved artifact is rebuilt from the live quote every time it is opened. Artifacts hold views only;
 * changes stay in the quote view, where they are previewed and applied.
 */
export type Design = { id?: string; name: string; widgets: Answer[]; mode: 'design' | 'preview'; shared?: boolean };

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
  const save = async () => {
    setSaving(true); setNote('');
    try {
      const v = await harness.saveArtifact(quoteId, design.id, design.name, design.widgets.map((w) => ({ capability: w.result.capability!, inputs: (w.result.inputs ?? {}) as Record<string, unknown> })));
      onChange({ ...design, id: v.id }); onSaved(v.id); setNote('Saved. It rebuilds from the live quote each time you open it.');
    } catch (e: any) { setNote(String(e.message ?? e)); } finally { setSaving(false); }
  };
  return (
    <div className="grid h-full min-h-[480px] grid-rows-[auto_minmax(0,1fr)_auto] gap-0">
      <div className="flex flex-wrap items-center justify-between gap-2 pb-4">
        <span className="flex items-center gap-3">
          <button onClick={onExit} className="inline-flex items-center gap-1 text-gray-600 hover:text-gray-900"><ArrowLeft className="size-4" />{exitLabel ?? 'Exit'}</button>
          <span className="flex rounded-full bg-gray-100 p-0.5 text-sm">
            {(['design', 'preview'] as const).map((m) => (
              <button key={m} onClick={() => onChange({ ...design, mode: m })} className={`inline-flex items-center gap-1.5 rounded-full px-3 py-1 ${design.mode === m ? 'bg-white font-semibold shadow-sm' : 'text-gray-600'}`}>
                {m === 'design' ? <PenTool className="size-3.5" /> : <Eye className="size-3.5" />}{m === 'design' ? 'Design' : 'Preview'}</button>
            ))}
          </span>
        </span>
        <span className="flex gap-2">
          <button className={btn.neutral} disabled={saving || design.widgets.length === 0} onClick={save}><Bookmark className="mr-1 inline size-4" />{saving ? 'Saving…' : 'Save artifact'}</button>
          <button className={btn.neutral} disabled={!design.id} title={design.id ? 'Share with people or groups' : 'Save it first'} onClick={() => design.id && onShare(design.id, design.name)}><Share2 className="mr-1 inline size-4" />Share</button>
        </span>
      </div>

      <div className="overflow-y-auto rounded-xl bg-canvas bg-[radial-gradient(var(--color-gray-200)_1px,transparent_1px)] bg-[size:22px_22px] px-4 py-10">
        <div className="mx-auto grid max-w-4xl content-start gap-6">
          <p className="text-xs text-gray-500">{editing ? 'Designing as' : 'Viewing as'} {me ?? 'you'}{account ? ` · ${account}` : ''}{quoteName ? ` · ${quoteName}` : ''}</p>
          {editing ? <input value={design.name} onChange={(e) => onChange({ ...design, name: e.target.value })} className="-mt-3 w-full bg-transparent text-3xl font-light tracking-tight text-gray-900 outline-none" aria-label="Artifact name" />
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
            <div key={i} className="relative">
              {editing && <button aria-label="Remove this widget" title="Remove" onClick={() => onChange({ ...design, widgets: design.widgets.filter((_, j) => j !== i) })}
                className="absolute right-2 top-2 z-10 inline-flex size-7 items-center justify-center rounded-full border border-gray-200 bg-white text-gray-500 shadow-sm hover:text-red-700"><X className="size-3.5" /></button>}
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
