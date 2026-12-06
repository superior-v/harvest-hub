import type { DispatchCandidate, DispatchFields, Donation } from '../data/types'

/**
 * Priority dispatch state machine. Mirrors
 * lib/core/services/dispatch_engine.dart in the mobile app.
 *
 * The queue and the moment the current offer started are stored on the
 * donation. Which NGO holds the offer right now is arithmetic on the clock,
 * so an unanswered offer passes on everywhere at once with no server timer.
 */
export type DispatchPhase = 'none' | 'offering' | 'open' | 'accepted'

export interface DispatchState {
  phase: DispatchPhase
  index: number
  current: DispatchCandidate | null
  offerEndsAt: number | null
  windowSec: number
  queue: DispatchCandidate[]
  acceptedByName: string | null
}

export const MAX_QUEUE = 3
/** Food with fewer safe hours than this is dispatched; the rest goes to the board. */
export const DISPATCH_BELOW_HOURS = 12

/** Seconds an NGO has to answer; tighter as the food gets closer to unsafe. */
export function windowSecondsFor(safeHours: number): number {
  if (safeHours < 2) return 120
  if (safeHours < 3) return 180
  return 300
}

export function buildDispatch(
  ranked: DispatchCandidate[],
  safeHours: number,
  now: number,
): DispatchFields | null {
  if (safeHours <= 0 || safeHours >= DISPATCH_BELOW_HOURS) return null
  const queue = ranked.slice(0, MAX_QUEUE)
  if (queue.length === 0) return null
  return {
    queue,
    queueIds: queue.map((c) => c.recipientId),
    windowSec: windowSecondsFor(safeHours),
    offerIndex: 0,
    offerStartedAt: now,
    declinedBy: [],
    acceptedBy: null,
    acceptedByName: null,
  }
}

const NONE: DispatchState = {
  phase: 'none',
  index: 0,
  current: null,
  offerEndsAt: null,
  windowSec: 0,
  queue: [],
  acceptedByName: null,
}

export function dispatchState(d: Pick<Donation, 'dispatch' | 'status'>, now: number): DispatchState {
  const raw = d.dispatch
  if (!raw || raw.queue.length === 0) return NONE
  const base = { ...NONE, queue: raw.queue, windowSec: raw.windowSec }

  if (raw.acceptedBy) {
    const i = raw.queue.findIndex((c) => c.recipientId === raw.acceptedBy)
    return {
      ...base,
      phase: 'accepted',
      index: Math.max(i, 0),
      current: i < 0 ? null : raw.queue[i],
      acceptedByName: raw.acceptedByName,
    }
  }
  if (d.status !== 'available') return { ...base, phase: 'open' }

  const elapsedSec = Math.floor((now - raw.offerStartedAt) / 1000)
  const passed = elapsedSec <= 0 ? 0 : Math.floor(elapsedSec / raw.windowSec)
  const index = raw.offerIndex + passed
  if (index >= raw.queue.length) return { ...base, phase: 'open', index: raw.queue.length }

  return {
    ...base,
    phase: 'offering',
    index,
    current: raw.queue[index],
    offerEndsAt: raw.offerStartedAt + raw.windowSec * (passed + 1) * 1000,
  }
}

export const isOfferedTo = (s: DispatchState, uid?: string | null) =>
  s.phase === 'offering' && !!uid && s.current?.recipientId === uid

export const remainingMs = (s: DispatchState, now: number) =>
  s.offerEndsAt === null ? 0 : Math.max(0, s.offerEndsAt - now)

/** While an exclusive offer runs, only the NGO holding it sees the donation. */
export function onOpenBoardFor(
  d: Pick<Donation, 'dispatch' | 'status'>,
  uid: string | null | undefined,
  now: number,
): boolean {
  const s = dispatchState(d, now)
  return s.phase !== 'offering' || isOfferedTo(s, uid)
}

/** First whole number in a free-text quantity ("20 packets" → 20). */
export function parsePortions(quantity?: string | null): number | null {
  const m = /\d+/.exec(quantity ?? '')
  if (!m) return null
  const n = parseInt(m[0], 10)
  return n > 0 ? n : null
}
