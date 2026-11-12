import { useState, type ReactNode } from 'react';
import { btn } from './ui';

type Ask = { title: string; body: string; ok: string; cancel?: string; resolve: (ok: boolean) => void };

/** One in-page confirmation used everywhere (Cancel working cart, Remove, narrowing locations); never the browser's own dialog. */
export function useConfirm(): [ReactNode, (title: string, body: string, ok: string, cancel?: string) => Promise<boolean>] {
  const [ask, setAsk] = useState<Ask | null>(null);
  const confirm = (title: string, body: string, ok: string, cancel?: string) => new Promise<boolean>((resolve) => setAsk({ title, body, ok, cancel, resolve }));
  const close = (v: boolean) => { const a = ask; setAsk(null); a?.resolve(v); };
  const el = ask ? (
    <div className="fixed inset-0 z-50 grid place-items-center bg-black/30 p-4" role="dialog" aria-modal="true">
      <div className="grid w-full max-w-md gap-3 rounded-md bg-white p-5 text-sm shadow-xl">
        <h2 className="text-base font-bold">{ask.title}</h2>
        <p className="text-gray-700">{ask.body}</p>
        <div className="flex justify-end gap-2">
          <button onClick={() => close(false)} className={btn.neutral}>{ask.cancel ?? 'Keep working'}</button>
          <button onClick={() => close(true)} className={btn.brand}>{ask.ok}</button>
        </div>
      </div>
    </div>
  ) : null;
  return [el, confirm];
}
