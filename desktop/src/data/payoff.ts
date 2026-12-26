// Debt payoff, month by month. The same maths as `Ledger.payoff` in the iPhone and Mac apps
// (ios/Twofold/Model/Ledger.swift): keep the two in step.
//
// Months are counted from this calendar month: 0 is this month, 1 next month, and so on.
// A debt whose payment for this month is still due pays in month 0; one already paid this
// month starts next month, so a payment made this month never pushes a date a month out.
//
// Normal (rollover off, no extra): each debt pays only its own installment or minimum and
// nothing moves on when a debt ends. Loans and card plans end on their own agreed month
// (`endsYm`), so the payoff plan matches the loan's page. Cards pay the minimum.
//
// Faster (rollover on): when a debt ends, its payment goes to the next debt in order, and
// any extra goes to the first debt still owing. Never later than the normal date.

export interface PayoffDebt {
  id: string
  balance: number
  /** yearly rate, % */
  apr: number
  /** installment or minimum a month */
  min: number
  /** "yyyy-MM" of the last installment as agreed (loans and card plans), else null */
  endsYm?: string | null
  /** this month's payment is still to make */
  dueThisMonth?: boolean
}

export interface PayoffPlan {
  /** months from this month until everything is paid (720 = never at this rate) */
  months: number
  interest: number
  /** debt id → month it's cleared (0 = this month) */
  done: Record<string, number>
  /** what's owed at the start of each month: series[0] is today */
  series: number[]
  /** ids in payoff order */
  order: string[]
}

export const NEVER = 720

/** Whole months from one "yyyy-MM" to another. */
export function monthsBetween(fromYm: string, toYm: string): number {
  const [fy, fm] = fromYm.split('-').map(Number)
  const [ty, tm] = toYm.split('-').map(Number)
  return (ty - fy) * 12 + (tm - fm)
}

export function payoff(
  debts: PayoffDebt[],
  opts: { extra: number; strategy: string; rollover: boolean; nowYm: string },
): PayoffPlan {
  const ds = debts.map((d) => ({
    id: d.id, b: d.balance, apr: d.apr, min: d.min,
    start: d.dueThisMonth ? 0 : 1,
    ends: d.endsYm ? Math.max(0, monthsBetween(opts.nowYm, d.endsYm)) : null,
  }))
  // Avalanche: highest rate first; snowball: smallest balance first. Ties go to the smaller
  // balance, so the order never depends on how the debts happen to be listed.
  const order = [...ds]
    .sort((a, b) => (opts.strategy === 'snowball' ? a.b - b.b : b.apr - a.apr) || a.b - b.b)
    .map((d) => d.id)
  const done: Record<string, number> = {}
  const series = [ds.reduce((a, d) => a + d.b, 0)]
  let interest = 0
  let k = 0
  while (ds.some((d) => d.b > 0.01) && k < NEVER) {
    let pool = opts.extra
    for (const d of ds) {
      if (k < d.start) continue
      if (d.b > 0.01) {
        const i = (d.b * d.apr) / 1200
        interest += i
        d.b += i
        const p = Math.min(d.b, d.min)
        d.b -= p
        if (opts.rollover) pool += d.min - p
      } else if (opts.rollover) {
        pool += d.min
      }
    }
    for (const id of order) {
      if (pool <= 0) break
      const d = ds.find((x) => x.id === id)!
      if (k >= d.start && d.b > 0.01) { const p = Math.min(d.b, pool); d.b -= p; pool -= p }
    }
    for (const d of ds) if (d.b <= 0.01 && done[d.id] === undefined) done[d.id] = k
    series.push(ds.reduce((a, d) => a + Math.max(0, d.b), 0))
    k++
  }
  // Loans and plans keep their agreed end month in the normal view, and never end later than
  // it in the faster one (the month-by-month maths can drift a month either way).
  for (const d of ds) {
    if (d.ends === null) continue
    const sim = done[d.id]
    done[d.id] = !opts.rollover && opts.extra <= 0 ? d.ends : sim === undefined ? d.ends : Math.min(sim, d.ends)
  }
  const never = ds.some((d) => done[d.id] === undefined)
  const months = never ? NEVER : ds.reduce((m, d) => Math.max(m, done[d.id] ?? 0), 0)
  return { months, interest, done, series, order }
}
