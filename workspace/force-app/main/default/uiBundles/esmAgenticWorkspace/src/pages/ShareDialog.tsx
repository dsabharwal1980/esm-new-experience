import { useEffect, useState } from 'react';
import { Search, Share2, User, Users, X } from 'lucide-react';
import { btn } from './ui';
import type { Person, SavedView } from '@/api/harness';
import { harness } from '@/api/harness';

/**
 * Share a saved view with chosen people or public groups. Salesforce sharing decides who sees it (read only); what the view shows is
 * still read with each person's own access. Only people who can use the workspace are offered.
 */
export default function ShareDialog({ view, onClose, onChanged }: { view: SavedView; onClose: () => void; onChanged: () => void }) {
  const [chosen, setChosen] = useState<Person[]>([]);
  const [search, setSearch] = useState('');
  const [found, setFound] = useState<Person[]>([]);
  const [busy, setBusy] = useState(false); const [error, setError] = useState('');
  useEffect(() => { harness.shares(view.id).then((r) => setChosen(r.with)).catch((e) => setError(String(e.message ?? e))); }, [view.id]);
  useEffect(() => {
    const t = setTimeout(() => harness.people(search).then((r) => setFound(r.people)).catch(() => undefined), 250);
    return () => clearTimeout(t);
  }, [search]);
  const add = (p: Person) => setChosen((c) => (c.some((x) => x.id === p.id) ? c : [...c, p]));
  const save = async () => {
    setBusy(true); setError('');
    try { await harness.shareView(view.id, chosen.map((c) => c.id)); onChanged(); onClose(); } catch (e: any) { setError(String(e.message ?? e)); } finally { setBusy(false); }
  };
  return (
    <div className="fixed inset-0 z-50 grid place-items-center bg-black/30 p-4" onClick={onClose}>
      <div className="grid w-full max-w-md gap-3 rounded-xl border border-gray-200 bg-white p-4 shadow-lg" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-center justify-between">
          <p className="flex items-center gap-2 font-semibold"><Share2 className="size-4 text-brand" />Share "{view.name}"</p>
          <button aria-label="Close" onClick={onClose} className="text-gray-400 hover:text-gray-700"><X className="size-4" /></button>
        </div>
        <p className="text-xs text-gray-600">They can open it and see it with their own access. Only you can change or remove it.</p>
        <div className="flex flex-wrap gap-1.5">
          {chosen.length === 0 ? <span className="text-xs text-gray-500">Only you can see it.</span> : chosen.map((c) => (
            <span key={c.id} className="inline-flex items-center gap-1 rounded-full border border-gray-200 bg-gray-50 px-2 py-0.5 text-xs">
              {c.kind === 'group' ? <Users className="size-3" /> : <User className="size-3" />}{c.name}
              <button aria-label={`Stop sharing with ${c.name}`} onClick={() => setChosen((x) => x.filter((y) => y.id !== c.id))} className="text-gray-400 hover:text-red-700"><X className="size-3" /></button>
            </span>
          ))}
        </div>
        <label className="relative block"><Search className="absolute left-2 top-2 size-4 text-gray-400" />
          <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Find a person or group" className="w-full rounded border border-gray-300 py-1.5 pl-8 pr-2" /></label>
        <ul className="grid max-h-48 gap-0.5 overflow-y-auto">
          {found.filter((p) => !chosen.some((c) => c.id === p.id)).map((p) => (
            <li key={p.id}><button onClick={() => add(p)} className="flex w-full items-center gap-2 rounded px-2 py-1.5 text-left hover:bg-gray-50">
              {p.kind === 'group' ? <Users className="size-4 text-gray-500" /> : <User className="size-4 text-gray-500" />}
              <span className="min-w-0 flex-1 truncate">{p.name}</span><span className="text-[11px] text-gray-500">{p.detail}</span></button></li>
          ))}
          {found.length === 0 && <li className="px-2 text-xs text-gray-500">No one else can use the workspace yet.</li>}
        </ul>
        {error && <p className="rounded border border-red-200 bg-red-50 p-2 text-xs text-red-800">{error}</p>}
        <div className="flex justify-end gap-2"><button className={btn.neutral} onClick={onClose}>Cancel</button><button className={btn.brand} disabled={busy} onClick={save}>Save sharing</button></div>
      </div>
    </div>
  );
}
