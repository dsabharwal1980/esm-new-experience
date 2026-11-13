import { useEffect, useState } from 'react';
import { RefreshCw } from 'lucide-react';

/** the build this tab is running: the hashed name of its main script */
const running = () => (document.querySelector('script[type="module"][src*="assets/index-"]') as HTMLScriptElement | null)?.src.match(/index-[\w-]+\.js/)?.[0] ?? null;

/**
 * A tab left open keeps running the version it loaded. This checks now and then (and when the tab comes back into view)
 * whether a newer version has been deployed, and offers a reload, so an old tab never shows old behaviour unnoticed.
 */
export default function UpdateBar() {
  const [newer, setNewer] = useState(false);
  useEffect(() => {
    const mine = running();
    if (!mine) return;
    let stop = false;
    const check = async () => {
      try {
        const html = await (await fetch(window.location.href, { cache: 'no-store', credentials: 'same-origin' })).text();
        const latest = html.match(/index-[\w-]+\.js/)?.[0];
        if (!stop && latest && latest !== mine) setNewer(true);
      } catch { /* offline or signed out: try again later */ }
    };
    const t = window.setInterval(check, 3 * 60 * 1000);
    const onVisible = () => { if (document.visibilityState === 'visible') void check(); };
    document.addEventListener('visibilitychange', onVisible);
    void check();
    return () => { stop = true; window.clearInterval(t); document.removeEventListener('visibilitychange', onVisible); };
  }, []);
  if (!newer) return null;
  return (
    <div role="status" className="sticky top-0 z-[60] flex items-center justify-center gap-3 bg-amber-50 px-4 py-1.5 text-sm text-amber-900 shadow-sm">
      A newer version of this app is available. Reload to use it.
      <button onClick={() => window.location.reload()} className="inline-flex items-center gap-1 rounded border border-amber-300 bg-white px-2 py-0.5 text-xs font-medium hover:bg-amber-100"><RefreshCw className="size-3" />Reload</button>
    </div>
  );
}
