import type { Role } from '../data/types'

/** "1:42" for a countdown. */
export function clock(ms: number): string {
  const total = Math.max(0, Math.ceil(ms / 1000))
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`
}

/** "40 min", "3.5 h", "2 days" for a length of time. */
export function duration(ms: number): string {
  const mins = Math.max(0, Math.round(ms / 60_000))
  if (mins < 90) return `${mins} min`
  const hours = mins / 60
  if (hours < 48) return `${hours < 10 ? hours.toFixed(1).replace(/\.0$/, '') : Math.round(hours)} h`
  return `${Math.round(hours / 24)} days`
}

/** "in 40 min" / "now" for a future moment. */
export function until(target: number, now: number): string {
  return target <= now ? 'now' : `in ${duration(target - now)}`
}

/** "5 min ago", "3 h ago", "2 days ago". */
export function ago(then: number, now: number): string {
  const d = now - then
  if (d < 60_000) return 'just now'
  return `${duration(d)} ago`
}

export function km(value: number): string {
  return value < 1 ? `${Math.round(value * 1000)} m` : `${value.toFixed(1)} km`
}

export const ROLE_LABEL: Record<Role, string> = {
  donor: 'Donor',
  recipient: 'NGO',
  farmer: 'Farmer',
}

/** Tailwind classes for each role's colour family. */
export const ROLE_THEME: Record<Role, { hero: string; solid: string; soft: string; text: string; ring: string }> = {
  donor: {
    hero: 'from-forest to-deep',
    solid: 'bg-leaf',
    soft: 'bg-dew',
    text: 'text-leaf',
    ring: 'ring-leaf',
  },
  recipient: {
    hero: 'from-ocean to-wave',
    solid: 'bg-wave',
    soft: 'bg-foam',
    text: 'text-wave',
    ring: 'ring-wave',
  },
  farmer: {
    hero: 'from-soil to-earth',
    solid: 'bg-earth',
    soft: 'bg-clay-pale',
    text: 'text-earth',
    ring: 'ring-earth',
  },
}

export function initials(name: string): string {
  const parts = name.trim().split(/\s+/).filter(Boolean)
  if (parts.length === 0) return '?'
  return (parts[0][0] + (parts.length > 1 ? parts[parts.length - 1][0] : '')).toUpperCase()
}
