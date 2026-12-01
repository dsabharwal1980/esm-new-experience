/**
 * The workspace's only connection to Salesforce: the harness (Apex REST /esmharness/v1). Everything the screen shows comes back from
 * the harness as a result plus the same card every other surface gets, so the workspace, Agentforce and other AI assistants agree.
 */
import { createDataSDK } from '@salesforce/platform-sdk';

const BASE = '/services/apexrest/esmharness/v1';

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

async function call<T>(method: 'GET' | 'POST', path: string, body?: unknown): Promise<T> {
  const f = await getFetch();
  const res = await f(BASE + path, { method, headers: { Accept: 'application/json', 'Content-Type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await res.text();
  let json: any = null;
  try { json = text ? JSON.parse(text) : null; } catch { throw new Error('The workspace could not read the answer.'); }
  if (!res.ok || json?.error) throw new Error(json?.error ?? (Array.isArray(json) ? json[0]?.message : null) ?? `Request failed (${res.status})`);
  return json as T;
}

/* ---------- what the harness returns ---------- */
export type CardStat = { label: string; value: string; detail?: string };
export type CardItem = { icon?: string; title: string; subtitle?: string; value?: string; hasBar?: boolean; percent?: number };
export type CardSection = { title: string; subtitle?: string; body: string };
export type CardButton = { label: string; variant?: string; isLink?: boolean; isMessage?: boolean; url?: string; message?: string };
export type Card = {
  title: string; subtitle?: string; hasBadge?: boolean; badgeLabel?: string; badgeVariant?: string;
  hasComparison?: boolean; nowRecurring?: string; nowOneTime?: string; afterRecurring?: string; afterOneTime?: string; hasDelta?: boolean; deltaLabel?: string; deltaVariant?: string;
  hasStats?: boolean; stats?: CardStat[]; hasCallout?: boolean; calloutTitle?: string; calloutText?: string; calloutVariant?: string;
  hasItems?: boolean; itemsTitle?: string; items?: CardItem[]; hasNote?: boolean; note?: string; hasSections?: boolean; sections?: CardSection[];
  hasButtons?: boolean; buttons?: CardButton[];
};
export type Option = { label: string; value: string | null; detail?: string; count?: number };
export type Question = { kind: string; input: string; prompt: string; options?: Option[]; suggested?: string | null; learn?: { kind: string; phrase: string; context?: string }; typed?: { input: string; placeholder?: string } };
export type Run = {
  runId?: string; capability?: string; label?: string; status?: string; message?: string; risk?: string; decision?: string; reason?: string;
  inputs?: Record<string, unknown>; questions?: Question[]; summary?: Record<string, unknown>; quoteId?: string; data?: unknown; widget?: string;
  /** why a prepared change can no longer be applied as it is (expired, quote changed, cart gone); it can be prepared again */
  stale?: string | null; canPrepareAgain?: boolean;
};
export type AddPrefill = { productIds: string[]; templates: { id: string; name: string }[]; promotionIds: string[]; memberIds: string[]; groupIds: string[]; settings?: string | null; sitesLabel?: string | null;
  /** opened from a prepared change: its working cart, used as it is */
  existing?: { runId: string; cartId: string; title: string } };
export type Answer = { kind?: 'read' | 'change' | 'addProducts'; prefill?: AddPrefill; result: Run; card: Card; understood?: { capability: string; label: string; kind: string; inputs: Record<string, unknown> }; reply?: string };
export type Capability = { name: string; label: string; description: string; kind: 'Read' | 'Change' | 'Create'; inputs: InputDef[]; sort?: number };
export type InputDef = { name: string; type?: string; required?: boolean; description?: string; options?: string[]; default?: unknown; /** several values, comma-separated */ multiple?: boolean };
export type RunRow = { runId: string; title: string; status: string; statusWords: string; by: string; via: string; when: string; optionGroup?: string; optionLabel?: string };
export type QuoteRow = { id: string; name: string; status?: string; account?: string; modified?: string };
export type InboxItem = { quoteId: string; quoteName: string; account?: string; kind: 'waiting' | 'working' | 'approval' | 'attention'; title: string; detail?: string; runId?: string; ask?: string; when?: string; prepared?: boolean; why?: string };
export type Inbox = { greeting: string; lead: string; since?: string; items: InboxItem[]; quotes: (QuoteRow & { things: number; monthly?: number; nextStep?: string; closeDate?: string; expires?: string })[]; recent: { runId: string; quoteId: string; quoteName: string; title: string; statusWords: string; when: string }[] };
export type SavedView = { widgets?: number; id: string; name: string; quoteId?: string; quoteName?: string; capability?: string; shared?: boolean; allQuotes?: boolean; owner?: string };
export type Briefing = { quote: QuoteRow; lead: string; currency?: string; overview?: { data?: Record<string, unknown> }; overviewCard?: Card; attention?: { key: string; title: string; ask?: string; count?: number }[]; runs: RunRow[] };

/* ---------- the sites the person selected on the quote: sent with every request, so "these sites" means them ---------- */
let selected: string[] = [];
export type CatalogueRow = { name: string; filters?: Record<string, string[]> | null; family?: string; category?: string; description?: string; code?: string; monthly?: number; oneTime?: number; onQuote?: boolean; offers?: string[]; products?: string[]; from?: string; until?: string; status?: string; approval?: string; approver?: string; amount?: string; appliesTo?: string; quoteId?: string; quoteName?: string };
export type TrailStep = { label: string; how?: string; amount: number; running?: number; kind?: string };
export type WorkingCartState = { quoteId: string; cartId: string; rootLineId: string; offer: string; productId: string; message?: string | null;
  settings: { code: string; label: string; values: string[]; value?: string; default?: string; changed?: boolean }[];
  monthly: number; oneTime: number; monthlyTrail: TrailStep[]; oneTimeTrail: TrailStep[];
  components: { lineId: string; name: string; monthly?: number; oneTime?: number }[];
  promotions: { id: string; name: string; description?: string; applied: boolean }[];
  adjustments: { id: string; value: number; amount?: number; charge: 'monthly' | 'oneTime' }[] };
export type Choices = { offers: { name: string; lines: number }[]; components: { name: string; lines: number }[]; cities: { name: string; sites: number }[]; access: { name: string; sites: number }[]; groups: { id: string; name: string; sites: number }[]; total: number };
export const selection = { get: () => selected, set: (ids: string[]) => { selected = ids; } };
export type SiteRowLite = { id: string; name: string; street?: string; city?: string; postcode?: string; group?: string };

/* ---------- calls ---------- */
export const harness = {
  /** How quotes move from start to order, from the quote-to-order event log (one quote, or all the person's quotes). */
  process: (quoteId?: string) => call<ProcessOverview>('GET', `/process?quoteId=${quoteId ?? ''}`),
  /** The event log for Apromore: XES (its import format) or CSV. */
  eventLog: (format: 'xes' | 'csv', quoteId?: string) => call<{ fileName: string; mime: string; content: string; events: number; cases?: number }>('GET', `/eventlog?format=${format}&quoteId=${quoteId ?? ''}`),
  /** Progress and answers for a workflow (the stand-in's simulated participant, or the tenant's callback). */
  workflowUpdate: (body: { workflowId: string; tasks: { taskId: string; status?: 'Done' | 'Declined'; answer?: unknown; by?: string }[] }) => call<WorkflowRow>('POST', '/workflowupdate', body),
  /** The change a completed workflow's result becomes, prepared for the person to review and apply. */
  workflowPrepare: (workflowId: string) => call<Answer>('POST', '/workflowprepare', { workflowId }),
  /** The promotions ESM applies to an offer (the same rule a prepared change is checked with). */
  promotionsFor: (offer: string) => call<{ rows: { name: string; description?: string }[] }>('GET', `/promotionsfor?offer=${encodeURIComponent(offer)}`).then((r) => r.rows),
  /** Where each step of a document plan stands, from the quote's change record (applied anywhere counts). */
  planStatus: (quoteId: string, steps: { capability: string; inputs: Record<string, unknown> }[]) => call<{ steps: ({ runId: string; status: string; detail?: string | null } | null)[] }>('POST', '/planstatus', { quoteId, steps }).then((r) => r.steps),
  catalogue: (quoteId: string | undefined, kind: string) => call<{ kind: string; rows: CatalogueRow[]; count: number }>('GET', `/catalogue?quoteId=${quoteId ?? ''}&kind=${kind}`),
  settingsOf: (offer: string) => call<{ settings: { label: string; values: string[]; default?: string }[] }>('GET', `/settingsof?offer=${encodeURIComponent(offer)}`),
  wc: (body: Record<string, unknown>) => call<WorkingCartState>('POST', '/wc', body),
  choices: (quoteId: string) => call<Choices>('GET', `/choices?quoteId=${quoteId}`),
  /** The Simple view of one offer line: its products, settings (allowed values and current) and totals. */
  simple: (quoteId: string, lineId: string) => call<Record<string, unknown>>('GET', `/simple?quoteId=${quoteId}&lineId=${lineId}`),
  offerSearch: (quoteId: string, q: string) => call<{ offers: { name: string; family?: string }[] }>('GET', `/offersearch?quoteId=${quoteId}&q=${encodeURIComponent(q)}`).then((r) => r.offers),
  sites: (quoteId: string, search = '') => call<{ groups: { id: string; name: string; sites: number }[]; sites: SiteRowLite[]; total: number }>('GET', `/sites?quoteId=${quoteId}&search=${encodeURIComponent(search)}`),
  inbox: () => call<Inbox>('GET', '/inbox'),
  me: () => call<Me>('GET', '/me'),
  options: (quoteId: string, capability: string, inputs: Record<string, unknown>, vary: string, values: string[]) =>
    call<OptionSet>('POST', '/options', { quoteId, capability, inputs, vary, values, selection: selected }),
  optionSet: (group: string, budget?: number) => call<OptionSet>('GET', `/options?group=${group}${budget ? `&budget=${budget}` : ''}`),
  chooseOption: (quoteId: string, group: string, runId: string) => call<Answer>('POST', '/chooseoption', { quoteId, group, runId }),
  saveArtifact: (quoteId: string, id: string | undefined, name: string, widgets: { capability: string; inputs: Record<string, unknown> }[], allQuotes = false) =>
    call<SavedView>('POST', '/saveartifact', { quoteId, id, name, widgets, allQuotes }),
  /** Adds answers to an artifact the person has (a single saved view becomes an artifact with several widgets). */
  addToArtifact: (id: string, widgets: { capability: string; inputs: Record<string, unknown> }[]) => call<SavedView>('POST', '/addtoartifact', { id, widgets }),
  openArtifact: (quoteId: string, id: string) => call<Omit<Answer, 'kind'> & { kind?: string; widgets?: Answer[]; view?: { name: string } }>('POST', '/openview', { quoteId, id }),
  /** Removes the person's working carts left on this quote (never brought back: the quote may have changed); says what they held. */
  tidyCarts: (quoteId: string) => call<{ removed: { offers: string; started: string }[]; more?: boolean }>('POST', '/tidycarts', { quoteId }),
  prep: (quoteId?: string) => call<{ prepared: { quoteId: string; quoteName: string; runId: string; why: string }[]; alreadyWaiting: number; quotes: number }>('POST', '/prep', { quoteId: quoteId ?? '' }),
  plan: (quoteId: string | null, doc: { fileName?: string; text?: string; rows?: unknown[]; customer?: string }) => call<Plan>('POST', '/plan', { quoteId: quoteId ?? '', ...doc }),
  views: (quoteId = '') => call<{ mine: SavedView[]; shared: SavedView[] }>('GET', `/views?quoteId=${quoteId}`),
  saveView: (quoteId: string, name: string, capability: string, inputs: Record<string, unknown>, allQuotes: boolean) =>
    call<SavedView>('POST', '/saveview', { quoteId, name, capability, inputs, allQuotes }),
  shareView: (id: string, withIds: string[]) => call<{ with: Person[] }>('POST', '/shareview', { id, with: withIds }),
  shares: (id: string) => call<{ with: Person[] }>('GET', `/shares?id=${id}`),
  people: (search: string) => call<{ people: Person[] }>('GET', `/people?search=${encodeURIComponent(search)}`),
  removeView: (id: string) => call<{ ok: boolean }>('POST', '/removeview', { id }),
  openView: (quoteId: string, id: string) => call<Answer>('POST', '/openview', { quoteId, id }),
  quotes: (search = '') => call<{ quotes: QuoteRow[] }>('GET', `/quotes?search=${encodeURIComponent(search)}`).then((r) => r.quotes),
  catalogInfo: () => call<{ capabilities: Capability[]; esmAccess: boolean }>('GET', '/catalog'),
  jobs: () => call<{ jobs: Job[] }>('GET', '/jobs').then((r) => r.jobs),
  catalog: () => call<{ capabilities: Capability[] }>('GET', '/catalog').then((r) => r.capabilities.sort((a, b) => (a.sort ?? 99) - (b.sort ?? 99))),
  briefing: (quoteId: string) => call<Briefing>('GET', `/briefing?quoteId=${quoteId}`),
  /** The live quote in one read: header, path, the stage's main button, changes waiting, lines, sites, discounts, orders, and what may be done */
  quoteView: (quoteId: string, siteSearch = '', f: SiteFilter = {}) => call<QuoteView>('GET', `/quoteview?quoteId=${quoteId}&siteSearch=${encodeURIComponent(siteSearch)}`
    + (['group', 'town', 'access', 'offer', 'line'] as const).map((k) => (f[k] ? `&site${k[0].toUpperCase()}${k.slice(1)}=${encodeURIComponent(f[k]!)}` : '')).join('')),
  runs: (quoteId: string) => call<{ runs: RunRow[] }>('GET', `/runs?quoteId=${quoteId}`).then((r) => r.runs),
  run: (runId: string) => call<Answer>('GET', `/run?id=${runId}`),
  ask: (quoteId: string, text: string) => call<Answer>('POST', '/ask', { quoteId, text, selection: selected }),
  read: (quoteId: string, capability: string, inputs: Record<string, unknown> = {}) => call<Answer>('POST', '/read', { quoteId, capability, inputs, selection: selected }),
  prepare: (quoteId: string, capability: string, inputs: Record<string, unknown>, answers?: Record<string, unknown>, remember?: unknown[], replaces?: string) =>
    call<Answer>('POST', '/prepare', { quoteId, capability, inputs, answers, remember, replaces, selection: selected }),
  apply: (quoteId: string, runId: string) => call<Answer>('POST', '/apply', { quoteId, runId }),
  discard: (quoteId: string, runId: string) => call<Answer>('POST', '/discard', { quoteId, runId }),
  undo: (quoteId: string, runId: string) => call<Answer>('POST', '/undo', { quoteId, runId }),
  /** The same change prepared again from its record, on the quote as it is now; changed values replace the recorded ones. */
  prepareAgain: (quoteId: string, runId: string, changes?: Record<string, unknown>) => call<Answer & { replaced?: string }>('POST', '/prepareagain', { quoteId, runId, changes: changes ?? {} }),
  /** Hands a prepared change over to the working cart screen to change it there (its cart becomes the person's working cart). */
  handOver: (quoteId: string, runId: string) => call<Answer>('POST', '/handover', { quoteId, runId }),
};

/** Statuses where ESM is still working in the background: the screen follows them. */
export const WORKING = new Set(['Preparing', 'Applying', 'Undoing']);

export type WorkflowTask = { id: string; title: string; role: string; status: string; who?: string; item?: any; answer?: any; due?: string; completed?: string };
export type WorkflowRow = { id: string; name: string; title: string; blueprint: string; blueprintLabel: string; kind?: string; status: string; channel: string; standIn: boolean; message?: string;
  due?: string; overdue?: boolean; completed?: string; started?: string; by?: string; tasks: WorkflowTask[]; done: number; total: number; open: boolean;
  next?: { capability: string; label: string; inputs: Record<string, unknown>; why?: string } | null; resultRunId?: string };
export type ProcessFinding = { key: string; title: string; count: number; severity?: string; details?: string[] };
export type ProcessOverview = { quotes: number; events: number; ordered: number; offPath: number; medianToOrder?: string | null; medianToFirstOffer?: string | null; medianApproval?: string | null;
  routes: { name: string; value: string }[]; slowest: { name: string; value: string }[]; offPathQuotes: { name: string; detail: string; quoteId: string }[];
  autonomy: { rows: { name: string; detail: string; prepared: number; appliedPct: number; discardedPct: number }[]; whatIf: string };
  findings?: ProcessFinding[]; note: string };
export type Me = { name: string; title?: string; email?: string; initials: string; mode: string };
export type PlanStep = { capability: string; label: string; inputs: Record<string, unknown>; why?: string };
export type Plan = { fileName?: string; customer?: string | null; sites: number; incomplete: number; groups: { name: string; sites: number }[]; steps: PlanStep[]; lead: string };
export type Person = { id: string; name: string; detail?: string; kind: 'person' | 'group' };
export type OptionSet = { group: string; ready: boolean; pick?: string | null; pickWhy?: string | null; budget?: number | null; options: { runId: string; label: string; status: string; monthlyAfter?: number | null; result: Run; card: Card }[] };
export type Job = { name: string; label: string; description?: string; icon?: string; needsQuote: boolean; steps: { read?: string; step?: string }[] };

/* ---------- the live quote ---------- */
export type Can = Record<string, { ok: boolean; why?: string | null }>;
export type PriceStep = { label: string; amount: number; running?: number; kind?: string; how?: string };
export type QuoteLineRow = { monthlySteps?: PriceStep[]; oneTimeSteps?: PriceStep[]; lineId: string; offer: string; appliesTo?: string; price?: string; sites?: number; monthly?: number; oneTime?: number; monthlyEach?: number; settings?: string; memberIds?: string[]; groupId?: string | null; quantity?: number; action?: string };
export type QuoteSiteRow = { id: string; site: string; street?: string; city?: string; postcode?: string; access?: string; group?: string | null; offers?: string[] };
/** What the quote's sites are narrowed by; line is one offer line (shown by lineLabel). */
export type SiteFilter = { group?: string; town?: string; access?: string; offer?: string; line?: string; lineLabel?: string };
export type FilterChoice = { value: string; count: number };
export type QuoteDiscountRow = { id: string; name: string; amount?: string; appliesTo?: string; status?: string; approver?: string };
export type QuoteView = {
  quote: { id: string; name: string; account?: string; status?: string };
  totals: { monthly?: number; oneTime?: number; sites?: number; groups?: number; discounts?: number };
  path?: { steps: { label: string; state: string; detail: string }[]; left: number };
  stage: 'build' | 'ready' | 'ordered';
  next?: { label: string; capability: string; inputs?: Record<string, unknown> } | null;
  waiting: Answer[];
  lines: QuoteLineRow[]; linesTotal?: number;
  sites: QuoteSiteRow[]; sitesTotal?: number; groups?: { id: string; name: string; sites?: number }[];
  siteFilters?: { group: FilterChoice[]; town: FilterChoice[]; access: FilterChoice[]; offer: FilterChoice[] };
  discounts: QuoteDiscountRow[];
  orders?: { number: string; status?: string; subOrders?: number; subs?: { id: string; number: string; site?: string; group?: string; offers?: string; monthly?: number; oneTime?: number; status?: string; fulfilment?: string }[] } | null;
  can: Can;
  process?: ProcessFinding[];
  workflows?: { items: WorkflowRow[]; governance?: { required: boolean; ok: boolean; state: string; message: string }; channel: string } | null;
};
