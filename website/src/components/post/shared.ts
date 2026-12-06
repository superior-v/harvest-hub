import type { Classification } from '../../lib/ml/classifier'
import type { Freshness } from '../../lib/ml/freshness'
import type { Tone } from '../ui'
import type { Urgency } from '../../lib/shelfLife'

/** Types and small helpers shared by the pieces of the Post a donation page. */

export const HOUR = 3_600_000

export interface Photo {
  id: string
  file: File
  url: string
}

export type Analysis =
  | { status: 'idle' }
  | { status: 'analysing' }
  | { status: 'error' }
  | {
      status: 'done'
      classification: Classification | null
      freshness: Freshness | null
      /** What the confident result changed on the form. */
      filledCategory: string | null
      filledTitle: string | null
    }

export type Prepared = { kind: 'preset'; hoursAgo: number } | { kind: 'time'; value: string }

/** When the food was cooked, as epoch ms, given the donor's choice. */
export function resolvePreparedAt(p: Prepared, t: number): number {
  if (p.kind === 'preset') return t - p.hoursAgo * HOUR
  const [h, m] = p.value.split(':').map(Number)
  if (!Number.isFinite(h) || !Number.isFinite(m)) return t
  const d = new Date(t)
  d.setHours(h, m, 0, 0)
  // A time later than now can only mean yesterday.
  return d.getTime() > t ? d.getTime() - 24 * HOUR : d.getTime()
}

/** Where a new listing goes first. */
export type Route =
  | { kind: 'dispatch'; first: string; others: string[]; windowSec: number }
  | { kind: 'board'; reason: string }
  | { kind: 'compost' }
  | { kind: 'farmers' }
  | { kind: 'pending' }

export type Outcome = { title: string; route: Exclude<Route, { kind: 'pending' }> }

export const URGENCY: Record<Urgency, { label: string; tone: Tone }> = {
  critical: { label: 'Critical', tone: 'red' },
  urgent: { label: 'Urgent', tone: 'amber' },
  moderate: { label: 'Moderate', tone: 'wheat' },
  stable: { label: 'Stable', tone: 'green' },
  indefinite: { label: 'No time limit', tone: 'grey' },
}

/** "42" + "min", "1.7" + "hours", "5" + "days": a safe window as a big number. */
export function hoursParts(hours: number): { value: string; unit: string } {
  if (hours < 1) return { value: String(Math.max(0, Math.round(hours * 60))), unit: 'min' }
  if (hours < 10) return { value: hours.toFixed(1).replace(/\.0$/, ''), unit: hours === 1 ? 'hour' : 'hours' }
  if (hours < 48) return { value: String(Math.round(hours)), unit: 'hours' }
  return { value: String(Math.round(hours / 24)), unit: 'days' }
}

const TIME = new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit' })
const DAY = new Intl.DateTimeFormat(undefined, { weekday: 'short' })

/** "4:12 pm", or "Wed 4:12 pm" when the moment is not today. */
export function timeLabel(ts: number, now: number): string {
  const sameDay = new Date(ts).toDateString() === new Date(now).toDateString()
  const time = TIME.format(ts).toLowerCase()
  return sameDay ? time : `${DAY.format(ts)} ${time}`
}

export const minutesLabel = (sec: number) => {
  const m = Math.round(sec / 60)
  return `${m} minute${m === 1 ? '' : 's'}`
}
