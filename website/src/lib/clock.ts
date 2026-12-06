import { useSyncExternalStore } from 'react'

/**
 * The app's clock.
 *
 * Dispatch offers and rescue tiers are worked out from timestamps, so
 * shifting "now" moves the whole app through time. Demo mode uses that to
 * let a visitor fast-forward and watch an offer pass on or food move down
 * the cascade. With real data the offset stays at zero.
 */
let offsetMs = 0
const listeners = new Set<() => void>()
let tickTimer: ReturnType<typeof setInterval> | null = null
let tick = 0

function emit() {
  tick++
  listeners.forEach((l) => l())
}

export const now = () => Date.now() + offsetMs
export const clockOffset = () => offsetMs

export function advanceClock(ms: number) {
  offsetMs += ms
  emit()
}

export function resetClock() {
  offsetMs = 0
  emit()
}

function subscribe(listener: () => void) {
  listeners.add(listener)
  if (!tickTimer) tickTimer = setInterval(emit, 1000)
  return () => {
    listeners.delete(listener)
    if (listeners.size === 0 && tickTimer) {
      clearInterval(tickTimer)
      tickTimer = null
    }
  }
}

/** Current time in ms, re-rendering the caller once a second. */
export function useNow(): number {
  useSyncExternalStore(subscribe, () => tick)
  return now()
}

/** Re-renders when the clock is shifted, but not every second. */
export function useClockOffset(): number {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l)
      return () => listeners.delete(l)
    },
    () => offsetMs,
  )
}
