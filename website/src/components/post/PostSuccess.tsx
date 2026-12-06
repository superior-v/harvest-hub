import { motion, useReducedMotion } from 'motion/react'
import { ArrowRight, Plus } from 'lucide-react'
import { useEffect, useRef } from 'react'
import { Button } from '../ui'
import { minutesLabel, type Outcome } from './shared'

function sentence(o: Outcome): string {
  const r = o.route
  switch (r.kind) {
    case 'dispatch':
      return `Offered first to ${r.first}, who has ${minutesLabel(r.windowSec)} to answer before it passes on.`
    case 'compost':
      return 'Sent to farmers for compost, because the photo showed spoilage.'
    case 'farmers':
      return 'Posted for farmers to request.'
    default:
      return 'Posted to the open board, where any NGO nearby can request it.'
  }
}

export function PostSuccess({
  outcome,
  onView,
  onAgain,
}: {
  outcome: Outcome
  onView: () => void
  onAgain: () => void
}) {
  const reduce = useReducedMotion()
  const heading = useRef<HTMLHeadingElement>(null)
  useEffect(() => heading.current?.focus(), [])

  return (
    <div className="mx-auto max-w-xl py-10 sm:py-16" data-testid="post-success">
      <div className="furrows rounded-3xl bg-gradient-to-br from-forest to-deep px-6 py-10 text-white sm:px-10">
        <motion.span
          className="flex size-16 items-center justify-center rounded-full bg-wheat text-ink"
          initial={reduce ? false : { scale: 0.6, opacity: 0 }}
          animate={{ scale: 1, opacity: 1 }}
          transition={{ duration: 0.35, ease: [0.25, 1, 0.5, 1] }}
        >
          <svg viewBox="0 0 24 24" className="size-8" fill="none" stroke="currentColor" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
            <motion.path
              d="M5 12.5l4.5 4.5L19 7.5"
              initial={reduce ? false : { pathLength: 0 }}
              animate={{ pathLength: 1 }}
              transition={{ duration: 0.4, delay: 0.2, ease: 'easeOut' }}
            />
          </svg>
        </motion.span>
        <h1
          ref={heading}
          tabIndex={-1}
          className="mt-6 text-3xl font-extrabold tracking-tight outline-none sm:text-4xl"
        >
          Donation posted
        </h1>
        <p className="mt-1 text-sm font-semibold text-white/60">{outcome.title}</p>
        <p className="mt-4 max-w-[52ch] text-[17px] leading-relaxed text-white/90" data-testid="post-outcome">
          {sentence(outcome)}
        </p>
        <div className="mt-8 flex flex-col gap-3 sm:flex-row">
          <Button variant="wheat" size="lg" trailingIcon={ArrowRight} onClick={onView}>
            View my donations
          </Button>
          <Button variant="onDark" size="lg" icon={Plus} onClick={onAgain}>
            Post another
          </Button>
        </div>
      </div>
    </div>
  )
}
