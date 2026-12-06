import { Camera, Check, Hourglass, ShieldCheck, Zap } from 'lucide-react'
import { useMemo, type ReactNode } from 'react'
import type { Donation } from '../../data/types'
import { planRescue } from '../../lib/rescue'
import { RescuePath } from '../rescue'
import { Eyebrow, Pill, Reveal } from '../ui'
import { Ring } from './bits'
import { HOUR, SAMPLE } from './simModel'

/**
 * The real sequence, each step with a small piece of the app's own UI.
 * Fragments are illustrations (aria-hidden); the text beside them carries
 * the meaning.
 */

function FormRow({ label, value, filled }: { label: string; value: string; filled?: boolean }) {
  return (
    <div className="flex items-center justify-between gap-3 py-2.5">
      <span className="text-xs font-semibold text-muted">{label}</span>
      <span className="flex min-w-0 items-center gap-2 text-sm font-semibold text-ink">
        <span className="truncate">{value}</span>
        {filled && <Check className="size-4 shrink-0 text-leaf" />}
      </span>
    </div>
  )
}

function PostFragment() {
  return (
    <div className="rounded-2xl border border-line bg-white p-4 shadow-card">
      <div className="flex items-center gap-3 border-b border-line pb-3">
        <span className="flex size-14 shrink-0 items-center justify-center rounded-xl bg-dew text-leaf">
          <Camera className="size-6" strokeWidth={1.75} />
        </span>
        <div className="min-w-0">
          <p className="text-sm font-semibold text-ink">Photo added</p>
          <p className="text-xs text-muted">Checked on this device</p>
        </div>
      </div>
      <div className="divide-y divide-line">
        <FormRow label="Item" value="Vegetable biryani" />
        <FormRow label="Category" value="Cooked Meals" />
        <FormRow label="Quantity" value="40 portions" />
        <FormRow label="Storage" value="Kept hot (> 60°C)" />
      </div>
    </div>
  )
}

function SafeWindowFragment() {
  // Hot-held food is allowed 4 hours from cooking; 2 h 24 min have gone.
  return (
    <div className="rounded-2xl border border-line bg-white p-4 shadow-card">
      <div className="flex items-center justify-between gap-3">
        <Eyebrow>Safe for people</Eyebrow>
        <Pill tone="amber" icon={Hourglass}>
          Critical
        </Pill>
      </div>
      <p className="tabular mt-1 font-display text-4xl font-extrabold tracking-tight text-ink">1 h 36 min</p>
      <div className="mt-3 flex h-2.5 overflow-hidden rounded-full bg-mist">
        <div className="w-[60%] bg-line" />
        <div className="w-[40%] rounded-r-full bg-leaf" />
      </div>
      <div className="mt-1.5 flex justify-between text-[11px] font-medium text-muted">
        <span>Cooked 2 h 24 min ago</span>
        <span>4 h limit</span>
      </div>
      <p className="mt-3 flex gap-2 text-[13px] leading-relaxed text-slate">
        <ShieldCheck className="mt-0.5 size-4 shrink-0 text-leaf" />
        Hot-held above 60°C: safe for up to 4 hours from cooking.
      </p>
    </div>
  )
}

function OfferFragment() {
  return (
    <div className="furrows rounded-3xl bg-gradient-to-br from-ocean to-wave p-4 text-white shadow-[0_14px_34px_rgb(26_107_138/0.28)]">
      <div className="flex items-center gap-3.5">
        <Ring fraction={0.85} color="#fff" track="rgb(255 255 255 / 0.18)" stroke={8} label="" className="size-16">
          <span className="tabular font-display text-[15px] font-bold">1:42</span>
        </Ring>
        <div className="min-w-0">
          <p className="flex items-center gap-1 text-[11px] font-bold tracking-[0.12em] text-wheat uppercase">
            <Zap className="size-3.5" /> Offered to you first
          </p>
          <p className="mt-0.5 font-display text-lg leading-tight font-bold tracking-tight">{SAMPLE.title}</p>
          <p className="mt-0.5 text-xs text-white/75">40 portions, 1.4 km, about 9 min away</p>
        </div>
      </div>
      <div className="mt-3.5 flex gap-2">
        <span className="flex h-10 flex-1 items-center justify-center rounded-xl border border-white/30 text-sm font-semibold">
          Pass
        </span>
        <span className="flex h-10 flex-[2] items-center justify-center gap-1.5 rounded-xl bg-wheat text-sm font-semibold text-ink">
          <Check className="size-4" /> Accept pickup
        </span>
      </div>
    </div>
  )
}

function HandOverFragment() {
  return (
    <div className="rounded-2xl border border-line bg-white p-4 shadow-card">
      <Eyebrow>What the donor sees</Eyebrow>
      <div className="mt-3 space-y-2.5 text-[13px]">
        <p className="flex items-center gap-2 text-muted">
          <Hourglass className="size-4 shrink-0" />
          <span className="min-w-0 flex-1 truncate">Marina Community Kitchen</span>
          <span className="shrink-0 font-semibold">No answer</span>
        </p>
        <p className="flex items-center gap-2 font-semibold text-ink">
          <Zap className="size-4 shrink-0 text-wheat-deep" />
          <span className="tabular min-w-0 flex-1 truncate">Offered to Guindy Food Bank · 1:12 left</span>
          <span className="flex shrink-0 items-center gap-1">
            <span className="size-1.5 rounded-full bg-slate/40" />
            <span className="h-1.5 w-5 rounded-full bg-wheat" />
            <span className="size-1.5 rounded-full bg-line" />
          </span>
        </p>
        <p className="flex items-center gap-2 text-muted">
          <span className="size-4 shrink-0" />
          <span className="min-w-0 flex-1 truncate">Adyar Night Shelter, then everyone nearby</span>
          <span className="shrink-0 font-semibold">Next</span>
        </p>
      </div>
    </div>
  )
}

function CascadeFragment() {
  // The app's own component, on a listing whose safe window ended an hour ago.
  const donation = useMemo<Donation>(() => {
    const now = Date.now()
    return {
      ...SAMPLE,
      dispatch: undefined,
      rescue: planRescue({ category: SAMPLE.category, safeUntil: now - HOUR, dietaryTags: SAMPLE.dietaryTags, now: now - 2.6 * HOUR })!,
    }
  }, [])
  return <RescuePath donation={donation} className="border border-line" />
}

const STEPS: { title: string; body: string; fragment: ReactNode }[] = [
  {
    title: 'Post it with a photo',
    body: 'Say what it is, how much there is and how it has been kept. A photo lets the app suggest the item and category, and you can correct anything it gets wrong.',
    fragment: <PostFragment />,
  },
  {
    title: 'The app estimates the safe window',
    body: 'A small model makes a first estimate from the category, storage and time since cooking. Fixed food-safety rules then override it wherever they are stricter, and the result is the deadline everything else runs on.',
    fragment: <SafeWindowFragment />,
  },
  {
    title: 'One NGO gets a timed offer',
    body: 'For food with under 12 safe hours, NGOs are ranked by distance, whether they can arrive in time, how well the quantity fits them and how often they accept. The top match alone sees the food, with two to five minutes to answer.',
    fragment: <OfferFragment />,
  },
  {
    title: 'No answer, and it hands over',
    body: 'When the timer runs out or the NGO passes, the offer moves to the next in the queue. After three it opens to every NGO nearby. The donor watches one status line and does nothing.',
    fragment: <HandOverFragment />,
  },
  {
    title: 'Past the deadline, it changes audience',
    body: 'Once the food is no longer safe for people, NGOs stop seeing it and farmers start: first as animal feed, then as compost. Same listing, no reposting.',
    fragment: <CascadeFragment />,
  },
]

export default function HowItWorks() {
  return (
    <div className="grid gap-10 lg:grid-cols-12 lg:gap-12">
      <div className="lg:col-span-4">
        <div className="lg:sticky lg:top-28">
          <Eyebrow className="text-leaf">How it works</Eyebrow>
          <h2 className="mt-3 text-3xl leading-[1.1] font-extrabold tracking-tight text-ink sm:text-4xl">
            Five steps, and the donor only does the first.
          </h2>
          <p className="mt-4 max-w-[46ch] leading-relaxed text-slate">
            A listing board waits for someone to notice. HarvestHub puts each donation on a timetable the moment it is
            posted and keeps moving it until someone takes it.
          </p>
        </div>
      </div>

      <ol className="lg:col-span-8">
        {STEPS.map((step, i) => (
          <li key={step.title} className="relative flex gap-4 pb-10 last:pb-0 sm:gap-6">
            {i < STEPS.length - 1 && <span className="absolute top-11 bottom-0 left-[19px] w-px bg-line" aria-hidden="true" />}
            <span className="tabular relative flex size-10 shrink-0 items-center justify-center rounded-full bg-forest font-display text-base font-bold text-white">
              {i + 1}
            </span>
            <Reveal className="grid min-w-0 flex-1 gap-4 md:grid-cols-2 md:gap-8">
              <div className="pt-1">
                <h3 className="text-xl leading-snug font-bold tracking-tight text-ink">{step.title}</h3>
                <p className="mt-2 max-w-[52ch] text-[15px] leading-relaxed text-slate">{step.body}</p>
              </div>
              <div aria-hidden="true" className="min-w-0">
                {step.fragment}
              </div>
            </Reveal>
          </li>
        ))}
      </ol>
    </div>
  )
}
