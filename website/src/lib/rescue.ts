import type { Donation, RescueFields } from '../data/types'

/**
 * The rescue cascade: who a food donation is meant for right now.
 *
 *   people  →  animal feed  →  compost  →  closed
 *
 * Mirrors lib/core/services/rescue_cascade.dart in the mobile app. Tiers are
 * derived from timestamps on the donation, so they change on every device at
 * the same moment without anything rewriting the record.
 */
export type RescueTier = 'people' | 'animalFeed' | 'compost' | 'closed'

export const TIER_LABEL: Record<RescueTier, string> = {
  people: 'For people',
  animalFeed: 'Animal feed',
  compost: 'Compost',
  closed: 'Closed',
}

const HOUR = 3_600_000
const FOOD = new Set(['food', 'raw produce', 'cooked meals'])
const FARMER = new Set(['organic waste', 'manure', 'seeds'])

const norm = (s?: string) => (s ?? '').toLowerCase().trim()
export const isFood = (category?: string) => FOOD.has(norm(category))
export const isFarmerCategory = (category?: string) => FARMER.has(norm(category))

export interface PlanInput {
  category: string
  safeUntil: number
  dietaryTags?: string[]
  allergenTags?: string[]
  spoiled?: boolean
  now: number
}

/**
 * Timetable for a new food donation.
 *  - Raw produce: 48 h as feed, then 72 h for compost.
 *  - Cooked or general food: 6 h as feed, then 48 h for compost.
 *  - Cooked food containing meat or seafood skips the feed tier.
 *  - Visibly spoiled food skips people and feed entirely.
 */
export function planRescue(input: PlanInput): RescueFields | null {
  if (!isFood(input.category)) return null
  const produce = norm(input.category) === 'raw produce'
  const spoiled = input.spoiled ?? false
  const peopleEnd = spoiled ? input.now : input.safeUntil

  const tags = [...(input.dietaryTags ?? []), ...(input.allergenTags ?? [])].map(norm)
  const hasAnimalProduct = tags.some((t) => t.includes('non-veg') || t.includes('seafood'))
  const feedAllowed = !spoiled && (produce || !hasAnimalProduct)

  const feedUntil = feedAllowed ? peopleEnd + (produce ? 48 : 6) * HOUR : null
  const compostUntil = (feedUntil ?? peopleEnd) + (produce ? 72 : 48) * HOUR
  return { safeUntil: peopleEnd, feedUntil, compostUntil }
}

export function tierAt(plan: RescueFields, t: number): RescueTier {
  if (t < plan.safeUntil) return 'people'
  if (plan.feedUntil !== null && t < plan.feedUntil) return 'animalFeed'
  if (t < plan.compostUntil) return 'compost'
  return 'closed'
}

/** When the tier active at `t` hands over to the next one. */
export function tierEndsAt(plan: RescueFields, t: number): number | null {
  switch (tierAt(plan, t)) {
    case 'people':
      return plan.safeUntil
    case 'animalFeed':
      return plan.feedUntil
    case 'compost':
      return plan.compostUntil
    default:
      return null
  }
}

/** The tiers a donation will pass through, in order. */
export function tierPath(plan: RescueFields): RescueTier[] {
  return plan.feedUntil !== null ? ['people', 'animalFeed', 'compost'] : ['people', 'compost']
}

/** Current tier, or null when the cascade does not apply to this item. */
export function tierOf(d: Pick<Donation, 'category' | 'rescue'>, t: number): RescueTier | null {
  if (!isFood(d.category) || !d.rescue) return null
  return tierAt(d.rescue, t)
}

/**
 * Whether a browsing user should see a donation. NGOs see goods and food
 * that is still safe for people; farmers see their own categories plus food
 * that has moved on to feed or compost.
 */
export function visibleTo(
  d: Pick<Donation, 'category' | 'rescue'>,
  isFarmer: boolean,
  t: number,
): boolean {
  const tier = tierOf(d, t)
  if (isFarmer) {
    if (isFarmerCategory(d.category)) return true
    return tier === 'animalFeed' || tier === 'compost'
  }
  if (isFarmerCategory(d.category)) return false
  if (tier === null) return true
  return tier === 'people'
}
