import { infer } from './ml/runtime'

/**
 * Shelf-life estimate: a small neural regressor, then deterministic food
 * safety rules that always override it. Mirrors
 * shelf_life_predictor_service.dart in the mobile app.
 */
export type Storage = 'room' | 'refrigerated' | 'hot' | 'airtight'
export type Urgency = 'critical' | 'urgent' | 'moderate' | 'stable' | 'indefinite'

export const STORAGE_LABEL: Record<Storage, string> = {
  room: 'Room temp (25°C)',
  refrigerated: 'Refrigerated (< 4°C)',
  hot: 'Kept hot (> 60°C)',
  airtight: 'Airtight sealed',
}

export interface ShelfLife {
  hoursRemaining: number
  pickupDeadline: number
  safeUntil: number
  urgency: Urgency
  isPerishable: boolean
  /** True when a food-safety rule, not the model, set the number. */
  ruleCapped: boolean
  /** Whether the neural model produced the estimate (vs the fallback formula). */
  fromModel: boolean
  safetyNote: string
  storageTip: string
}

export interface ShelfLifeInput {
  category: string
  itemName?: string
  preparedAt?: number
  storage: Storage
  /** true = looks fresh, false = spoiled, undefined = not assessed. */
  visuallyFresh?: boolean
  now: number
}

const HOUR = 3_600_000
const NON_PERISHABLE = new Set(['clothes', 'books', 'electronics', 'furniture', 'medicine', 'other', 'seeds', 'manure', 'organic waste'])

/** 0 cooked · 1 raw produce · 2 dairy · 3 bakery · 4 packaged */
export function categoryId(category: string, itemName = ''): number {
  const c = category.toLowerCase()
  const item = itemName.toLowerCase()
  if (/milk|curd|dairy|yogurt|paneer/.test(item)) return 2
  if (c.includes('produce') || c.includes('raw')) return 1
  if (c.includes('bakery') || /bread|bun|bagel|loaf/.test(item)) return 3
  if (c.includes('packaged')) return 4
  return 0
}

/** The rules-only estimate, used when the model is unavailable. */
function formulaHours(cat: number, storage: Storage, fresh: boolean | undefined, elapsed: number) {
  const base = [48, 120, 72, 96, 720][cat]
  return base * (storage === 'refrigerated' ? 3.5 : 1) * (fresh === false ? 0.25 : 1) - elapsed
}

/** Applies the safety rules to a raw estimate. Pure, for testing. */
export function applyGuards(
  modelHours: number,
  cat: number,
  tempC: number,
  elapsed: number,
  vision: number,
): { hours: number; ruleCapped: boolean } {
  let hours = modelHours * 0.85 // 15% safety margin
  let ruleCapped = false
  const tcs = cat === 0 || cat === 2 // time/temperature-controlled foods

  if (vision < 0.4) {
    hours = 0
    ruleCapped = true
  } else if (tcs && tempC > 5 && tempC < 60) {
    // Danger zone: at most 2 h out (1 h on a hot day).
    const cap = tempC >= 32.2 ? 1 : 2
    const max = Math.min(cap, Math.max(0, cap - elapsed))
    if (hours > max) {
      hours = max
      ruleCapped = true
    }
  } else if (tcs && tempC >= 60) {
    // Hot-held food is outside the danger zone; the regressor saw too few
    // such examples and predicts under 30 minutes. Standard allowance: 4 h.
    hours = Math.min(4, Math.max(0, 4 - elapsed))
    ruleCapped = true
  }
  return { hours: Math.min(720, Math.max(0, hours)), ruleCapped }
}

export async function predictShelfLife(input: ShelfLifeInput): Promise<ShelfLife> {
  const { now } = input
  if (NON_PERISHABLE.has(input.category.toLowerCase())) {
    return {
      hoursRemaining: 8760,
      pickupDeadline: now + 30 * 24 * HOUR,
      safeUntil: now + 365 * 24 * HOUR,
      urgency: 'indefinite',
      isPerishable: false,
      ruleCapped: false,
      fromModel: false,
      safetyNote: 'Safe indefinitely under clean, dry conditions.',
      storageTip: 'Store away from moisture and direct sunlight.',
    }
  }

  const cat = categoryId(input.category, input.itemName)
  const elapsed = Math.min(48, Math.max(0, (now - (input.preparedAt ?? now)) / HOUR))
  const tempC = input.storage === 'refrigerated' ? 4 : input.storage === 'hot' ? 62 : 25
  const airtight = input.storage === 'airtight' ? 1 : 0
  const vision = input.visuallyFresh === true ? 0.95 : input.visuallyFresh === false ? 0.15 : 0.9

  let modelHours: number | null = null
  try {
    const out = await infer('shelfLife', new Float32Array([cat, tempC, airtight, elapsed, vision]), [1, 5])
    if (Number.isFinite(out[0])) modelHours = out[0]
  } catch {
    // fall through to the formula
  }
  const fromModel = modelHours !== null
  const raw = modelHours ?? formulaHours(cat, input.storage, input.visuallyFresh, elapsed)
  const { hours, ruleCapped } = applyGuards(raw, cat, tempC, elapsed, vision)

  const urgency: Urgency = hours <= 4 ? 'critical' : hours <= 12 ? 'urgent' : hours <= 48 ? 'moderate' : 'stable'

  let safetyNote = 'Safe window estimated from category and storage.'
  let storageTip = 'Keep containers covered and shaded from heat.'
  if (input.storage !== 'refrigerated' && input.storage !== 'hot' && hours <= 4) {
    safetyNote = 'Cooked and dairy food between 5°C and 60°C must be eaten within 2 hours.'
    storageTip = 'Chill below 4°C now to extend the pickup window by 12 to 18 hours.'
  } else if (input.storage === 'refrigerated') {
    safetyNote = 'Cold chain active. Bacterial growth is held back.'
    storageTip = 'Keep the lid sealed to avoid condensation and cross-contamination.'
  } else if (input.storage === 'hot') {
    safetyNote = 'Hot-held above 60°C: safe for up to 4 hours from cooking.'
    storageTip = 'Keep it in the insulated container until handover.'
  }

  return {
    hoursRemaining: hours,
    pickupDeadline: now + hours * 0.7 * HOUR,
    safeUntil: now + hours * HOUR,
    urgency,
    isPerishable: true,
    ruleCapped,
    fromModel,
    safetyNote,
    storageTip,
  }
}
