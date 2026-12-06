import clsx from 'clsx'
import { motion } from 'motion/react'
import { Check, Pause, Play } from 'lucide-react'
import { clock } from '../../lib/format'
import { remainingMs } from '../../lib/dispatch'
import { Ring, faceColor, stopIcon } from './bits'
import { useSim } from './SimContext'
import { SAMPLE, STATUS_TEXT, STOPS, faceOf, fmtOffset, stopName, stopStatus, type StopKey } from './simModel'

const ROUTE: StopKey[] = STOPS.filter((s) => s !== 'closed')

/**
 * The hero's visual: the simulator's clock, live, with the route the listing
 * travels. It shares its time with the console further down the page.
 */
export default function HeroClock() {
  const { moment: m, t, playing, toggle } = useSim()
  const face = faceOf(m)

  return (
    <div>
      <div className="flex items-center justify-between gap-3">
        <p className="text-[11px] font-bold tracking-[0.12em] text-white/60 uppercase">Live example, invented data</p>
        <div className="flex shrink-0 items-center gap-3">
          <span className="tabular font-display text-lg font-bold tracking-tight whitespace-nowrap text-white">{fmtOffset(t)}</span>
          <button
            type="button"
            onClick={toggle}
            aria-label={playing ? 'Pause the example' : 'Play the example'}
            className="flex size-11 items-center justify-center rounded-full border border-white/25 text-white transition hover:bg-white/10 focus-visible:outline-wheat active:scale-95"
          >
            {playing ? <Pause className="size-4.5" /> : <Play className="size-4.5 translate-x-px" />}
          </button>
        </div>
      </div>

      <div className="mt-6 flex flex-col items-center gap-7 sm:flex-row sm:items-center sm:gap-9">
        <Ring
          fraction={face.fraction}
          color={faceColor(face.kind, face.urgent, true)}
          track="rgb(255 255 255 / 0.14)"
          stroke={4.5}
          label={`${face.big} ${face.caption}`}
          className="size-52 sm:size-60"
        >
          {face.kind === 'accepted' ? (
            <Check className="size-14 text-sprout" strokeWidth={2.5} />
          ) : (
            <span
              className={clsx(
                'tabular font-display leading-none font-extrabold tracking-tight text-white',
                face.big.length > 5 ? 'text-4xl sm:text-5xl' : 'text-5xl sm:text-6xl',
              )}
            >
              {face.big}
            </span>
          )}
          <span className="mt-2 max-w-[9rem] text-[13px] leading-snug font-medium text-white/70">{face.caption}</span>
        </Ring>

        <ol className="w-full min-w-0 flex-1">
          {ROUTE.map((key) => {
            const status = stopStatus(m, key)
            const on = status === 'active' || status === 'accepted'
            const done = status === 'passed' || status === 'noAnswer' || status === 'ended'
            const Icon = stopIcon(key)
            const right =
              status === 'active' && key.startsWith('ngo') ? clock(remainingMs(m.state, m.now)) : STATUS_TEXT[status]
            return (
              <li key={key} className="relative flex min-h-11 items-center gap-3 px-3.5">
                {on && (
                  <motion.span
                    layoutId="hero-holder"
                    className="absolute inset-0 rounded-xl bg-white/12 ring-1 ring-white/20"
                    transition={{ duration: 0.4, ease: [0.25, 1, 0.5, 1] }}
                  />
                )}
                <Icon
                  className={clsx('relative size-4.5 shrink-0', on ? 'text-wheat' : done ? 'text-white/30' : 'text-white/55')}
                />
                <span
                  className={clsx(
                    'relative min-w-0 flex-1 truncate text-[15px]',
                    on ? 'font-semibold text-white' : done || status === 'notReached' ? 'text-white/40' : 'text-white/75',
                  )}
                >
                  {stopName(key)}
                </span>
                <span
                  className={clsx(
                    'tabular relative shrink-0 text-xs font-semibold',
                    on ? 'font-display text-sm font-bold text-wheat' : 'text-white/40',
                  )}
                >
                  {right}
                </span>
              </li>
            )
          })}
        </ol>
      </div>

      <p className="mt-6 border-t border-white/12 pt-4 text-sm leading-relaxed text-white/65">
        <span className="font-semibold text-white">
          {SAMPLE.title}, {SAMPLE.quantity}.
        </span>{' '}
        Safe for people for about 1 h 36 min when posted. The organisations are examples.
      </p>
    </div>
  )
}
