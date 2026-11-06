import type { QuoteAdjustment } from '@/api/esmCart';
import { money } from './Waterfall';

const fmtDate = (d?: string) => (d ? new Date(d).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : '');

/** Details of a quote discount, as recorded on the Enterprise Quote; same layout as a promotion's View Details. */
export function DiscountDetails({ d, impact }: { d: QuoteAdjustment; impact?: { perLocation: number; total: number; locations: number; label?: string } | null }) {
  const off = `${d.method === 'percent' ? `${Math.abs(d.value)}% off` : `${money(Math.abs(d.value))} off`} the ${d.charge === 'recurring' ? 'monthly' : 'one-time'} price`;
  return (
    <dl className="grid gap-x-6 gap-y-1.5 rounded border border-blue-200 bg-blue-50 px-3 py-2 text-xs text-blue-950 sm:grid-cols-2">
      <div className="sm:col-span-2"><dt className="text-gray-600">Quote discount</dt><dd className="font-semibold">{d.name}</dd></div>
      {d.description && <div className="sm:col-span-2"><dt className="text-gray-600">Description</dt><dd>{d.description}</dd></div>}
      <div><dt className="text-gray-600">Discount</dt><dd>{off}</dd></div>
      <div><dt className="text-gray-600">Applies to</dt><dd>{d.appliesToAll ? 'Every eligible line on the quote, including lines added later' : `Only lines for these products: ${(d.productNames ?? []).join(', ') || 'the products it names'}, including ones added later; other lines are not discounted`}</dd></div>
      {impact && <div><dt className="text-gray-600">{impact.label ?? (impact.locations > 1 ? 'In this working cart' : 'On this line')}</dt><dd className="tabular-nums">{money(impact.perLocation)}/mo per location{impact.locations > 1 ? ` · ${money(impact.total)}/mo across ${impact.locations.toLocaleString()} locations` : ''}</dd></div>}
      <div><dt className="text-gray-600">Valid</dt><dd>{d.startDate ? `From ${fmtDate(d.startDate)}` : 'Now'}{d.endDate ? ` to ${fmtDate(d.endDate)}` : ', no end date'}</dd></div>
      <div><dt className="text-gray-600">Duration</dt><dd>{d.duration ? `${d.duration} ${(d.durationUnit ?? 'months').toLowerCase()}${d.duration === 1 ? '' : 's'}` : 'For as long as the line is on the quote'}</dd></div>
      {d.approvalStatus && <div><dt className="text-gray-600">Approval</dt><dd>{d.approvalStatus}</dd></div>}
      {d.createdBy && <div><dt className="text-gray-600">Added by</dt><dd>{d.createdBy}{d.createdDate ? ` on ${fmtDate(d.createdDate)}` : ''}</dd></div>}
      <div className="sm:col-span-2 text-gray-600">Add or remove quote discounts with Discounts in the quote header, on any tab and in the working cart.</div>
    </dl>
  );
}
