import { useEffect, useState } from 'react';
import type { CwSelection } from '@/api/coworker';

/* What panels outside the tabs (the Discounts panel) have selected, and whether the coworker is open, shared without prop threading. */
let disc: CwSelection | null = null;
let cwOpen = false;
let openCart: string | null = null;
const listeners = new Set<() => void>();
const emit = () => listeners.forEach((f) => f());
export const setDiscountSelection = (s: CwSelection | null) => { if (JSON.stringify(s) === JSON.stringify(disc)) return; disc = s; emit(); };
export const setCoworkerOpen = (o: boolean) => { if (o === cwOpen) return; cwOpen = o; emit(); };
/** the working cart open on screen (the user's own, not only one the coworker prepared), so the coworker reads that cart */
export const setOpenCart = (id: string | null) => { if (id === openCart) return; openCart = id; emit(); };
export const getOpenCart = () => openCart;
export function useScreenBus() {
  const [, tick] = useState(0);
  useEffect(() => { const f = () => tick((x) => x + 1); listeners.add(f); return () => { listeners.delete(f); }; }, []);
  return { discounts: disc, coworkerOpen: cwOpen, openCart };
}
