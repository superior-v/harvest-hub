import { describe, expect, it } from 'vitest'
import type { DispatchCandidate, Donation } from '../data/types'
import {
  buildDispatch,
  dispatchState,
  isOfferedTo,
  onOpenBoardFor,
  parsePortions,
  remainingMs,
  windowSecondsFor,
} from './dispatch'
import { etaMinutes, haversineKm, reliabilityOf } from './matching'
import { interpret, labelOffset } from './ml/classifier'
import { assess } from './ml/freshness'
import { planRescue, tierAt, tierPath, visibleTo } from './rescue'
import { applyGuards, categoryId } from './shelfLife'

const T0 = Date.UTC(2026, 0, 10, 12)
const MIN = 60_000
const HOUR = 60 * MIN

describe('rescue cascade', () => {
  it('moves cooked vegetarian food people, feed, compost, closed', () => {
    const plan = planRescue({
      category: 'Cooked Meals',
      safeUntil: T0 + 2 * HOUR,
      dietaryTags: ['Vegetarian'],
      now: T0,
    })!
    expect(tierAt(plan, T0)).toBe('people')
    expect(tierAt(plan, T0 + 2 * HOUR)).toBe('animalFeed')
    expect(tierAt(plan, T0 + 8 * HOUR)).toBe('compost')
    expect(tierAt(plan, T0 + 56 * HOUR)).toBe('closed')
    expect(tierPath(plan)).toEqual(['people', 'animalFeed', 'compost'])
  })

  it('skips feed for cooked food with meat or seafood', () => {
    const meat = planRescue({ category: 'Cooked Meals', safeUntil: T0 + HOUR, dietaryTags: ['Non-Veg'], now: T0 })!
    const fish = planRescue({ category: 'Food', safeUntil: T0 + HOUR, allergenTags: ['Contains Seafood'], now: T0 })!
    expect(meat.feedUntil).toBeNull()
    expect(fish.feedUntil).toBeNull()
    expect(tierAt(meat, T0 + 2 * HOUR)).toBe('compost')
  })

  it('never offers spoiled food to people or as feed', () => {
    const plan = planRescue({ category: 'Raw Produce', safeUntil: T0 + 24 * HOUR, spoiled: true, now: T0 })!
    expect(tierAt(plan, T0)).toBe('compost')
    expect(plan.feedUntil).toBeNull()
  })

  it('leaves non-food outside the cascade', () => {
    expect(planRescue({ category: 'Clothes', safeUntil: T0, now: T0 })).toBeNull()
  })

  it('shows food to NGOs while safe, then to farmers', () => {
    const d = {
      category: 'Cooked Meals',
      rescue: planRescue({ category: 'Cooked Meals', safeUntil: T0 + 2 * HOUR, now: T0 })!,
    }
    expect(visibleTo(d, false, T0)).toBe(true)
    expect(visibleTo(d, true, T0)).toBe(false)
    expect(visibleTo(d, false, T0 + 3 * HOUR)).toBe(false)
    expect(visibleTo(d, true, T0 + 3 * HOUR)).toBe(true)
    expect(visibleTo(d, true, T0 + 240 * HOUR)).toBe(false)
    expect(visibleTo({ category: 'Manure' }, false, T0)).toBe(false)
    expect(visibleTo({ category: 'Clothes' }, false, T0)).toBe(true)
  })
})

describe('dispatch', () => {
  const ngos = (n: number): DispatchCandidate[] =>
    Array.from({ length: n }, (_, i) => ({
      recipientId: `ngo${i}`,
      name: `NGO ${i}`,
      score: 90 - i,
      etaMinutes: 10,
      distanceKm: 1,
    }))
  const donation = (): Pick<Donation, 'dispatch' | 'status'> => ({
    status: 'available',
    dispatch: buildDispatch(ngos(3), 1.5, T0)!,
  })

  it('tightens the answer window as food nears unsafe', () => {
    expect([windowSecondsFor(1), windowSecondsFor(2.5), windowSecondsFor(6)]).toEqual([120, 180, 300])
  })

  it('does not dispatch long-lived food or empty queues, and caps the queue at three', () => {
    expect(buildDispatch(ngos(3), 40, T0)).toBeNull()
    expect(buildDispatch([], 1, T0)).toBeNull()
    expect(buildDispatch(ngos(6), 1, T0)!.queueIds).toEqual(['ngo0', 'ngo1', 'ngo2'])
  })

  it('passes an unanswered offer down the queue on the clock alone, then opens', () => {
    const d = donation()
    const first = dispatchState(d, T0 + 5000)
    expect(first.current?.recipientId).toBe('ngo0')
    expect(remainingMs(first, T0 + 5000)).toBe(115_000)
    expect(dispatchState(d, T0 + 121_000).current?.recipientId).toBe('ngo1')
    expect(dispatchState(d, T0 + 250_000).current?.recipientId).toBe('ngo2')
    expect(dispatchState(d, T0 + 361_000).phase).toBe('open')
  })

  it('hides an exclusive offer from everyone but its holder', () => {
    const d = donation()
    expect(onOpenBoardFor(d, 'ngo0', T0 + 1000)).toBe(true)
    expect(onOpenBoardFor(d, 'ngo2', T0 + 1000)).toBe(false)
    expect(onOpenBoardFor(d, 'ngo2', T0 + 10 * MIN)).toBe(true)
  })

  it('keeps an accepted offer accepted whatever the clock says', () => {
    const d = donation()
    d.dispatch!.acceptedBy = 'ngo1'
    d.dispatch!.acceptedByName = 'NGO 1'
    d.status = 'reserved'
    const s = dispatchState(d, T0 + 5 * HOUR)
    expect(s.phase).toBe('accepted')
    expect(isOfferedTo(s, 'ngo1')).toBe(false)
  })

  it('reads portions from free text', () => {
    expect(parsePortions('20 packets')).toBe(20)
    expect(parsePortions('a few boxes')).toBeNull()
  })
})

describe('matching', () => {
  it('measures distance and travel time', () => {
    expect(haversineKm(13.0213, 80.204, 13.0331, 80.2146)).toBeCloseTo(1.74, 1)
    expect(etaMinutes(2)).toBe(11)
    expect(etaMinutes(0)).toBe(5)
  })

  it('smooths reliability so one miss does not sink a new NGO', () => {
    expect(reliabilityOf({})).toBeCloseTo(0.667, 3)
    expect(reliabilityOf({ dispatchOffers: 1, dispatchAccepts: 0 })).toBe(0.5)
    expect(reliabilityOf({ dispatchOffers: 10, dispatchAccepts: 10 })).toBeGreaterThan(0.9)
  })
})

describe('shelf-life guards', () => {
  it('caps cooked food at room temperature to two hours', () => {
    expect(applyGuards(40, 0, 25, 0, 0.9)).toEqual({ hours: 2, ruleCapped: true })
    expect(applyGuards(40, 0, 25, 1.5, 0.9).hours).toBeCloseTo(0.5)
  })

  it('allows one hour on a hot day and four when hot-held', () => {
    expect(applyGuards(40, 0, 35, 0, 0.9).hours).toBe(1)
    expect(applyGuards(0.3, 0, 62, 1, 0.9).hours).toBe(3)
  })

  it('zeroes anything that looks spoiled and leaves produce to the model', () => {
    expect(applyGuards(100, 1, 25, 0, 0.15).hours).toBe(0)
    expect(applyGuards(100, 1, 25, 0, 0.9)).toEqual({ hours: 85, ruleCapped: false })
  })

  it('maps categories to the model ids', () => {
    expect([
      categoryId('Cooked Meals'),
      categoryId('Raw Produce'),
      categoryId('Food', 'milk'),
      categoryId('Food', 'French loaf'),
    ]).toEqual([0, 1, 2, 3])
  })
})

describe('image model gating', () => {
  const labels = ['background', 'tench', 'pineapple', 'banana', 'meat loaf', 'pizza', 'burrito', 'potpie', 'jersey', 'pelican']
  const probs = (by: Record<string, number>) => {
    const out = new Array(labels.length - 1).fill(0)
    for (const [l, p] of Object.entries(by)) out[labels.indexOf(l) - 1] = p
    return out
  }

  it('corrects the one-label shift', () => {
    const off = labelOffset(labels, labels.length - 1)
    expect(off).toBe(1)
    expect(interpret(probs({ banana: 0.97 }), labels, off)?.itemName).toBe('Banana')
    // The original bug: with no offset the same output reads one label early.
    expect(interpret(probs({ banana: 0.97 }), labels, 0)?.rawLabel).toBe('pineapple')
  })

  it('sums probability per category and abstains when unsure', () => {
    const meal = interpret(probs({ pizza: 0.3, burrito: 0.22, potpie: 0.12 }), labels, 1)!
    expect(meal.category).toBe('Cooked Meals')
    expect(meal.isConfident).toBe(true)
    expect(interpret(probs({ jersey: 0.3 }), labels, 1)?.isConfident).toBe(false)
    expect(interpret(probs({ pizza: 0.1 }), labels, 1)).toBeNull()
    expect(interpret(probs({ pelican: 0.95 }), labels, 1)).toBeNull()
  })

  const fl = ['freshapples', 'freshbanana', 'freshoranges', 'rottenapples', 'rottenbanana', 'rottenoranges']

  it('only judges freshness for a confirmed supported fruit', () => {
    expect(assess([0, 0.99, 0, 0, 0.01, 0], fl, { rawLabel: 'banana', isConfident: true })?.isSpoiled).toBe(false)
    expect(assess([0, 0.05, 0, 0, 0.95, 0], fl, { rawLabel: 'banana', isConfident: true })?.isSpoiled).toBe(true)
    // Measured output of the real model on a pizza photo.
    const pizza = [0.001, 0, 0, 0.835, 0.013, 0.151]
    expect(assess(pizza, fl, { rawLabel: 'pizza', isConfident: true })).toBeNull()
    expect(assess(pizza, fl)).toBeNull()
    expect(assess([0, 0, 0, 0.97, 0, 0.03], fl, { rawLabel: 'banana', isConfident: true })).toBeNull()
  })
})
