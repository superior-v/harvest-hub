import type { DispatchCandidate, User } from '../data/types'
import { infer } from './ml/runtime'
import { categoryId } from './shelfLife'

/**
 * Ranks NGOs for a donation. Mirrors proximity_matching_service.dart: the
 * dispatch model scores each pairing, hard rules filter the impossible ones,
 * and each NGO's real acceptance history adjusts the result.
 */
export interface Match extends DispatchCandidate {
  reachesInTime: boolean
  reliability: number
  capacity: number
}

export function haversineKm(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const rad = (d: number) => (d * Math.PI) / 180
  const dLat = rad(lat2 - lat1)
  const dLon = rad(lon2 - lon1)
  const a = Math.sin(dLat / 2) ** 2 + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLon / 2) ** 2
  return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
}

/** Urban transit ETA: ~22 km/h plus 5 minutes to get going. */
export const etaMinutes = (km: number) => Math.min(180, Math.max(5, Math.ceil((km / 22) * 60 + 5)))

/**
 * Smoothed acceptance rate. A new NGO starts at 0.67 and moves toward its
 * real rate as offers accumulate, so one missed offer does not sink it.
 */
export const reliabilityOf = (u: Pick<User, 'dispatchOffers' | 'dispatchAccepts'>) =>
  ((u.dispatchAccepts ?? 0) + 2) / ((u.dispatchOffers ?? 0) + 3)

/** The model's own formula, used when it cannot be loaded. */
function fallbackScores(km: number, eta: number, portions: number, safeHours: number, capacity: number, inTime: boolean) {
  const safeMins = safeHours * 60
  const slack = Math.min(1, Math.max(0, (safeMins - eta) / safeMins))
  const ratio = portions / capacity
  const capFit = ratio <= 1 ? 1 - Math.min(1, Math.abs(ratio - 0.5) / 0.5) : 0
  const prox = Math.exp(-km / 6)
  return {
    pSuccess: inTime ? 0.75 + 0.25 * prox : 0.05,
    matchScore: 0.45 * slack + 0.3 * capFit + 0.25 * prox,
  }
}

export interface RankInput {
  donorLat: number
  donorLng: number
  category: string
  safeHours: number
  portions?: number | null
  recipients: User[]
}

export async function rankRecipients(input: RankInput): Promise<Match[]> {
  const portions = input.portions ?? 30
  const cat = categoryId(input.category)
  const out: Match[] = []

  for (const r of input.recipients) {
    if (r.role !== 'recipient' || r.lat === undefined || r.lng === undefined) continue
    const km = haversineKm(input.donorLat, input.donorLng, r.lat, r.lng)
    const eta = etaMinutes(km)
    const capacity = r.capacity ?? 80
    // Hard rule: arrival plus a 15-minute handover must beat the safe clock.
    const inTime = eta / 60 + 0.25 <= input.safeHours

    let pSuccess: number | null = null
    let matchScore: number | null = null
    try {
      const res = await infer(
        'dispatch',
        new Float32Array([km, eta, portions, input.safeHours, cat, capacity]),
        [1, 6],
      )
      if (Number.isFinite(res[0]) && Number.isFinite(res[1])) {
        pSuccess = res[0]
        matchScore = res[1]
      }
    } catch {
      // fall back below
    }
    if (pSuccess === null || matchScore === null) {
      ;({ pSuccess, matchScore } = fallbackScores(km, eta, portions, input.safeHours, capacity, inTime))
    }

    const reliability = reliabilityOf(r)
    const priority = pSuccess * (0.5 + 0.5 * matchScore) * (0.6 + 0.4 * reliability)
    const round = (v: number, d = 4) => Number(v.toFixed(d))

    out.push({
      recipientId: r.uid,
      name: r.name,
      score: round(Math.min(99.4, Math.max(10, priority * 100)), 1),
      etaMinutes: eta,
      distanceKm: round(km, 2),
      reachesInTime: inTime,
      reliability,
      capacity,
      features: {
        distance_km: round(km, 2),
        eta_mins: eta,
        portions,
        safe_hours: round(input.safeHours, 2),
        category_id: cat,
        hub_capacity: capacity,
        p_success: round(pSuccess),
        match_score: round(matchScore),
        reliability: round(reliability),
      },
    })
  }
  return out.sort((a, b) => b.score - a.score)
}
