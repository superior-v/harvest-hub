import clsx from 'clsx'
import { motion } from 'motion/react'
import { Globe, Recycle, Timer, TimerOff } from 'lucide-react'
import { MAX_QUEUE } from '../../lib/dispatch'
import { km } from '../../lib/format'
import type { Match } from '../../lib/matching'
import { Skeleton } from '../ui'
import { minutesLabel } from './shared'

function Notice({ icon: Icon, children }: { icon: typeof Globe; children: React.ReactNode }) {
  return (
    <div className="flex gap-3 rounded-2xl bg-mist p-4 text-sm leading-relaxed text-slate">
      <Icon className="mt-0.5 size-5 shrink-0 text-wave" />
      <p className="max-w-[62ch]">{children}</p>
    </div>
  )
}

export type DispatchView =
  | { kind: 'spoiled' }
  | { kind: 'noLocation' }
  | { kind: 'longWindow'; hours: number }
  | { kind: 'expired' }
  | { kind: 'loading' }
  | { kind: 'queue'; matches: Match[]; windowSec: number; sample: boolean }

/** The NGOs a short-lived listing is offered to, in order. */
export function DispatchPreview({ view }: { view: DispatchView }) {
  if (view.kind === 'spoiled') {
    return (
      <Notice icon={Recycle}>
        No NGO is asked. Spoiled food is listed for farmers to collect as compost.
      </Notice>
    )
  }
  if (view.kind === 'noLocation') {
    return (
      <Notice icon={Globe}>
        Without a pickup location the nearest NGOs cannot be worked out, so this will go straight to the open board
        where any NGO can request it. Add a location above to offer it to the closest ones first.
      </Notice>
    )
  }
  if (view.kind === 'longWindow') {
    return (
      <Notice icon={Globe}>
        This is safe for 12 hours or more, so there is no rush to pick one NGO. It will go straight to the open board
        where any NGO can request it.
      </Notice>
    )
  }
  if (view.kind === 'expired') {
    return (
      <Notice icon={TimerOff}>
        The safe time for people has already passed, so no NGO is asked. The listing starts at the next stage of the
        rescue path.
      </Notice>
    )
  }
  if (view.kind === 'loading') {
    return (
      <div className="space-y-3" aria-busy="true" aria-label="Ranking nearby NGOs">
        {[0, 1, 2].map((i) => (
          <Skeleton key={i} className="h-16 w-full" />
        ))}
      </div>
    )
  }

  const queued = view.matches.filter((m) => m.reachesInTime).slice(0, MAX_QUEUE)
  const tooFar = view.matches.filter((m) => !m.reachesInTime).slice(0, Math.max(0, MAX_QUEUE - queued.length))

  if (queued.length === 0) {
    return (
      <div className="space-y-4">
        <Notice icon={Globe}>
          No NGO can reach this before the safe time ends, so it will go straight to the open board.
        </Notice>
        {tooFar.length > 0 && <ol className="divide-y divide-line">{tooFar.map((m) => <Entry key={m.recipientId} m={m} />)}</ol>}
      </div>
    )
  }

  return (
    <div data-testid="dispatch-queue">
      <ol className="divide-y divide-line">
        {queued.map((m, i) => (
          <Entry key={m.recipientId} m={m} position={i + 1} />
        ))}
        {tooFar.map((m) => (
          <Entry key={m.recipientId} m={m} />
        ))}
      </ol>
      <p className="mt-4 flex gap-2.5 border-t border-line pt-4 text-sm leading-relaxed text-slate">
        <Timer className="mt-0.5 size-4.5 shrink-0 text-wheat-deep" />
        <span className="max-w-[62ch]">
          Each NGO gets <strong className="font-semibold text-ink">{minutesLabel(view.windowSec)}</strong> to answer. If
          one does not, the offer passes to the next. If none accept, the listing opens to everyone.
          {view.sample && ' These are sample organisations made up for the demo.'}
        </span>
      </p>
    </div>
  )
}

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <div className="min-w-0">
      <dt className="text-[11px] font-semibold tracking-wide text-muted uppercase">{label}</dt>
      <dd className="tabular font-display text-[15px] font-bold text-ink">{value}</dd>
    </div>
  )
}

function Entry({ m, position }: { m: Match; position?: number }) {
  const queued = position !== undefined
  return (
    <motion.li
      layout
      transition={{ duration: 0.3, ease: [0.25, 1, 0.5, 1] }}
      className={clsx('flex gap-3.5 py-3.5 first:pt-0', !queued && 'opacity-55')}
      data-testid={queued ? 'queue-entry' : 'queue-skipped'}
    >
      <span
        className={clsx(
          'tabular flex size-9 shrink-0 items-center justify-center rounded-full font-display text-sm font-bold',
          position === 1 ? 'bg-wheat text-ink' : queued ? 'bg-foam text-wave' : 'bg-mist text-muted',
        )}
      >
        {queued ? position : <TimerOff className="size-4" />}
      </span>
      <div className="min-w-0 flex-1">
        <p className="flex flex-wrap items-baseline gap-x-2 text-[15px] font-semibold text-ink">
          <span className="min-w-0 truncate">{m.name}</span>
          {position === 1 && <span className="text-xs font-bold text-wheat-deep">Asked first</span>}
          {!queued && <span className="text-xs font-bold text-muted">Cannot arrive in time, not asked</span>}
        </p>
        <dl className="mt-1.5 grid grid-cols-4 gap-x-3">
          <Stat label="Distance" value={km(m.distanceKm)} />
          <Stat label="ETA" value={`${m.etaMinutes} min`} />
          <Stat label="Match" value={m.score.toFixed(0)} />
          <Stat label="Reliable" value={`${Math.round(m.reliability * 100)}%`} />
        </dl>
      </div>
    </motion.li>
  )
}
