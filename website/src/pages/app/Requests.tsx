import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import { Check, ClipboardList, MapPin, PackageCheck, X, Zap } from 'lucide-react'
import { useState } from 'react'
import { categoryIcon } from '../../components/rescue'
import { useToast } from '../../components/Toast'
import { Avatar, Button, Card, Chip, EmptyState, IconBadge, Pill, Reveal, Skeleton, type Tone } from '../../components/ui'
import { useRequests, useSession } from '../../data/hooks'
import type { PickupRequest, RequestStatus } from '../../data/types'
import { useNow } from '../../lib/clock'
import { ago, ROLE_THEME } from '../../lib/format'

const STATUS: Record<RequestStatus, { label: string; tone: Tone }> = {
  pending: { label: 'Waiting for the donor', tone: 'amber' },
  approved: { label: 'Approved for pickup', tone: 'green' },
  completed: { label: 'Collected', tone: 'green' },
  rejected: { label: 'Declined', tone: 'red' },
  cancelled: { label: 'Cancelled', tone: 'grey' },
}

/** requested → approved → collected, drawn from the request's status. */
function Lifecycle({ status }: { status: RequestStatus }) {
  if (status === 'rejected' || status === 'cancelled') return null
  const step = status === 'pending' ? 0 : status === 'approved' ? 1 : 2
  const labels = ['Requested', 'Approved', 'Collected']
  return (
    <div className="mt-3.5" aria-label={`Step ${step + 1} of 3: ${labels[step]}`}>
      <div className="flex gap-1.5">
        {labels.map((l, i) => (
          <div key={l} className="h-1.5 flex-1 overflow-hidden rounded-full bg-line">
            <motion.div
              className="h-full rounded-full bg-leaf"
              initial={{ width: 0 }}
              animate={{ width: i <= step ? '100%' : '0%' }}
              transition={{ duration: 0.5, delay: i * 0.12, ease: [0.25, 1, 0.5, 1] }}
            />
          </div>
        ))}
      </div>
      <div className="mt-1.5 flex justify-between text-[11px] font-medium text-muted">
        {labels.map((l, i) => (
          <span key={l} className={clsx(i === step && 'font-bold text-ink')}>
            {l}
          </span>
        ))}
      </div>
    </div>
  )
}

function RequestCard({ request, asDonor }: { request: PickupRequest; asDonor: boolean }) {
  const { store } = useSession()
  const now = useNow()
  const toast = useToast()
  const [busy, setBusy] = useState<RequestStatus | null>(null)
  const status = STATUS[request.status]
  const other = asDonor ? request.recipientName : request.donorName

  async function set(next: RequestStatus, done: string) {
    if (!store || busy) return
    setBusy(next)
    try {
      await store.setRequestStatus(request.id, next)
      toast.success(done)
    } catch {
      toast.error('Could not update the request. Try again.')
    } finally {
      setBusy(null)
    }
  }

  return (
    <Card className="p-4">
      <div className="flex items-start gap-3">
        <IconBadge icon={categoryIcon(request.donationCategory)} tone="grey" />
        <div className="min-w-0 flex-1">
          <div className="flex items-start justify-between gap-3">
            <h3 className="truncate font-display text-[17px] font-semibold">{request.donationTitle}</h3>
            <span className="shrink-0 text-xs text-muted">{ago(request.createdAt, now)}</span>
          </div>
          <div className="mt-1.5 flex flex-wrap items-center gap-1.5">
            <Pill tone={status.tone}>{status.label}</Pill>
            {request.viaDispatch && (
              <Pill tone="wheat" icon={Zap}>
                Priority dispatch
              </Pill>
            )}
          </div>
        </div>
      </div>

      <div className="mt-3.5 space-y-2 text-sm text-slate">
        <p className="flex items-center gap-2.5">
          <Avatar name={other || '?'} className="!size-7 bg-mist text-[11px] text-slate" />
          <span className="min-w-0 truncate">
            {asDonor ? 'Requested by ' : 'From '}
            <span className="font-semibold text-ink">{other || 'Unknown'}</span>
          </span>
        </p>
        <p className="flex items-center gap-2.5">
          <span className="flex size-7 shrink-0 items-center justify-center">
            <MapPin className="size-4 text-faint" />
          </span>
          <span className="min-w-0 truncate">{request.pickupAddress || 'Pickup address not given'}</span>
        </p>
        {request.message && !request.viaDispatch && (
          <p className="rounded-xl bg-mist px-3 py-2 text-[13px] leading-relaxed">“{request.message}”</p>
        )}
      </div>

      <Lifecycle status={request.status} />

      {/* Actions depend on who is looking and where the request stands. */}
      {asDonor && request.status === 'pending' && (
        <div className="mt-4 flex gap-2.5 border-t border-line pt-4">
          <Button
            variant="outline"
            icon={X}
            className="flex-1 !text-bad"
            loading={busy === 'rejected'}
            disabled={busy !== null}
            onClick={() => set('rejected', 'Request declined.')}
          >
            Decline
          </Button>
          <Button
            icon={Check}
            className="flex-[2]"
            loading={busy === 'approved'}
            disabled={busy !== null}
            onClick={() => set('approved', 'Approved. The donation is reserved for them.')}
          >
            Approve
          </Button>
        </div>
      )}
      {asDonor && request.status === 'approved' && (
        <div className="mt-4 border-t border-line pt-4">
          <Button
            block
            variant="outline"
            icon={PackageCheck}
            loading={busy === 'completed'}
            onClick={() => set('completed', 'Marked as collected.')}
          >
            Mark as collected
          </Button>
        </div>
      )}
      {!asDonor && (request.status === 'pending' || request.status === 'approved') && (
        <div className="mt-4 border-t border-line pt-4">
          <Button
            block
            variant="ghost"
            className="!text-bad hover:!bg-bad-pale"
            loading={busy === 'cancelled'}
            onClick={() => set('cancelled', 'Request cancelled.')}
          >
            Cancel {request.status === 'approved' ? 'pickup' : 'request'}
          </Button>
        </div>
      )}
    </Card>
  )
}

export default function Requests() {
  const { user } = useSession()
  const requests = useRequests()
  const [tab, setTab] = useState<'active' | 'history'>('active')
  if (!user) return null

  const asDonor = user.role === 'donor'
  const theme = ROLE_THEME[user.role]
  const isActive = (r: PickupRequest) => r.status === 'pending' || r.status === 'approved'
  const active = (requests ?? []).filter(isActive)
  const history = (requests ?? []).filter((r) => !isActive(r))
  const shown = tab === 'active' ? active : history

  return (
    <>
      <div className={clsx('furrows bg-gradient-to-br text-white', theme.hero)}>
        <div className="mx-auto max-w-6xl px-4 pt-8 pb-7 sm:px-6">
          <Reveal immediate>
            <h1 className="text-3xl font-bold tracking-tight sm:text-4xl">{asDonor ? 'Incoming requests' : 'My pickups'}</h1>
            <p className="mt-1.5 max-w-xl text-[15px] text-white/75">
              {asDonor
                ? 'Approve a request to reserve the donation for that organisation.'
                : 'Offers you accepted and requests you sent, with where each one stands.'}
            </p>
          </Reveal>
        </div>
      </div>

      <main className="mx-auto max-w-6xl px-4 pt-6 pb-20 sm:px-6">
        <div className="flex gap-2">
          <Chip
            selected={tab === 'active'}
            onClick={() => setTab('active')}
            count={active.length}
            activeClass={clsx(theme.solid, 'border-transparent text-white')}
          >
            Active
          </Chip>
          <Chip
            selected={tab === 'history'}
            onClick={() => setTab('history')}
            count={history.length}
            activeClass={clsx(theme.solid, 'border-transparent text-white')}
          >
            History
          </Chip>
        </div>

        <div className="mt-5">
          {requests === null ? (
            <div className="grid gap-4 md:grid-cols-2">
              {Array.from({ length: 4 }, (_, i) => (
                <div key={i} className="space-y-3 rounded-2xl border border-line bg-white p-4">
                  <Skeleton className="h-5 w-2/3" />
                  <Skeleton className="h-6 w-36 !rounded-full" />
                  <Skeleton className="h-3 w-1/2" />
                  <Skeleton className="h-2 w-full" />
                </div>
              ))}
            </div>
          ) : shown.length === 0 ? (
            <EmptyState
              icon={ClipboardList}
              tone={asDonor ? 'green' : user.role === 'farmer' ? 'earth' : 'ocean'}
              title={tab === 'active' ? 'Nothing in progress' : 'No history yet'}
              message={
                tab === 'history'
                  ? 'Collected, declined and cancelled requests are kept here.'
                  : asDonor
                    ? 'Requests for your donations will appear here.'
                    : 'Accept an offer or request something from the board and it will appear here.'
              }
            />
          ) : (
            <motion.ul layout className="grid gap-4 md:grid-cols-2">
              <AnimatePresence mode="popLayout" initial={false}>
                {shown.map((r, i) => (
                  <motion.li
                    key={r.id}
                    layout
                    initial={{ opacity: 0, y: 12 }}
                    animate={{ opacity: 1, y: 0 }}
                    exit={{ opacity: 0, scale: 0.97 }}
                    transition={{ duration: 0.3, delay: Math.min(i, 8) * 0.03, ease: [0.25, 1, 0.5, 1] }}
                  >
                    <RequestCard request={r} asDonor={asDonor} />
                  </motion.li>
                ))}
              </AnimatePresence>
            </motion.ul>
          )}
        </div>
      </main>
    </>
  )
}
