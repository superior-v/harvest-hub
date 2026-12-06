import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import { Inbox, LayoutGrid, MapPin, Navigation, PawPrint, Recycle, Search, ShieldAlert, Timer, User as UserIcon } from 'lucide-react'
import { useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { DonationSheet } from '../../components/DonationSheet'
import { categoryIcon, DonationImage, OfferCard, TierPill } from '../../components/rescue'
import { useToast } from '../../components/Toast'
import { Card, Chip, EmptyState, Pill, Reveal, SectionTitle, Skeleton } from '../../components/ui'
import { useDonations, useSession } from '../../data/hooks'
import type { Donation } from '../../data/types'
import { useNow } from '../../lib/clock'
import { dispatchState, isOfferedTo, onOpenBoardFor } from '../../lib/dispatch'
import { duration, km, ROLE_THEME } from '../../lib/format'
import { haversineKm } from '../../lib/matching'
import { isFood, tierOf, visibleTo } from '../../lib/rescue'

const NGO_FILTERS = ['All', 'Food', 'Clothes', 'Books', 'Electronics', 'Furniture', 'Medicine', 'Other']
const FARMER_FILTERS = ['All', 'Animal Feed', 'Compost', 'Organic Waste', 'Manure', 'Seeds']

const FILTER_ICON: Record<string, typeof LayoutGrid> = {
  All: LayoutGrid,
  'Animal Feed': PawPrint,
  Compost: Recycle,
}

function matchesFilter(d: Donation, filter: string, now: number): boolean {
  if (filter === 'All') return true
  if (filter === 'Animal Feed') return tierOf(d, now) === 'animalFeed'
  if (filter === 'Compost') return tierOf(d, now) === 'compost'
  if (filter === 'Food') return isFood(d.category)
  return d.category === filter
}

function DonationCard({
  donation,
  distance,
  onOpen,
  tint,
}: {
  donation: Donation
  distance: number | null
  onOpen: () => void
  tint: string
}) {
  const now = useNow()
  const tier = tierOf(donation, now)
  const safeLeft = donation.rescue && tier === 'people' ? donation.rescue.safeUntil - now : null
  // Under two hours the clock is the most important thing on the card.
  const urgent = safeLeft !== null && safeLeft < 2 * 3_600_000

  return (
    <Card onClick={onOpen} className="flex h-full flex-col overflow-hidden">
      <div className="relative">
        <DonationImage donation={donation} className="h-32 w-full" tint={tint} />
        <span className="absolute top-2.5 left-2.5">
          <Pill tone="grey" icon={categoryIcon(donation.category)} className="!bg-white/92 !text-ink shadow-card backdrop-blur">
            {donation.category}
          </Pill>
        </span>
        {donation.allergenTags.length > 0 && (
          <span
            title={donation.allergenTags.join(', ')}
            className="absolute top-2.5 right-2.5 flex size-7 items-center justify-center rounded-full bg-white/92 text-warn shadow-card"
          >
            <ShieldAlert className="size-4" />
            <span className="sr-only">Allergens: {donation.allergenTags.join(', ')}</span>
          </span>
        )}
      </div>
      <div className="flex flex-1 flex-col p-3.5">
        <h3 className="line-clamp-2 font-display text-[17px] leading-snug font-semibold">{donation.title}</h3>
        <dl className="mt-2 space-y-1 text-[13px] text-slate">
          <div className="flex items-center gap-1.5">
            <UserIcon className="size-3.5 shrink-0 text-faint" />
            <dd className="truncate">{donation.donorName || 'Donor'}</dd>
          </div>
          <div className="flex items-center gap-1.5">
            {distance !== null ? <Navigation className="size-3.5 shrink-0 text-faint" /> : <MapPin className="size-3.5 shrink-0 text-faint" />}
            <dd className="truncate">{distance !== null ? `${km(distance)} away` : donation.location}</dd>
          </div>
        </dl>
        <div className="mt-auto flex flex-wrap items-center gap-1.5 pt-3">
          {tier && tier !== 'people' ? (
            <TierPill tier={tier} />
          ) : safeLeft !== null ? (
            <Pill tone={urgent ? 'red' : safeLeft < 12 * 3_600_000 ? 'amber' : 'green'} icon={Timer} className="tabular">
              Safe for {duration(safeLeft)}
            </Pill>
          ) : (
            <Pill tone="green">Available</Pill>
          )}
          {donation.quantity && <span className="truncate text-xs font-medium text-muted">{donation.quantity}</span>}
        </div>
      </div>
    </Card>
  )
}

export default function Board() {
  const { store, user } = useSession()
  const donations = useDonations()
  const now = useNow()
  const toast = useToast()
  const navigate = useNavigate()
  const [filter, setFilter] = useState('All')
  const [search, setSearch] = useState('')
  const [openId, setOpenId] = useState<string | null>(null)

  const isFarmer = user?.role === 'farmer'
  const theme = ROLE_THEME[user?.role ?? 'recipient']
  const filters = isFarmer ? FARMER_FILTERS : NGO_FILTERS

  // An offer that was on screen and ran out unanswered counts against the
  // NGO's reliability. One that was never shown does not.
  const seenOffers = useRef(new Map<string, number>())

  // The persona changed (demo "view as"): start from a clean view, and
  // forget the previous account's offers so they are not counted against
  // this one.
  useEffect(() => {
    setFilter('All')
    setOpenId(null)
    seenOffers.current.clear()
  }, [user?.uid])

  const { offers, board } = useMemo(() => {
    const list = donations ?? []
    const offers = isFarmer
      ? []
      : list.filter(
          (d) => d.status === 'available' && tierOf(d, now) === 'people' && isOfferedTo(dispatchState(d, now), user?.uid),
        )
    const offerIds = new Set(offers.map((d) => d.id))
    const q = search.trim().toLowerCase()
    const board = list.filter((d) => {
      if (d.status !== 'available' || offerIds.has(d.id)) return false
      if (!visibleTo(d, isFarmer, now)) return false
      // While one NGO holds an exclusive offer, nobody else can request it.
      if (!isFarmer && !onOpenBoardFor(d, user?.uid, now)) return false
      if (!matchesFilter(d, filter, now)) return false
      if (q && !`${d.title} ${d.description} ${d.category} ${d.location}`.toLowerCase().includes(q)) return false
      return true
    })
    return { offers, board }
  }, [donations, now, isFarmer, user?.uid, filter, search])

  useEffect(() => {
    if (!store || !user) return
    const current = new Set(offers.map((d) => d.id))
    for (const [id] of seenOffers.current) {
      if (current.has(id)) continue
      seenOffers.current.delete(id)
      const d = donations?.find((x) => x.id === id)
      // Still available and not ours any more means the timer ran out
      // (accepting reserves it; passing records its own outcome).
      if (d && d.status === 'available' && !d.dispatch?.declinedBy.includes(user.uid)) {
        void store.recordTimedOut(id, user.uid)
      }
    }
    offers.forEach((d) => seenOffers.current.set(d.id, now))
  }, [offers, donations, store, user, now])

  if (!store || !user) return null
  const open = donations?.find((d) => d.id === openId) ?? null
  const distanceTo = (d: Donation) =>
    user.lat !== undefined && user.lng !== undefined && d.latitude !== undefined && d.longitude !== undefined
      ? haversineKm(user.lat, user.lng, d.latitude, d.longitude)
      : null

  async function accept(d: Donation) {
    const outcome = await store!.acceptOffer(d.id, user!)
    if (outcome === 'accepted') toast.success('Pickup accepted. The donor has been told you are coming.')
    else if (outcome === 'gone') toast.info('That offer has already moved on.')
    else toast.error('Could not accept the offer. Check your connection and try again.')
    if (outcome === 'accepted') navigate('/app/requests')
  }

  async function pass(d: Donation) {
    const outcome = await store!.passOffer(d.id, user!.uid)
    if (outcome === 'failed') toast.error('Could not pass the offer. It will move on when the timer ends.')
    else toast.info('Passed to the next NGO.')
  }

  async function request(d: Donation, message: string) {
    try {
      await store!.requestDonation(d, user!, message)
      toast.success('Request sent. The donor will be notified.')
      setOpenId(null)
    } catch (e) {
      toast.error(e instanceof Error ? e.message : 'Could not send the request.')
    }
  }

  return (
    <>
      {/* Header band */}
      <div className={clsx('furrows bg-gradient-to-br text-white', theme.hero)}>
        <div className="mx-auto max-w-6xl px-4 pt-8 pb-7 sm:px-6">
          <Reveal immediate>
            <p className="text-[11px] font-bold tracking-[0.12em] text-white/65 uppercase">{user.name}</p>
            <h1 className="mt-1 text-3xl font-bold tracking-tight sm:text-4xl">
              {isFarmer ? 'Feed and compost near you' : 'What is available now'}
            </h1>
            <p className="mt-1.5 max-w-xl text-[15px] text-white/75">
              {isFarmer
                ? 'Food that is past its safe window for people moves here, first as animal feed and then for compost.'
                : 'Offers made to you first appear at the top with a timer. Everything else is open to request.'}
            </p>
          </Reveal>
          <Reveal immediate delay={0.08} className="mt-5">
            <label className="relative block max-w-md">
              <span className="sr-only">Search donations</span>
              <Search className="pointer-events-none absolute top-1/2 left-3.5 size-4.5 -translate-y-1/2 text-white/60" />
              <input
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                placeholder="Search by item or place"
                className="h-12 w-full rounded-xl border border-white/20 bg-white/12 pr-4 pl-11 text-[15px] text-white placeholder:text-white/55 focus:border-white/50 focus:bg-white/18 focus:outline-none"
              />
            </label>
          </Reveal>
        </div>
      </div>

      <main className="mx-auto max-w-6xl px-4 pt-6 pb-20 sm:px-6">
        {/* Timed offers */}
        <AnimatePresence initial={false}>
          {offers.length > 0 && (
            <motion.section
              key="offers"
              initial={{ opacity: 0, height: 0 }}
              animate={{ opacity: 1, height: 'auto' }}
              exit={{ opacity: 0, height: 0 }}
              className="overflow-hidden"
              aria-label="Rescue offers"
            >
              <SectionTitle
                title={offers.length === 1 ? 'Rescue offer' : 'Rescue offers'}
                subtitle="Yours first. Answer before the timer runs out."
              />
              <div className="mt-3 grid gap-4 pb-8 lg:grid-cols-2">
                <AnimatePresence mode="popLayout">
                  {offers.map((d) => (
                    <OfferCard
                      key={`${d.id}-${dispatchState(d, now).index}`}
                      donation={d}
                      state={dispatchState(d, now)}
                      onAccept={() => accept(d)}
                      onPass={() => pass(d)}
                      onDetails={() => setOpenId(d.id)}
                    />
                  ))}
                </AnimatePresence>
              </div>
            </motion.section>
          )}
        </AnimatePresence>

        {/* Filters */}
        <div className="-mx-4 flex gap-2 overflow-x-auto px-4 pb-1 sm:mx-0 sm:flex-wrap sm:px-0" role="group" aria-label="Filter by type">
          {filters.map((f) => (
            <Chip
              key={f}
              selected={filter === f}
              onClick={() => setFilter(f)}
              icon={FILTER_ICON[f] ?? categoryIcon(f)}
              activeClass={clsx(theme.solid, 'border-transparent text-white')}
            >
              {f}
            </Chip>
          ))}
        </div>

        {/* Board */}
        <div className="mt-5">
          {donations === null ? (
            <div className="grid grid-cols-2 gap-3 sm:gap-4 md:grid-cols-3 lg:grid-cols-4">
              {Array.from({ length: 8 }, (_, i) => (
                <div key={i} className="overflow-hidden rounded-2xl border border-line bg-white">
                  <Skeleton className="h-32 w-full !rounded-none" />
                  <div className="space-y-2.5 p-3.5">
                    <Skeleton className="h-4 w-3/4" />
                    <Skeleton className="h-3 w-1/2" />
                    <Skeleton className="h-6 w-24 !rounded-full" />
                  </div>
                </div>
              ))}
            </div>
          ) : board.length === 0 ? (
            <EmptyState
              icon={Inbox}
              tone={isFarmer ? 'earth' : 'ocean'}
              title={offers.length > 0 ? 'Nothing else on the board' : 'Nothing here right now'}
              message={
                search || filter !== 'All'
                  ? 'No listings match that filter. Try "All" or clear the search.'
                  : isFarmer
                    ? 'Food appears here once it is past its safe window for people.'
                    : 'New donations appear here as soon as they are posted.'
              }
            />
          ) : (
            <motion.ul layout className="grid grid-cols-2 gap-3 sm:gap-4 md:grid-cols-3 lg:grid-cols-4">
              <AnimatePresence mode="popLayout" initial={false}>
                {board.map((d, i) => (
                  <motion.li
                    key={d.id}
                    layout
                    initial={{ opacity: 0, y: 14 }}
                    animate={{ opacity: 1, y: 0 }}
                    exit={{ opacity: 0, scale: 0.96 }}
                    transition={{ duration: 0.3, delay: Math.min(i, 8) * 0.03, ease: [0.25, 1, 0.5, 1] }}
                  >
                    <DonationCard donation={d} distance={distanceTo(d)} onOpen={() => setOpenId(d.id)} tint={clsx(theme.soft, theme.text)} />
                  </motion.li>
                ))}
              </AnimatePresence>
            </motion.ul>
          )}
        </div>
      </main>

      <DonationSheet
        donation={open}
        onClose={() => setOpenId(null)}
        onRequest={open && isOfferedTo(dispatchState(open, now), user.uid) ? undefined : request}
        requestLabel={isFarmer ? 'Request collection' : 'Request pickup'}
      />
    </>
  )
}
