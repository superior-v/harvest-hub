import clsx from 'clsx'
import { animate, motion, useInView, useReducedMotion } from 'motion/react'
import { Loader2, type LucideIcon } from 'lucide-react'
import { useEffect, useRef, useState, type ButtonHTMLAttributes, type ReactNode } from 'react'
import { initials } from '../lib/format'

/**
 * HarvestHub web UI kit. Pages build from these so buttons, cards, pills and
 * motion behave the same everywhere.
 *
 *   Button · Card · Pill · IconBadge · Avatar · Chip · SectionTitle
 *   Reveal (scroll/entrance) · CountUp · Skeleton · EmptyState · Field
 */

// ── Button ───────────────────────────────────────────────────────────────────

type Variant = 'primary' | 'wheat' | 'outline' | 'ghost' | 'danger' | 'onDark'

const VARIANT: Record<Variant, string> = {
  primary: 'bg-leaf text-white shadow-[0_6px_16px_rgb(47_125_77/0.3)] hover:bg-deep',
  wheat: 'bg-wheat text-ink shadow-[0_6px_16px_rgb(237_185_60/0.35)] hover:brightness-105',
  outline: 'border border-line bg-white text-ink hover:border-slate/40 hover:bg-mist',
  ghost: 'text-slate hover:bg-mist hover:text-ink',
  danger: 'bg-bad text-white hover:brightness-95',
  onDark: 'border border-white/30 text-white hover:bg-white/10',
}

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: Variant
  size?: 'sm' | 'md' | 'lg'
  icon?: LucideIcon
  trailingIcon?: LucideIcon
  loading?: boolean
  block?: boolean
}

export function Button({
  variant = 'primary',
  size = 'md',
  icon: Icon,
  trailingIcon: Trailing,
  loading,
  block,
  className,
  children,
  disabled,
  ...rest
}: ButtonProps) {
  return (
    <button
      {...rest}
      disabled={disabled || loading}
      className={clsx(
        'inline-flex items-center justify-center gap-2 rounded-xl font-semibold transition duration-150',
        'active:scale-[0.97] disabled:opacity-50 disabled:active:scale-100',
        size === 'sm' && 'h-9 px-3.5 text-sm',
        size === 'md' && 'h-11 px-5 text-[15px]',
        size === 'lg' && 'h-13 px-7 text-base',
        block && 'w-full',
        VARIANT[variant],
        className,
      )}
    >
      {loading ? <Loader2 className="size-4.5 animate-spin" /> : Icon && <Icon className="size-4.5" />}
      {children}
      {Trailing && !loading && <Trailing className="size-4.5" />}
    </button>
  )
}

// ── Surfaces ─────────────────────────────────────────────────────────────────

export function Card({
  children,
  className,
  onClick,
}: {
  children: ReactNode
  className?: string
  onClick?: () => void
}) {
  const interactive = Boolean(onClick)
  return (
    <div
      onClick={onClick}
      onKeyDown={interactive ? (e) => (e.key === 'Enter' || e.key === ' ') && onClick?.() : undefined}
      role={interactive ? 'button' : undefined}
      tabIndex={interactive ? 0 : undefined}
      className={clsx(
        'rounded-2xl border border-line bg-white shadow-card',
        interactive &&
          'cursor-pointer transition duration-200 hover:-translate-y-0.5 hover:shadow-lift active:translate-y-0 active:scale-[0.99]',
        className,
      )}
    >
      {children}
    </div>
  )
}

// ── Small pieces ─────────────────────────────────────────────────────────────

export type Tone = 'green' | 'wheat' | 'ocean' | 'earth' | 'red' | 'amber' | 'grey'

const TONE: Record<Tone, { soft: string; solid: string }> = {
  green: { soft: 'bg-leaf/12 text-leaf', solid: 'bg-leaf text-white' },
  wheat: { soft: 'bg-wheat-pale text-wheat-deep', solid: 'bg-wheat text-ink' },
  ocean: { soft: 'bg-foam text-wave', solid: 'bg-wave text-white' },
  earth: { soft: 'bg-clay-pale text-earth', solid: 'bg-earth text-white' },
  red: { soft: 'bg-bad-pale text-bad', solid: 'bg-bad text-white' },
  amber: { soft: 'bg-warn-pale text-warn', solid: 'bg-warn text-white' },
  grey: { soft: 'bg-mist text-slate', solid: 'bg-slate text-white' },
}

/** State label. Always carries words, never colour alone. */
export function Pill({
  tone = 'grey',
  icon: Icon,
  solid,
  children,
  className,
}: {
  tone?: Tone
  icon?: LucideIcon
  solid?: boolean
  children: ReactNode
  className?: string
}) {
  return (
    <span
      className={clsx(
        'inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-xs leading-none font-bold whitespace-nowrap',
        solid ? TONE[tone].solid : TONE[tone].soft,
        className,
      )}
    >
      {Icon && <Icon className="size-3.5" />}
      {children}
    </span>
  )
}

export function IconBadge({
  icon: Icon,
  tone = 'green',
  size = 'md',
  className,
}: {
  icon: LucideIcon
  tone?: Tone
  size?: 'sm' | 'md' | 'lg'
  className?: string
}) {
  return (
    <span
      className={clsx(
        'inline-flex shrink-0 items-center justify-center',
        size === 'sm' && 'size-8 rounded-lg',
        size === 'md' && 'size-10 rounded-xl',
        size === 'lg' && 'size-14 rounded-2xl',
        TONE[tone].soft,
        className,
      )}
    >
      <Icon className={size === 'lg' ? 'size-7' : size === 'md' ? 'size-5' : 'size-4'} />
    </span>
  )
}

export function Avatar({ name, className }: { name: string; className?: string }) {
  return (
    <span
      className={clsx(
        'inline-flex size-10 shrink-0 items-center justify-center rounded-full font-display text-sm font-bold',
        className ?? 'bg-leaf text-white',
      )}
    >
      {initials(name)}
    </span>
  )
}

/** Selectable filter chip. */
export function Chip({
  selected,
  onClick,
  icon: Icon,
  children,
  count,
  activeClass = 'bg-leaf border-leaf text-white',
}: {
  selected: boolean
  onClick: () => void
  icon?: LucideIcon
  children: ReactNode
  count?: number
  activeClass?: string
}) {
  return (
    <button
      type="button"
      aria-pressed={selected}
      onClick={onClick}
      className={clsx(
        'inline-flex h-10 shrink-0 items-center gap-1.5 rounded-full border px-3.5 text-sm font-semibold transition duration-150 active:scale-95',
        selected ? activeClass : 'border-line bg-white text-ink hover:border-slate/40',
      )}
    >
      {Icon && <Icon className="size-4" />}
      {children}
      {count !== undefined && (
        <span className={clsx('rounded-md px-1.5 text-xs', selected ? 'bg-white/20' : 'bg-mist text-slate')}>
          {count}
        </span>
      )}
    </button>
  )
}

export function SectionTitle({
  title,
  subtitle,
  action,
}: {
  title: string
  subtitle?: string
  action?: ReactNode
}) {
  return (
    <div className="flex items-end justify-between gap-4">
      <div className="min-w-0">
        <h2 className="text-lg font-bold tracking-tight text-ink">{title}</h2>
        {subtitle && <p className="mt-0.5 text-sm text-slate">{subtitle}</p>}
      </div>
      {action}
    </div>
  )
}

/** Uppercase eyebrow label. */
export function Eyebrow({ children, className }: { children: ReactNode; className?: string }) {
  return (
    <p className={clsx('text-[11px] font-bold tracking-[0.12em] uppercase', className ?? 'text-muted')}>{children}</p>
  )
}

// ── Motion ───────────────────────────────────────────────────────────────────

/**
 * Fades and lifts its children in. By default it plays when scrolled into
 * view; pass `immediate` for content that is on screen at load.
 */
export function Reveal({
  children,
  delay = 0,
  y = 18,
  immediate,
  className,
}: {
  children: ReactNode
  delay?: number
  y?: number
  immediate?: boolean
  className?: string
}) {
  const reduce = useReducedMotion()
  if (reduce) return <div className={className}>{children}</div>
  const target = { opacity: 1, y: 0 }
  return (
    <motion.div
      className={className}
      initial={{ opacity: 0, y }}
      {...(immediate ? { animate: target } : { whileInView: target, viewport: { once: true, margin: '-60px' } })}
      transition={{ duration: 0.5, delay, ease: [0.25, 1, 0.5, 1] }}
    >
      {children}
    </motion.div>
  )
}

/** A number that counts up to its value when it first scrolls into view. */
export function CountUp({
  value,
  decimals = 0,
  prefix = '',
  suffix = '',
  className,
}: {
  value: number
  decimals?: number
  prefix?: string
  suffix?: string
  className?: string
}) {
  const ref = useRef<HTMLSpanElement>(null)
  const inView = useInView(ref, { once: true })
  const reduce = useReducedMotion()
  const [shown, setShown] = useState(reduce ? value : 0)

  useEffect(() => {
    if (!inView || reduce) {
      if (reduce) setShown(value)
      return
    }
    const controls = animate(0, value, { duration: 1, ease: [0.25, 1, 0.5, 1], onUpdate: setShown })
    return () => controls.stop()
  }, [inView, value, reduce])

  return (
    <span ref={ref} className={clsx('tabular', className)}>
      {prefix}
      {shown.toFixed(decimals)}
      {suffix}
    </span>
  )
}

// ── States ───────────────────────────────────────────────────────────────────

export function Skeleton({ className }: { className?: string }) {
  return <div className={clsx('skeleton', className)} />
}

export function EmptyState({
  icon: Icon,
  title,
  message,
  action,
  tone = 'green',
}: {
  icon: LucideIcon
  title: string
  message: string
  action?: ReactNode
  tone?: Tone
}) {
  return (
    <div className="flex flex-col items-center px-6 py-14 text-center">
      <span className={clsx('flex size-20 animate-float items-center justify-center rounded-full', TONE[tone].soft)}>
        <Icon className="size-9" />
      </span>
      <h3 className="mt-6 text-xl font-bold tracking-tight">{title}</h3>
      <p className="mt-1.5 max-w-sm text-sm leading-relaxed text-slate">{message}</p>
      {action && <div className="mt-6">{action}</div>}
    </div>
  )
}

// ── Forms ────────────────────────────────────────────────────────────────────

export const inputClass =
  'h-12 w-full rounded-xl border border-line bg-white px-4 text-[15px] text-ink placeholder:text-faint transition focus:border-leaf focus:ring-2 focus:ring-leaf/20 focus:outline-none'

export function Field({
  label,
  hint,
  error,
  htmlFor,
  children,
}: {
  label: string
  hint?: string
  error?: string | null
  htmlFor?: string
  children: ReactNode
}) {
  return (
    <div>
      <label htmlFor={htmlFor} className="mb-1.5 block text-sm font-semibold text-ink">
        {label}
      </label>
      {children}
      {error ? (
        <p className="mt-1.5 text-xs font-medium text-bad">{error}</p>
      ) : (
        hint && <p className="mt-1.5 text-xs text-muted">{hint}</p>
      )}
    </div>
  )
}
