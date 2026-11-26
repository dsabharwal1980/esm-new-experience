import { useEffect, useState } from 'react';
import { ArrowUp } from 'lucide-react';

/**
 * The one place to ask, at the bottom of the centre on every screen. The answer appears above it, in the centre; the assistant panel
 * keeps the thread and the record. When the panel is hidden, its suggestions sit just above the box so nothing is lost.
 */
export default function AskBox({ placeholder, suggestions = [], busy, onAsk, hideWhenPanelOpen }: { placeholder: string; suggestions?: string[]; busy?: boolean; onAsk: (q: string) => void; hideWhenPanelOpen?: boolean }) {
  const [text, setText] = useState('');
  const [panelOpen, setPanelOpen] = useState(true);
  useEffect(() => { const h = (e: Event) => setPanelOpen((e as CustomEvent<boolean>).detail); window.addEventListener('esm-assistant-state', h); return () => window.removeEventListener('esm-assistant-state', h); }, []);
  const send = (q: string) => { if (q.trim() && !busy) { onAsk(q.trim()); setText(''); } };
  // with the assistant open, its own box is the one place to type
  if (hideWhenPanelOpen && panelOpen) return null;
  return (
    <div className="sticky bottom-4 z-10 grid gap-2">
      {!panelOpen && suggestions.length > 0 && (
        <div className="flex flex-wrap justify-center gap-1.5 justify-self-center rounded-full bg-gray-50/90 px-2 py-1 backdrop-blur">
          {suggestions.slice(0, 3).map((s) => <button key={s} disabled={busy} onClick={() => send(s)} className="rounded-full border border-gray-200 bg-white px-3 py-1 text-xs text-gray-700 shadow-sm hover:border-brand hover:text-brand">{s}</button>)}
        </div>
      )}
      <form onSubmit={(e) => { e.preventDefault(); send(text); }} className="flex items-center gap-2 rounded-2xl border border-gray-300 bg-white px-4 py-3 shadow-lg focus-within:border-brand">
        <input aria-label="Ask" value={text} onChange={(e) => setText(e.target.value)} placeholder={placeholder} className="w-full bg-transparent outline-none" />
        <button type="submit" aria-label="Ask" disabled={busy || !text.trim()} className="inline-flex size-8 shrink-0 items-center justify-center rounded-full bg-brand text-white disabled:bg-gray-300"><ArrowUp className="size-4" /></button>
      </form>
    </div>
  );
}
