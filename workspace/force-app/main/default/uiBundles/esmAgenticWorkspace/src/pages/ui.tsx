import type { ReactNode } from 'react';
import {
  Wifi, Network, Phone, Globe, Smartphone, Boxes, Wrench, HardDrive, Package, type LucideIcon,
} from 'lucide-react';

/** Lightning-style icon tile: coloured rounded square with a white glyph. */
/**
 * Icon tile. Default is the subtle Lightning style (brand-tinted glyph on a light tile) so screens stay calm;
 * `solid` is used only for the record's object icon in the page header, as Lightning does.
 */
export function IconTile({ icon: Icon, color, size = 'md', solid = false }: { icon: LucideIcon; color?: string; size?: 'sm' | 'md' | 'lg'; solid?: boolean }) {
  const box = size === 'lg' ? 'size-10' : size === 'sm' ? 'size-6' : 'size-8';
  const glyph = size === 'lg' ? 'size-6' : size === 'sm' ? 'size-3.5' : 'size-4';
  const look = solid ? `${color} text-white` : 'bg-blue-50 text-brand';
  return <span className={`inline-flex shrink-0 items-center justify-center rounded ${box} ${look}`}><Icon className={glyph} /></span>;
}

/** Lightning-style card with an icon tile in the header. */
export function Card({ icon, color, title, subtitle, actions, children, className = '' }: {
  icon: LucideIcon; color?: string; title: ReactNode; subtitle?: ReactNode; actions?: ReactNode; children?: ReactNode; className?: string;
}) {
  return (
    // one column that never grows past the card: long lines wrap or truncate inside it, and nothing is pushed off the screen
    <section className={`grid min-w-0 grid-cols-[minmax(0,1fr)] content-start gap-3 rounded-xl border border-gray-200/70 bg-white p-5 shadow-xs ${className}`}>
      <header className="flex flex-wrap items-center gap-3">
        <IconTile icon={icon} color={color} />
        <div className="min-w-0 flex-1 basis-60">
          <h2 className="text-base font-bold break-words">{title}</h2>
          {subtitle && <p className="text-xs text-gray-500">{subtitle}</p>}
        </div>
        {actions}
      </header>
      {children}
    </section>
  );
}

/** Product families get a recognisable icon and colour everywhere they appear. */
export const FAMILY: Record<string, { icon: LucideIcon; color: string }> = {
  Broadband: { icon: Wifi, color: 'bg-[#06a59a]' },
  Network: { icon: Network, color: 'bg-[#5867e8]' },
  'Digital Voice': { icon: Phone, color: 'bg-[#e3066a]' },
  Internet: { icon: Globe, color: 'bg-[#0b827c]' },
  Mobile: { icon: Smartphone, color: 'bg-[#dd7a01]' },
  Bundles: { icon: Boxes, color: 'bg-[#9050e9]' },
  Service: { icon: Wrench, color: 'bg-[#3a49da]' },
  Hardware: { icon: HardDrive, color: 'bg-[#747474]' },
  Other: { icon: Package, color: 'bg-[#939393]' },
};
const KEYWORDS: [RegExp, string][] = [[/broadband|fibre/i, 'Broadband'], [/\bnet\b|vpn|sd ?wan|network|leased|ethernet|mpls|wan\b/i, 'Network'], [/voice|phone|calling|sip/i, 'Digital Voice'],
  [/internet/i, 'Internet'], [/mobile|plan|handset/i, 'Mobile'], [/bundle|add ?on/i, 'Bundles'], [/hardware|device/i, 'Hardware'], [/service/i, 'Service']];
export const familyStyle = (f?: string) => FAMILY[f ?? 'Other'] ?? FAMILY[(KEYWORDS.find(([re]) => re.test(f ?? ''))?.[1]) ?? 'Other'] ?? FAMILY.Other;

export const btn = {
  brand: 'inline-flex items-center justify-center gap-1.5 rounded border border-brand bg-brand px-3 py-1.5 font-medium text-white hover:bg-brand-dark disabled:opacity-50',
  neutral: 'inline-flex items-center justify-center gap-1.5 rounded border border-gray-300 bg-white px-3 py-1.5 font-medium text-brand hover:bg-gray-50 disabled:opacity-50',
};
