import { apiGet as get, apiPost as post } from './esmCart';

/** Starting a deal and finishing it: accounts, opportunities, new quotes, locations, final orders (service /esmquote/v1). */
const BASE = '/services/apexrest/esmquote/v1';
const enc = encodeURIComponent;

export type AccountHit = { id: string; name: string; city?: string; type?: string; openOpportunities: number; quotes: number };
export type OpportunityHit = { id: string; name: string; stage: string; closeDate?: string; quotes: number };
export type PriceList = { id: string; name: string; default: boolean };
export type NewMember = { name?: string; street?: string; city?: string; postcode?: string; country?: string; state?: string; type?: 'Location' | 'Subscriber';
  firstName?: string; lastName?: string; email?: string; phone?: string; groupId?: string; groupName?: string };
export type AddMembersResult = { added: number; memberIds: string[]; skipped: { name: string; why: string }[]; groupsCreated: number; addressCheck: string };
export type OrderCheck = { key: string; ok: boolean; blocking: boolean; text: string; fix: 'summary' | 'discounts' | 'orders' | 'locations' };
export type OrderPreview = { suborders: number; forLocations: number; openSlots: number; independent: number; ready: boolean; masterOrderId?: string | null;
  openSlotGroups: { group: string; groupId: string; expected: number; locations: number; openSlots: number }[]; checks: OrderCheck[] };
export type SubOrder = { id: string; number: string; label: string; kind: 'location' | 'openSlot' | 'independent'; group?: string | null; groupId?: string | null;
  city?: string | null; postcode?: string | null; status: string; fulfilment?: string; lines: number; monthly?: number; oneTime?: number };
export type OrdersView = { master: null | { id: string; number: string; status: string; created: string }; suborders: SubOrder[]; total: number; all?: number; expected?: number;
  byStatus?: Record<string, number>; byKind?: Record<string, number>; monthly?: number; oneTime?: number; page?: number; pageSize?: number; preview?: OrderPreview };

export const setup = {
  accounts: (search: string) => get<{ accounts: AccountHit[] }>(`${BASE}/accounts?search=${enc(search)}`),
  opportunities: (accountId: string) => get<{ opportunities: OpportunityHit[]; stages: string[] }>(`${BASE}/opportunities?accountId=${accountId}`),
  priceLists: () => get<{ priceLists: PriceList[] }>(`${BASE}/pricelists`),
  createQuote: (b: { accountId: string; quoteName: string; opportunityId?: string; newOpportunity?: { name: string; closeDate?: string; stage?: string }; priceListId?: string }) =>
    post<{ quoteId: string; opportunityId: string; newOpportunity: boolean }>(`${BASE}/createquote`, b),
  addMembers: (quoteId: string, members: NewMember[]) => post<AddMembersResult>(`${BASE}/addmembers`, { quoteId, members }),
  orderPreview: (quoteId: string) => get<OrderPreview>(`${BASE}/orderpreview?quoteId=${quoteId}`),
  createFinalOrders: (quoteId: string) => post<{ masterOrderId: string; expectedSuborders: number }>(`${BASE}/createfinalorders`, { quoteId }),
  orders: (quoteId: string, o: { page?: number; search?: string; groupId?: string; status?: string } = {}) =>
    get<OrdersView>(`${BASE}/orders?quoteId=${quoteId}&page=${o.page ?? 1}${o.search ? `&search=${enc(o.search)}` : ''}${o.groupId ? `&groupId=${o.groupId}` : ''}${o.status ? `&status=${enc(o.status)}` : ''}`),
};
