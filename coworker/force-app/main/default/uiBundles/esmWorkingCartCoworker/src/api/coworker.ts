/**
 * ESM Coworker: talks to the coworker service in the org (runs as the signed-in user).
 * The coworker never changes the quote: it prepares proposals; Apply / Undo / Discard / Re-check run ESM operations in the background.
 */
import { getFetch } from './esmCart';

const BASE = '/services/apexrest/esmcoworker/v1';

export type ProposalState = 'Info' | 'Open' | 'Applying' | 'Applied' | 'Undoing' | 'Undone' | 'Discarding' | 'Discarded' | 'Checking' | 'Stale' | 'Failed';
export type Proposal = {
  id: string; kind: 'cart' | 'discount' | 'group' | 'document_plan' | 'screen'; state: ProposalState; title: string; facts: string[];
  primary?: string; stale?: boolean; error?: string | null; expired?: boolean;
  payload?: any; result?: any;
};
export type CoworkerView = {
  requestId: string; name: string; status: 'Working' | 'Waiting for user' | 'Done' | 'Failed'; statusText?: string | null;
  reply?: string | null; agentSessionId?: string | null; proposals: Proposal[]; ms?: number | null;
};
/** One "To check" item, worked out from the ESM Coworker Check settings: the screen and filter that show it, and an optional follow-up question */
export type Insight = { key: string; count: number; title: string; ask?: string | null; screen?: 'locations' | 'summary' | 'discounts' | 'none'; filter?: Record<string, unknown> | null };
export type CoworkerContext = { quoteId: string; tab: string; cartId?: string | null; selection: CwSelection;
  /** the start page: no quote yet; what the user attached, as read in the browser */
  start?: boolean; fileName?: string; documentText?: string };
/** What the user has selected in the screen: locations, groups and, on the Summary tab, a quote line; label says it in words. */
export type CwSelection = { groupIds: string[]; memberIds: string[]; lineIds?: string[]; label?: string; source?: string;
  discountIds?: string[]; discountDraft?: { name?: string; value: string; method: string; charge: string; productIds: string[] } };

async function call<T>(method: 'GET' | 'POST', path: string, body?: unknown): Promise<T> {
  const f = await getFetch();
  const res = await f(BASE + path, { method, headers: { Accept: 'application/json', 'Content-Type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await res.text();
  let json: any = null;
  try { json = text ? JSON.parse(text) : null; } catch { throw new Error('The coworker sent an unexpected response.'); }
  if (!res.ok || json?.error) throw new Error(json?.error ?? `The coworker is not available (HTTP ${res.status}).`);
  return json as T;
}

export const coworker = {
  ask: (ctx: CoworkerContext, text: string, agentSessionId?: string | null, previousRequestId?: string | null) =>
    call<{ requestId: string; status: string; statusText?: string }>('POST', '/requests', { ...ctx, text, agentSessionId, previousRequestId }),
  get: (requestId: string) => call<CoworkerView>('GET', `/requests/${requestId}`),
  op: (requestId: string, pid: string, op: 'apply' | 'undo' | 'discard' | 'recheck', edits?: Record<string, string>) =>
    call<CoworkerView>('POST', `/requests/${requestId}/proposals/${pid}/${op}`, edits ? { edits } : {}),
  setState: (requestId: string, pid: string, state: ProposalState, result?: unknown) =>
    call<CoworkerView>('POST', `/requests/${requestId}/proposals/${pid}/state`, { state, result }),
  document: (quoteId: string, fileName: string, body: { rows?: unknown[]; text?: string }) =>
    call<{ requestId: string; status: string; statusText?: string }>('POST', '/documents', { quoteId, fileName, ...body }),
  answers: (requestId: string, pid: string, answers: Record<string, string>) =>
    call<CoworkerView>('POST', `/requests/${requestId}/proposals/${pid}/answers`, { answers }),
  insights: (quoteId: string) => call<{ count: number; items: Insight[] }>('GET', `/insights?quoteId=${encodeURIComponent(quoteId)}`),
};

/** States in which ESM is still working on a proposal in the background. */
export const BUSY: ProposalState[] = ['Applying', 'Undoing', 'Discarding', 'Checking'];
