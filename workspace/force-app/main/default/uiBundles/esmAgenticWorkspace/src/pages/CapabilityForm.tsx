import { useEffect, useState } from 'react';
import { X } from 'lucide-react';
import { btn } from './ui';
import { harness, type Capability, type Choices } from '@/api/harness';
import { OfferPicker, PromotionPicker, SettingsPicker, SitesPicker } from './FormPickers';

/**
 * A form built from the capability's definition: one field per declared input, in plain words. Nothing here is specific to a
 * capability, so a new definition appears here without new code. Values are checked by the harness, which asks when unsure.
 */
export default function CapabilityForm({ capability, quoteId, initial, busy, onClose, onRun, onOptions, compareDefault }: { capability: Capability; quoteId?: string; initial?: Record<string, string>; busy?: boolean; onClose: () => void; onRun: (inputs: Record<string, unknown>) => void; compareDefault?: boolean;
  onOptions?: (inputs: Record<string, unknown>, vary: string, values: string[]) => void }) {
  const [compare, setCompare] = useState(!!compareDefault);
  const [vary, setVary] = useState('');
  const [alts, setAlts] = useState<string[]>(['', '', '']);
  const [values, setValues] = useState<Record<string, string>>(initial ?? {});
  // what the quote has, so offers and sites are chosen rather than typed from memory
  const [choices, setChoices] = useState<Choices | null>(null);
  useEffect(() => { if (quoteId) harness.choices(quoteId).then(setChoices).catch(() => setChoices(null)); }, [quoteId]);
  const inputs = (capability.inputs ?? []).filter((d) => d.type !== 'rows');
  const missing = inputs.some((d) => d.required && d.name !== (compare ? vary : '') && !values[d.name]?.trim()) || (compare && (!vary || alts.filter((a) => a.trim()).length < 2));
  const canCompare = !!onOptions && capability.kind !== 'Read' && inputs.length > 0;
  const set = (k: string, v: string) => setValues((p) => ({ ...p, [k]: v }));
  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/30 p-4" onClick={onClose}>
      <div className="w-full max-w-lg rounded-md border border-gray-200 bg-white p-5 text-sm shadow-xl" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-start justify-between">
          <div>
            <h3 className="text-base font-bold">{capability.label}</h3>
            <p className="mt-1 text-sm text-muted-foreground">{capability.description}</p>
          </div>
          <button onClick={onClose} aria-label="Close"><X className="h-5 w-5 text-muted-foreground" /></button>
        </div>
        <form className="mt-4 space-y-3" onSubmit={(e) => {
          e.preventDefault(); if (missing) return;
          const filled = Object.fromEntries(Object.entries(values).filter(([k, v]) => v.trim() && !(compare && k === vary)));
          if (compare) onOptions!(filled, vary, alts.map((a) => a.trim()).filter(Boolean)); else onRun(filled);
        }}>
          {inputs.length === 0 && <p className="text-sm text-muted-foreground">Nothing to fill in.</p>}
          {canCompare && (
            <div className="rounded-md border border-gray-200 bg-gray-50 p-3">
              <label className="flex items-center gap-2 font-medium"><input type="checkbox" checked={compare} onChange={(e) => setCompare(e.target.checked)} />Compare 2–3 options</label>
              {compare && (
                <div className="mt-2 grid gap-2">
                  <select className="w-full rounded border border-gray-300 bg-white px-3 py-2" value={vary} onChange={(e) => setVary(e.target.value)}>
                    <option value="">What differs between the options?</option>
                    {inputs.map((d) => <option key={d.name} value={d.name}>{label(d.name)}</option>)}
                  </select>
                  {vary && alts.map((a, i) => (
                    <input key={i} className="w-full rounded border border-gray-300 bg-white px-3 py-2" value={a} placeholder={`Option ${i + 1}${i === 2 ? ' (optional)' : ''}`}
                      onChange={(e) => setAlts((x) => x.map((y, j) => (j === i ? e.target.value : y)))} />
                  ))}
                </div>
              )}
            </div>
          )}
          {inputs.filter((d) => !(compare && d.name === vary)).map((d) => (
            <div key={d.name} className="block">
              <span className="text-sm font-medium text-slate-800">{label(d.name)}{d.required ? ' *' : ''}</span>
              {quoteId && OFFER_INPUTS.has(d.name) ? (
                <OfferPicker quoteId={quoteId} choices={choices} withComponents={d.name !== 'offer'} value={values[d.name] ?? ''} onChange={(v) => set(d.name, v)} />
              ) : d.name === 'settings' && inputs.some((x) => x.name === 'offer') ? (
                <SettingsPicker offer={values.offer ?? ''} value={values[d.name] ?? ''} onChange={(v) => set(d.name, v)} />
              ) : d.name === 'promotion' ? (
                <PromotionPicker quoteId={quoteId} offer={values.offer ?? ''} value={values[d.name] ?? ''} onChange={(v) => set(d.name, v)} />
              ) : quoteId && d.name === 'sites' ? (
                <SitesPicker quoteId={quoteId} choices={choices} value={values[d.name] ?? ''} onChange={(v) => set(d.name, v)} emptyMeans={d.required ? undefined : 'all sites'} />
              ) : d.options && d.options.length > 0 ? (
                <select className="mt-1 w-full rounded border border-gray-300 bg-white px-3 py-2 text-sm" value={values[d.name] ?? ''} onChange={(e) => set(d.name, e.target.value)}>
                  <option value="">Choose…</option>
                  {d.options.map((o) => <option key={o} value={o}>{o}</option>)}
                </select>
              ) : (
                <input className="mt-1 w-full rounded border border-gray-300 px-3 py-2 text-sm" value={values[d.name] ?? ''} onChange={(e) => set(d.name, e.target.value)} placeholder={d.description} />
              )}
            </div>
          ))}
          <div className="flex justify-end gap-2 pt-2">
            <button type="button" className={btn.neutral} onClick={onClose}>Cancel</button>
            <button type="submit" className={btn.brand} disabled={busy || missing}>{capability.kind === 'Read' ? 'Show' : compare ? 'Prepare the options' : 'Prepare'}</button>
          </div>
        </form>
      </div>
    </div>
  );
}

// inputs that name an offer or one of its components
const OFFER_INPUTS = new Set(['offer', 'item', 'component', 'product']);

/** "wholeGroups" -> "Whole groups" */
function label(name: string) {
  const w = name.replace(/([a-z0-9])([A-Z])/g, '$1 $2').toLowerCase();
  return w.charAt(0).toUpperCase() + w.slice(1);
}
