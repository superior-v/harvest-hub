import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import {
  Ban,
  BookOpen,
  Check,
  CookingPot,
  Globe,
  type LucideIcon,
  Laptop,
  Leaf,
  MapPin,
  Package,
  PawPrint,
  Pill as PillIcon,
  Recycle,
  Shirt,
  Sofa,
  Sprout,
  Timer,
  Tractor,
  Users,
  Utensils,
  Zap,
  BadgeCheck,
  ShieldCheck,
  Navigation,
  Box,
} from 'lucide-react'
import { useState } from 'react'
import type { Donation } from '../data/types'
import { useNow } from '../lib/clock'
import { dispatchState, remainingMs, type DispatchState } from '../lib/dispatch'
import { clock, duration, km, until } from '../lib/format'
import { TIER_LABEL, tierAt, tierEndsAt, tierOf, tierPath, type RescueTier } from '../lib/rescue'
import { Button, Eyebrow, Pill, type Tone } from './ui'

/**
 * Pieces for priority dispatch and the rescue cascade:
 *   categoryIcon · DonationImage · TierPill · RescuePath
 *   OfferCard (timed offer to one NGO) · DispatchStatus (donor's live line)
 */

export const TIER_ICON: Record<RescueTier, LucideIcon> = {
  people: Users,
  animalFeed: PawPrint,
  compost: Recycle,
  closed: Ban,
}

export const TIER_TONE: Record<RescueTier, Tone> = {
  people: 'green',
  animalFeed: 'wheat',
  compost: 'earth',
  closed: 'grey',
}

const CATEGORY_ICON: Record<string, LucideIcon> = {
  food: Utensils,
  'raw produce': Leaf,
  'cooked meals': CookingPot,
  clothes: Shirt,
  books: BookOpen,
  electronics: Laptop,
  furniture: Sofa,
  medicine: PillIcon,
  'organic waste': Recycle,
  manure: Tractor,
  seeds: Sprout,
}

export const categoryIcon = (category: string): LucideIcon => CATEGORY_ICON[category.toLowerCase()] ?? Package

/** The donation's photo, or a tinted panel with its category icon. */
export function DonationImage({
  donation,
  className,
  tint = 'bg-dew text-leaf',
}: {
  donation: Pick<Donation, 'imageUrls' | 'category' | 'title'>
  className?: string
  tint?: string
}) {
  const [failed, setFailed] = useState(false)
  const url = donation.imageUrls[0]
  const Icon = categoryIcon(donation.category)
  if (!url || failed) {
    return (
      <div className={clsx('flex items-center justify-center', tint, className)}>
        <Icon className="size-1/3 max-h-12 opacity-60" strokeWidth={1.5} />
      </div>
    )
  }
  return (
    <img
      src={url}
      alt={donation.title}
      loading="lazy"
      onError={() => setFailed(true)}
      className={clsx('object-cover', className)}
    />
  )
}

export function TierPill({ tier, className }: { tier: RescueTier; className?: string }) {
  return (
    <Pill tone={TIER_TONE[tier]} icon={TIER_ICON[tier]} className={className}>
      {TIER_LABEL[tier]}
    </Pill>
  )
}

// ── Rescue path ──────────────────────────────────────────────────────────────

const STAGE_BG: Record<RescueTier, string> = {
  people: 'bg-leaf border-leaf',
  animalFeed: 'bg-wheat-deep border-wheat-deep',
  compost: 'bg-earth border-earth',
  closed: 'bg-slate border-slate',
}

/** The stages a donation passes through, with the current one highlighted. */
export function RescuePath({ donation, className }: { donation: Donation; className?: string }) {
  const now = useNow()
  const plan = donation.rescue
  if (!plan) return null
  const current = tierAt(plan, now)
  const path = tierPath(plan)
  const at = path.indexOf(current)
  const closed = current === 'closed'

  const caption: Record<RescueTier, string> = {
    people: `Safe for people. Moves to ${path.length > 2 ? 'animal feed' : 'compost'} ${until(plan.safeUntil, now)}.`,
    animalFeed: `Past the safe window for people. Offered as animal feed; the farmer should judge whether it suits their livestock. Moves to compost ${until(plan.feedUntil ?? now, now)}.`,
    compost: `Not for eating. Offered for composting; closes ${until(plan.compostUntil, now)}.`,
    closed: 'This listing has closed.',
  }

  return (
    <div className={clsx('rounded-2xl bg-mist p-4', className)}>
      <Eyebrow>Rescue path</Eyebrow>
      <div className="mt-3 flex items-start">
        {path.map((tier, i) => {
          const Icon = TIER_ICON[tier]
          const isCurrent = i === at
          const isPast = closed || at > i
          return (
            <div key={tier} className="flex flex-1 items-start last:flex-none">
              <div className="flex flex-col items-center gap-1.5">
                <motion.span
                  layout
                  className={clsx(
                    'flex size-10 items-center justify-center rounded-full border-2 transition-colors duration-300',
                    isCurrent ? [STAGE_BG[tier], 'text-white'] : 'border-line bg-white text-faint',
                  )}
                >
                  {isPast ? <Check className="size-4.5 text-muted" /> : <Icon className="size-4.5" />}
                </motion.span>
                <span className={clsx('text-xs whitespace-nowrap', isCurrent ? 'font-bold text-ink' : 'text-muted')}>
                  {TIER_LABEL[tier]}
                </span>
              </div>
              {i < path.length - 1 && (
                <div className="mx-2 mt-5 h-0.5 flex-1 overflow-hidden rounded bg-line">
                  <div
                    className={clsx('h-full rounded bg-slate/50 transition-[width] duration-500', isPast ? 'w-full' : 'w-0')}
                  />
                </div>
              )}
            </div>
          )
        })}
      </div>
      <p className="mt-3 text-[13px] leading-relaxed text-slate">{caption[current]}</p>
    </div>
  )
}

// ── Offer card ───────────────────────────────────────────────────────────────

function Fact({ icon: Icon, children }: { icon: LucideIcon; children: React.ReactNode }) {
  return (
    <span className="inline-flex items-center gap-1.5 rounded-full bg-white/12 px-2.5 py-1.5 text-xs font-semibold text-white">
      <Icon className="size-3.5 opacity-85" />
      {children}
    </span>
  )
}

/** A timed, exclusive offer of a donation to one NGO. */
export function OfferCard({
  donation,
  state,
  onAccept,
  onPass,
  onDetails,
}: {
  donation: Donation
  state: DispatchState
  onAccept: () => Promise<void>
  onPass: () => Promise<void>
  onDetails?: () => void
}) {
  const now = useNow()
  const [busy, setBusy] = useState<'accept' | 'pass' | null>(null)
  const left = remainingMs(state, now)
  const fraction = Math.min(1, left / (state.windowSec * 1000))
  const urgent = left <= 30_000
  const offer = state.current

  const run = async (kind: 'accept' | 'pass', fn: () => Promise<void>) => {
    if (busy) return
    setBusy(kind)
    try {
      await fn()
    } finally {
      setBusy(null)
    }
  }

  const R = 26
  const C = 2 * Math.PI * R

  return (
    <motion.div
      layout
      initial={{ opacity: 0, y: 16, scale: 0.98 }}
      animate={{ opacity: 1, y: 0, scale: 1 }}
      exit={{ opacity: 0, scale: 0.96, transition: { duration: 0.2 } }}
      transition={{ duration: 0.4, ease: [0.25, 1, 0.5, 1] }}
      className="furrows overflow-hidden rounded-3xl bg-gradient-to-br from-ocean to-wave p-5 text-white shadow-[0_14px_34px_rgb(26_107_138/0.32)]"
    >
      <div className="flex items-center gap-4">
        {/* Countdown ring */}
        <div className="relative size-16 shrink-0" role="timer" aria-label={`${clock(left)} left to answer`}>
          <svg viewBox="0 0 64 64" className="size-full -rotate-90">
            <circle cx="32" cy="32" r={R} fill="none" stroke="rgb(255 255 255 / 0.18)" strokeWidth="5" />
            <circle
              cx="32"
              cy="32"
              r={R}
              fill="none"
              stroke={urgent ? 'var(--color-wheat)' : '#fff'}
              strokeWidth="5"
              strokeLinecap="round"
              strokeDasharray={C}
              strokeDashoffset={C * (1 - fraction)}
              style={{ transition: 'stroke-dashoffset 1s linear, stroke 0.3s' }}
            />
          </svg>
          <span className="tabular absolute inset-0 flex items-center justify-center font-display text-[15px] font-bold">
            {clock(left)}
          </span>
        </div>
        <div className="min-w-0">
          <p className="flex items-center gap-1 text-[11px] font-bold tracking-[0.12em] text-wheat uppercase">
            <Zap className="size-3.5" /> Offered to you first
          </p>
          <h3 className="mt-0.5 line-clamp-2 text-xl leading-tight font-bold tracking-tight">{donation.title}</h3>
        </div>
      </div>

      <div className="mt-4 flex flex-wrap gap-2">
        {donation.quantity && <Fact icon={Box}>{donation.quantity}</Fact>}
        {offer && (
          <>
            <Fact icon={Navigation}>{km(offer.distanceKm)}</Fact>
            <Fact icon={Timer}>~{offer.etaMinutes} min away</Fact>
          </>
        )}
        {donation.rescue && (
          <Fact icon={ShieldCheck}>Safe for {duration(Math.max(0, donation.rescue.safeUntil - now))}</Fact>
        )}
        <Fact icon={MapPin}>{donation.location}</Fact>
      </div>

      <div className="mt-4 flex gap-2.5">
        <Button variant="onDark" className="flex-1" loading={busy === 'pass'} disabled={busy !== null} onClick={() => run('pass', onPass)}>
          Pass
        </Button>
        <Button
          variant="wheat"
          icon={Check}
          className="flex-[2]"
          loading={busy === 'accept'}
          disabled={busy !== null}
          onClick={() => run('accept', onAccept)}
        >
          Accept pickup
        </Button>
      </div>
      {onDetails && (
        <button
          type="button"
          onClick={onDetails}
          className="mx-auto mt-2 block rounded-lg px-3 py-1.5 text-sm font-semibold text-white/80 hover:text-white"
        >
          View details
        </button>
      )}
    </motion.div>
  )
}

// ── Donor status ─────────────────────────────────────────────────────────────

/** What a donor's live status line says about a donation. Null = nothing to say. */
export function describeStatus(
  donation: Donation,
  now: number,
): { icon: LucideIcon; tone: Tone; text: string; queue?: { state: DispatchState } } | null {
  const state = dispatchState(donation, now)
  const tier = tierOf(donation, now)

  if (state.phase === 'accepted') {
    return { icon: BadgeCheck, tone: 'green', text: `Accepted by ${state.acceptedByName ?? state.current?.name ?? 'an NGO'}` }
  }
  if (donation.status !== 'available') return null
  if (tier === 'animalFeed' || tier === 'compost') {
    const ends = donation.rescue ? tierEndsAt(donation.rescue, now) : null
    const what = tier === 'animalFeed' ? 'as animal feed' : 'for compost'
    return {
      icon: TIER_ICON[tier],
      tone: TIER_TONE[tier],
      text: `Now offered to farmers ${what}${ends ? ` · ${duration(ends - now)} left` : ''}`,
    }
  }
  if (tier === 'closed') return { icon: Ban, tone: 'grey', text: 'Listing closed' }
  if (state.phase === 'offering') {
    return {
      icon: Zap,
      tone: 'wheat',
      text: `Offered to ${state.current?.name ?? 'an NGO'} · ${clock(remainingMs(state, now))} left`,
      queue: { state },
    }
  }
  if (state.phase === 'open') return { icon: Globe, tone: 'ocean', text: 'Open to everyone nearby' }
  return null
}

const TONE_TEXT: Record<Tone, string> = {
  green: 'text-leaf',
  wheat: 'text-wheat-deep',
  ocean: 'text-wave',
  earth: 'text-earth',
  red: 'text-bad',
  amber: 'text-warn',
  grey: 'text-muted',
}

/**
 * One line telling a donor where their donation stands, plus dots for the
 * NGOs in the queue while an offer is running.
 */
export function DispatchStatus({ donation, className }: { donation: Donation; className?: string }) {
  const now = useNow()
  const s = describeStatus(donation, now)
  if (!s) return null
  const Icon = s.icon
  return (
    <div className={clsx('flex items-center gap-2 text-[13px] font-semibold text-ink', className)}>
      <Icon className={clsx('size-4 shrink-0', TONE_TEXT[s.tone])} />
      <AnimatePresence mode="wait" initial={false}>
        <motion.span
          // Re-keyed when the holder changes, so the hand-over is visible.
          key={s.queue ? `offer-${s.queue.state.index}` : s.text.split('·')[0]}
          initial={{ opacity: 0, y: 4 }}
          animate={{ opacity: 1, y: 0 }}
          exit={{ opacity: 0, y: -4 }}
          transition={{ duration: 0.2 }}
          className="tabular min-w-0 truncate"
        >
          {s.text}
        </motion.span>
      </AnimatePresence>
      {s.queue && (
        <span className="ml-auto flex shrink-0 items-center gap-1" aria-label={`NGO ${s.queue.state.index + 1} of ${s.queue.state.queue.length}`}>
          {s.queue.state.queue.map((c, i) => (
            <span
              key={c.recipientId}
              className={clsx(
                'h-1.5 rounded-full transition-all duration-300',
                i === s.queue!.state.index ? 'w-5 bg-wheat' : i < s.queue!.state.index ? 'w-1.5 bg-slate/40' : 'w-1.5 bg-line',
              )}
            />
          ))}
        </span>
      )}
    </div>
  )
}
