import { describe, expect, it } from 'vitest'
import { monthsBetween, payoff, type PayoffDebt } from './payoff'

const NOW = '2026-12'
const normal = (ds: PayoffDebt[]) => payoff(ds, { extra: 0, strategy: 'avalanche', rollover: false, nowYm: NOW })
const faster = (ds: PayoffDebt[], extra = 0) => payoff(ds, { extra, strategy: 'avalanche', rollover: true, nowYm: NOW })

// A 48-month reducing loan of 100,000 at 4%: about 2,258 a month, last installment Dec 2030 (Jan 2027 + 47).
const carLoan: PayoffDebt = { id: 'car', balance: 100000, apr: 4, min: 2258, endsYm: '2030-12', dueThisMonth: false }
const small: PayoffDebt[] = [
  { id: 'cardA', balance: 1800, apr: 36, min: 200 },
  { id: 'cardB', balance: 900, apr: 30, min: 150 },
  { id: 'plan', balance: 1200, apr: 0, min: 300, endsYm: '2027-04', dueThisMonth: false },
]

describe('payoff', () => {
  it('keeps a 48-month loan on its agreed end month in the normal view', () => {
    const p = normal([carLoan, ...small])
    expect(p.done.car).toBe(monthsBetween(NOW, '2030-12'))
    expect(p.months).toBe(monthsBetween(NOW, '2030-12'))
  })

  it('ends the same loan earlier in the faster view, when the small debts free their payments', () => {
    const n = normal([carLoan, ...small])
    const f = faster([carLoan, ...small])
    expect(f.done.car).toBeLessThan(n.done.car)
    expect(f.months).toBeLessThan(n.months)
  })

  it('gives the same date both ways with no other debts and no extra', () => {
    const n = normal([carLoan])
    const f = faster([carLoan])
    expect(f.done.car).toBe(n.done.car)
    expect(f.months).toBe(n.months)
  })

  it('does not push a date a month out for a payment already made this month', () => {
    // One installment left. Paid this month: it ends next month. Due this month: it ends now.
    const paid: PayoffDebt = { id: 'x', balance: 500, apr: 0, min: 500, dueThisMonth: false }
    const due: PayoffDebt = { id: 'x', balance: 500, apr: 0, min: 500, dueThisMonth: true }
    expect(normal([paid]).done.x).toBe(1)
    expect(normal([due]).done.x).toBe(0)
    expect(faster([due]).done.x).toBe(0)
    // A loan whose last installment is this month ends this month, both ways.
    const last: PayoffDebt = { id: 'l', balance: 400, apr: 0, min: 400, endsYm: NOW, dueThisMonth: true }
    expect(normal([last]).done.l).toBe(0)
    expect(faster([last]).done.l).toBe(0)
  })

  it('compares like with like for what the extra saves', () => {
    const ds = [carLoan, ...small]
    const base = faster(ds, 0)
    const withExtra = faster(ds, 1000)
    expect(withExtra.months).toBeLessThanOrEqual(base.months)
    expect(withExtra.interest).toBeLessThan(base.interest)
  })

  it('never ends a debt later in the faster view than in the normal one', () => {
    const ds = [carLoan, ...small]
    const n = normal(ds), f = faster(ds, 500)
    for (const id of Object.keys(n.done)) expect(f.done[id]).toBeLessThanOrEqual(n.done[id])
  })

  it('says never when a card minimum does not cover its interest', () => {
    const p = normal([{ id: 'c', balance: 10000, apr: 40, min: 100 }])
    expect(p.months).toBe(720)
  })
})
