import { useState } from 'react';
import type { CartAttribute } from './esmCart';

/** A setting's value picker: a list of allowed values, or free input. */
export function AttrSelect({ a, disabled, onChange }: { a: CartAttribute; disabled?: boolean; onChange: (v: string) => void }) {
  const [q, setQ] = useState('');
  // a typed value (no list of values): a box to type in, of the kind ESM asks for; the value is kept when the box is left
  if (a.options.length === 0) {
    const kind = `${a.inputType ?? ''} ${a.dataType ?? ''} ${a.label}`.toLowerCase();
    const type = /e-?mail/.test(kind) ? 'email' : /phone|mobile/.test(kind) ? 'tel' : /date ?time|datetime|appointment/.test(kind) ? 'datetime-local' : /\bdate\b/.test(kind) ? 'date' : /number|currency|percent|integer|decimal/.test(kind) ? 'number' : 'text';
    return <TypedValue a={a} type={type} disabled={disabled || a.readonly} onChange={onChange} />;
  }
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

function TypedValue({ a, type, disabled, onChange }: { a: CartAttribute; type: string; disabled?: boolean; onChange: (v: string) => void }) {
  const [v, setV] = useState(a.value ?? '');
  return (
    <input type={type} disabled={disabled} value={v} required={a.required} placeholder={a.required ? 'Required' : `Enter ${a.label.toLowerCase()}`}
      onChange={(e) => setV(e.target.value)} onBlur={() => { if (v !== (a.value ?? '')) onChange(v); }}
      onKeyDown={(e) => { if (e.key === 'Enter' && v !== (a.value ?? '')) onChange(v); }}
      className={`rounded border bg-white px-2 py-1 ${a.required && !v ? 'border-red-400' : 'border-gray-300'}`} />
  );
}
