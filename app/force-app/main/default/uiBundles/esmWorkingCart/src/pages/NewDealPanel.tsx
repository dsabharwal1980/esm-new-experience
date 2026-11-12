import { useEffect, useMemo, useRef, useState } from 'react';
import { Building2, Check, ChevronDown, Loader2, Plus, Search, Sparkles, X, Briefcase, FileText, AlertTriangle } from 'lucide-react';
import { setup, type AccountHit, type OpportunityHit, type PriceList } from '@/api/quoteSetup';
import { btn } from './ui';

export type NewDealPrefill = { accountName?: string; opportunityName?: string; newOpportunityName?: string; quoteName?: string };

/**
 * Start a deal in one panel: the customer, an open opportunity (or a new one) and the quote name. The price list defaults to the
 * B2B Pricelist under "More". Creates an Enterprise Quote as the user and opens it on the Location tab.
 */
export default function NewDealPanel({ open, onClose, onCreated, prefill }: {
  open: boolean; onClose: () => void; onCreated: (quoteId: string, info: { accountName: string; quoteName: string; newOpportunity: boolean }) => void; prefill?: NewDealPrefill | null;
}) {
  const [q, setQ] = useState('');
  const [hits, setHits] = useState<AccountHit[] | null>(null);
  const [account, setAccount] = useState<AccountHit | null>(null);
  const [opps, setOpps] = useState<OpportunityHit[] | null>(null);
  const [stages, setStages] = useState<string[]>([]);
  const [oppId, setOppId] = useState<string>('new');
  const [newOpp, setNewOpp] = useState({ name: '', closeDate: '', stage: 'Prospecting' });
  const [quoteName, setQuoteName] = useState('');
  const [nameTouched, setNameTouched] = useState(false);
  const [more, setMore] = useState(false);
  const [lists, setLists] = useState<PriceList[]>([]);
  const [priceListId, setPriceListId] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const searchRef = useRef<HTMLInputElement>(null);

  /* reset on open; apply what the coworker filled in */
  useEffect(() => {
    if (!open) return;
    setError(null); setBusy(false); setAccount(null); setOpps(null); setOppId('new'); setNameTouched(!!prefill?.quoteName); setQuoteName(prefill?.quoteName ?? '');
    setNewOpp({ name: prefill?.newOpportunityName ?? '', closeDate: new Date(Date.now() + 90 * 864e5).toISOString().slice(0, 10), stage: 'Prospecting' });
    setQ(prefill?.accountName ?? '');
    setTimeout(() => searchRef.current?.focus(), 50);
    setup.priceLists().then((r) => { setLists(r.priceLists); setPriceListId(r.priceLists.find((p) => p.default)?.id ?? r.priceLists[0]?.id ?? ''); }).catch(() => null);
  }, [open]);

  /* customer search as you type */
  useEffect(() => {
    if (!open || account) return;
    const t = setTimeout(() => { setup.accounts(q.trim()).then((r) => {
      setHits(r.accounts);
      if (prefill?.accountName && r.accounts.length === 1 && q === prefill.accountName) pick(r.accounts[0]);
    }).catch(() => setHits([])); }, q ? 250 : 0);
    return () => clearTimeout(t);
  }, [q, open, account]);

  const pick = (a: AccountHit) => {
    setAccount(a); setOpps(null);
    setup.opportunities(a.id).then((r) => {
      setOpps(r.opportunities); setStages(r.stages);
      const named = prefill?.opportunityName ? r.opportunities.find((o) => o.name.toLowerCase().includes(prefill.opportunityName!.toLowerCase())) : undefined;
      setOppId(named ? named.id : r.opportunities.length && !prefill?.newOpportunityName ? r.opportunities[0].id : 'new');
      setNewOpp((n) => ({ ...n, name: n.name || `${a.name} – new deal` }));
    }).catch((e) => setError(String(e.message ?? e)));
  };

  /* quote name follows the choices until the user types their own */
  const opp = opps?.find((o) => o.id === oppId);
  const suggested = useMemo(() => {
    if (!account) return '';
    const n = (oppId === 'new' ? newOpp.name : opp?.name ?? '').trim();
    /* "Northgate Retail – 2027 openings" rather than repeating the customer: drop the part of the customer name the opportunity starts with */
    const words = account.name.split(/\s+/);
    for (let k = words.length; k > 0; k--) {
      const pre = words.slice(0, k).join(' ');
      const m = n.match(new RegExp('^' + pre.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '\\s*[-–:]\\s*(.+)$', 'i'));
      if (m) return `${pre} – ${m[1]}`;
    }
    return n ? `${account.name} – ${n}` : `${account.name} – new deal`;
  }, [account, oppId, newOpp.name, opp]);
  useEffect(() => { if (!nameTouched) setQuoteName(suggested); }, [suggested, nameTouched]);

  const valid = !!account && quoteName.trim().length > 1 && (oppId !== 'new' || newOpp.name.trim().length > 1);
  const create = async () => {
    if (!valid || !account) return;
    setBusy(true); setError(null);
    try {
      const r = await setup.createQuote({ accountId: account.id, quoteName: quoteName.trim(), priceListId: priceListId || undefined,
        ...(oppId === 'new' ? { newOpportunity: { name: newOpp.name.trim(), closeDate: newOpp.closeDate || undefined, stage: newOpp.stage || undefined } } : { opportunityId: oppId }) });
      onCreated(r.quoteId, { accountName: account.name, quoteName: quoteName.trim(), newOpportunity: r.newOpportunity });
    } catch (e: any) { setError(String(e.message ?? e)); setBusy(false); }
  };

  if (!open) return null;
  const step = (n: number, label: string, done: boolean) => (
    <p className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wide text-gray-500">
      <span className={'inline-flex size-5 items-center justify-center rounded-full text-[11px] ' + (done ? 'bg-green-600 text-white' : 'bg-gray-200 text-gray-700')}>{done ? <Check className="size-3" /> : n}</span>{label}
    </p>
  );
  return (
    <div className="fixed inset-x-0 bottom-0 top-9 z-50 flex justify-end bg-black/20" onClick={onClose}>
      <aside role="dialog" aria-label="Create Enterprise Quote" onClick={(e) => e.stopPropagation()} onKeyDown={(e) => { if (e.key === 'Escape') onClose(); if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) create(); }}
        className="flex h-full w-full max-w-lg flex-col bg-white shadow-xl">
        <header className="flex items-start gap-3 border-b border-gray-200 p-4">
          <span className="inline-flex size-9 items-center justify-center rounded-lg bg-brand text-white"><Sparkles className="size-4" /></span>
          <div className="min-w-0 flex-1">
            <h2 className="text-base font-bold">Create Enterprise Quote</h2>
            <p className="text-xs text-gray-500">Customer, opportunity, quote name. That's it: the quote opens ready for its sites.</p>
          </div>
          <button onClick={onClose} title="Close" className="text-gray-500 hover:text-gray-800"><X className="size-5" /></button>
        </header>

        <div className="grid flex-1 content-start gap-5 overflow-auto p-4 text-sm">
          {/* 1. customer */}
          <section className="grid gap-2">
            {step(1, 'Customer', !!account)}
            {account ? (
              <div className="flex items-center gap-3 rounded-lg border border-brand bg-blue-50/60 p-3">
                <Building2 className="size-5 text-brand" />
                <div className="min-w-0 flex-1"><p className="font-semibold">{account.name}</p><p className="text-xs text-gray-600">{[account.city, `${account.quotes} quote${account.quotes === 1 ? '' : 's'}`, `${account.openOpportunities} open opportunit${account.openOpportunities === 1 ? 'y' : 'ies'}`].filter(Boolean).join(' · ')}</p></div>
                <button onClick={() => { setAccount(null); setOpps(null); setTimeout(() => searchRef.current?.focus(), 30); }} className="text-xs font-medium text-brand hover:underline">Change</button>
              </div>
            ) : (
              <>
                <label className="relative block"><Search className="pointer-events-none absolute left-2.5 top-2.5 size-4 text-gray-400" />
                  <input ref={searchRef} value={q} onChange={(e) => setQ(e.target.value)} placeholder="Type the customer's name" className="w-full rounded-lg border border-gray-300 py-2 pl-8 pr-3 focus:border-brand focus:outline-none" /></label>
                <div className="grid max-h-64 gap-1 overflow-auto">
                  {hits == null ? <p className="flex items-center gap-2 text-xs text-gray-500"><Loader2 className="size-3.5 animate-spin" />Looking…</p>
                    : hits.length === 0 ? <p className="text-xs text-gray-500">No customer matches "{q}".</p>
                    : hits.map((a) => (
                      <button key={a.id} onClick={() => pick(a)} className="flex items-center gap-3 rounded-lg border border-gray-200 p-2.5 text-left hover:border-brand hover:bg-blue-50/40">
                        <Building2 className="size-4 text-gray-400" />
                        <span className="min-w-0 flex-1"><span className="block font-medium text-gray-900">{a.name}</span><span className="text-xs text-gray-500">{[a.city, `${a.quotes} quote${a.quotes === 1 ? '' : 's'}`, `${a.openOpportunities} open opportunit${a.openOpportunities === 1 ? 'y' : 'ies'}`].filter(Boolean).join(' · ')}</span></span>
                      </button>
                    ))}
                </div>
              </>
            )}
          </section>

          {/* 2. opportunity */}
          {account && (
            <section className="grid gap-2">
              {step(2, 'Opportunity', oppId !== 'new' || newOpp.name.trim().length > 1)}
              {opps == null ? <p className="flex items-center gap-2 text-xs text-gray-500"><Loader2 className="size-3.5 animate-spin" />Loading open opportunities…</p> : (
                <div className="grid gap-1.5">
                  {opps.map((o) => (
                    <label key={o.id} className={'flex cursor-pointer items-center gap-3 rounded-lg border p-2.5 ' + (oppId === o.id ? 'border-brand bg-blue-50/60' : 'border-gray-200 hover:border-gray-300')}>
                      <input type="radio" name="opp" checked={oppId === o.id} onChange={() => setOppId(o.id)} />
                      <Briefcase className="size-4 text-gray-400" />
                      <span className="min-w-0 flex-1"><span className="block font-medium">{o.name}</span><span className="text-xs text-gray-500">{o.stage}{o.closeDate ? ` · closes ${new Date(o.closeDate).toLocaleDateString()}` : ''} · {o.quotes} quote{o.quotes === 1 ? '' : 's'}</span></span>
                    </label>
                  ))}
                  <label className={'grid cursor-pointer gap-2 rounded-lg border p-2.5 ' + (oppId === 'new' ? 'border-brand bg-blue-50/60' : 'border-dashed border-gray-300 hover:border-gray-400')}>
                    <span className="flex items-center gap-3"><input type="radio" name="opp" checked={oppId === 'new'} onChange={() => setOppId('new')} /><Plus className="size-4 text-brand" /><span className="font-medium text-brand">New opportunity</span></span>
                    {oppId === 'new' && (
                      <span className="grid gap-2 pl-7">
                        <input value={newOpp.name} onChange={(e) => setNewOpp({ ...newOpp, name: e.target.value })} placeholder="Opportunity name" className="rounded border border-gray-300 px-2 py-1.5" />
                        <span className="flex gap-2">
                          <label className="grid flex-1 gap-0.5 text-xs text-gray-600">Close date<input type="date" value={newOpp.closeDate} onChange={(e) => setNewOpp({ ...newOpp, closeDate: e.target.value })} className="rounded border border-gray-300 px-2 py-1 text-sm text-gray-900" /></label>
                          <label className="grid flex-1 gap-0.5 text-xs text-gray-600">Stage<select value={newOpp.stage} onChange={(e) => setNewOpp({ ...newOpp, stage: e.target.value })} className="rounded border border-gray-300 px-2 py-1 text-sm text-gray-900">{(stages.length ? stages : ['Prospecting']).map((s) => <option key={s}>{s}</option>)}</select></label>
                        </span>
                      </span>
                    )}
                  </label>
                </div>
              )}
            </section>
          )}

          {/* 3. quote */}
          {account && opps != null && (
            <section className="grid gap-2">
              {step(3, 'Quote', quoteName.trim().length > 1)}
              <label className="relative block"><FileText className="pointer-events-none absolute left-2.5 top-2.5 size-4 text-gray-400" />
                <input value={quoteName} onChange={(e) => { setQuoteName(e.target.value); setNameTouched(true); }} className="w-full rounded-lg border border-gray-300 py-2 pl-8 pr-3 focus:border-brand focus:outline-none" /></label>
              <button onClick={() => setMore(!more)} className="inline-flex w-fit items-center gap-1 text-xs text-gray-600 hover:text-gray-900"><ChevronDown className={'size-3.5 transition ' + (more ? 'rotate-180' : '')} />More</button>
              {more && (
                <label className="grid gap-0.5 text-xs text-gray-600">Price list
                  <select value={priceListId} onChange={(e) => setPriceListId(e.target.value)} className="rounded border border-gray-300 px-2 py-1.5 text-sm text-gray-900">{lists.map((p) => <option key={p.id} value={p.id}>{p.name}{p.default ? ' (default)' : ''}</option>)}</select>
                </label>
              )}
            </section>
          )}
          {error && <p className="flex items-start gap-1.5 rounded border border-red-200 bg-red-50 p-2 text-xs text-red-800"><AlertTriangle className="mt-0.5 size-3.5 shrink-0" />{error}</p>}
        </div>

        <footer className="flex items-center gap-2 border-t border-gray-200 p-4">
          <span className="flex-1 text-xs text-gray-500">{account ? `An Enterprise Quote for ${account.name}${oppId === 'new' ? ', with a new opportunity' : ''}.` : 'Start with the customer.'}</span>
          <button onClick={onClose} className={btn.neutral}>Cancel</button>
          <button disabled={!valid || busy} onClick={create} className={btn.brand + ' px-4'}>{busy ? <Loader2 className="size-4 animate-spin" /> : <Check className="size-4" />}Create quote</button>
        </footer>
      </aside>
    </div>
  );
}
