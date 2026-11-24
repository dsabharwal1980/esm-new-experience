import { Bookmark, FileText, Share2, Trash2, Users } from 'lucide-react';
import type { SavedView } from '@/api/harness';

/**
 * The left panel, as in the Revenue IDE: this quote, the views the person saved, and the views colleagues shared. A saved view keeps its
 * recipe, not a snapshot: opening it reads the live quote again with the person's own access.
 */
type Props = {
  quoteName?: string;
  mine: SavedView[];
  shared: SavedView[];
  onHome?: () => void;
  onOpen: (v: SavedView) => void;
  onShare: (v: SavedView) => void;
  onRemove: (v: SavedView) => void;
};

export default function SavedViews({ quoteName, mine, shared, onHome, onOpen, onShare, onRemove }: Props) {
  return (
    <nav className="grid min-w-0 grid-cols-[minmax(0,1fr)] content-start gap-4">
      {quoteName && (
        <div className="grid gap-1">
          <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">This quote</p>
          <button onClick={onHome} className="flex items-center gap-2 rounded-lg bg-blue-50/60 px-2 py-1.5 text-left font-medium text-gray-900 hover:bg-blue-50"><FileText className="size-4 text-brand" /><span className="truncate">{quoteName}</span></button>
        </div>
      )}
      <div className="grid gap-1">
        <p className="flex items-center gap-1.5 text-xs font-semibold uppercase tracking-wide text-gray-500"><Bookmark className="size-3.5" />Saved views</p>
        {mine.length === 0 ? <p className="px-2 text-xs text-gray-500">Save a view to keep it here.</p> : mine.map((v) => (
          <div key={v.id} className="group flex items-center gap-1 rounded-lg px-2 py-1.5 hover:bg-gray-50">
            <button className="min-w-0 flex-1 text-left" onClick={() => onOpen(v)} title={v.allQuotes ? 'Saved for all your quotes' : v.quoteName}>
              <span className="block truncate text-gray-900">{v.name}</span>
              <span className="text-[11px] text-gray-500">{v.allQuotes ? 'All my quotes' : v.quoteName}{v.shared ? ' · shared' : ''}</span>
            </button>
            <button className={`rounded p-1 ${v.shared ? 'text-brand' : 'text-gray-400 opacity-0 group-hover:opacity-100'} hover:bg-white`} title={v.shared ? 'Shared: change who can see it' : 'Share with people or groups'} onClick={() => onShare(v)}><Share2 className="size-3.5" /></button>
            <button className="rounded p-1 text-gray-400 opacity-0 hover:bg-white hover:text-red-700 group-hover:opacity-100" title="Remove" onClick={() => onRemove(v)}><Trash2 className="size-3.5" /></button>
          </div>
        ))}
      </div>
      <div className="grid gap-1">
        <p className="flex items-center gap-1.5 text-xs font-semibold uppercase tracking-wide text-gray-500"><Users className="size-3.5" />Shared with me</p>
        {shared.length === 0 ? <p className="px-2 text-xs text-gray-500">Nothing yet.</p> : shared.map((v) => (
          <button key={v.id} className="rounded-lg px-2 py-1.5 text-left hover:bg-gray-50" onClick={() => onOpen(v)}>
            <span className="block truncate text-gray-900">{v.name}</span>
            <span className="text-[11px] text-gray-500">from {v.owner}</span>
          </button>
        ))}
      </div>
      <p className="rounded border border-dashed border-gray-300 p-2 text-[11px] leading-snug text-gray-500">A saved view keeps its recipe, not a snapshot. It reads the live quote each time you open it, with your own access.</p>
    </nav>
  );
}
