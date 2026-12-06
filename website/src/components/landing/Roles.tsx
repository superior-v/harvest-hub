import clsx from 'clsx'
import { Eye, PawPrint, Recycle, Zap, type LucideIcon } from 'lucide-react'
import type { ReactNode } from 'react'
import { Eyebrow, Reveal } from '../ui'

/**
 * Three roles in three colour families, set along the listing's own
 * timeline: the donor at posting, NGOs while it is safe for people,
 * farmers after. Each panel steps down as time moves right.
 */
interface Role {
  when: string
  name: string
  who: string
  does: string[]
  sees: string
  bg: string
  accent: string
  offset: string
  fragment: ReactNode
}

function Chip({ icon: Icon, children, className }: { icon: LucideIcon; children: ReactNode; className?: string }) {
  return (
    <span className={clsx('inline-flex items-center gap-1.5 rounded-full px-3 py-1.5 text-xs font-bold', className)}>
      <Icon className="size-3.5" />
      {children}
    </span>
  )
}

const ROLES: Role[] = [
  {
    when: 'At posting',
    name: 'Donors',
    who: 'Restaurants, caterers, hostels, households.',
    does: [
      'Post surplus with a photo, the quantity and how it has been stored.',
      'Hand it over when someone arrives. There is no need to chase anyone or repost.',
    ],
    sees: 'A safe-until time on every listing and one live line saying who holds the offer, who accepted, or which stage it has moved to.',
    bg: 'bg-forest',
    accent: 'text-sprout',
    offset: '',
    fragment: (
      <p className="tabular flex items-center gap-2 text-[13px] font-semibold text-white">
        <Zap className="size-4 shrink-0 text-wheat" />
        <span className="min-w-0 truncate">Offered to Guindy Food Bank · 1:12 left</span>
      </p>
    ),
  },
  {
    when: 'While it is safe for people',
    name: 'NGOs',
    who: 'Community kitchens, food banks, shelters.',
    does: [
      'Answer timed offers: accept the pickup, or pass so the next NGO gets it sooner.',
      'Request anything on the open board that is still inside its safe window.',
    ],
    sees: 'Only food that is still safe for people, with the distance, the travel time and the time left. Expired food never reaches this board.',
    bg: 'bg-ocean',
    accent: 'text-[#8fd0e6]',
    offset: 'lg:mt-14',
    fragment: (
      <p className="flex items-center gap-3 text-[13px] font-semibold text-white">
        <span className="tabular flex size-11 shrink-0 items-center justify-center rounded-full border-[3px] border-white/85 font-display text-xs font-bold">
          1:42
        </span>
        <span className="min-w-0">
          <span className="block text-[11px] font-bold tracking-[0.12em] text-wheat uppercase">Offered to you first</span>
          <span className="block truncate">Vegetable biryani, 40 portions</span>
        </span>
      </p>
    ),
  },
  {
    when: 'After the safe window',
    name: 'Farmers',
    who: 'Smallholders with livestock or a compost heap.',
    does: [
      'Collect food that people can no longer eat: first as animal feed, later as compost.',
      'Judge on arrival whether the feed suits their animals. The app labels it, the farmer decides.',
    ],
    sees: 'Listings marked Animal feed or Compost with the time left at that stage. Cooked food containing meat or seafood skips feed and goes straight to compost.',
    bg: 'bg-soil',
    accent: 'text-clay',
    offset: 'lg:mt-28',
    fragment: (
      <p className="flex flex-wrap gap-2">
        <Chip icon={PawPrint} className="bg-wheat text-ink">
          Animal feed · 5.2 h left
        </Chip>
        <Chip icon={Recycle} className="bg-white/15 text-white">
          Compost next
        </Chip>
      </p>
    ),
  },
]

export default function Roles() {
  return (
    <div>
      <div className="max-w-2xl">
        <Eyebrow className="text-leaf">Who uses it</Eyebrow>
        <h2 className="mt-3 text-3xl leading-[1.1] font-extrabold tracking-tight text-ink sm:text-4xl">
          Three kinds of people, each at a different point on the clock.
        </h2>
        <p className="mt-4 max-w-[60ch] leading-relaxed text-slate">
          Everyone looks at the same listing. What differs is when it reaches them, and that is decided by how long the
          food has left.
        </p>
      </div>

      {/* The listing's timeline, left to right */}
      <div className="mt-10 hidden items-center gap-3 lg:flex" aria-hidden="true">
        <span className="size-2.5 rounded-full bg-leaf" />
        <span className="h-px flex-1 bg-gradient-to-r from-leaf to-wave" />
        <span className="size-2.5 rounded-full bg-wave" />
        <span className="h-px flex-1 bg-gradient-to-r from-wave to-earth" />
        <span className="size-2.5 rounded-full bg-earth" />
        <span className="h-px w-16 bg-gradient-to-r from-earth to-transparent" />
      </div>

      <div className="mt-8 grid gap-5 lg:mt-5 lg:grid-cols-3 lg:items-start lg:gap-6">
        {ROLES.map((role, i) => (
          <Reveal key={role.name} delay={i * 0.08} className={role.offset}>
            <article className={clsx('furrows overflow-hidden rounded-3xl p-6 text-white sm:p-7', role.bg)}>
              <p className={clsx('text-[11px] font-bold tracking-[0.12em] uppercase', role.accent)}>{role.when}</p>
              <h3 className="mt-2 text-4xl font-extrabold tracking-tight">{role.name}</h3>
              <p className="mt-1 text-sm text-white/65">{role.who}</p>

              <ul className="mt-5 space-y-2.5 text-[15px] leading-relaxed text-white/90">
                {role.does.map((line) => (
                  <li key={line} className="flex gap-3">
                    <span className={clsx('mt-[0.6em] h-px w-3 shrink-0 bg-current', role.accent)} />
                    {line}
                  </li>
                ))}
              </ul>

              <div className="mt-6 rounded-2xl bg-black/20 p-4">
                <p className={clsx('flex items-center gap-1.5 text-[11px] font-bold tracking-[0.12em] uppercase', role.accent)}>
                  <Eye className="size-3.5" /> What they see
                </p>
                <div className="mt-3" aria-hidden="true">
                  {role.fragment}
                </div>
                <p className="mt-3 text-[13px] leading-relaxed text-white/75">{role.sees}</p>
              </div>
            </article>
          </Reveal>
        ))}
      </div>
    </div>
  )
}
