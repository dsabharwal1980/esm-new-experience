import { useState } from 'react';
import type { CartAttribute } from '@/api/esmCart';

/** A setting's value picker: a list of allowed values, or free input. */
export function AttrSelect({ a, disabled, onChange }: { a: CartAttribute; disabled?: boolean; onChange: (v: string) => void }) {
  const [q, setQ] = useState('');
  if (a.options.length <= 6) {
    return (
      <select disabled={disabled} className="rounded border border-gray-300 bg-white px-2 py-1" value={a.value} onChange={(e) => onChange(e.target.value)}>
        {a.options.map((o) => <option key={o} value={o}>{o}</option>)}
      </select>
    );
  }
  const shown = a.options.filter((o) => !q || o.toLowerCase().includes(q.toLowerCase()));
  return (
    <div className="grid gap-1">
      <input disabled={disabled} value={q} onChange={(e) => setQ(e.target.value)} placeholder={`Type to find (${a.options.length} values)`} className="rounded border border-gray-300 bg-white px-2 py-1" />
      <select disabled={disabled} size={Math.min(5, Math.max(2, shown.length))} className="rounded border border-gray-300 bg-white px-1 py-0.5" value={a.value} onChange={(e) => { onChange(e.target.value); setQ(''); }}>
        {shown.map((o) => <option key={o} value={o}>{o}</option>)}
      </select>
    </div>
  );
}
