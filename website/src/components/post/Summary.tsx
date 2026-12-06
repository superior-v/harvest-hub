import { Globe, MapPin, Recycle, ShieldCheck, Tractor, Zap, type LucideIcon } from 'lucide-react'
import { categoryIcon } from '../rescue'
import { Card, Eyebrow, Pill } from '../ui'
import type { ShelfEstimate } from './SafeWindow'
import { hoursParts, minutesLabel, timeLabel, URGENCY, type Route } from './shared'

export interface SummaryData {
  photoUrl?: string
  title: string
  category: string
  quantity: string
  address: string
  tags: string[]
  food: boolean
  spoiled: boolean
  estimate: ShelfEstimate | null
  route: Route
  missing: string[]
}

export function routeText(route: Route): { icon: LucideIcon; head: string; detail: string } {
  switch (route.kind) {
    case 'dispatch':
      return {
        icon: Zap,
        head: `First: ${route.first}`,
        detail:
          `${minutesLabel(route.windowSec)} to answer` +
          (route.others.length ? `, then ${route.others.join(', then ')}` : '') +
          ', then the open board.',
      }
    case 'compost':
      return { icon: Recycle, head: 'Farmers, for compost', detail: 'Not offered to people or as animal feed.' }
    case 'farmers':
      return { icon: Tractor, head: 'Farmers', detail: 'Shown on the board that farmers see.' }
    case 'board':
      return { icon: Globe, head: 'The open board', detail: route.reason }
    default:
      return { icon: Globe, head: 'Working it out', detail: 'Ranking nearby NGOs.' }
  }
}

function safeLine(d: SummaryData): string {
  if (!d.food) return 'No time limit'
  if (d.spoiled) return 'Not for people'
  if (!d.estimate) return 'Estimating'
  const { value, unit } = hoursParts(d.estimate.life.hoursRemaining)
  return `${value} ${unit}`
}

/** Desktop: the sticky card beside the form. */
export function SummaryCard({ data }: { data: SummaryData }) {
  const Icon = categoryIcon(data.category)
  const route = routeText(data.route)
  const life = data.estimate?.life

  return (
    <Card className="p-5" >
      <Eyebrow>What recipients will see</Eyebrow>
      <div className="mt-3 flex gap-3.5">
        {data.photoUrl ? (
          <img src={data.photoUrl} alt="" className="size-16 shrink-0 rounded-xl object-cover" />
        ) : (
          <span className="flex size-16 shrink-0 items-center justify-center rounded-xl bg-dew text-leaf">
            <Icon className="size-7 opacity-70" strokeWidth={1.5} />
          </span>
        )}
        <div className="min-w-0">
          <p className={`line-clamp-2 font-display text-[17px] leading-snug font-bold tracking-tight ${data.title ? 'text-ink' : 'text-faint'}`}>
            {data.title || 'Untitled donation'}
          </p>
          <p className="mt-0.5 truncate text-sm text-slate">
            {data.category}
            {data.quantity && ` · ${data.quantity}`}
          </p>
          <p className="mt-0.5 flex items-center gap-1 truncate text-sm text-muted">
            <MapPin className="size-3.5 shrink-0" />
            <span className="truncate">{data.address || 'No address yet'}</span>
          </p>
        </div>
      </div>
      {data.tags.length > 0 && (
        <div className="mt-3 flex flex-wrap gap-1.5">
          {data.tags.map((t) => (
            <Pill key={t} tone={t.startsWith('Contains') ? 'amber' : 'grey'}>
              {t}
            </Pill>
          ))}
        </div>
      )}

      <div className="mt-5 border-t border-line pt-4">
        <Eyebrow>Safe for people</Eyebrow>
        <div className="mt-1.5 flex flex-wrap items-center gap-x-3 gap-y-1.5">
          <p className="tabular font-display text-3xl leading-none font-extrabold tracking-tight text-ink" data-testid="summary-safe">
            {safeLine(data)}
          </p>
          {data.food && !data.spoiled && life && <Pill tone={URGENCY[life.urgency].tone}>{URGENCY[life.urgency].label}</Pill>}
        </div>
        <p className="tabular mt-1.5 flex items-center gap-1.5 text-sm text-slate">
          {data.food && !data.spoiled && life && data.estimate ? (
            <>
              <ShieldCheck className="size-4 shrink-0 text-leaf" />
              Until {timeLabel(life.safeUntil, data.estimate.at)}, then on to farmers
            </>
          ) : data.food && data.spoiled ? (
            'Spoilage was detected in the photo.'
          ) : data.food ? (
            'Working out the safe time.'
          ) : (
            'Goods are not on a safety clock.'
          )}
        </p>
      </div>

      <div className="mt-4 border-t border-line pt-4">
        <Eyebrow>Offered to</Eyebrow>
        <p className="mt-1.5 flex items-center gap-2 text-[15px] font-semibold text-ink" data-testid="summary-route">
          <route.icon className="size-4.5 shrink-0 text-wheat-deep" />
          <span className="min-w-0">{route.head}</span>
        </p>
        <p className="mt-1 text-sm leading-relaxed text-slate">{route.detail}</p>
      </div>

      {data.missing.length > 0 && (
        <p className="mt-4 border-t border-line pt-4 text-sm text-muted">
          Still needed: <span className="font-medium text-slate">{data.missing.join(', ')}</span>
        </p>
      )}
    </Card>
  )
}

/** Mobile: one line that sits above the submit button. */
export function SummaryBar({ data }: { data: SummaryData }) {
  const route = routeText(data.route)
  return (
    <div className="flex items-center gap-2 text-[13px] leading-tight">
      <span className="tabular flex shrink-0 items-center gap-1.5 font-display text-[15px] font-bold text-ink">
        <ShieldCheck className="size-4 text-leaf" />
        {safeLine(data)}
      </span>
      <span className="h-4 w-px shrink-0 bg-line" />
      <span className="flex min-w-0 items-center gap-1.5 font-semibold text-slate">
        <route.icon className="size-4 shrink-0 text-wheat-deep" />
        <span className="truncate">{route.head}</span>
      </span>
    </div>
  )
}
