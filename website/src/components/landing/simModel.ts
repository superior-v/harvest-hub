import type { DispatchCandidate, Donation } from '../../data/types'
import { buildDispatch, dispatchState, remainingMs, type DispatchState } from '../../lib/dispatch'
import { duration, clock } from '../../lib/format'
import { planRescue, tierAt, type RescueTier } from '../../lib/rescue'

/**
 * The landing page simulator's model. One invented donation is built with the
 * app's own `buildDispatch` and `planRescue`; every state shown on the page is
 * `dispatchState` / `tierAt` evaluated at the scrubbed time. Nothing here
 * re-implements the state machine.
 */
export const SEC = 1000
export const MIN = 60 * SEC
export const HOUR = 60 * MIN

/** A fixed, arbitrary "moment of posting". The page only ever shows offsets from it. */
export const T0 = Date.UTC(2026, 0, 12, 7, 30)
export const SAFE_HOURS = 1.6
/** The first track covers the dispatch; the second runs on to here. */
export const NEAR_END = 10 * MIN
export const END = 60 * HOUR

/** Invented organisations, shown on the page as examples. */
export const NGOS: DispatchCandidate[] = [
  { recipientId: 'example-marina', name: 'Marina Community Kitchen', score: 86.2, etaMinutes: 9, distanceKm: 1.4 },
  { recipientId: 'example-guindy', name: 'Guindy Food Bank', score: 78.5, etaMinutes: 14, distanceKm: 3.1 },
  { recipientId: 'example-adyar', name: 'Adyar Night Shelter', score: 71.9, etaMinutes: 18, distanceKm: 4.6 },
]

export const SAMPLE: Donation = {
  id: 'example-biryani',
  donorId: 'example-donor',
  donorName: 'Example donor',
  title: 'Vegetable biryani',
  description: 'Left over from a lunch service, kept hot since cooking.',
  category: 'Cooked Meals',
  condition: 'Fresh',
  quantity: '40 portions',
  location: 'Mylapore, Chennai',
  imageUrls: [],
  status: 'available',
  createdAt: T0,
  cookedAt: T0 - 2.4 * HOUR,
  dietaryTags: ['Vegetarian'],
  allergenTags: [],
  requestCount: 0,
  rescue: planRescue({
    category: 'Cooked Meals',
    safeUntil: T0 + SAFE_HOURS * HOUR,
    dietaryTags: ['Vegetarian'],
    now: T0,
  })!,
  dispatch: buildDispatch(NGOS, SAFE_HOURS, T0)!,
}

/** Something the visitor did as the NGO holding the offer, at an offset from T0. */
export interface SimAction {
  at: number
  kind: 'accept' | 'pass'
}

/**
 * The donation record as it stands at offset `t`: the sample plus every
 * visitor action up to then, written the way the stores write them.
 */
export function donationAt(actions: SimAction[], t: number): Donation {
  let d = SAMPLE
  for (const a of actions) {
    if (a.at > t) break
    const s = dispatchState(d, T0 + a.at)
    if (s.phase !== 'offering' || !s.current || !d.dispatch) continue
    d =
      a.kind === 'accept'
        ? {
            ...d,
            status: 'reserved',
            requestCount: 1,
            dispatch: { ...d.dispatch, acceptedBy: s.current.recipientId, acceptedByName: s.current.name },
          }
        : {
            ...d,
            dispatch: {
              ...d.dispatch,
              offerIndex: s.index + 1,
              offerStartedAt: T0 + a.at,
              declinedBy: [...d.dispatch.declinedBy, s.current.recipientId],
            },
          }
  }
  return d
}

export type StopKey = 'ngo0' | 'ngo1' | 'ngo2' | 'open' | 'animalFeed' | 'compost' | 'closed'
export const STOPS: StopKey[] = ['ngo0', 'ngo1', 'ngo2', 'open', 'animalFeed', 'compost', 'closed']

export interface Moment {
  t: number
  now: number
  donation: Donation
  state: DispatchState
  tier: RescueTier
  /** Who the listing is with right now. */
  stop: StopKey
  accepted: boolean
}

export function momentAt(actions: SimAction[], t: number): Moment {
  const donation = donationAt(actions, t)
  const now = T0 + t
  const state = dispatchState(donation, now)
  const tier = tierAt(donation.rescue!, now)
  let stop: StopKey
  if (state.phase === 'accepted') stop = `ngo${state.index}` as StopKey
  else if (tier !== 'people') stop = tier
  else if (state.phase === 'offering') stop = `ngo${state.index}` as StopKey
  else stop = 'open'
  return { t, now, donation, state, tier, stop, accepted: state.phase === 'accepted' }
}

export interface Segment {
  stop: StopKey
  accepted: boolean
  from: number
  to: number
}

const SAMPLE_TIMES: number[] = []
for (let s = 0; s <= NEAR_END; s += SEC) SAMPLE_TIMES.push(s)
for (let s = NEAR_END + MIN; s < END; s += MIN) SAMPLE_TIMES.push(s)

/** The whole 60 hours as runs of "who has it", found by sampling the real logic. */
export function segmentsFor(actions: SimAction[]): Segment[] {
  const out: Segment[] = []
  for (const t of SAMPLE_TIMES) {
    const m = momentAt(actions, t)
    const last = out[out.length - 1]
    if (last && last.stop === m.stop && last.accepted === m.accepted) continue
    if (last) last.to = t
    out.push({ stop: m.stop, accepted: m.accepted, from: t, to: END })
  }
  return out
}

export type StopStatus = 'active' | 'accepted' | 'passed' | 'noAnswer' | 'ended' | 'upcoming' | 'notReached'

/** Where one stop on the route stands at this moment. */
export function stopStatus(m: Moment, key: StopKey): StopStatus {
  const ngo = key.startsWith('ngo') ? NGOS[Number(key.slice(3))] : null
  const declined = ngo ? (m.donation.dispatch?.declinedBy.includes(ngo.recipientId) ?? false) : false
  const before = STOPS.indexOf(key) < STOPS.indexOf(m.stop)
  if (key === m.stop) return m.accepted ? 'accepted' : 'active'
  if (declined) return 'passed'
  if (m.accepted) return before ? 'noAnswer' : 'notReached'
  if (!before) return 'upcoming'
  return ngo ? 'noAnswer' : 'ended'
}

export const STATUS_TEXT: Record<StopStatus, string> = {
  active: 'Now',
  accepted: 'Accepted',
  passed: 'Passed',
  noAnswer: 'No answer',
  ended: 'Ended',
  upcoming: '',
  notReached: 'Not needed',
}

export function stopName(key: StopKey): string {
  switch (key) {
    case 'open':
      return 'Everyone nearby'
    case 'animalFeed':
      return 'Farmers: animal feed'
    case 'compost':
      return 'Farmers: compost'
    case 'closed':
      return 'Closed'
    default:
      return NGOS[Number(key.slice(3))].name
  }
}

export type FaceKind = 'offer' | 'open' | 'animalFeed' | 'compost' | 'closed' | 'accepted'

/** What the big clock shows: how much of the current stop's time is left. */
export function faceOf(m: Moment): { kind: FaceKind; fraction: number; big: string; caption: string; urgent: boolean } {
  const plan = m.donation.rescue!
  if (m.accepted) return { kind: 'accepted', fraction: 1, big: '', caption: 'Accepted', urgent: false }
  if (m.stop === 'closed') return { kind: 'closed', fraction: 0, big: 'Closed', caption: 'nobody took it', urgent: false }
  if (m.stop === 'compost') {
    const left = plan.compostUntil - m.now
    const span = plan.compostUntil - (plan.feedUntil ?? plan.safeUntil)
    return { kind: 'compost', fraction: left / span, big: duration(left), caption: 'left for compost', urgent: false }
  }
  if (m.stop === 'animalFeed') {
    const left = (plan.feedUntil ?? m.now) - m.now
    return {
      kind: 'animalFeed',
      fraction: left / ((plan.feedUntil ?? m.now) - plan.safeUntil),
      big: duration(left),
      caption: 'left as animal feed',
      urgent: false,
    }
  }
  if (m.stop === 'open') {
    const left = plan.safeUntil - m.now
    return {
      kind: 'open',
      fraction: left / (SAFE_HOURS * HOUR),
      big: duration(left),
      caption: 'still safe for people',
      urgent: false,
    }
  }
  const left = remainingMs(m.state, m.now)
  return {
    kind: 'offer',
    fraction: left / (m.state.windowSec * 1000),
    big: clock(left),
    caption: 'left to answer',
    urgent: left <= 30 * SEC,
  }
}

/** "+ 42 s", "+ 2 min 10 s", "+ 1 h 36 min", "+ 31 h". */
export function fmtOffset(t: number): string {
  const s = Math.floor(t / SEC)
  if (s < 60) return `+ ${s} s`
  if (t < NEAR_END) return `+ ${Math.floor(s / 60)} min ${String(s % 60).padStart(2, '0')} s`
  const mins = Math.floor(s / 60)
  if (mins < 60) return `+ ${mins} min`
  const h = Math.floor(mins / 60)
  if (h < 10) return `+ ${h} h ${String(mins % 60).padStart(2, '0')} min`
  return `+ ${h} h`
}

// The second track gives each tier room to be read: time is linear inside a
// tier but the tiers do not share one scale (compost alone is 48 of 60 hours).
const plan = SAMPLE.rescue!
const KNOT_T = [NEAR_END, plan.safeUntil - T0, (plan.feedUntil ?? plan.safeUntil) - T0, plan.compostUntil - T0, END]
const KNOT_P = [0, 26, 52, 84, 100]
export const FAR_TICKS = KNOT_T.map((t, i) => ({ pct: KNOT_P[i], t }))

export function farPct(t: number): number {
  if (t <= KNOT_T[0]) return 0
  for (let i = 1; i < KNOT_T.length; i++) {
    if (t <= KNOT_T[i]) {
      const f = (t - KNOT_T[i - 1]) / (KNOT_T[i] - KNOT_T[i - 1])
      return KNOT_P[i - 1] + f * (KNOT_P[i] - KNOT_P[i - 1])
    }
  }
  return 100
}

export function farTime(pct: number): number {
  if (pct <= 0) return KNOT_T[0]
  for (let i = 1; i < KNOT_P.length; i++) {
    if (pct <= KNOT_P[i]) {
      const f = (pct - KNOT_P[i - 1]) / (KNOT_P[i] - KNOT_P[i - 1])
      return KNOT_T[i - 1] + f * (KNOT_T[i] - KNOT_T[i - 1])
    }
  }
  return END
}
