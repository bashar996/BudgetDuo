// Skip a month (the iPhone's BillSkip, fix 16): one month of a bill left out.
// - `Bill.skip["YYYY-MM"]` (the calendar month of the day it's due, the same key as `paid`).
// - A skipped payment is neither due, late nor paid: it leaves what's still due, the calendar's
//   due and overdue days, the next 30 days and the forecast. Bills lists it as skipped.
// - Only that month: the next one comes back by itself.
// - A month that's paid is paid, whatever `skip` says, and paying it deletes `skip.<ym>`.
// The desktop app has no Skip button: the iPhone skips.
import { DELETE } from './backend'
import type { Bill } from './types'
import { MN } from '../lib/dates'

/** The payment due in `ym` ("YYYY-MM") is skipped (and not paid). */
export const isSkipped = (b: Pick<Bill, 'paid' | 'skip'>, ym: string): boolean => !b.paid?.[ym] && !!b.skip?.[ym]

/** "Skipped in December". */
export const skipLabel = (ym: string): string => 'Skipped in ' + MN[Number(ym.slice(5, 7)) - 1]

/**
 * The field writes that mark a bill's month paid or not. Paid also deletes `skip.<ym>`: a paid
 * month isn't skipped, and un-paying it later makes it due, not skipped again (as the iPhone).
 */
export const paidFields = (ym: string, on: boolean): Record<string, unknown> =>
  on ? { ['paid.' + ym]: true, ['skip.' + ym]: DELETE } : { ['paid.' + ym]: false }
