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
  city?: string | null; postcode?: string | null; status: string; fulfilment?: string; lines: number; products?: string[]; monthly?: number; oneTime?: number };
export type OrderFilters = { search?: string; statuses?: string[]; kinds?: string[]; cities?: string[]; products?: string[]; sort?: string };
export type OrdersView = { master: null | { id: string; number: string; status: string; created: string }; suborders: SubOrder[]; total: number; all?: number; expected?: number;
  byStatus?: Record<string, number>; byKind?: Record<string, number>; byCity?: Record<string, number>; byProduct?: Record<string, number>; filteredMonthly?: number; filteredOneTime?: number; monthly?: number; oneTime?: number; page?: number; pageSize?: number; preview?: OrderPreview };

export type Installed = { product: string; sites: number; monthly: number; onThisQuote: number; memberIds: string[]; examples: string[]; since?: string };
export type CustomerView = { account: { id: string; name: string }; installedSites: number; installed: Installed[];
  quotes: { id: string; name: string; status: string; opportunity?: string; thisQuote: boolean; lines: number; locations: number; monthly?: number; oneTime?: number; modified: string }[];
  orders: { id: string; number: string; name?: string; quote?: string | null; status: string; date?: string; suborders: number; monthly: number; byStatus: Record<string, number> }[] };

export type SubAttr = { code: string; label: string; value: string };
export type SubProduct = { id: string; name: string; code?: string | null; quantity: number; action?: string; provisioning?: string; line?: string; monthly: number; oneTime: number; attributes: SubAttr[]; items: SubProduct[] };
export type SubmitResult = { done: boolean; total: number; jobId?: string; submitted?: number; failed?: number; status?: string; message?: string | null };
export type SuborderDetail = { id: string; number: string; account?: string | null; location?: string | null; address?: string | null; status: string; fulfilment?: string | null; startDate?: string | null;
  amount: number; monthly: number; oneTime: number; primaryOrder?: string | null; quote?: string | null; products: SubProduct[]; productCount: number; itemCount: number };

export const setup = {
  suborder: (orderId: string) => get<SuborderDetail>(`${BASE}/suborder?orderId=${orderId}`),
  account: (quoteId: string) => get<CustomerView>(`${BASE}/account?quoteId=${quoteId}`),
  accounts: (search: string) => get<{ accounts: AccountHit[] }>(`${BASE}/accounts?search=${enc(search)}`),
  opportunities: (accountId: string) => get<{ opportunities: OpportunityHit[]; stages: string[] }>(`${BASE}/opportunities?accountId=${accountId}`),
  priceLists: () => get<{ priceLists: PriceList[] }>(`${BASE}/pricelists`),
  createQuote: (b: { accountId: string; quoteName: string; opportunityId?: string; newOpportunity?: { name: string; closeDate?: string; stage?: string }; priceListId?: string }) =>
    post<{ quoteId: string; opportunityId: string; newOpportunity: boolean }>(`${BASE}/createquote`, b),
  addMembers: (quoteId: string, members: NewMember[]) => post<AddMembersResult>(`${BASE}/addmembers`, { quoteId, members }),
  orderPreview: (quoteId: string) => get<OrderPreview>(`${BASE}/orderpreview?quoteId=${quoteId}`),
  /** ESM's own submit: only suborders that are Ready To Submit; all of them when no orderIds. One runs at once, several in ESM's background job. */
  submitSuborders: (quoteId: string, orderIds?: string[]) => post<SubmitResult>(`${BASE}/submitsuborders`, { quoteId, orderIds }),
  submitStatus: (jobId: string) => get<{ done: boolean; status: string; priced: number; failed: number; total: number; message?: string | null }>(`${BASE}/submitstatus?jobId=${jobId}`),
  createFinalOrders: (quoteId: string) => post<{ masterOrderId: string; expectedSuborders: number }>(`${BASE}/createfinalorders`, { quoteId }),
  orders: (quoteId: string, o: OrderFilters & { page?: number; all?: boolean } = {}) => {
    const l = (k: string, v?: string[]) => (v?.length ? `&${k}=${enc(v.join(','))}` : '');
    return get<OrdersView>(`${BASE}/orders?quoteId=${quoteId}&page=${o.page ?? 1}${o.search ? `&search=${enc(o.search)}` : ''}${l('statuses', o.statuses)}${l('kinds', o.kinds)}${l('cities', o.cities)}${l('products', o.products)}${o.sort ? `&sort=${o.sort}` : ''}${o.all ? '&pageSize=all' : ''}`);
  },
};
