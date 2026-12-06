import clsx from 'clsx'
import { AnimatePresence, motion, useReducedMotion } from 'motion/react'
import { Ban, Cpu, Lightbulb, Recycle, ShieldCheck, Thermometer } from 'lucide-react'
import type { RescueFields } from '../../data/types'
import { duration } from '../../lib/format'
import { TIER_LABEL, type RescueTier } from '../../lib/rescue'
import type { ShelfLife } from '../../lib/shelfLife'
import { TIER_ICON } from '../rescue'
import { Eyebrow, Pill, Skeleton } from '../ui'
import { hoursParts, timeLabel, URGENCY } from './shared'

// The bar is cut at the urgency thresholds, so each band gets equal room
// even though the hours they cover differ by an order of magnitude.
const BANDS = [
  { upTo: 4, label: 'Critical' },
  { upTo: 12, label: 'Urgent' },
  { upTo: 48, label: 'Moderate' },
  { upTo: 168, label: 'Stable' },
]

function barFraction(hours: number): number {
  let from = 0
  for (let i = 0; i < BANDS.length; i++) {
    const to = BANDS[i].upTo
    if (hours <= to) return (i + (hours - from) / (to - from)) / BANDS.length
    from = to
  }
  return 1
}

export interface ShelfEstimate {
  life: ShelfLife
  /** The clock time the estimate was made at. */
  at: number
}

/** The page's hero: how long the food is safe for people. */
export function SafeWindowHero({
  estimate,
  busy,
  spoiled,
}: {
  estimate: ShelfEstimate | null
  busy: boolean
  spoiled: boolean
}) {
  const reduce = useReducedMotion()

  if (!estimate) {
    return (
      <div className="furrows rounded-3xl bg-gradient-to-br from-forest to-deep p-6 text-white">
        <Eyebrow className="text-white/60">Safe for people for</Eyebrow>
        <Skeleton className="mt-4 h-16 w-40 opacity-20" />
        <Skeleton className="mt-6 h-2.5 w-full opacity-20" />
      </div>
    )
  }

  if (spoiled) {
    return (
      <div className="furrows rounded-3xl bg-gradient-to-br from-soil to-earth p-6 text-white" data-testid="safe-hero">
        <Eyebrow className="text-white/60">Safe window</Eyebrow>
        <p className="mt-2 flex items-center gap-3 font-display text-4xl leading-none font-extrabold tracking-tight sm:text-5xl">
          <Recycle className="size-9 shrink-0 text-clay" /> Not for people
        </p>
        <p className="mt-4 max-w-[60ch] text-sm leading-relaxed text-white/80">
          The photo shows spoilage, so this skips people and animal feed. It goes straight to farmers for compost.
        </p>
      </div>
    )
  }

  const { life, at } = estimate
  const { value, unit } = hoursParts(life.hoursRemaining)
  const urgency = URGENCY[life.urgency]
  const fraction = barFraction(life.hoursRemaining)

  return (
    <div
      className={clsx(
        'furrows rounded-3xl bg-gradient-to-br from-forest to-deep p-6 text-white transition-opacity duration-200',
        busy && 'opacity-80',
      )}
      data-testid="safe-hero"
    >
      <div className="flex flex-wrap items-start justify-between gap-x-6 gap-y-3">
        <div>
          <Eyebrow className="text-white/60">Safe for people for</Eyebrow>
          <p className="mt-1.5 flex items-baseline gap-2.5" aria-live="polite">
            <AnimatePresence mode="popLayout" initial={false}>
              <motion.span
                key={value + unit}
                data-testid="safe-hours"
                data-hours={life.hoursRemaining.toFixed(2)}
                initial={reduce ? false : { opacity: 0, y: 12 }}
                animate={{ opacity: 1, y: 0 }}
                exit={reduce ? { opacity: 0 } : { opacity: 0, y: -12 }}
                transition={{ duration: 0.25, ease: [0.25, 1, 0.5, 1] }}
                className="tabular inline-block font-display text-7xl leading-none font-extrabold tracking-tighter text-wheat sm:text-8xl"
              >
                {value}
              </motion.span>
            </AnimatePresence>
            <span className="font-display text-2xl font-bold tracking-tight text-white/90">{unit}</span>
          </p>
          <p className="tabular mt-2 text-sm text-white/75">
            {life.hoursRemaining > 0 ? `Until ${timeLabel(life.safeUntil, at)}` : 'The safe time has already passed'}
          </p>
        </div>
        <Pill tone={urgency.tone} solid className={clsx('mt-1', life.urgency === 'stable' && '!bg-white/15')}>
          {urgency.label}
        </Pill>
      </div>

      {/* Urgency bar */}
      <div className="mt-6" aria-hidden="true">
        <div className="relative h-2.5 overflow-hidden rounded-full bg-white/15">
          <motion.div
            className="absolute inset-y-0 left-0 rounded-full bg-wheat"
            initial={false}
            animate={{ width: `${Math.max(1.5, fraction * 100)}%` }}
            transition={{ duration: reduce ? 0 : 0.5, ease: [0.25, 1, 0.5, 1] }}
          />
          {[1, 2, 3].map((i) => (
            <span key={i} className="absolute inset-y-0 w-0.5 bg-forest/70" style={{ left: `${i * 25}%` }} />
          ))}
        </div>
        <div className="mt-2 grid grid-cols-4 text-[11px] font-semibold text-white/55">
          {BANDS.map((b, i) => (
            <span key={b.label} className={clsx(Math.min(3, Math.floor(fraction * 4)) === i && 'text-white')}>
              {b.label}
              <span className="tabular block font-normal">
                {i === 0 ? 'under 4 h' : i === 3 ? 'over 48 h' : `to ${b.upTo} h`}
              </span>
            </span>
          ))}
        </div>
      </div>

      <p className="mt-5 flex items-start gap-2 border-t border-white/12 pt-4 text-[13px] leading-relaxed text-white/80">
        {life.ruleCapped ? (
          <>
            <ShieldCheck className="mt-0.5 size-4 shrink-0 text-wheat" />
            <span>
              <strong className="font-semibold text-white">Set by a food-safety rule.</strong>{' '}
              {life.fromModel ? 'The model gave its own estimate; the rule overrides it.' : 'Rules always override the estimate.'}
            </span>
          </>
        ) : (
          <>
            <Cpu className="mt-0.5 size-4 shrink-0 text-wheat" />
            <span>
              <strong className="font-semibold text-white">
                {life.fromModel ? 'Estimated by the shelf-life model.' : 'Estimated by formula.'}
              </strong>{' '}
              {life.fromModel
                ? 'A 15% safety margin is taken off, and no food-safety rule cut it shorter.'
                : 'The model could not be loaded, so a simpler rule of thumb was used.'}
            </span>
          </>
        )}
      </p>
    </div>
  )
}

export function SafetyNotes({ life }: { life: ShelfLife }) {
  return (
    <div className="grid gap-x-6 gap-y-3 sm:grid-cols-2">
      <p className="flex gap-2.5 text-sm leading-relaxed text-slate">
        <Thermometer className="mt-0.5 size-4.5 shrink-0 text-leaf" />
        {life.safetyNote}
      </p>
      <p className="flex gap-2.5 text-sm leading-relaxed text-slate">
        <Lightbulb className="mt-0.5 size-4.5 shrink-0 text-wheat-deep" />
        {life.storageTip}
      </p>
    </div>
  )
}

// ── Rescue path preview ──────────────────────────────────────────────────────

const STAGE: Record<RescueTier, string> = {
  people: 'bg-leaf text-white',
  animalFeed: 'bg-wheat-deep text-white',
  compost: 'bg-earth text-white',
  closed: 'bg-mist text-muted',
}

interface Step {
  tier: RescueTier
  from?: number
  to?: number
  skipped?: string
  note: string
}

/** people → animal feed → compost, with the hand-over times for this listing. */
export function RescuePreview({
  plan,
  at,
  spoiled,
}: {
  plan: RescueFields
  at: number
  spoiled: boolean
}) {
  const feedStart = plan.safeUntil
  const compostStart = plan.feedUntil ?? plan.safeUntil

  const steps: Step[] = [
    spoiled
      ? { tier: 'people', skipped: 'Skipped: spoilage was detected in the photo.', note: '' }
      : { tier: 'people', from: at, to: plan.safeUntil, note: 'NGOs can collect it for people to eat.' },
    plan.feedUntil === null
      ? {
          tier: 'animalFeed',
          skipped: spoiled
            ? 'Skipped: spoiled food is not offered as feed.'
            : 'Skipped: cooked food with meat or seafood is not offered as feed.',
          note: '',
        }
      : { tier: 'animalFeed', from: feedStart, to: plan.feedUntil, note: 'Farmers can collect it for livestock.' },
    { tier: 'compost', from: compostStart, to: plan.compostUntil, note: 'Farmers can collect it for composting.' },
  ]

  return (
    <div data-testid="rescue-preview">
      <Eyebrow>Then it moves on</Eyebrow>
      <ol className="mt-3">
        {steps.map((s, i) => {
          const Icon = TIER_ICON[s.tier]
          return (
            <li key={s.tier} className="relative flex gap-3.5 pb-5">
              {/* connector */}
              <span className="absolute top-9 bottom-0 left-[17px] w-0.5 bg-line" aria-hidden="true" />
              <span
                className={clsx(
                  'relative flex size-9 shrink-0 items-center justify-center rounded-full',
                  s.skipped ? 'border-2 border-dashed border-line bg-white text-faint' : STAGE[s.tier],
                )}
              >
                <Icon className="size-4.5" />
              </span>
              <div className="min-w-0 flex-1 pt-1">
                <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-0.5">
                  <p className={clsx('text-[15px] font-semibold', s.skipped ? 'text-muted line-through' : 'text-ink')}>
                    {i === 0 ? TIER_LABEL.people : TIER_LABEL[s.tier]}
                  </p>
                  {!s.skipped && s.from !== undefined && s.to !== undefined && (
                    <p className="tabular text-sm font-semibold text-ink">
                      {s.from === at ? 'Now' : timeLabel(s.from, at)} to {timeLabel(s.to, at)}
                      <span className="ml-2 font-normal text-muted">{duration(s.to - s.from)}</span>
                    </p>
                  )}
                </div>
                <p className="mt-0.5 text-sm text-slate">{s.skipped ?? s.note}</p>
              </div>
            </li>
          )
        })}
        <li className="flex gap-3.5">
          <span className={clsx('flex size-9 shrink-0 items-center justify-center rounded-full', STAGE.closed)}>
            <Ban className="size-4.5" />
          </span>
          <div className="flex min-w-0 flex-1 flex-wrap items-baseline justify-between gap-x-4 pt-1.5">
            <p className="text-[15px] font-semibold text-muted">Listing closes</p>
            <p className="tabular text-sm text-muted">{timeLabel(plan.compostUntil, at)}</p>
          </div>
        </li>
      </ol>
    </div>
  )
}
