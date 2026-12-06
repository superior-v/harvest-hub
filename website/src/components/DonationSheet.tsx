import { AnimatePresence, motion } from 'motion/react'
import { Box, CalendarClock, MapPin, Send, ShieldAlert, Star, Tag, User as UserIcon, X } from 'lucide-react'
import { useEffect, useState, type ReactNode } from 'react'
import type { Donation } from '../data/types'
import { useNow } from '../lib/clock'
import { ago } from '../lib/format'
import { isFood, tierOf } from '../lib/rescue'
import { categoryIcon, DispatchStatus, DonationImage, RescuePath, TierPill } from './rescue'
import { Button, Eyebrow, IconBadge, Pill } from './ui'

function Row({ icon, label, value }: { icon: typeof Box; label: string; value: ReactNode }) {
  return (
    <div className="flex items-center gap-3 py-2.5">
      <IconBadge icon={icon} tone="grey" size="sm" />
      <div className="min-w-0">
        <p className="text-xs text-muted">{label}</p>
        <p className="text-sm font-semibold break-words">{value}</p>
      </div>
    </div>
  )
}

/**
 * Detail view for one donation: a drawer from the right on desktop, a sheet
 * from the bottom on phones. Pass `onRequest` to show the request footer;
 * leave it out for a donor looking at their own listing.
 */
export function DonationSheet({
  donation,
  onClose,
  onRequest,
  requestLabel = 'Request pickup',
  viewerIsDonor,
}: {
  donation: Donation | null
  onClose: () => void
  onRequest?: (donation: Donation, message: string) => Promise<void>
  requestLabel?: string
  viewerIsDonor?: boolean
}) {
  const now = useNow()
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  // Which edge the panel slides in from: the right on desktop, the bottom
  // on phones.
  const wide = typeof window !== 'undefined' && window.matchMedia('(min-width: 640px)').matches
  const off = wide ? { x: '100%', y: 0 } : { x: 0, y: '100%' }

  useEffect(() => {
    if (!donation) return
    setMessage('')
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && onClose()
    document.addEventListener('keydown', esc)
    document.body.style.overflow = 'hidden'
    return () => {
      document.removeEventListener('keydown', esc)
      document.body.style.overflow = ''
    }
  }, [donation, onClose])

  return (
    <AnimatePresence>
      {donation && (
        <div className="fixed inset-0 z-50 flex items-end justify-end sm:items-stretch" role="dialog" aria-modal="true" aria-label={donation.title}>
          <motion.div
            className="absolute inset-0 bg-ink/45"
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            onClick={onClose}
          />
          <motion.div
            className="relative flex max-h-[92dvh] w-full flex-col overflow-hidden rounded-t-3xl bg-white shadow-lift sm:max-h-none sm:max-w-md sm:rounded-none sm:rounded-l-3xl"
            initial={off}
            animate={{ y: 0, x: 0 }}
            exit={off}
            transition={{ type: 'spring', stiffness: 380, damping: 38 }}
          >
            <button
              type="button"
              onClick={onClose}
              aria-label="Close"
              className="absolute top-3 right-3 z-10 flex size-10 items-center justify-center rounded-full bg-white/90 text-ink shadow-card backdrop-blur transition hover:bg-white"
            >
              <X className="size-5" />
            </button>

            <div className="flex-1 overflow-y-auto">
              <DonationImage donation={donation} className="h-52 w-full" tint="bg-mist text-slate" />
              <div className="space-y-5 p-5">
                <div>
                  <div className="flex flex-wrap items-center gap-2">
                    <Pill tone="grey" icon={categoryIcon(donation.category)}>
                      {donation.category}
                    </Pill>
                    {(() => {
                      const tier = tierOf(donation, now)
                      return tier ? <TierPill tier={tier} /> : null
                    })()}
                    {donation.status !== 'available' && <Pill tone="ocean">Reserved</Pill>}
                  </div>
                  <h2 className="mt-2.5 text-2xl leading-tight font-bold tracking-tight">{donation.title}</h2>
                  <p className="mt-1 text-sm text-muted">Posted {ago(donation.createdAt, now)}</p>
                </div>

                {donation.description && <p className="text-[15px] leading-relaxed text-slate">{donation.description}</p>}

                {viewerIsDonor && <DispatchStatus donation={donation} className="rounded-xl bg-mist px-3.5 py-3" />}

                <RescuePath donation={donation} />

                {isFood(donation.category) && (donation.dietaryTags.length > 0 || donation.allergenTags.length > 0) && (
                  <div className="space-y-2.5">
                    {donation.dietaryTags.length > 0 && (
                      <div className="flex flex-wrap gap-1.5">
                        {donation.dietaryTags.map((t) => (
                          <Pill key={t} tone="green">
                            {t}
                          </Pill>
                        ))}
                      </div>
                    )}
                    {donation.allergenTags.length > 0 && (
                      <div className="flex flex-wrap gap-1.5">
                        {donation.allergenTags.map((t) => (
                          <Pill key={t} tone="amber" icon={ShieldAlert}>
                            {t}
                          </Pill>
                        ))}
                      </div>
                    )}
                  </div>
                )}

                <div>
                  <Eyebrow>Details</Eyebrow>
                  <div className="mt-1 divide-y divide-line">
                    <Row icon={Box} label="Quantity" value={donation.quantity || 'Not given'} />
                    <Row icon={Star} label="Condition" value={donation.condition || 'Not given'} />
                    <Row icon={MapPin} label="Pickup" value={donation.location || 'Not given'} />
                    <Row icon={UserIcon} label="Donor" value={donation.donorName || 'Donor'} />
                    {donation.cookedAt && <Row icon={CalendarClock} label="Prepared" value={ago(donation.cookedAt, now)} />}
                    <Row icon={Tag} label="Requests so far" value={donation.requestCount} />
                  </div>
                </div>
              </div>
            </div>

            {onRequest && donation.status === 'available' && (
              <div className="space-y-3 border-t border-line bg-white p-4">
                <label className="sr-only" htmlFor="request-message">
                  Message to the donor
                </label>
                <input
                  id="request-message"
                  value={message}
                  onChange={(e) => setMessage(e.target.value)}
                  placeholder="Add a note for the donor (optional)"
                  className="h-11 w-full rounded-xl border border-line bg-mist/60 px-3.5 text-sm placeholder:text-faint focus:border-wave focus:bg-white focus:ring-2 focus:ring-wave/20 focus:outline-none"
                />
                <Button
                  block
                  icon={Send}
                  loading={busy}
                  className="!bg-wave !shadow-[0_6px_16px_rgb(26_107_138/0.3)] hover:!bg-ocean"
                  onClick={async () => {
                    setBusy(true)
                    try {
                      await onRequest(donation, message.trim())
                    } finally {
                      setBusy(false)
                    }
                  }}
                >
                  {requestLabel}
                </Button>
              </div>
            )}
          </motion.div>
        </div>
      )}
    </AnimatePresence>
  )
}
