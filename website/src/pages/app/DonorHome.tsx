import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import { ClipboardList, HandHeart, PawPrint, Plus, Recycle, Users } from 'lucide-react'
import { useMemo, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { DonationSheet } from '../../components/DonationSheet'
import { categoryIcon, DispatchStatus, DonationImage, TIER_TONE, TierPill } from '../../components/rescue'
import { Button, Card, Chip, CountUp, EmptyState, Pill, Reveal, SectionTitle, Skeleton, type Tone } from '../../components/ui'
import { useDonations, useRequests, useSession } from '../../data/hooks'
import type { Donation } from '../../data/types'
import { useNow } from '../../lib/clock'
import { dispatchState } from '../../lib/dispatch'
import { ago } from '../../lib/format'
import { tierOf, type RescueTier } from '../../lib/rescue'

type Filter = 'active' | 'reserved' | 'all'

/** Where each of a donor's food listings ended up or is heading. */
function useOutcomes(mine: Donation[], now: number) {
  return useMemo(() => {
    const out = { people: 0, animalFeed: 0, compost: 0 }
    for (const d of mine) {
      if (d.status !== 'available') {
        out.people++ // reserved or completed: someone is collecting it
        continue
      }
      const tier = tierOf(d, now)
      if (tier === 'people' || tier === null) continue // still waiting
      if (tier === 'animalFeed') out.animalFeed++
      else if (tier === 'compost') out.compost++
    }
    return out
  }, [mine, now])
}

function DonationRow({ donation, pending, onOpen }: { donation: Donation; pending: number; onOpen: () => void }) {
  const now = useNow()
  const tier = tierOf(donation, now)
  const state = dispatchState(donation, now)
  return (
    <Card onClick={onOpen} className="flex h-full gap-3.5 p-3">
      <DonationImage donation={donation} className="size-20 shrink-0 rounded-xl" />
      <div className="min-w-0 flex-1">
        <div className="flex items-start justify-between gap-3">
          <h3 className="truncate font-display text-[17px] font-semibold">{donation.title}</h3>
          <span className="shrink-0 text-xs text-muted">{ago(donation.createdAt, now)}</span>
        </div>
        <div className="mt-1.5 flex flex-wrap items-center gap-1.5">
          <Pill tone="grey" icon={categoryIcon(donation.category)}>
            {donation.category}
          </Pill>
          {donation.status === 'reserved' ? (
            <Pill tone="ocean">Reserved</Pill>
          ) : donation.status === 'completed' ? (
            <Pill tone="green">Collected</Pill>
          ) : tier && tier !== 'people' ? (
            <TierPill tier={tier} />
          ) : (
            <Pill tone="green">Available</Pill>
          )}
          {pending > 0 && state.phase !== 'accepted' && (
            <Pill tone="amber" icon={ClipboardList}>
              {pending} waiting for your answer
            </Pill>
          )}
        </div>
        <DispatchStatus donation={donation} className="mt-2.5" />
      </div>
    </Card>
  )
}

export default function DonorHome() {
  const { user } = useSession()
  const donations = useDonations()
  const requests = useRequests()
  const now = useNow()
  const navigate = useNavigate()
  const [filter, setFilter] = useState<Filter>('all')
  const [openId, setOpenId] = useState<string | null>(null)

  const mine = useMemo(() => (donations ?? []).filter((d) => d.donorId === user?.uid), [donations, user?.uid])
  const outcomes = useOutcomes(mine, now)
  const pendingBy = useMemo(() => {
    const m = new Map<string, number>()
    for (const r of requests ?? []) if (r.status === 'pending') m.set(r.donationId, (m.get(r.donationId) ?? 0) + 1)
    return m
  }, [requests])
  const pendingTotal = [...pendingBy.values()].reduce((a, b) => a + b, 0)

  if (!user) return null

  const active = mine.filter((d) => d.status === 'available' && tierOf(d, now) !== 'closed')
  const reserved = mine.filter((d) => d.status !== 'available')
  const shown = filter === 'active' ? active : filter === 'reserved' ? reserved : mine
  const open = mine.find((d) => d.id === openId) ?? null
  const hour = new Date(now).getHours()
  const greeting = hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening'

  const outcomeTiles: { tier: Exclude<RescueTier, 'closed'>; icon: typeof Users; label: string; value: number }[] = [
    { tier: 'people', icon: Users, label: 'Going to people', value: outcomes.people },
    { tier: 'animalFeed', icon: PawPrint, label: 'Now animal feed', value: outcomes.animalFeed },
    { tier: 'compost', icon: Recycle, label: 'Now compost', value: outcomes.compost },
  ]
  const TILE_TEXT: Record<Tone, string> = {
    green: 'text-sprout',
    wheat: 'text-wheat',
    earth: 'text-clay',
    ocean: '',
    red: '',
    amber: '',
    grey: '',
  }

  return (
    <>
      <div className="furrows bg-gradient-to-br from-forest to-deep text-white">
        <div className="mx-auto max-w-6xl px-4 pt-8 pb-8 sm:px-6">
          <div className="flex flex-wrap items-end justify-between gap-5">
            <Reveal immediate>
              <p className="text-[11px] font-bold tracking-[0.12em] text-white/65 uppercase">{greeting}</p>
              <h1 className="mt-1 text-3xl font-bold tracking-tight sm:text-4xl">{user.name}</h1>
            </Reveal>
            <Reveal immediate delay={0.06}>
              <Link to="/app/post">
                <Button variant="wheat" size="lg" icon={Plus}>
                  Post a donation
                </Button>
              </Link>
            </Reveal>
          </div>

          {/* Summary: one headline number, then where the food went */}
          <Reveal immediate delay={0.12} className="mt-7 grid gap-3 sm:grid-cols-[1.1fr_2fr]">
            <div className="rounded-2xl bg-white/10 p-5 ring-1 ring-white/12">
              <p className="text-[11px] font-bold tracking-[0.12em] text-white/65 uppercase">Donations posted</p>
              <p className="mt-1 font-display text-6xl leading-none font-extrabold tracking-tighter">
                <CountUp value={mine.length} />
              </p>
              <p className="mt-2 text-sm text-white/70">
                {active.length} active now
                {pendingTotal > 0 && (
                  <>
                    {' · '}
                    <Link to="/app/requests" className="font-semibold text-wheat underline-offset-2 hover:underline">
                      {pendingTotal} request{pendingTotal === 1 ? '' : 's'} to answer
                    </Link>
                  </>
                )}
              </p>
            </div>
            <div className="grid grid-cols-3 divide-x divide-white/12 rounded-2xl bg-white/10 ring-1 ring-white/12">
              {outcomeTiles.map(({ tier, icon: Icon, label, value }) => (
                <div key={tier} className="p-4 sm:p-5">
                  <Icon className={clsx('size-5', TILE_TEXT[TIER_TONE[tier]])} />
                  <p className="mt-3 font-display text-3xl leading-none font-bold tracking-tight">
                    <CountUp value={value} />
                  </p>
                  <p className="mt-1.5 text-xs leading-snug text-white/70">{label}</p>
                </div>
              ))}
            </div>
          </Reveal>
        </div>
      </div>

      <main className="mx-auto max-w-6xl px-4 pt-7 pb-20 sm:px-6">
        <SectionTitle
          title="Your donations"
          subtitle="Each one shows who holds the offer and how long is left."
          action={
            <div className="hidden gap-2 sm:flex">
              <Chip selected={filter === 'active'} onClick={() => setFilter('active')} count={active.length}>
                Active
              </Chip>
              <Chip selected={filter === 'reserved'} onClick={() => setFilter('reserved')} count={reserved.length}>
                Reserved
              </Chip>
              <Chip selected={filter === 'all'} onClick={() => setFilter('all')} count={mine.length}>
                All
              </Chip>
            </div>
          }
        />
        <div className="mt-3 flex gap-2 sm:hidden">
          <Chip selected={filter === 'active'} onClick={() => setFilter('active')} count={active.length}>
            Active
          </Chip>
          <Chip selected={filter === 'reserved'} onClick={() => setFilter('reserved')} count={reserved.length}>
            Reserved
          </Chip>
          <Chip selected={filter === 'all'} onClick={() => setFilter('all')} count={mine.length}>
            All
          </Chip>
        </div>

        <div className="mt-4">
          {donations === null ? (
            <div className="grid gap-3 lg:grid-cols-2">
              {Array.from({ length: 4 }, (_, i) => (
                <div key={i} className="flex gap-3.5 rounded-2xl border border-line bg-white p-3">
                  <Skeleton className="size-20 !rounded-xl" />
                  <div className="flex-1 space-y-2.5 py-1">
                    <Skeleton className="h-4 w-2/3" />
                    <Skeleton className="h-6 w-28 !rounded-full" />
                    <Skeleton className="h-3 w-1/2" />
                  </div>
                </div>
              ))}
            </div>
          ) : shown.length === 0 ? (
            <EmptyState
              icon={HandHeart}
              title={mine.length === 0 ? 'Nothing posted yet' : 'Nothing in this view'}
              message={
                mine.length === 0
                  ? 'Post surplus food or goods and nearby NGOs are offered it straight away.'
                  : 'Try another filter to see the rest of your donations.'
              }
              action={
                mine.length === 0 ? (
                  <Button icon={Plus} onClick={() => navigate('/app/post')}>
                    Post a donation
                  </Button>
                ) : undefined
              }
            />
          ) : (
            <motion.ul layout className="grid gap-3 lg:grid-cols-2">
              <AnimatePresence mode="popLayout" initial={false}>
                {shown.map((d, i) => (
                  <motion.li
                    key={d.id}
                    layout
                    initial={{ opacity: 0, y: 12 }}
                    animate={{ opacity: 1, y: 0 }}
                    exit={{ opacity: 0, scale: 0.97 }}
                    transition={{ duration: 0.3, delay: Math.min(i, 8) * 0.03, ease: [0.25, 1, 0.5, 1] }}
                  >
                    <DonationRow donation={d} pending={pendingBy.get(d.id) ?? 0} onOpen={() => setOpenId(d.id)} />
                  </motion.li>
                ))}
              </AnimatePresence>
            </motion.ul>
          )}
        </div>
      </main>

      <DonationSheet donation={open} onClose={() => setOpenId(null)} viewerIsDonor />
    </>
  )
}
