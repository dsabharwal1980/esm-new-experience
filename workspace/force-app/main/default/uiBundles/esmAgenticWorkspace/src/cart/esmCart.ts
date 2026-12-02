/**
 * Client for the connected org. Everything here is live:
 *  - /services/apexrest/esmcart/*                     read model (quote, locations, catalog, quote lines with price waterfall)
 *  - /services/apexrest/vlocity_cmt/v1/integrationprocedure/*   standard ESM procedures (working cart, apply to groups, edit)
 *  - /services/apexrest/vlocity_cmt/v2/cpq/carts/*    standard cart APIs (add, promotions, price adjustment, attributes)
 * Inside Salesforce the platform SDK supplies the authenticated fetch; in the local live preview the same paths are
 * forwarded to the org by the preview server. There is no sample data.
 */
import { createDataSDK } from '@salesforce/platform-sdk';

export type Member = {
  id: string; name: string; type?: string; street?: string; city?: string; postalCode?: string;
  country?: string; addressStatus?: string; connectionType?: string; maxDownload?: string | number; maxUpload?: string | number; group?: string;
  groupId?: string; createdDate?: string;
};
export type QuoteInfo = { id: string; name: string; status: string; accountName: string; accountId?: string; priceList: string; priceListId?: string; oneTimeTotal: number; recurringTotal: number; oneTimeExpected?: number; recurringExpected?: number; totalSalesValue?: number };
export type Bucket = { key: string; count: number; id?: string };
export type Scope = { total: number; quoteTotal: number; groupIds: string[]; memberIds: string[]; byGroup: Bucket[]; byConnectionType: Bucket[]; byCity: Bucket[]; byAddressStatus: Bucket[] };
export type QuoteAdjustment = {
  id: string; name: string; kind: 'promotion' | 'discount'; charge: 'recurring' | 'oneTime'; method: 'percent' | 'amount';
  value: number; appliesToAll: boolean; productIds: string[]; families?: string[]; status?: string; applied?: boolean;
  /* quote discount details, as recorded on the Enterprise Quote */
  description?: string; approvalStatus?: string; startDate?: string; endDate?: string; duration?: number; durationUnit?: string;
  productNames?: string[]; createdBy?: string; createdDate?: string;
};
export type TrailStep = { source: 'list' | 'quote' | 'cart'; kind: 'list' | 'promotion' | 'discount' | 'adjustment' | 'rule'; label: string; how: string; amount: number; running?: number; promotionId?: string; adjustmentId?: string; discountId?: string };
export type QuoteLineVariant = { count: number; expected?: number | null; lineNumber?: string; action?: string; createdDate?: string; quantity?: number; components?: number; groupId?: string; memberIds?: string[]; lineId?: string; member?: string; site?: string; recurringNet: number; oneTimeNet: number; recurringTrail: TrailStep[]; oneTimeTrail: TrailStep[]; note?: string; bundleRecurring?: number | null; bundleOneTime?: number | null;
  /** the settings of the offer and the items inside it (Summary tab) */
  settings?: LineSetting[] };
export type RootItem = { lineId: string; name: string; code?: string; quantity?: number; depth: number; root: boolean; recurringNet?: number; oneTimeNet?: number; recurringTrail: TrailStep[]; oneTimeTrail: TrailStep[] };
export type QuoteLineProduct = { productId: string; name: string; lines: number; variants: QuoteLineVariant[] };
export type Context = { quote: QuoteInfo; members: Member[]; scope: Scope; appliedPromotions: { id: string; name: string; status?: string }[]; quoteAdjustments?: QuoteAdjustment[] };
export type MemberPage = { total: number; page: number; pageSize: number; rows: Member[] };
/* ---------- Summary and Location tab filters ---------- */
export type Facet = { id?: string; name: string; count: number };
/** one setting of an offer or of an item inside it, as configured on a quote line */
export type LineSetting = { item: string; root: boolean; label: string; value: string };
export type SummaryFacets = { rootProducts: Facet[]; childProducts: Facet[]; groups: Facet[]; actions: Facet[]; settings?: { label: string; values: { value: string; count: number }[] }[]; firstAdded?: string; lastAdded?: string; total: number };
export type SummaryFilters = { addedFrom?: string; addedTo?: string; rootProductIds?: string[]; settings?: string[]; childProductId?: string; appliedTo?: '' | 'group' | 'location';
  groupIds?: string[]; actions?: string[]; minMonthly?: string; maxMonthly?: string; priceChanges?: string[]; sort?: string };
export type MemberFacets = { groups: Facet[]; cities: Facet[]; connectionTypes: Facet[]; addressStatuses: Facet[]; offers?: Facet[]; notChecked?: number; quoted?: number; notQuoted?: number; firstAdded?: string; lastAdded?: string };
export type MemberIdResult = { ids: string[]; total: number; unmatched: string[]; inGroups: Facet[]; ungrouped: number; ungroupedIds: string[] };
export type MemberFilters = { addedFrom?: string; addedTo?: string; groupIds?: string[]; cities?: string[]; connectionTypes?: string[]; addressStatuses?: string[];
  products?: '' | 'with' | 'without'; list?: string[]; offerIds?: string[]; sort?: string;
  /** specific locations, for example the ones that already have a product: these locations and every location of these groups */
  ids?: string[]; idGroups?: string[]; idsLabel?: string };
const cleanF = (f?: object) => Object.fromEntries(Object.entries(f ?? {}).filter(([, v]) => v !== undefined && v !== '' && !(Array.isArray(v) && !v.length)));
const filtersQs = (f?: object) => { const clean = cleanF(f); return Object.keys(clean).length ? `&filters=${encodeURIComponent(JSON.stringify(clean))}` : ''; };
export type ScopeParams = { groupIds?: string[]; memberIds?: string[] };
export type MemberQuery = { scope?: ScopeParams; search?: string; groupId?: string; page?: number; pageSize?: number; targetGroupIds?: string[]; connectionType?: string; city?: string };
export type Product = { id: string; name: string; code: string; family?: string; description?: string; recurring?: number | null; oneTime?: number | null; pricebookEntryId?: string; catalog?: string; subCatalog?: string; attributes?: Record<string, string | string[]> };
export type QuoteSummary = { id: string; name: string; status: string; accountName: string; members: number };
export type CartAttribute = { code: string; label: string; value: string; options: string[]; hasRules?: boolean;
  /** how ESM asks for it: a list of values, or a typed value (text, email, phone, date, number) */
  inputType?: string; dataType?: string; required?: boolean; readonly?: boolean };
/* ---------- bundles: one root line with its children, add-ons, rules and Relies On links ---------- */
export type TreeItem = { lineId: string; productId: string; name: string; code: string; quantity: number; ref: string; parentRef?: string; lineNumber?: string;
  recurring?: number; oneTime?: number; values: Record<string, string>; message?: string; action?: string;
  /** this line's own price steps (list, quote discount, promotion, price adjustment) */
  recurringTrail?: TrailStep[]; oneTimeTrail?: TrailStep[] };
export type StructNode = { parentProductId: string; productId: string; name: string; min: number; max: number; defaultQty: number; depth: number;
  price?: { recurring: number; oneTime: number }; pricebookEntryId?: string };
export type RuleRef = { rule: string; because?: string; triggerProductId: string; productId: string; productName: string };
export type ReliesOn = { id: string; name: string; sourceProductId: string; sourceName: string; targetProductId: string; targetName: string; max?: number };
export type LinkRef = { id: string; sourceLineId: string; sourceName: string; targetLineId?: string; targetName?: string; type: string };
export type LineTree = { rootLineId: string; rootProductId: string; items: TreeItem[]; structure: StructNode[]; autoAdds: RuleRef[]; excludes: RuleRef[];
  reliesOn: ReliesOn[]; links: LinkRef[]; labels: Record<string, string> };
/** Why some locations can't take a product, from ESM's eligibility rules (context rules / ProductEligibilityMatrix). */
export type EligibilityReason = { message?: string; count: number; field: string; required: string[]; found: Record<string, number> };
export type Eligibility = { total: number; rules: number; products: Record<string, { ineligible: number; reasons: EligibilityReason[]; memberIds?: string[] }>;
  /** Bulk Eligibility API: matrix and version used, distinct location contexts evaluated, rules it could not evaluate */
  matrix?: string; version?: number; contexts?: number; evaluatedBy?: string; unsupported?: { productCode?: string; expression?: string; why: string }[]; cached?: boolean; ms?: number };
/** Catalog: which products appear comes from ESM's standard offers (source); list prices from the quote's price list. */
export type Catalog = { products: Product[]; source?: string; onPriceList?: number; hiddenByEsm?: number };
const CATALOG_TTL = 15 * 60 * 1000;
/** where the last catalog came from (shown in Add products) */
export const catalogMeta: { source?: string; hiddenByEsm?: number } = {};
/** A promotion applied in a cart, with the details ESM shows under View Details. */
export type AppliedPromotion = { id: string; promotionId: string; name: string; lineId?: string; code?: string; description?: string; startDate?: string; endDate?: string; duration?: number; durationUnit?: string; cannotBeCombined?: boolean };
/* ---------- cart templates: pre-configured products with options, promotions and price adjustments ---------- */
export type TemplateOption = { label: string; value: string; preset: boolean; defaultValue?: string };
export type TemplateProduct = { productId: string; name: string; code: string; quantity: number; ref: string; parentRef?: string; recurring?: number; oneTime?: number;
  options: TemplateOption[]; adjusted?: boolean };
/** products = root products; lines = every line (components too) with the attribute values the template sets */
export type CartTemplate = { id: string; name: string; category?: string; description?: string; tags: string[]; recurring?: number; oneTime?: number;
  products: TemplateProduct[]; lines: TemplateProduct[]; promotions: string[]; adjustedLines: number };

const BASE = '/services/apexrest/esmcart';
const IP = '/services/apexrest/vlocity_cmt/v1/integrationprocedure';
const CART = '/services/apexrest/vlocity_cmt/v2/cpq/carts';
const scopeQs = (s?: ScopeParams) => (s?.groupIds?.length ? `&groupIds=${s.groupIds.join(',')}` : '') + (s?.memberIds?.length ? `&memberIds=${s.memberIds.join(',')}` : '');
const FIELDS_TO_COPY = ['Name', 'OpportunityId', 'Pricebook2Id', 'vlocity_cmt__PriceListId__c', 'vlocity_cmt__PriceListId__r.Name'];

let fetcher: Promise<typeof fetch> | null = null;
function getFetch(): Promise<typeof fetch> {
  if (!fetcher) {
    const inSalesforce = typeof (globalThis as any).SFDC_ENV !== 'undefined';
    fetcher = inSalesforce
      ? createDataSDK().then((s: any) => (s.fetch ? s.fetch.bind(s) : fetch.bind(window))).catch(() => fetch.bind(window))
      : Promise.resolve(fetch.bind(window));
  }
  return fetcher;
}
/* ---------- internal performance capture (not shown in the UI) ---------- */
export type PerfEntry = { at: string; method: string; call: string; ms: number; ok: boolean; note?: string };
const perfLog: PerfEntry[] = ((globalThis as any).__esmPerf = (globalThis as any).__esmPerf ?? []);
const perfOn = () => { try { return /[?&]c__perf=1/.test(location.search) || localStorage.getItem('esmPerf') === '1'; } catch { return false; } };
let perfNote = '';
/** Labels the next calls with the user action that caused them (for example "Changed Access speed (rule)"). */
export const perfAction = (note: string) => { perfNote = note; };
const callName = (method: string, path: string) => {
  const p = path.split('?')[0];
  if (/\/itemattributes$/i.test(p)) return 'putItemAttributes';
  if (/\/carts\/[^/]+\/items$/.test(p)) return method === 'PUT' ? 'putCartItems' : method === 'POST' ? 'postCartItems' : 'getCartItems';
  if (/\/items\/[^/]+\/pricing\/[^/]+$/.test(p)) return 'deleteAdjustment';
  if (/\/items\/[^/]+\/pricing$/.test(p)) return 'applyAdjustment';
  if (/\/promotions$/.test(p)) return method === 'DELETE' ? 'deleteAppliedPromoItems' : 'postCartPromotions';
  if (/\/price$/.test(p)) return 'getCartLineItemPrices';
  if (/integrationprocedure\//.test(p)) return 'IP ' + p.split('integrationprocedure/')[1].replace(/\/$/, '');
  if (/apexrest\/esmcart\//.test(p)) return 'read ' + p.split('esmcart/')[1];
  if (/apexrest\/esmquote\//.test(p)) return 'setup ' + p.split('esmquote/')[1];
  return method + ' ' + p;
};
async function request<T>(method: string, path: string, body?: unknown): Promise<T> {
  const f = await getFetch();
  const t0 = performance.now();
  const res = await f(path, { method, headers: { Accept: 'application/json', 'Content-Type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await res.text();
  const entry: PerfEntry = { at: new Date().toISOString().slice(11, 19), method, call: callName(method, path), ms: Math.round(performance.now() - t0), ok: res.ok, note: perfNote || undefined };
  perfLog.push(entry);
  if (perfOn()) console.info('[esm-perf]', entry.call, entry.ms + ' ms', entry.note ?? '');
  let json: any = null;
  try { json = text ? JSON.parse(text) : null; } catch { throw new Error(`${path}: unexpected response`); }
  if (!res.ok || (json && json.error && !json.records)) throw new Error(typeof json?.error === 'string' ? json.error : `${path}: HTTP ${res.status}`);
  if (Array.isArray(json) && json[0]?.errorCode) throw new Error(json[0].message);
  if (json && json.success === false) throw new Error(json.result?.error ?? 'The request failed');
  return json as T;
}
const get = <T,>(p: string) => request<T>('GET', p);
const post = <T,>(p: string, b: unknown) => request<T>('POST', p, b);

const idOf = (r: any) => (typeof r?.Id === 'object' ? r?.Id?.value : r?.Id);
/** Finds a line (any depth) inside a bundle record from getCartItems. */
export function findLine(record: any, lineId: string): any {
  if (!record) return null;
  if (idOf(record) === lineId) return record;
  for (const k of ['lineItems', 'childProducts', 'productGroups']) for (const x of record?.[k]?.records ?? []) { const f = findLine(x, lineId); if (f) return f; }
  return null;
}
/** Runs one of the actions the cart returns on a record (deleteitem, cloneitem, ...) exactly as described by the action. */
async function runAction(action: any) {
  const rest = action?.rest; if (!rest) throw new Error('This action is not available for the line.');
  const link = String(rest.link).replace(/^.*?(\/services\/)/, '/services/');
  const params = rest.params ?? {};
  if (rest.method === 'GET' || rest.method === 'DELETE') {
    const qs = Object.entries(params).filter(([, v]) => v != null && typeof v !== 'object').map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`).join('&');
    return request<any>(rest.method, link + (link.includes('?') ? '&' : '?') + qs);
  }
  return request<any>(rest.method, link, params);
}
/** Attributes of a cart line record (from getCartItems or putItemAttributes). */
export function attributesOf(record: any): CartAttribute[] {
  const out: CartAttribute[] = [];
  for (const c of record?.attributeCategories?.records ?? []) for (const a of c.productAttributes?.records ?? [])
    out.push({ code: a.code, label: a.label, value: a.userValues == null ? '' : String(a.userValues),
      // a typed value (an email, a name, a date) has one empty entry, not a list: only real values are choices
      options: (a.values ?? []).filter((v: any) => !v.disabled && v.value != null && String(v.value) !== '').map((v: any) => String(v.value)),
      hasRules: !!a.hasRules, inputType: a.inputType ?? undefined, dataType: a.dataType ?? undefined, required: !!a.required, readonly: !!a.readonly });
  return out;
}
/** Sets one attribute value on a cart line record (in place). */
export function setAttr(record: any, label: string, value: string) {
  for (const c of record?.attributeCategories?.records ?? []) for (const a of c.productAttributes?.records ?? []) if (a.label === label) a.userValues = value;
}


/* ---------- quote discounts (same records as Price Changes on the Enterprise Quote) ---------- */
export type DiscountPricing = { charge: 'recurring' | 'oneTime'; method: 'percent' | 'amount'; value: number; label?: string };
export type QuoteDiscountInfo = { id: string; name: string; description?: string; appliesToAll: boolean; productIds?: string[]; productNames?: string[]; approvalStatus?: string;
  createdBy?: string; createdDate?: string; templateId?: string; pricing: DiscountPricing[];
  /** a custom discount waiting for approval: it changes no price until it is approved */
  held?: boolean;
  /* approval: who it is with and since when, whether this user can decide, and the last decision */
  approver?: string; submittedDate?: string; canDecide?: boolean; decisionBy?: string; decisionDate?: string; decisionComment?: string };
export type DiscountTemplate = { id: string; name: string; code?: string; description?: string; appliesToAll: boolean; pricing: DiscountPricing[] };
/** A discount as something that can be created: from a template, or custom. */
export type DiscountDef = { templateId?: string; name: string; description?: string; reason?: string; charge?: 'recurring' | 'oneTime'; method?: 'percent' | 'amount'; value?: number; productIds?: string[] };
export type DiscountList = { discounts: QuoteDiscountInfo[]; templates: DiscountTemplate[]; products: { id: string; name: string; count: number }[];
  approval?: { active: boolean; approvers: string[]; queue: string };
  /** approved discounts that were activated when the list was read: the quote needs repricing */
  activated?: number };
export type DiscountPreview = { lines: number; rootLines: number; locations: number; total: number; perLocation: number; charge: 'recurring' | 'oneTime' };

/** Bundle structure per bundle line for this session: ESM's catalog read is the slow part and does not change while you edit. */
const structureMemo = new Map<string, Promise<{ structure: StructNode[]; productIds: string[] }>>();

export const api = {
  /* ---------- read model ---------- */
  quotes: () => get<{ quotes: QuoteSummary[] }>(`${BASE}/quotes`),
  context: (quoteId: string, scope?: ScopeParams) => get<Context>(`${BASE}/context?quoteId=${encodeURIComponent(quoteId)}${scopeQs(scope)}`),
  members: (quoteId: string, o: MemberQuery) => get<MemberPage>(
    `${BASE}/members?quoteId=${encodeURIComponent(quoteId)}${scopeQs(o.scope)}` +
    `${o.search ? `&search=${encodeURIComponent(o.search)}` : ''}${o.groupId ? `&groupId=${o.groupId}` : ''}` +
    `${o.targetGroupIds?.length ? `&targetGroupIds=${o.targetGroupIds.join(',')}` : ''}` +
    `${o.connectionType ? `&connectionType=${encodeURIComponent(o.connectionType)}` : ''}${o.city ? `&city=${encodeURIComponent(o.city)}` : ''}` +
    `&page=${o.page ?? 1}&pageSize=${o.pageSize ?? 25}`),
  memberIds: (quoteId: string, scope: ScopeParams, t: { targetGroupIds?: string[]; connectionType?: string; city?: string }) => get<{ ids: string[]; total: number }>(
    `${BASE}/memberids?quoteId=${quoteId}${scopeQs(scope)}${t.targetGroupIds?.length ? `&targetGroupIds=${t.targetGroupIds.join(',')}` : ''}` +
    `${t.connectionType ? `&connectionType=${encodeURIComponent(t.connectionType)}` : ''}${t.city ? `&city=${encodeURIComponent(t.city)}` : ''}`),
  /** Eligibility of every product with rules, for the selected locations narrowed by a configuration's target. */
  eligibility: (quoteId: string, scope: ScopeParams, t: { targetGroupIds?: string[]; connectionType?: string; city?: string }) => get<Eligibility>(
    `${BASE}/eligibility?quoteId=${quoteId}${scopeQs(scope)}${t.targetGroupIds?.length ? `&targetGroupIds=${t.targetGroupIds.join(',')}` : ''}` +
    `${t.connectionType ? `&connectionType=${encodeURIComponent(t.connectionType)}` : ''}${t.city ? `&city=${encodeURIComponent(t.city)}` : ''}`),
  /** cached in the browser for 15 minutes per quote, so reopening a quote does not wait for ESM's offers again */
  catalog: async (quoteId: string, fresh = false): Promise<Catalog> => {
    const key = `esm.catalog.${quoteId}`;
    try { const c = JSON.parse(sessionStorage.getItem(key) ?? 'null'); if (!fresh && c && Date.now() - c.at < CATALOG_TTL) { catalogMeta.source = c.data.source; catalogMeta.hiddenByEsm = c.data.hiddenByEsm; return c.data; } } catch { /* no storage */ }
    const data = await get<Catalog>(`${BASE}/catalog?quoteId=${encodeURIComponent(quoteId)}`);
    try { sessionStorage.setItem(key, JSON.stringify({ at: Date.now(), data })); } catch { /* quota */ }
    catalogMeta.source = data.source; catalogMeta.hiddenByEsm = data.hiddenByEsm;
    return data;
  },
  /** Bulk Eligibility API with the ineligible location ids per product (the gate before applying a working cart) */
  bulkEligibility: (quoteId: string, t: { groupIds?: string[]; memberIds?: string[] }, productCodes: string[]) =>
    post<Eligibility>(`${BASE}/bulkeligibility`, { quoteId, groupIds: t.groupIds ?? [], memberIds: t.memberIds ?? [], productCodes, withMembers: true }),
  /** Lines of a quote or working cart with the actual price waterfall from the pricing log. */
  /** Summary tab: one row per root line (a location or a quote group), paged, as in ESM. */
  summaryLines: (quoteId: string, page = 1, pageSize = 10, search = '', filters?: SummaryFilters) => get<{ total: number; page: number; pageSize: number; rows: QuoteLineProduct[]; recurringTotal?: number; oneTimeTotal?: number; recurringExpected?: number; oneTimeExpected?: number }>(`${BASE}/summarylines?quoteId=${encodeURIComponent(quoteId)}&page=${page}&pageSize=${pageSize}${search ? `&search=${encodeURIComponent(search)}` : ''}${filtersQs(filters)}`),
  /** Summary tab: the offer and every item it includes, each with its own price steps. */
  rootItems: (quoteId: string, lineId: string) => get<{ items: RootItem[]; recurringTotal: number; oneTimeTotal: number }>(`${BASE}/rootitems?quoteId=${encodeURIComponent(quoteId)}&lineId=${lineId}`),
  summaryFacets: (quoteId: string, rootProductIds: string[] = []) => get<SummaryFacets>(`${BASE}/summaryfacets?quoteId=${encodeURIComponent(quoteId)}${rootProductIds.length ? `&rootProductIds=${rootProductIds.join(',')}` : ''}`),
  /* POST so a pasted list of hundreds of sites fits */
  memberList: (quoteId: string, page: number, pageSize: number, search: string, filters?: MemberFilters) => post<MemberPage>(`${BASE}/memberlist`, { quoteId, page, pageSize, search, filters: cleanF(filters) }),
  memberListIds: (quoteId: string, search: string, filters?: MemberFilters) => post<MemberIdResult>(`${BASE}/memberlistids`, { quoteId, search, filters: cleanF(filters) }),
  /** Standard ESM procedure: creates a quote group and moves the given locations into it. */
  createGroup: (quoteId: string, name: string, memberIds: string[]) => post<any>(`${IP}/create_NewGroupAssignMembers/`, { GroupName: name, MemberType: 'Location', SalesQuoteId: quoteId, Members: memberIds.map((Id) => ({ Id })) }),
  memberFacets: (quoteId: string) => get<MemberFacets>(`${BASE}/memberfacets?quoteId=${encodeURIComponent(quoteId)}`),
  quoteLines: (quoteId: string, scope?: ScopeParams) => get<{ products: QuoteLineProduct[] }>(`${BASE}/quotelines?quoteId=${encodeURIComponent(quoteId)}${scopeQs(scope)}`),

  /* ---------- quote discounts ---------- */
  discounts: (cartId: string) => get<DiscountList>(`${BASE}/discounts?cartId=${encodeURIComponent(cartId)}`),
  discountPreview: (cartId: string, d: { charge: 'recurring' | 'oneTime'; method: 'percent' | 'amount'; value: number; productIds?: string[] }) => post<DiscountPreview>(`${BASE}/discountpreview`, { cartId, ...d }),
  addDiscount: (cartId: string, d: DiscountDef) => post<DiscountList & { createdId?: string }>(`${BASE}/adddiscount`, { cartId, ...d }),
  removeDiscount: (cartId: string, discountId: string) => post<DiscountList & { removed: DiscountDef }>(`${BASE}/removediscount`, { cartId, discountId }),
  /**
   * Reprices a quote or cart with ESM: small carts at once; larger quotes with ESM's background bulk pricing, followed here
   * until it finishes (it carries on on the server if the screen is closed).
   */
  repriceAll: async (cartId: string, onProgress?: (done: number, total: number) => void) => {
    const s = await post<{ done: boolean; jobId?: string; priced?: number; total: number }>(`${BASE}/reprice`, { cartId });
    if (s.done || !s.jobId) { onProgress?.(s.total, s.total); return; }
    onProgress?.(0, s.total);
    for (let i = 0; i < 720; i++) {
      await new Promise((r) => setTimeout(r, 2500));
      const st = await get<{ done: boolean; status: string; priced: number; failed: number; total: number; message?: string }>(`${BASE}/repricestatus?jobId=${s.jobId}`);
      onProgress?.(st.priced, st.total);
      if (st.done) { if (st.status !== 'Success') throw new Error(`ESM could not price every line${st.message ? ': ' + st.message : ''}.`); return; }
    }
  },
  /** Approve or reject a discount (the assigned approver or an admin); a rejection needs a reason. */
  decideDiscount: (cartId: string, discountId: string, decision: 'Approve' | 'Reject', comments?: string) => post<DiscountList>(`${BASE}/decidediscount`, { cartId, discountId, decision, comments }),
  resubmitDiscount: (cartId: string, discountId: string, reason?: string) => post<DiscountList>(`${BASE}/resubmitdiscount`, { cartId, discountId, reason }),
  /** applies an approved custom discount to the Enterprise Quote (approving and applying are separate); reprice afterwards */
  applyDiscount: (quoteId: string, discountId: string) => post<DiscountList>(`${BASE}/applydiscount`, { cartId: quoteId, discountId }),
  /** After a working cart is applied: its discount changes reach the Enterprise Quote. */
  /** after an apply: ESM copied the cart's discounts onto the quote; copies of discounts already there are removed */
  removeCopiedDiscounts: (quoteId: string) => post<{ removed: number }>(`${BASE}/removecopieddiscounts`, { quoteId }),
  syncDiscounts: (quoteId: string, add: DiscountDef[], remove: string[]) => post<{ added: number; removed: number }>(`${BASE}/syncdiscounts`, { quoteId, add, remove }),

  /* ---------- standard ESM procedures ---------- */
  /** Creates a working cart from the Enterprise Quote. The procedure also copies the quote's discounts into it. */
  createWorkingCart: (quoteId: string) => post<{ WorkingCartId: string }>(`${IP}/create_WorkingCart/`, { SalesQuoteId: quoteId, FieldsToCopy: FIELDS_TO_COPY, DefaultFieldValues: {} }),
  /** Copies the working cart to quote groups and/or locations on the Enterprise Quote. */
  applyToQuote: (quoteId: string, cartId: string, groupIds: string[], memberIds: string[]) =>
    post<any>(`${IP}/AddQMQGToWC_CopyToEQ/`, { SalesQuoteId: quoteId, WorkingCartId: cartId, QuoteGroupIds: groupIds.map((Id) => ({ Id })), MemberIds: memberIds.map((Id) => ({ Id })) }),
  /**
   * ESM's own sequence for quote groups: a line on a quote group carries one unit per location in the group, so before copying ESM sets
   * the working cart's quantity to the group's size (b2bExpress_updateQuantityAndReprice) and copies group by group; single locations get
   * quantity 1. ESM later splits the group line into one suborder per location by dividing that quantity by the group's size.
   */
  applyToQuoteGrouped: async (quoteId: string, cartId: string, groupIds: string[], memberIds: string[], batch: boolean, onStep?: (text: string) => void) => {
    /* ESM's copy deletes the working cart once it has copied it, so each further target gets a fresh cart that ESM clones from the
       lines the previous copy created (CloneSalesQToWC_Discounts keeps their settings, adjustments and discounts) */
    let jobId: string | undefined;
    const sizes = groupIds.length ? await get<Record<string, number>>(`${BASE}/groupsizes?quoteId=${quoteId}&groupIds=${groupIds.join(',')}`) : {};
    const targets: { group?: string }[] = [...groupIds.map((g) => ({ group: g })), ...(memberIds.length ? [{}] : [])];
    let cart = cartId; let created: string[] = [];
    const idsOf = (v: unknown) => (Array.isArray(v) ? v.map(String) : String(v ?? '').split(',')).map((x) => x.replace(/[\[\]"' ]/g, '')).filter(Boolean);
    for (let i = 0; i < targets.length; i++) {
      const t = targets[i];
      if (i > 0) {
        if (!created.length) throw new Error('ESM did not say which lines it added, so the cart could not be applied to the next target.');
        cart = (await post<{ WorkingCartId?: string }>(`${IP}/CloneSalesQToWC_Discounts/`, { SalesQuoteId: quoteId, RootItemIds: created.map((Id) => ({ Id })) })).WorkingCartId ?? '';
        if (!cart) throw new Error('ESM could not prepare the cart for the next target.');
      }
      onStep?.(t.group ? (groupIds.length > 1 ? `group ${groupIds.indexOf(t.group) + 1} of ${groupIds.length}` : 'the group') : `${memberIds.length.toLocaleString()} locations`);
      await post<any>(`${IP}/b2bExpress_updateQuantityAndReprice/`, { QuoteId: cart, Quantity: t.group ? Math.max(1, sizes[t.group] ?? 1) : 1 });
      if (t.group) {
        const r = await post<{ createdRootQLIIds?: unknown }>(`${IP}/AddQMQGToWC_CopyToEQ/`, { SalesQuoteId: quoteId, WorkingCartId: cart, QuoteGroupIds: [{ Id: t.group }], MemberIds: [], returnRootItemIds: true });
        created = idsOf(r.createdRootQLIIds);
      } else if (batch) {
        jobId = (await post<{ AddToMemberJobId?: string }>(`${IP}/AddQMQGToWC_CopyToEQBatch/`, { SalesQuoteId: quoteId, WorkingCartId: cart, QuoteGroupIds: [], MemberIds: memberIds.map((Id) => ({ Id })), BatchSize: 20 })).AddToMemberJobId;
      } else {
        await post<any>(`${IP}/AddQMQGToWC_CopyToEQ/`, { SalesQuoteId: quoteId, WorkingCartId: cart, QuoteGroupIds: [], MemberIds: memberIds.map((Id) => ({ Id })) });
      }
    }
    return { jobId };
  },
  /** Large targets: same copy as a background batch job. */
  applyToQuoteBatch: (quoteId: string, cartId: string, groupIds: string[], memberIds: string[]) =>
    post<{ AddToMemberJobId?: string }>(`${IP}/AddQMQGToWC_CopyToEQBatch/`, { SalesQuoteId: quoteId, WorkingCartId: cartId, QuoteGroupIds: groupIds.map((Id) => ({ Id })), MemberIds: memberIds.map((Id) => ({ Id })), BatchSize: 20 }),
  /** Edit: opens quote lines in a working cart with their discounts and adjustments. */
  openForEdit: (quoteId: string, rootIds: string[]) => post<{ WorkingCartId: string }>(`${IP}/CloneSalesQToWC_Discounts/`, { SalesQuoteId: quoteId, RootItemIds: rootIds.map((Id) => ({ Id })) }),
  /** Edit: copies the modified lines back, then completes the clean-up if the procedure stopped early. */
  saveEdit: async (quoteId: string, cartId: string, oldRootIds: string[], onProgress?: (done: number, total: number) => void) => {
    let warning: string | undefined;
    /* the exact records being replaced, and for a quote group line its size: ESM's edit opens a group line with quantity 1, so the cart
       quantity goes back to one unit per location before ESM copies it (as ESM's own apply does) */
    const prep = await post<{ oldLineIds: string[]; groupSize: number | null; mixedGroups: boolean; adjustments: { ref: string; charge: 'monthly' | 'oneTime'; method: 'Percent' | 'Absolute'; value: number }[] }>(`${BASE}/prepareeditsave`, { quoteId, cartId, oldRootIds });
    if (prep.groupSize) await post<any>(`${IP}/b2bExpress_updateQuantityAndReprice/`, { QuoteId: cartId, Quantity: prep.groupSize });
    else if (prep.mixedGroups) warning = 'Lines from different quote groups were edited together; check their quantities on the Summary.';
    try { await post(`${IP}/CloneModifyTo_SalesQLIs/`, { SalesQuoteId: quoteId, GroupCartId: cartId, RootItemIds: oldRootIds.map((Id) => ({ Id })) }); }
    catch (e: any) { warning = warning ?? String(e.message ?? e); }
    const fin = await post<{ removedLines: number; workingCartRemoved: boolean; newLineByRef: Record<string, string> }>(`${BASE}/finishedit`, { quoteId, workingCartId: cartId, oldRootIds, oldLineIds: prep.oldLineIds });
    if (fin.removedLines) {
      /* ESM's copy back does not carry manual price adjustments or quote discounts in this org: the cart's adjustments go back on the
         copies through ESM's price adjustment, then ESM reprices the quote (which applies the quote discounts) */
      for (const a of prep.adjustments ?? []) {
        const line = fin.newLineByRef?.[a.ref];
        if (line) await api.adjustPrice(quoteId, line, { charge: a.charge, method: a.method, value: Number(a.value) }).catch(() => { warning = warning ?? 'A price adjustment could not be applied again; check the line.'; });
      }
      await api.repriceAll(quoteId, onProgress);
    }
    return { ...fin, warning };
  },

  /** Leave an edit without saving: removes the working cart that was opened for it (original lines are untouched). */
  discardCart: (quoteId: string, cartId: string) => post<{ workingCartRemoved: boolean }>(`${BASE}/finishedit`, { quoteId, workingCartId: cartId, oldRootIds: [] }),
  /** The same removal while the page is closing: the request is allowed to finish after the tab has gone (what it misses is tidied later). */
  discardOnExit: (quoteId: string, cartId: string) => {
    getFetch().then((f) => f(`${BASE}/finishedit`, { method: 'POST', keepalive: true, headers: { Accept: 'application/json', 'Content-Type': 'application/json' }, body: JSON.stringify({ quoteId, workingCartId: cartId, oldRootIds: [] }) } as RequestInit)).catch(() => undefined);
  },

  /* ---------- standard cart APIs (on the working cart) ---------- */
  /** Adds offers one per call (a multi-item add only kept one item in this org), then prices the whole cart once. */
  addToCart: async (cartId: string, pricebookEntryIds: string[]) => {
    if (pricebookEntryIds.length === 1) return post<any>(`${CART}/${cartId}/items`, { items: [{ itemId: pricebookEntryIds[0] }], price: true, validate: true });
    for (const itemId of pricebookEntryIds) await post<any>(`${CART}/${cartId}/items`, { items: [{ itemId }], price: false, validate: false });
    return get<any>(`${CART}/${cartId}/price?price=true&validate=true`);
  },
  applyPromotion: (cartId: string, promotionId: string) => post<any>(`${CART}/${cartId}/promotions`, { items: [{ itemId: promotionId }], price: true, validate: true }),
  /** Manual price adjustment on a line (absolute amount, recurring). */
  /**
   * Manual price adjustment on a line, as in ESM's working cart Adjust Price dialog:
   * charge = monthly or one-time; method = Percent / Absolute (signed: negative = discount, positive = upcharge) or Override (new price).
   */
  adjustPrice: (cartId: string, lineId: string, a: { charge: 'monthly' | 'oneTime'; method: 'Percent' | 'Absolute' | 'Override'; value: number }) => {
    const [field, variable] = a.charge === 'monthly' ? ['vlocity_cmt__RecurringCharge__c', 'REC_MNTH_STD_PRC'] : ['vlocity_cmt__OneTimeCharge__c', 'OT_STD_PRC'];
    const override = a.method === 'Override';
    return post<any>(`${CART}/${cartId}/items/${lineId}/pricing`, {
      price: true, validate: true,
      adjustments: [{ AdjustmentValue: Math.round(a.value * 100) / 100, AdjustmentMethod: override ? 'Absolute' : a.method, AdjustmentType: override ? 'Override' : 'Adjustment', Field: field, PricingVariableCode: variable, DetailType: override ? 'OVERRIDE' : 'ADJUSTMENT' }],
    });
  },
  /** Reads a line's configurable attributes from the cart. */
  getAttributes: async (cartId: string, lineId: string): Promise<{ record: any; attributes: CartAttribute[] }> => {
    const r = await get<any>(`${CART}/${cartId}/items?id=${lineId}&includeAttachment=false`);
    const record = r.records?.[0];
    return { record, attributes: attributesOf(record) };
  },
  /** Updates attributes on a line; the cart runs its rules and reprices in the same call. */
  setAttributes: (cartId: string, record: any, changes: Record<string, string>) => {
    for (const c of record?.attributeCategories?.records ?? []) for (const a of c.productAttributes?.records ?? []) if (a.label in changes) a.userValues = changes[a.label];
    return request<any>('PUT', `${CART}/${cartId}/items`, { items: { records: [record] }, price: true, validate: true });
  },
  /** Applies catalog configuration rules for an attribute with Has Rule: putCartItems without pricing (validate only). Pricing waits for Save. */
  applyRules: (cartId: string, record: any) => request<any>('PUT', `${CART}/${cartId}/items`, { items: { records: [record] }, price: false, validate: true }),
  /** Attribute-only rule evaluation (putItemAttributes), used by procedure-based attribute rules; not persisted until putCartItems. */
  checkRules: (cartId: string, lineId: string, record: any) => request<any>('PUT', `${CART}/${cartId}/items/${lineId}/itemattributes`, { items: { records: [record] } }),
  /** One putCartItems with every staged attribute change; prices once. */
  saveAttributes: (cartId: string, record: any) => request<any>('PUT', `${CART}/${cartId}/items`, { items: { records: [record] }, price: true, validate: true }),
  appliedPromotions: (cartId: string) => get<{ promotions: AppliedPromotion[] }>(`${BASE}/appliedpromotions?cartId=${cartId}`),
  /** Removes a promotion from the cart line (shallow delete keeps the product), then reprices. */
  removePromotion: async (cartId: string, appliedId: string) => {
    await request<any>('DELETE', `${CART}/${cartId}/promotions?id=${appliedId}&price=true&validate=true`);
    return get<any>(`${CART}/${cartId}/price?price=true`);
  },
  /** Removes a manual price adjustment; the documented follow-up call reprices the cart. */
  removeAdjustment: async (cartId: string, lineId: string, adjustmentId: string) => {
    await request<any>('DELETE', `${CART}/${cartId}/items/${lineId}/pricing/${adjustmentId}`);
    return get<any>(`${CART}/${cartId}/price?price=true`);
  },
  /* ---------- bundles ---------- */
  /** A bundle line with its structure. The structure comes from ESM (bundlestructure) once per bundle line and session. */
  lineTree: async (cartId: string, lineId: string): Promise<LineTree> => {
    const key = `${cartId}:${lineId}`;
    let st = structureMemo.get(key);
    if (!st) { st = get<{ structure: StructNode[]; productIds: string[] }>(`${BASE}/bundlestructure?cartId=${cartId}&lineId=${lineId}`); structureMemo.set(key, st); }
    let s: { structure: StructNode[]; productIds: string[] };
    try { s = await st; } catch (e) {
      structureMemo.delete(key);
      // ESM will not give the bundle's structure while a required setting is empty (for example an Installation's contact): the lines
      // are still read, so the product and its settings show and the missing values can be filled in; the structure is read again after
      const t = await get<LineTree>(`${BASE}/linetree?cartId=${cartId}&lineId=${lineId}&products=-`);
      return { ...t, structure: [] };
    }
    const t = await get<LineTree>(`${BASE}/linetree?cartId=${cartId}&lineId=${lineId}&products=${s.productIds.join(',')}`);
    return { ...t, structure: s.structure };
  },
  bundleRecord: async (cartId: string, rootLineId: string) => (await get<any>(`${CART}/${cartId}/items?id=${rootLineId}&includeAttachment=false`)).records?.[0],
  /** Adds an add-on (optional child) under its parent in the bundle: one call, then the cart prices once. */
  addChild: async (cartId: string, rootLineId: string, pricebookEntryId: string) => {
    const rec = await api.bundleRecord(cartId, rootLineId);
    return post<any>(`${CART}/${cartId}/items`, { items: [{ itemId: pricebookEntryId, parentRecord: { records: [rec] } }], price: true, validate: true });
  },
  /** Applies attribute values on any line of a bundle without pricing, then repeats while catalog rules keep changing other lines (chained rules move one step per update). */
  applyBundleRules: async (cartId: string, rootLineId: string, lineId: string, changes: Record<string, string>, maxPasses = 3, price = true) => {
    const snap = (t: LineTree) => JSON.stringify(t.items.map((i) => [i.lineId, i.values]));
    let rec = await api.bundleRecord(cartId, rootLineId);
    let target = findLine(rec, lineId) ?? rec;
    for (const [label, v] of Object.entries(changes)) setAttr(target, label, v);
    await request<any>('PUT', `${CART}/${cartId}/items`, { items: { records: [target] }, price: false, validate: true });
    let tree = await api.lineTree(cartId, rootLineId); let passes = 1;
    for (; passes < maxPasses; passes++) {
      const before = snap(tree);
      rec = await api.bundleRecord(cartId, rootLineId);
      await request<any>('PUT', `${CART}/${cartId}/items`, { items: { records: [rec] }, price: false, validate: true });
      tree = await api.lineTree(cartId, rootLineId);
      if (snap(tree) === before) break;
    }
    if (price) { await get<any>(`${CART}/${cartId}/price?price=true`); tree = await api.lineTree(cartId, rootLineId); }
    return { tree, passes };
  },
  /** Sets the quantity of a line inside a bundle (for add-ons that allow more than one) and prices once. */
  setQuantity: async (cartId: string, rootLineId: string, lineId: string, qty: number) => {
    const rec = await api.bundleRecord(cartId, rootLineId); const t = findLine(rec, lineId); if (!t) throw new Error('Line not found in the bundle.');
    if (t.Quantity && typeof t.Quantity === 'object') t.Quantity.value = qty; else t.Quantity = qty;
    return request<any>('PUT', `${CART}/${cartId}/items`, { items: { records: [t] }, price: true, validate: true });
  },
  /** Removes a line (an add-on inside a bundle, or a whole product) with the cart's own delete action, then prices. */
  removeLine: async (cartId: string, rootLineId: string, lineId: string) => {
    const rec = await api.bundleRecord(cartId, rootLineId); const t = findLine(rec, lineId) ?? rec;
    await runAction(t.actions?.deleteitem);
    return get<any>(`${CART}/${cartId}/price?price=true`);
  },
  /** Clones a product as configured, with the cart's own clone action (respects the product's cardinality). */
  cloneLine: async (cartId: string, rootLineId: string) => {
    const rec = await api.bundleRecord(cartId, rootLineId);
    await runAction(rec.actions?.cloneitem);
    return get<any>(`${CART}/${cartId}/price?price=true`);
  },
  /** Relies On: link a source line to the line it relies on (ESM link procedure), and de-link. */
  linkProducts: (cartId: string, sourceLineId: string, productRelationshipId: string, targetLineId: string) =>
    post<any>(`${IP}/ESM_LinkProducts/`, { cartId, LineItemLinkage: { [sourceLineId]: { [productRelationshipId]: [{ Id: targetLineId }] } } }),
  delink: (linkId: string) => post<any>(`${IP}/ESM_DelinkRelatedItemFromCart/`, { Id: linkId }),
  /* ---------- cart templates ---------- */
  /** Approved templates for this quote's price list, with what each one contains. */
  templates: (quoteId: string) => get<{ templates: CartTemplate[] }>(`${BASE}/templates?quoteId=${encodeURIComponent(quoteId)}`),
  /** Apply Template: brings the template's products, promotions and adjustments into the working cart (no pricing; price once afterwards). */
  applyTemplate: (cartId: string, templateId: string) => post<{ success: boolean; messages: string[]; addedRootLineIds: string[] }>(`${BASE}/applytemplate`, { cartId, templateId }),
  priceCart: (cartId: string) => get<any>(`${CART}/${cartId}/price?price=true&validate=true`),
  cartLineIds: async (cartId: string) => {
    const r = await get<any>(`${CART}/${cartId}/items?pagesize=50`);
    return (r.records ?? []).map((x: any) => ({ id: x.Id?.value ?? x.Id, productId: x.Product2Id?.value ?? x.Product2?.Id ?? x.Product2Id, name: x.Name?.value ?? x.Name }));
  },
};

/** shared by the other service clients (same session, error handling and timing) */
export const apiGet = get;
export const apiPost = post;
