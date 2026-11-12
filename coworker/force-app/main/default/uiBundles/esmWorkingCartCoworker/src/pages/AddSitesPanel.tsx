import { useEffect, useMemo, useRef, useState } from 'react';
import { AlertTriangle, Check, CheckCircle2, FileSpreadsheet, Loader2, MapPin, Plus, Sparkles, Upload, User, X } from 'lucide-react';
import { setup, type NewMember } from '@/api/quoteSetup';
import { readFile, type SiteRow } from '@/coworker/readFile';
import { btn } from './ui';

type Group = { id?: string; name: string; count: number };
type Row = { n: number; name: string; street: string; city: string; postcode: string; type: string; group: string; source?: string; status: 'ready' | 'fix' | 'skip'; why?: string };

const UK_POSTCODE = /^[A-Z]{1,2}[0-9][A-Z0-9]? ?[0-9][A-Z]{2}$/i;
const plural = (t: string) => (t ? (t.endsWith('s') ? t : t.replace(/y$/i, 'ie') + 's') : '');
const cap = (t: string) => t.charAt(0).toUpperCase() + t.slice(1);

/** the quote group for a site type: an existing group with a similar name, else a new one named after the type */
function groupFor(type: string, groups: Group[]): string {
  const t = type.trim().toLowerCase().replace(/s$/, '');
  if (!t) return '';
  const hit = groups.find((g) => { const n = g.name.toLowerCase().replace(/s$/, ''); return n === t || n.includes(t) || t.includes(n); });
  return hit ? hit.name : cap(plural(type.trim()));
}

function check(r: Row, seen: Set<string>, existing: Set<string>): Row {
  const k = r.name.trim().toLowerCase();
  if (!r.name.trim()) return { ...r, status: 'skip', why: 'no site name' };
  if (existing.has(k)) return { ...r, status: 'skip', why: 'already on the quote' };
  if (seen.has(k)) return { ...r, status: 'skip', why: 'listed twice' };
  seen.add(k);
  if (!r.street.trim() || !r.postcode.trim()) return { ...r, status: 'fix', why: !r.street.trim() ? 'street missing' : 'postcode missing' };
  if (!UK_POSTCODE.test(r.postcode.trim())) return { ...r, status: 'fix', why: 'postcode not valid' };
  return { ...r, status: 'ready', why: undefined };
}

/**
 * Get the customer's sites onto the quote: drop an Excel or CSV (read here, exactly), check the preview, fix what needs it in place,
 * import. Or add sites one by one. Sites go into quote groups by site type; ESM checks the addresses in the background.
 * A PDF is handed to the coworker (when present) to read.
 */
export default function AddSitesPanel({ open, onClose, quoteId, groups, existingNames, onAdded, onPdf, initialFile, startMode }: {
  open: boolean; onClose: () => void; quoteId: string; groups: Group[]; existingNames: string[]; onAdded: (n: number) => void; onPdf?: (f: File) => void; initialFile?: File | null; startMode?: 'file' | 'one';
}) {
  const [mode, setMode] = useState<'file' | 'one'>('file');
  const [rows, setRows] = useState<Row[] | null>(null);
  const [fileName, setFileName] = useState('');
  const [reading, setReading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [importing, setImporting] = useState<{ done: number; total: number } | null>(null);
  const [result, setResult] = useState<{ added: number; skipped: { name: string; why: string }[]; groupsCreated: number } | null>(null);
  const [dragging, setDragging] = useState(false);
  const [one, setOne] = useState({ type: 'Location' as 'Location' | 'Subscriber', name: '', street: '', city: '', postcode: '', group: '', firstName: '', lastName: '', email: '', phone: '' });
  const [added, setAdded] = useState<string[]>([]);
  const [saving, setSaving] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);
  const firstRef = useRef<HTMLInputElement>(null);
  const existing = useMemo(() => new Set(existingNames.map((n) => n.toLowerCase())), [existingNames]);

  useEffect(() => { if (open) { setRows(null); setResult(null); setError(null); setImporting(null); setAdded([]); setMode(startMode ?? 'file'); if (initialFile) read(initialFile); } }, [open]);

  const recheck = (rs: Row[]) => { const seen = new Set<string>(); return rs.map((r) => check(r, seen, existing)); };
  async function read(f: File) {
    setError(null); setResult(null); setFileName(f.name);
    if (/\.pdf$/i.test(f.name)) {
      if (onPdf) { onPdf(f); onClose(); return; }
      setError('A PDF is read by the coworker. Open the app with the coworker, or attach the Excel or CSV here.'); return;
    }
    setReading(true);
    try {
      const r = await readFile(f);
      if (r.kind !== 'rows') throw new Error('No site table found in this file.');
      setRows(recheck(r.rows.map((s: SiteRow, i) => ({ n: i + 1, name: s.name ?? '', street: s.street ?? '', city: s.town ?? '', postcode: (s.postcode ?? '').toUpperCase(), type: s.type ?? '', group: groupFor(s.type ?? '', groups), source: s.source, status: 'ready' as const }))));
    } catch (e: any) { setError(String(e.message ?? e)); }
    setReading(false);
  }
  const edit = (n: number, patch: Partial<Row>) => setRows((rs) => rs && recheck(rs.map((r) => (r.n === n ? { ...r, ...patch } : r))));
  const counts = useMemo(() => ({ ready: rows?.filter((r) => r.status === 'ready').length ?? 0, fix: rows?.filter((r) => r.status === 'fix').length ?? 0, skip: rows?.filter((r) => r.status === 'skip').length ?? 0 }), [rows]);
  const newGroups = useMemo(() => Array.from(new Set((rows ?? []).filter((r) => r.status === 'ready' && r.group && !groups.some((g) => g.name.toLowerCase() === r.group.toLowerCase())).map((r) => r.group))), [rows, groups]);

  async function importReady() {
    if (!rows) return;
    const ready = rows.filter((r) => r.status === 'ready');
    setImporting({ done: 0, total: ready.length }); setError(null);
    let addedN = 0, created = 0; const skipped: { name: string; why: string }[] = [];
    try {
      for (let i = 0; i < ready.length; i += 200) {
        const chunk = ready.slice(i, i + 200).map<NewMember>((r) => ({ name: r.name.trim(), street: r.street.trim(), city: r.city.trim(), postcode: r.postcode.trim().toUpperCase(), groupName: r.group || undefined }));
        const res = await setup.addMembers(quoteId, chunk);
        addedN += res.added; created += res.groupsCreated; skipped.push(...res.skipped);
        setImporting({ done: Math.min(ready.length, i + 200), total: ready.length });
      }
      setResult({ added: addedN, skipped: [...skipped, ...rows.filter((r) => r.status !== 'ready').map((r) => ({ name: r.name || `(row ${r.n})`, why: r.why ?? '' }))], groupsCreated: created });
      onAdded(addedN);
    } catch (e: any) { setError(String(e.message ?? e)); }
    setImporting(null);
  }

  async function addOne() {
    const isLoc = one.type === 'Location';
    if (isLoc ? !(one.name && one.street && one.postcode) : !(one.firstName || one.lastName)) return;
    if (isLoc && !UK_POSTCODE.test(one.postcode.trim())) { setError('That postcode does not look right.'); return; }
    setSaving(true); setError(null);
    try {
      const m: NewMember = isLoc ? { type: 'Location', name: one.name.trim(), street: one.street.trim(), city: one.city.trim(), postcode: one.postcode.trim().toUpperCase(), groupName: one.group || undefined }
        : { type: 'Subscriber', firstName: one.firstName.trim(), lastName: one.lastName.trim(), email: one.email.trim(), phone: one.phone.trim(), groupName: one.group || undefined };
      const res = await setup.addMembers(quoteId, [m]);
      if (res.added) { setAdded((a) => [isLoc ? one.name : `${one.firstName} ${one.lastName}`.trim(), ...a]); onAdded(1); setOne({ ...one, name: '', street: '', postcode: '', firstName: '', lastName: '', email: '', phone: '' }); setTimeout(() => firstRef.current?.focus(), 20); }
      else setError(res.skipped[0] ? `${res.skipped[0].name}: ${res.skipped[0].why}` : 'Not added.');
    } catch (e: any) { setError(String(e.message ?? e)); }
    setSaving(false);
  }

  if (!open) return null;
  const tab = (k: 'file' | 'one', label: string, Icon: typeof Upload) => (
    <button onClick={() => setMode(k)} className={'-mb-px inline-flex items-center gap-1.5 border-b-2 px-3 py-2 text-sm ' + (mode === k ? 'border-brand font-semibold text-brand' : 'border-transparent text-gray-600 hover:text-gray-900')}><Icon className="size-4" />{label}</button>
  );
  const pill = (s: Row['status']) => s === 'ready' ? 'bg-green-100 text-green-800' : s === 'fix' ? 'bg-amber-100 text-amber-900' : 'bg-gray-100 text-gray-600';
  const input = 'rounded border border-gray-300 px-2 py-1.5 text-sm focus:border-brand focus:outline-none';

  return (
    <div className="fixed inset-x-0 bottom-0 top-9 z-50 flex justify-end bg-black/20" onClick={onClose}>
      <aside role="dialog" aria-label="Add sites" onClick={(e) => e.stopPropagation()} onKeyDown={(e) => { if (e.key === 'Escape') onClose(); }} className="flex h-full w-full max-w-4xl flex-col bg-white shadow-xl">
        <header className="flex items-start gap-3 border-b border-gray-200 p-4 pb-0">
          <span className="inline-flex size-9 items-center justify-center rounded-lg bg-brand text-white"><MapPin className="size-4" /></span>
          <div className="min-w-0 flex-1">
            <h2 className="text-base font-bold">Add sites</h2>
            <p className="text-xs text-gray-500">From the customer's file, or one by one. Sites go into quote groups by type; ESM checks the addresses in the background.</p>
            <nav className="mt-2 flex gap-1">{tab('file', 'From a file', FileSpreadsheet)}{tab('one', 'One by one', Plus)}</nav>
          </div>
          <button onClick={onClose} title="Close" className="text-gray-500 hover:text-gray-800"><X className="size-5" /></button>
        </header>

        <div className="grid flex-1 content-start gap-4 overflow-auto p-4 text-sm">
          {error && <p className="flex items-start gap-1.5 rounded border border-red-200 bg-red-50 p-2 text-xs text-red-800"><AlertTriangle className="mt-0.5 size-3.5 shrink-0" />{error}</p>}

          {mode === 'file' && !rows && !result && (
            <div onDragOver={(e) => { e.preventDefault(); setDragging(true); }} onDragLeave={() => setDragging(false)} onDrop={(e) => { e.preventDefault(); setDragging(false); const f = e.dataTransfer.files[0]; if (f) read(f); }}
              onClick={() => fileRef.current?.click()}
              className={'grid cursor-pointer place-items-center gap-2 rounded-xl border-2 border-dashed p-10 text-center ' + (dragging ? 'border-brand bg-blue-50' : 'border-gray-300 hover:border-brand hover:bg-blue-50/40')}>
              {reading ? <Loader2 className="size-8 animate-spin text-brand" /> : <Upload className="size-8 text-brand" />}
              <p className="text-base font-semibold text-gray-900">{reading ? `Reading ${fileName}…` : "Drop the customer's site list here"}</p>
              <p className="text-xs text-gray-500">Excel or CSV, read exactly here{onPdf ? '; a PDF goes to the coworker to read' : ''}. Columns are found by their headings: site name, address, town, postcode, site type.</p>
              <input ref={fileRef} type="file" accept=".xlsx,.xls,.csv,.pdf" className="hidden" onChange={(e) => { const f = e.target.files?.[0]; if (f) read(f); e.target.value = ''; }} />
            </div>
          )}

          {mode === 'file' && rows && !result && (
            <>
              <div className="flex flex-wrap items-center gap-2">
                <span className="font-semibold">{fileName}</span><span className="text-gray-500">· {rows.length} rows</span>
                <span className={'rounded-full px-2 py-0.5 text-xs font-medium ' + pill('ready')}>{counts.ready} ready</span>
                {counts.fix > 0 && <span className={'rounded-full px-2 py-0.5 text-xs font-medium ' + pill('fix')}>{counts.fix} to fix</span>}
                {counts.skip > 0 && <span className={'rounded-full px-2 py-0.5 text-xs font-medium ' + pill('skip')}>{counts.skip} skipped</span>}
                {newGroups.length > 0 && <span className="text-xs text-gray-600">New quote groups: {newGroups.join(', ')}</span>}
                <button onClick={() => setRows(null)} className="ml-auto text-xs text-brand hover:underline">Choose another file</button>
              </div>
              <div className="overflow-auto rounded border border-gray-200">
                <table className="w-full text-xs">
                  <thead className="sticky top-0 bg-gray-50 text-left text-gray-600"><tr><th className="p-2">Status</th><th className="p-2">Site</th><th className="p-2">Street</th><th className="p-2">Town</th><th className="p-2">Postcode</th><th className="p-2">Quote group</th></tr></thead>
                  <tbody>
                    {[...rows].sort((a, b) => ({ fix: 0, ready: 1, skip: 2 }[a.status] - { fix: 0, ready: 1, skip: 2 }[b.status]) || a.n - b.n).slice(0, 300).map((r) => (
                      <tr key={r.n} className="border-t border-gray-100 align-top">
                        <td className="p-2"><span className={'rounded-full px-2 py-0.5 font-medium ' + pill(r.status)}>{r.status === 'ready' ? 'Ready' : r.status === 'fix' ? 'Fix' : 'Skip'}</span>{r.why && <span className="block pt-0.5 text-[11px] text-gray-500">{r.why}</span>}</td>
                        <td className="p-2"><input value={r.name} onChange={(e) => edit(r.n, { name: e.target.value })} className="w-40 rounded border border-transparent px-1 py-0.5 hover:border-gray-300 focus:border-brand" /><span className="block px-1 text-[11px] text-gray-400">{r.source}</span></td>
                        <td className="p-2"><input value={r.street} onChange={(e) => edit(r.n, { street: e.target.value })} className={'w-44 rounded border px-1 py-0.5 ' + (!r.street ? 'border-amber-400 bg-amber-50' : 'border-transparent hover:border-gray-300')} /></td>
                        <td className="p-2"><input value={r.city} onChange={(e) => edit(r.n, { city: e.target.value })} className="w-28 rounded border border-transparent px-1 py-0.5 hover:border-gray-300" /></td>
                        <td className="p-2"><input value={r.postcode} onChange={(e) => edit(r.n, { postcode: e.target.value.toUpperCase() })} className={'w-24 rounded border px-1 py-0.5 ' + (r.status === 'fix' && /postcode/.test(r.why ?? '') ? 'border-amber-400 bg-amber-50' : 'border-transparent hover:border-gray-300')} /></td>
                        <td className="p-2"><input list="sitegroups" value={r.group} onChange={(e) => edit(r.n, { group: e.target.value })} className="w-36 rounded border border-transparent px-1 py-0.5 hover:border-gray-300" /></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
                {rows.length > 300 && <p className="p-2 text-xs text-gray-500">Showing the first 300 rows; all {counts.ready} ready rows are imported.</p>}
              </div>
            </>
          )}

          {mode === 'file' && result && (
            <div className="grid gap-3 rounded-xl border border-green-200 bg-green-50 p-4">
              <p className="flex items-center gap-2 text-base font-semibold text-green-900"><CheckCircle2 className="size-5" />{result.added} site{result.added === 1 ? '' : 's'} added{result.groupsCreated ? ` · ${result.groupsCreated} new quote group${result.groupsCreated === 1 ? '' : 's'}` : ''}</p>
              <p className="text-xs text-green-900">ESM is checking the addresses in the background. Next: select sites and Add Products, or ask the coworker.</p>
              {result.skipped.length > 0 && <details className="text-xs text-gray-700"><summary className="cursor-pointer">{result.skipped.length} not added</summary><ul className="mt-1 grid gap-0.5">{result.skipped.slice(0, 50).map((s, i) => <li key={i}>{s.name} · {s.why}</li>)}</ul></details>}
            </div>
          )}

          {mode === 'one' && (
            <div className="grid gap-3">
              <span className="inline-flex w-fit overflow-hidden rounded border border-gray-300 text-xs">
                {(['Location', 'Subscriber'] as const).map((t) => <button key={t} onClick={() => setOne({ ...one, type: t })} className={'inline-flex items-center gap-1 px-3 py-1.5 ' + (one.type === t ? 'bg-brand text-white' : 'bg-white text-gray-700')}>{t === 'Location' ? <MapPin className="size-3.5" /> : <User className="size-3.5" />}{t}</button>)}
              </span>
              <form onSubmit={(e) => { e.preventDefault(); addOne(); }} className="grid grid-cols-2 gap-2 md:grid-cols-6">
                {one.type === 'Location' ? <>
                  <input ref={firstRef} autoFocus value={one.name} onChange={(e) => setOne({ ...one, name: e.target.value })} placeholder="Site name" className={input + ' md:col-span-2'} />
                  <input value={one.street} onChange={(e) => setOne({ ...one, street: e.target.value })} placeholder="Street" className={input + ' md:col-span-2'} />
                  <input value={one.city} onChange={(e) => setOne({ ...one, city: e.target.value })} placeholder="Town" className={input} />
                  <input value={one.postcode} onChange={(e) => setOne({ ...one, postcode: e.target.value.toUpperCase() })} placeholder="Postcode" className={input + (one.postcode && !UK_POSTCODE.test(one.postcode.trim()) ? ' border-amber-400 bg-amber-50' : '')} />
                </> : <>
                  <input ref={firstRef} autoFocus value={one.firstName} onChange={(e) => setOne({ ...one, firstName: e.target.value })} placeholder="First name" className={input} />
                  <input value={one.lastName} onChange={(e) => setOne({ ...one, lastName: e.target.value })} placeholder="Last name" className={input} />
                  <input value={one.email} onChange={(e) => setOne({ ...one, email: e.target.value })} placeholder="Email" className={input + ' md:col-span-2'} />
                  <input value={one.phone} onChange={(e) => setOne({ ...one, phone: e.target.value })} placeholder="Mobile number" className={input + ' md:col-span-2'} />
                </>}
                <input list="sitegroups" value={one.group} onChange={(e) => setOne({ ...one, group: e.target.value })} placeholder="Quote group (pick or type a new one)" className={input + ' md:col-span-4'} />
                <button disabled={saving} className={btn.brand + ' md:col-span-2'}>{saving ? <Loader2 className="size-4 animate-spin" /> : <Plus className="size-4" />}Add {one.type === 'Location' ? 'site' : 'subscriber'}</button>
              </form>
              <p className="text-xs text-gray-500">Press Enter to add and start the next one.</p>
              {added.length > 0 && <ul className="grid gap-1">{added.map((a, i) => <li key={i} className="flex items-center gap-2 text-sm text-green-800"><Check className="size-4" />{a} added</li>)}</ul>}
            </div>
          )}
          <datalist id="sitegroups">{groups.map((g) => <option key={g.name} value={g.name} />)}</datalist>
        </div>

        <footer className="flex items-center gap-2 border-t border-gray-200 p-4">
          {mode === 'file' && rows && !result ? (
            <>
              <span className="flex-1 text-xs text-gray-500">{importing ? `Adding sites: ${importing.done} of ${importing.total}…` : counts.fix ? `Fix ${counts.fix} row${counts.fix === 1 ? '' : 's'} in the table to include ${counts.fix === 1 ? 'it' : 'them'}, or import the ${counts.ready} ready now.` : 'Everything ready.'}</span>
              <button onClick={onClose} className={btn.neutral}>Cancel</button>
              <button disabled={!counts.ready || !!importing} onClick={importReady} className={btn.brand + ' px-4'}>{importing ? <Loader2 className="size-4 animate-spin" /> : <Sparkles className="size-4" />}Add {counts.ready} site{counts.ready === 1 ? '' : 's'}</button>
            </>
          ) : <><span className="flex-1" /><button onClick={onClose} className={btn.neutral}>Done</button></>}
        </footer>
      </aside>
    </div>
  );
}
