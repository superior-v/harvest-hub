import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react'
import {
  END,
  MIN,
  SEC,
  momentAt,
  segmentsFor,
  type Moment,
  type Segment,
  type SimAction,
} from './simModel'

/**
 * One simulated clock for the whole landing page: the hero's live clock and
 * the simulator console read the same time, so they are the same example.
 */
export interface Sim {
  t: number
  moment: Moment
  segments: Segment[]
  actions: SimAction[]
  playing: boolean
  /** Move the clock by hand (pauses playback). */
  seek: (t: number) => void
  toggle: () => void
  /** Answer as the NGO currently holding the offer. */
  act: (kind: SimAction['kind']) => void
  reset: () => void
}

const SimCtx = createContext<Sim | null>(null)

/** Playback speed: 20x through the dispatch, then accelerating through the days. */
const DISPATCH_PART = 6.5 * MIN
function advance(t: number, dtMs: number): number {
  const speed = t < DISPATCH_PART ? 20 : 20 + (0.55 * (t - DISPATCH_PART)) / SEC
  return t + dtMs * speed
}

const prefersReducedMotion = () =>
  typeof window !== 'undefined' && window.matchMedia('(prefers-reduced-motion: reduce)').matches

export function SimProvider({ children }: { children: ReactNode }) {
  // With reduced motion nothing plays by itself: start paused on a telling moment.
  const [t, setT] = useState(() => (prefersReducedMotion() ? 130 * SEC : 0))
  const [playing, setPlaying] = useState(() => !prefersReducedMotion())
  const [actions, setActions] = useState<SimAction[]>([])
  // Until the visitor touches a control the example loops.
  const touched = useRef(false)
  const actionsRef = useRef(actions)
  actionsRef.current = actions

  useEffect(() => {
    if (!playing) return
    let raf = 0
    let last = performance.now()
    const tick = (n: number) => {
      const dt = Math.min(100, n - last)
      last = n
      setT((prev) => {
        let next = Math.min(END, advance(prev, dt))
        // Stop on a recorded acceptance rather than running through it.
        const accept = actionsRef.current.find((a) => a.kind === 'accept' && a.at > prev && a.at <= next)
        if (accept) {
          next = accept.at
          setPlaying(false)
        } else if (next >= END) setPlaying(false)
        return next
      })
      raf = requestAnimationFrame(tick)
    }
    raf = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(raf)
  }, [playing])

  // Loop while untouched.
  useEffect(() => {
    if (playing || t < END || touched.current) return
    const id = setTimeout(() => {
      if (touched.current) return
      setT(0)
      setPlaying(true)
    }, 3500)
    return () => clearTimeout(id)
  }, [playing, t])

  const seek = useCallback((next: number) => {
    touched.current = true
    setPlaying(false)
    setT(Math.min(END, Math.max(0, next)))
  }, [])

  const toggle = useCallback(() => {
    touched.current = true
    setPlaying((p) => {
      if (!p) setT((cur) => (cur >= END ? 0 : cur))
      return !p
    })
  }, [])

  const act = useCallback(
    (kind: SimAction['kind']) => {
      touched.current = true
      const at = Math.floor(t / SEC) * SEC
      // Acting rewrites the future: anything recorded after this moment goes.
      setActions((prev) => [...prev.filter((a) => a.at <= at), { at, kind }])
      setT(at)
      if (kind === 'accept') setPlaying(false)
    },
    [t],
  )

  const reset = useCallback(() => {
    touched.current = true
    setActions([])
    setT(0)
    setPlaying(false)
  }, [])

  const segments = useMemo(() => segmentsFor(actions), [actions])
  const moment = useMemo(() => momentAt(actions, t), [actions, t])

  const value = useMemo<Sim>(
    () => ({ t, moment, segments, actions, playing, seek, toggle, act, reset }),
    [t, moment, segments, actions, playing, seek, toggle, act, reset],
  )
  return <SimCtx.Provider value={value}>{children}</SimCtx.Provider>
}

export function useSim(): Sim {
  const sim = useContext(SimCtx)
  if (!sim) throw new Error('useSim needs a SimProvider')
  return sim
}
