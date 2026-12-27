import { describe, expect, it } from 'vitest'
import { isSkipped, paidFields, skipLabel } from './billSkip'
import { DELETE, memoryBackend } from './backend'
import { emptyData } from './demo'
import { makeLedger } from './ledger'
import { makeActions } from './store'
import type { Bill, Data, Debt } from './types'

// Skip a month (set on the iPhone): a skipped payment is neither due, late nor paid. It leaves
// what's still due and the next 30 days, and comes back the month after by itself.
// Today is Saturday 12 December 2026.
const TODAY = new Date(2026, 11, 12)

const bill = (id: string, day: number, amt: number, more: Partial<Bill> = {}): Bill =>
  ({ id, day, name: id, amt, cat: 'utilities', sub: false, paid: {}, ...more })

const data = (bills: Bill[], debts: Debt[] = []): Data => ({
  ...emptyData(),
  accounts: [{ id: 'cur', name: 'Current', type: 'current', who: 'J', opening: 10000 }],
  bills, debts,
})

const ledger = (bills: Bill[]) => makeLedger(data(bills), '2026-12', TODAY)

describe('billSkip', () => {
  it('skips only that month, and a paid month is paid whatever skip says', () => {
    const b = bill('Phone', 18, 350, { skip: { '2026-12': true } })
    expect(isSkipped(b, '2026-12')).toBe(true)
    expect(isSkipped(b, '2027-01')).toBe(false)
    expect(isSkipped({ ...b, paid: { '2026-12': true } }, '2026-12')).toBe(false)
    expect(isSkipped(bill('Water', 22, 120), '2026-12')).toBe(false)
    expect(skipLabel('2026-12')).toBe('Skipped in December')
  })

  it('deletes the skip when a month is marked paid, and leaves it alone when un-paid', () => {
    expect(paidFields('2026-12', true)).toEqual({ 'paid.2026-12': true, 'skip.2026-12': DELETE })
    expect(paidFields('2026-12', false)).toEqual({ 'paid.2026-12': false })
  })
})

describe('ledger with a skipped month', () => {
  it('leaves it out of what is still due, but still lists it as skipped', () => {
    const L = ledger([bill('Phone', 18, 350, { skip: { '2026-12': true } }), bill('Internet', 20, 300)])
    expect(L.unpaid).toBe(300)
    const phone = L.billsM.find((b) => b.id === 'Phone')!
    expect(phone.isSkipped).toBe(true)
    expect(phone.isPaid).toBe(false)
    expect(L.billsM.find((b) => b.id === 'Internet')!.isSkipped).toBe(false)
  })

  it('counts a paid month as paid, not skipped', () => {
    const L = ledger([bill('Phone', 18, 350, { paid: { '2026-12': true }, skip: { '2026-12': true } })])
    const phone = L.billsM[0]
    expect(phone.isPaid).toBe(true)
    expect(phone.isSkipped).toBe(false)
    expect(L.unpaid).toBe(0)
  })

  it('isn’t coming up or late, and comes back next month', () => {
    const L = ledger([
      bill('Phone', 18, 350, { skip: { '2026-12': true } }),
      // Its day has gone by: it would be late today if it weren't skipped.
      bill('Gym', 5, 250, { skip: { '2026-12': true } }),
      bill('Water', 22, 120),
    ])
    // Through 21 January.
    const ev = L.events(40).filter((e) => !e.inc)
    expect(ev.filter((e) => e.name === 'Phone').map((e) => e.d.getMonth())).toEqual([0])
    expect(ev.filter((e) => e.name === 'Gym').map((e) => e.d.getMonth())).toEqual([0])
    expect(ev.filter((e) => e.late)).toEqual([])
    expect(ev.some((e) => e.name === 'Water' && e.d.getMonth() === 11)).toBe(true)
  })
})

describe('bill writes keep the skip', () => {
  const setup = (d: Data) => {
    let cur = d
    const be = memoryBackend(d, (n) => (cur = n))
    return { act: makeActions(be, () => cur), get: () => cur }
  }

  it('paying a skipped month makes it paid and deletes the skip', () => {
    const { act, get } = setup(data([bill('Phone', 18, 350, { skip: { '2026-12': true, '2027-02': true } })]))
    act.togglePaid(get().bills[0], '2026-12', 'cur')
    const b = get().bills[0]
    expect(b.paid['2026-12']).toBe(true)
    expect(b.skip?.['2026-12']).toBeUndefined()
    // Other months' skips stay.
    expect(b.skip?.['2027-02']).toBe(true)
    // Un-paying makes it due again, not skipped.
    act.togglePaid(get().bills[0], '2026-12', 'cur')
    expect(isSkipped(get().bills[0], '2026-12')).toBe(false)
    expect(get().bills[0].paid['2026-12']).toBe(false)
  })

  it('editing a bill (the bill form spreads the document) keeps its skip', () => {
    const { act, get } = setup(data([bill('Phone', 18, 350, { skip: { '2026-12': true } })]))
    const old = get().bills[0]
    act.saveBill({ ...old, name: 'Mobile', amt: 360 })
    expect(get().bills[0]).toMatchObject({ name: 'Mobile', amt: 360, skip: { '2026-12': true } })
  })

  it('saving a loan rewrites its bill without dropping the skip or other fields', () => {
    const loan: Debt = {
      id: 'car', name: 'Car loan', principal: 60000, rate: 4, termMonths: 36, firstDue: '2026-06-26',
      billId: 'carBill', balance: 60000, apr: 4, min: 1771,
    }
    const extra = { skip: { '2026-12': true }, icon: '🚗', amts: { '2026-12': 900 }, amtBefore: 1500, nextAmt: 1800 } as Partial<Bill>
    const { act, get } = setup(data([bill('carBill', 26, 1771, { debtId: 'car', paid: { '2026-11': true }, ...extra })], [loan]))
    act.saveLoan({ ...loan, name: 'Family car' }, true)
    const b = get().bills.find((x) => x.id === 'carBill') as Bill & { icon?: string }
    expect(b.name).toBe('Family car')
    expect(b.skip).toEqual({ '2026-12': true })
    expect(b.icon).toBe('🚗')
    expect(b.paid).toEqual({ '2026-11': true })
    // Typed amounts go, so the new installment wins (as the iPhone's saveLoan does).
    const raw = b as Bill & Record<string, unknown>
    expect(raw.amts).toBeUndefined()
    expect(raw.amtBefore).toBeUndefined()
    expect(raw.nextAmt).toBeUndefined()
  })
})
