import clsx from 'clsx'
import { Globe, HandHeart, type LucideIcon } from 'lucide-react'
import type { ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { TIER_ICON } from '../rescue'
import type { FaceKind, StopKey } from './simModel'

/** Countdown ring. `fraction` is how much time is left (1 = full). */
export function Ring({
  fraction,
  color,
  track,
  stroke = 6,
  label,
  className,
  children,
}: {
  fraction: number
  color: string
  track: string
  stroke?: number
  label: string
  className?: string
  children?: ReactNode
}) {
  const R = 50 - stroke / 2 - 1
  const C = 2 * Math.PI * R
  const f = Math.min(1, Math.max(0, fraction))
  return (
    <div className={clsx('relative shrink-0', className)} role="timer" aria-label={label}>
      <svg viewBox="0 0 100 100" className="size-full -rotate-90" aria-hidden="true">
        <circle cx="50" cy="50" r={R} fill="none" stroke={track} strokeWidth={stroke} />
        <circle
          cx="50"
          cy="50"
          r={R}
          fill="none"
          stroke={color}
          strokeWidth={stroke}
          strokeLinecap="round"
          strokeDasharray={C}
          strokeDashoffset={C * (1 - f)}
          style={{ transition: 'stroke 0.3s' }}
        />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center text-center">{children}</div>
    </div>
  )
}

/** Ring colour for each kind of clock face, on the dark field and on white. */
export function faceColor(kind: FaceKind, urgent: boolean, dark: boolean): string {
  if (dark) {
    if (kind === 'offer') return urgent ? 'var(--color-wheat)' : '#fff'
    if (kind === 'animalFeed') return 'var(--color-wheat)'
    if (kind === 'compost') return 'var(--color-clay)'
    return 'var(--color-sprout)'
  }
  if (kind === 'offer') return urgent ? 'var(--color-wheat-deep)' : 'var(--color-wave)'
  if (kind === 'animalFeed') return 'var(--color-wheat-deep)'
  if (kind === 'compost') return 'var(--color-earth)'
  return 'var(--color-leaf)'
}

export const stopIcon = (key: StopKey): LucideIcon =>
  key === 'open' ? Globe : key === 'animalFeed' || key === 'compost' || key === 'closed' ? TIER_ICON[key] : HandHeart

const LINK_BASE =
  'inline-flex items-center justify-center gap-2 rounded-xl font-semibold transition duration-150 active:scale-[0.97]'
const LINK_SIZE = { md: 'h-11 px-5 text-[15px]', lg: 'h-13 px-7 text-base' }
const LINK_VARIANT = {
  wheat: 'bg-wheat text-ink shadow-[0_6px_16px_rgb(237_185_60/0.35)] hover:brightness-105',
  onDark: 'border border-white/30 text-white hover:bg-white/10',
  light: 'bg-white text-forest hover:bg-dew',
  primary: 'bg-leaf text-white shadow-[0_6px_16px_rgb(47_125_77/0.3)] hover:bg-deep',
}

/** A link that looks like the kit's Button. `to` starting with # scrolls in-page. */
export function ButtonLink({
  to,
  variant = 'wheat',
  size = 'md',
  icon: Icon,
  trailingIcon: Trailing,
  className,
  children,
}: {
  to: string
  variant?: keyof typeof LINK_VARIANT
  size?: keyof typeof LINK_SIZE
  icon?: LucideIcon
  trailingIcon?: LucideIcon
  className?: string
  children: ReactNode
}) {
  const cls = clsx(LINK_BASE, LINK_SIZE[size], LINK_VARIANT[variant], className)
  const inner = (
    <>
      {Icon && <Icon className="size-4.5" />}
      {children}
      {Trailing && <Trailing className="size-4.5" />}
    </>
  )
  return to.startsWith('#') ? (
    <a href={to} className={cls}>
      {inner}
    </a>
  ) : (
    <Link to={to} className={cls}>
      {inner}
    </Link>
  )
}
