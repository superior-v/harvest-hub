import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import { Check, CookingPot, Hourglass, Pause, Play, RotateCcw, X } from 'lucide-react'
import { useRef, type KeyboardEvent, type PointerEvent } from 'react'
import { remainingMs } from '../../lib/dispatch'
import { clock, km } from '../../lib/format'
import { TierPill } from '../rescue'
import { Button, Eyebrow } from '../ui'
import { Ring, faceColor, stopIcon } from './bits'
import { useSim, type Sim } from './SimContext'
import {
  END,
  FAR_TICKS,
  HOUR,
  MIN,
  NEAR_END,
  NGOS,
  SAMPLE,
  SEC,
  STATUS_TEXT,
  faceOf,
  farPct,
  farTime,
  fmtOffset,
  stopStatus,
  type Moment,
  type Segment,
  type StopKey,
} from './simModel'

// ── What the status line says ────────────────────────────────────────────────

function statusCopy(sim: Sim): { title: string; detail: string } {
  const m = sim.moment
  const { state } = m
  const windowMin = state.windowSec / 60
  if (m.accepted) {
    const at = sim.actions.findLast((a) => a.kind === 'accept' && a.at <= m.t)?.at ?? 0
    return {
      title: `Accepted by ${state.acceptedByName}`,
      detail: `They accepted at ${fmtOffset(at)} and are about ${state.current?.etaMinutes} minutes away. The offer stops moving, and the rest of the route is never needed. Scrub back to try a different answer.`,
    }
  }
  switch (m.stop) {
    case 'open':
      return {
        title: 'Open to everyone nearby',
        detail:
          'Every NGO in the queue has had its turn. The listing is now on the open board, where any NGO in range can request it while it is still safe for people.',
      }
    case 'animalFeed':
      return {
        title: 'Offered to farmers as animal feed',
        detail:
          'The safe window for people has ended, so NGOs no longer see it. Farmers do. It is listed as animal feed for 6 hours, and the farmer judges whether it suits their animals.',
      }
    case 'compost':
      return {
        title: 'Offered to farmers for compost',
        detail: 'Too old to feed to animals. It stays listed for farmers as compost material for another 48 hours.',
      }
    case 'closed':
      return {
        title: 'Listing closed',
        detail:
          'Nobody collected it in 55 hours and 36 minutes. After six separate chances, this is the only way a listing ends unused.',
      }
  }
  const name = state.current?.name ?? 'an NGO'
  const prev = state.index > 0 ? state.queue[state.index - 1] : null
  const dispatch = m.donation.dispatch!
  const viaPass = prev && dispatch.declinedBy.includes(prev.recipientId) && state.index === dispatch.offerIndex
  return {
    title: `Offered only to ${name}`,
    detail: !prev
      ? `The best-placed NGO sees it first and nobody else sees it at all. If they do not answer within ${windowMin} minutes, it moves on.`
      : viaPass
        ? `${prev.name} passed, so the offer moved on at once instead of waiting out the timer. ${name} now has ${windowMin} minutes.`
        : `${prev.name} did not answer within ${windowMin} minutes, so the offer moved on by itself. Nobody had to press anything.`,
  }
}

// ── The relay: three NGOs, then the open board ───────────────────────────────

const RELAY: StopKey[] = ['ngo0', 'ngo1', 'ngo2', 'open']

function RelayCell({ stop, m }: { stop: StopKey; m: Moment }) {
  const status = stopStatus(m, stop)
  const ngo = stop.startsWith('ngo') ? NGOS[Number(stop.slice(3))] : null
  const on = status === 'active' || status === 'accepted'
  const left = remainingMs(m.state, m.now)
  const Icon = stopIcon(stop)

  return (
    <li className="relative flex items-center gap-3 rounded-2xl p-3 sm:flex-col sm:items-start sm:gap-2.5 sm:p-4">
      {on && (
        <motion.span
          layoutId="relay-holder"
          transition={{ duration: 0.45, ease: [0.25, 1, 0.5, 1] }}
          className={clsx(
            'absolute inset-0 rounded-2xl ring-1',
            status === 'accepted' || !ngo ? 'bg-dew ring-leaf/30' : 'bg-foam ring-wave/30',
          )}
        />
      )}
      <div className="relative size-12 shrink-0">
        {status === 'active' && ngo ? (
          <Ring
            fraction={left / (m.state.windowSec * 1000)}
            color={faceColor('offer', left <= 30 * SEC, false)}
            track="rgb(26 107 138 / 0.16)"
            stroke={9}
            label={`${clock(left)} left for ${ngo.name} to answer`}
            className="size-12"
          >
            <span className="tabular font-display text-[13px] font-bold text-ocean">{clock(left)}</span>
          </Ring>
        ) : (
          <span
            className={clsx(
              'flex size-12 items-center justify-center rounded-full border-2',
              status === 'accepted' && 'border-leaf bg-leaf text-white',
              status === 'active' && 'border-leaf bg-white text-leaf',
              status === 'upcoming' && 'border-line bg-white text-slate',
              (status === 'passed' || status === 'noAnswer' || status === 'ended' || status === 'notReached') &&
                'border-line bg-mist text-faint',
            )}
          >
            {status === 'accepted' ? (
              <Check className="size-5" />
            ) : status === 'passed' ? (
              <X className="size-5" />
            ) : status === 'noAnswer' ? (
              <Hourglass className="size-4.5" />
            ) : (
              <Icon className="size-5" />
            )}
          </span>
        )}
      </div>
      <div className="relative min-w-0 flex-1">
        <p className="text-[11px] font-bold tracking-[0.1em] text-muted uppercase">
          {ngo ? `NGO ${Number(stop.slice(3)) + 1}` : 'Then'}
        </p>
        <p className={clsx('text-sm leading-snug font-semibold', on || status === 'upcoming' ? 'text-ink' : 'text-muted')}>
          {ngo ? ngo.name : 'Everyone nearby'}
        </p>
        <p className="mt-0.5 text-xs text-muted">
          {ngo ? `${km(ngo.distanceKm)}, about ${ngo.etaMinutes} min away` : 'The open board'}
        </p>
      </div>
      <p
        className={clsx(
          'relative shrink-0 text-xs font-bold sm:min-h-4',
          status === 'accepted' ? 'text-leaf' : status === 'active' ? (ngo ? 'text-wave' : 'text-leaf') : 'text-muted',
        )}
      >
        {status === 'active' ? (ngo ? 'Deciding' : 'Open now') : status === 'upcoming' ? 'Waiting' : STATUS_TEXT[status]}
      </p>
    </li>
  )
}

// ── Scrubber track ───────────────────────────────────────────────────────────

interface Band {
  key: string
  left: number
  width: number
  cls: string
  label: string
}

function bandStyle(s: Segment, far: boolean): { cls: string; label: string } {
  if (s.accepted) return { cls: 'bg-leaf text-white', label: 'Accepted' }
  switch (s.stop) {
    case 'ngo0':
      return { cls: 'bg-ocean text-white', label: 'NGO 1' }
    case 'ngo1':
      return { cls: 'bg-wave text-white', label: 'NGO 2' }
    case 'ngo2':
      return { cls: 'bg-wave/70 text-white', label: 'NGO 3' }
    case 'open':
      return { cls: 'bg-sprout text-forest', label: far ? 'For people' : 'Open to all' }
    case 'animalFeed':
      return { cls: 'bg-wheat text-ink', label: 'Animal feed' }
    case 'compost':
      return { cls: 'bg-earth text-white', label: 'Compost' }
    default:
      return { cls: 'bg-slate/60 text-white', label: 'Closed' }
  }
}

function bands(segments: Segment[], far: boolean): Band[] {
  const lo = far ? NEAR_END : 0
  const hi = far ? END : NEAR_END
  const pct = (t: number) => (far ? farPct(t) : (t / NEAR_END) * 100)
  return segments
    .filter((s) => s.to > lo && s.from < hi)
    .map((s) => {
      const left = pct(Math.max(lo, s.from))
      return { key: `${s.stop}-${s.accepted}-${s.from}`, left, width: pct(Math.min(hi, s.to)) - left, ...bandStyle(s, far) }
    })
}

function Track({
  title,
  note,
  pct,
  parked,
  bands,
  ticks,
  valueText,
  step,
  onChange,
}: {
  title: string
  note: string
  /** Playhead position, 0 to 100. */
  pct: number
  /** The clock is currently on the other track. */
  parked: boolean
  bands: Band[]
  ticks: { pct: number; label: string }[]
  valueText: string
  step: number
  onChange: (pct: number) => void
}) {
  const rail = useRef<HTMLDivElement>(null)
  const dragging = useRef(false)

  const fromPointer = (e: PointerEvent) => {
    const r = rail.current?.getBoundingClientRect()
    if (!r) return
    onChange(Math.min(100, Math.max(0, ((e.clientX - r.left) / r.width) * 100)))
  }
  const onKey = (e: KeyboardEvent) => {
    const move: Record<string, number> = {
      ArrowRight: step,
      ArrowUp: step,
      ArrowLeft: -step,
      ArrowDown: -step,
      PageUp: step * 6,
      PageDown: -step * 6,
    }
    if (e.key === 'Home') onChange(0)
    else if (e.key === 'End') onChange(100)
    else if (e.key in move) onChange(Math.min(100, Math.max(0, pct + move[e.key])))
    else return
    e.preventDefault()
  }

  return (
    <div>
      <div className="flex items-baseline justify-between gap-3">
        <p className="text-sm font-bold text-ink">{title}</p>
        <p className="hidden text-xs text-muted sm:block">{note}</p>
      </div>
      <div
        role="slider"
        tabIndex={0}
        aria-label={title}
        aria-valuemin={0}
        aria-valuemax={100}
        aria-valuenow={Math.round(pct)}
        aria-valuetext={valueText}
        onKeyDown={onKey}
        onPointerDown={(e) => {
          e.currentTarget.setPointerCapture(e.pointerId)
          dragging.current = true
          fromPointer(e)
        }}
        onPointerMove={(e) => dragging.current && fromPointer(e)}
        onPointerUp={() => (dragging.current = false)}
        onPointerCancel={() => (dragging.current = false)}
        className="relative mt-1 flex h-12 cursor-ew-resize touch-none items-center rounded-xl select-none"
      >
        <div ref={rail} className="relative h-7 w-full">
          <div className="absolute inset-0 overflow-hidden rounded-lg bg-mist">
            {bands.map((b) => (
              <div
                key={b.key}
                className={clsx('absolute inset-y-0 flex items-center justify-center border-r border-white/70', b.cls)}
                style={{ left: `${b.left}%`, width: `${b.width}%` }}
              >
                {b.width >= 13 && <span className="truncate px-1 text-[11px] leading-none font-bold">{b.label}</span>}
              </div>
            ))}
          </div>
          {/* Elapsed time, underlined. */}
          <div className="absolute -bottom-1.5 left-0 h-[3px] rounded-full bg-ink" style={{ width: `${pct}%` }} />
          <div
            className={clsx(
              'absolute -top-2 -bottom-2.5 w-1.5 -translate-x-1/2 rounded-full bg-ink ring-2 ring-white transition-opacity',
              parked && 'opacity-25',
            )}
            style={{ left: `${pct}%` }}
          />
        </div>
      </div>
      <div className="relative h-4 text-[11px] font-medium text-muted" aria-hidden="true">
        {ticks.map((tick, i) => (
          <span
            key={tick.label}
            className={clsx(
              'tabular absolute top-0 whitespace-nowrap',
              i === 0 ? '' : i === ticks.length - 1 ? '-translate-x-full' : '-translate-x-1/2',
            )}
            style={{ left: `${tick.pct}%` }}
          >
            {tick.label}
          </span>
        ))}
      </div>
    </div>
  )
}

const NEAR_TICKS = [0, 2, 4, 6, 10].map((min) => ({ pct: min * 10, label: min === 0 ? 'Posted' : `${min} min` }))
const tickLabel = (t: number) => (t < HOUR ? `${t / MIN} min` : `${Number((t / HOUR).toFixed(1))} h`)
const FAR_TICK_LABELS = FAR_TICKS.map((k) => ({ pct: k.pct, label: tickLabel(k.t) }))

const JUMP_LABEL: Record<StopKey, string> = {
  ngo0: 'Posted',
  ngo1: 'NGO 2 gets it',
  ngo2: 'NGO 3 gets it',
  open: 'Open to all',
  animalFeed: 'Animal feed',
  compost: 'Compost',
  closed: 'Closed',
}

// ── Console ──────────────────────────────────────────────────────────────────

export default function Simulator() {
  const sim = useSim()
  const { moment: m, t, playing, segments } = sim
  const copy = statusCopy(sim)
  const face = faceOf(m)
  const offering = m.state.phase === 'offering' && m.tier === 'people'
  const far = t > NEAR_END
  const safeLeft = m.donation.rescue!.safeUntil - m.now

  const jumps = segments.filter((s, i) => s.accepted || segments.findIndex((x) => x.stop === s.stop && !x.accepted) === i)

  return (
    <div className="rounded-3xl border border-line bg-white shadow-lift">
      {/* The donation */}
      <div className="flex flex-wrap items-center gap-x-4 gap-y-3 border-b border-line p-4 sm:px-7 sm:py-5">
        <span className="flex size-12 shrink-0 items-center justify-center rounded-xl bg-dew text-leaf">
          <CookingPot className="size-6" strokeWidth={1.75} />
        </span>
        <div className="min-w-0 flex-1 basis-48">
          <p className="font-display text-lg leading-tight font-bold tracking-tight text-ink">
            {SAMPLE.title}, {SAMPLE.quantity}
          </p>
          <p className="mt-0.5 text-sm text-slate">
            Cooked meal, vegetarian, kept hot.{' '}
            {m.accepted
              ? 'Collected while safe.'
              : safeLeft > 0
                ? `Safe for people for ${safeLeft >= HOUR ? `${Math.floor(safeLeft / HOUR)} h ${Math.floor((safeLeft % HOUR) / MIN)} min` : `${Math.ceil(safeLeft / MIN)} min`} more.`
                : 'No longer safe for people.'}
          </p>
        </div>
        <AnimatePresence mode="popLayout" initial={false}>
          <motion.div
            key={m.tier}
            initial={{ opacity: 0, y: 8, scale: 0.9 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: -8, scale: 0.9 }}
            transition={{ duration: 0.3, ease: [0.25, 1, 0.5, 1] }}
          >
            <TierPill tier={m.tier} className="px-3 py-1.5 text-[13px]" />
          </motion.div>
        </AnimatePresence>
      </div>

      <div className="p-4 sm:p-7">
        {/* Clock and status */}
        <div className="flex items-start gap-4 sm:gap-6">
          <Ring
            fraction={face.fraction}
            color={faceColor(face.kind, face.urgent, false)}
            track="var(--color-mist)"
            stroke={8}
            label={`${face.big} ${face.caption}`}
            className="size-20 sm:size-28"
          >
            {face.kind === 'accepted' ? (
              <Check className="size-8 text-leaf sm:size-10" strokeWidth={2.5} />
            ) : (
              <span
                className={clsx(
                  'tabular font-display leading-none font-extrabold tracking-tight text-ink',
                  face.big.length > 5 ? 'text-sm sm:text-xl' : 'text-lg sm:text-[26px]',
                )}
              >
                {face.big}
              </span>
            )}
          </Ring>
          <div className="min-w-0 flex-1" aria-live="polite">
            <Eyebrow>
              <span className="tabular">{fmtOffset(t)}</span> since posting
            </Eyebrow>
            <AnimatePresence mode="wait" initial={false}>
              <motion.div
                key={copy.title}
                initial={{ opacity: 0, x: 14 }}
                animate={{ opacity: 1, x: 0 }}
                exit={{ opacity: 0, x: -14 }}
                transition={{ duration: 0.22, ease: 'easeOut' }}
              >
                <h3 className="mt-1 text-xl leading-tight font-bold tracking-tight text-ink sm:text-2xl">{copy.title}</h3>
                <p className="mt-1.5 max-w-[60ch] text-sm leading-relaxed text-slate sm:min-h-[4.5rem]">{copy.detail}</p>
              </motion.div>
            </AnimatePresence>
          </div>
        </div>

        {/* Who has it */}
        <ol className="mt-4 grid gap-1 sm:mt-5 sm:grid-cols-4 sm:gap-2">
          {RELAY.map((stop) => (
            <RelayCell key={stop} stop={stop} m={m} />
          ))}
        </ol>

        {/* Answer for the NGO */}
        <div className="mt-4 flex flex-col gap-3 rounded-2xl bg-mist p-4 sm:flex-row sm:items-center">
          <p className="min-w-0 flex-1 text-sm leading-snug text-slate">
            {offering ? (
              <>
                <span className="font-semibold text-ink">You are {m.state.current?.name}.</span> Answer the offer and see
                what happens next.
              </>
            ) : m.accepted ? (
              'Accepted. Reset to run the example again.'
            ) : (
              'No timed offer is running at this moment. Scrub back into the first minutes to answer one.'
            )}
          </p>
          <div className="flex flex-wrap gap-2">
            <Button variant="outline" disabled={!offering} onClick={() => sim.act('pass')}>
              Pass
            </Button>
            <Button variant="wheat" icon={Check} disabled={!offering} onClick={() => sim.act('accept')}>
              {offering ? `Accept as NGO ${m.state.index + 1}` : 'Accept'}
            </Button>
            <Button variant="ghost" icon={RotateCcw} onClick={sim.reset}>
              Reset
            </Button>
          </div>
        </div>

        {/* Time */}
        <div className="mt-6 flex items-center gap-4 border-t border-line pt-5">
          <button
            type="button"
            onClick={sim.toggle}
            aria-label={playing ? 'Pause' : 'Play'}
            className="flex size-13 shrink-0 items-center justify-center rounded-full bg-forest text-white shadow-card transition hover:bg-deep active:scale-95"
          >
            {playing ? <Pause className="size-5" /> : <Play className="size-5 translate-x-px" />}
          </button>
          <div className="min-w-0">
            <p className="tabular font-display text-3xl leading-none font-extrabold tracking-tight text-ink sm:text-4xl">
              {fmtOffset(t)}
            </p>
            <p className="mt-1 text-xs text-muted">
              Time since the donor posted. Drag either track, or press play: it speeds up once the dispatch is over.
            </p>
          </div>
        </div>

        <div className="mt-5 grid gap-5 lg:grid-cols-2 lg:gap-8">
          <Track
            title="The first 10 minutes"
            note="Timed offers, one NGO at a time"
            pct={Math.min(100, (t / NEAR_END) * 100)}
            parked={far}
            bands={bands(segments, false)}
            ticks={NEAR_TICKS}
            valueText={fmtOffset(Math.min(t, NEAR_END))}
            step={100 / 120}
            onChange={(pct) => sim.seek(Math.round(((pct / 100) * NEAR_END) / SEC) * SEC)}
          />
          <Track
            title="The next 60 hours"
            note="People, then feed, then compost"
            pct={farPct(t)}
            parked={!far}
            bands={bands(segments, true)}
            ticks={FAR_TICK_LABELS}
            valueText={fmtOffset(Math.max(t, NEAR_END))}
            step={1}
            onChange={(pct) => sim.seek(Math.round(farTime(pct) / MIN) * MIN)}
          />
        </div>

        <div className="mt-5 flex flex-wrap items-center gap-2">
          <span className="mr-1 text-xs font-bold tracking-[0.1em] text-muted uppercase">Jump to</span>
          {jumps.map((s) => {
            const current = t >= s.from && t < s.to
            return (
              <button
                key={`${s.stop}-${s.accepted}`}
                type="button"
                aria-pressed={current}
                onClick={() => sim.seek(s.from)}
                className={clsx(
                  'h-11 rounded-full border px-3.5 text-sm font-semibold transition duration-150 active:scale-95',
                  current ? 'border-forest bg-forest text-white' : 'border-line bg-white text-ink hover:border-slate/40',
                )}
              >
                {s.accepted ? 'Accepted' : JUMP_LABEL[s.stop]}
              </button>
            )
          })}
        </div>
      </div>
      <p className="border-t border-line px-4 py-3 text-xs leading-relaxed text-muted sm:px-7">
        Example data. The three organisations are invented. The states come from the same dispatch and rescue rules the
        app runs, evaluated at the time you pick. Timer length here: {SAMPLE.dispatch!.windowSec / 60} minutes per NGO,
        because the food had under 2 safe hours left when it was posted.
      </p>
    </div>
  )
}
