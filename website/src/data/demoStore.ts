import { now } from '../lib/clock'
import { dispatchState, isOfferedTo } from '../lib/dispatch'
import { DEMO_USERS, seedDonations, seedRequests } from './seed'
import type { OfferOutcome, Store } from './store'
import type { Donation, NewDonation, PickupRequest, RequestStatus, Role, User } from './types'

const KEY = 'harvesthub.demo.v1'
/** Sample data older than this is replaced so the demo never looks stale. */
const STALE_AFTER = 6 * 3_600_000

interface State {
  seededAt: number
  currentUid: string | null
  users: User[]
  donations: Donation[]
  requests: PickupRequest[]
  events: { donationId: string; recipientId: string; outcome: string; at: number }[]
}

function fresh(): State {
  const t = Date.now()
  return {
    seededAt: t,
    currentUid: null,
    users: DEMO_USERS.map((u) => ({ ...u })),
    donations: seedDonations(t),
    requests: seedRequests(t),
    events: [],
  }
}

function load(): State {
  try {
    const raw = localStorage.getItem(KEY)
    if (raw) {
      const s = JSON.parse(raw) as State
      if (Date.now() - s.seededAt < STALE_AFTER) return s
      // Keep whoever was signed in across a refresh of the sample data.
      return { ...fresh(), currentUid: s.currentUid }
    }
  } catch {
    // unreadable or blocked storage: start clean
  }
  return fresh()
}

const uid = () => `d-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 7)}`

/** Shrinks a photo to a small JPEG data URL so it fits in localStorage. */
async function toDataUrl(image: Blob): Promise<string> {
  const bmp = await createImageBitmap(image)
  const scale = Math.min(1, 560 / Math.max(bmp.width, bmp.height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.round(bmp.width * scale)
  canvas.height = Math.round(bmp.height * scale)
  canvas.getContext('2d')!.drawImage(bmp, 0, 0, canvas.width, canvas.height)
  bmp.close()
  return canvas.toDataURL('image/jpeg', 0.72)
}

export function createDemoStore(): Store {
  let state = load()
  const userSubs = new Set<(u: User | null) => void>()
  const donationSubs = new Set<(d: Donation[]) => void>()
  const requestSubs = new Set<(r: PickupRequest[]) => void>()

  const currentUser = () => state.users.find((u) => u.uid === state.currentUid) ?? null
  const sorted = () => [...state.donations].sort((a, b) => b.createdAt - a.createdAt)

  function notify() {
    const user = currentUser()
    userSubs.forEach((cb) => cb(user))
    donationSubs.forEach((cb) => cb(sorted()))
    requestSubs.forEach((cb) => cb([...state.requests].sort((a, b) => b.createdAt - a.createdAt)))
  }

  function commit() {
    try {
      localStorage.setItem(KEY, JSON.stringify(state))
    } catch {
      // storage full or blocked: keep working from memory
    }
    notify()
  }

  // Save the sample data as soon as it exists, so a second window opens on
  // the same donations and timers instead of seeding its own.
  try {
    if (!localStorage.getItem(KEY)) localStorage.setItem(KEY, JSON.stringify(state))
  } catch {
    // storage blocked: this window still works from memory
  }

  // Two windows side by side (donor in one, NGO in the other) stay in sync.
  window.addEventListener('storage', (e) => {
    if (e.key !== KEY || !e.newValue) return
    try {
      const incoming = JSON.parse(e.newValue) as State
      // Each window keeps its own signed-in persona.
      state = { ...incoming, currentUid: state.currentUid }
      notify()
    } catch {
      // ignore a half-written value
    }
  })

  function bumpReliability(recipientId: string, accepted: boolean, donationId: string, outcome: string) {
    const u = state.users.find((x) => x.uid === recipientId)
    if (u) {
      u.dispatchOffers = (u.dispatchOffers ?? 0) + 1
      if (accepted) u.dispatchAccepts = (u.dispatchAccepts ?? 0) + 1
    }
    state.events.push({ donationId, recipientId, outcome, at: now() })
  }

  return {
    mode: 'demo',

    subscribeUser(cb) {
      userSubs.add(cb)
      cb(currentUser())
      return () => userSubs.delete(cb)
    },
    async signIn(email) {
      const u = state.users.find((x) => x.email?.toLowerCase() === email.trim().toLowerCase())
      if (!u) throw new Error('No demo account uses that email. Pick one of the sample accounts instead.')
      state.currentUid = u.uid
      commit()
    },
    async signUp(name, email, _password, role: Role) {
      const u: User = { uid: uid(), name: name.trim() || 'New member', email: email.trim(), role }
      if (role === 'recipient') Object.assign(u, { lat: 13.02, lng: 80.21, capacity: 80 })
      state.users.push(u)
      state.currentUid = u.uid
      commit()
    },
    async signOut() {
      state.currentUid = null
      commit()
    },
    personas: () => state.users.filter((u) => DEMO_USERS.some((d) => d.uid === u.uid)),
    switchPersona(id) {
      state.currentUid = id
      commit()
    },
    resetDemo() {
      state = { ...fresh(), currentUid: state.currentUid }
      commit()
    },

    subscribeDonations(cb) {
      donationSubs.add(cb)
      cb(sorted())
      return () => donationSubs.delete(cb)
    },
    subscribeRequests(cb) {
      requestSubs.add(cb)
      cb([...state.requests].sort((a, b) => b.createdAt - a.createdAt))
      return () => requestSubs.delete(cb)
    },
    async listRecipients() {
      return state.users.filter((u) => u.role === 'recipient')
    },

    async createDonation(donation: NewDonation, images) {
      const imageUrls: string[] = []
      for (const img of images.slice(0, 3)) imageUrls.push(await toDataUrl(img))
      const id = uid()
      state.donations.push({
        ...donation,
        id,
        imageUrls,
        status: 'available',
        createdAt: now(),
        requestCount: 0,
      })
      commit()
      return id
    },

    async requestDonation(donation, user, message) {
      const dup = state.requests.some(
        (r) => r.donationId === donation.id && r.recipientId === user.uid && ['pending', 'approved'].includes(r.status),
      )
      if (dup) throw new Error('You have already requested this donation.')
      state.requests.push({
        id: uid(),
        donationId: donation.id,
        donationTitle: donation.title,
        donationCategory: donation.category,
        donorId: donation.donorId,
        donorName: donation.donorName,
        recipientId: user.uid,
        recipientName: user.name,
        pickupAddress: donation.location,
        message,
        status: 'pending',
        createdAt: now(),
      })
      const d = state.donations.find((x) => x.id === donation.id)
      if (d) d.requestCount++
      commit()
    },

    async setRequestStatus(requestId, status: RequestStatus) {
      const r = state.requests.find((x) => x.id === requestId)
      if (!r) return
      r.status = status
      const d = state.donations.find((x) => x.id === r.donationId)
      if (d) {
        if (status === 'approved') d.status = 'reserved'
        if (status === 'completed') d.status = 'completed'
        if ((status === 'cancelled' || status === 'rejected') && d.status === 'reserved') {
          const others = state.requests.some((x) => x.donationId === d.id && x.id !== r.id && x.status === 'approved')
          if (!others && !d.dispatch?.acceptedBy) d.status = 'available'
        }
      }
      commit()
    },

    async saveLocation(id, lat, lng) {
      const u = state.users.find((x) => x.uid === id)
      if (u) Object.assign(u, { lat, lng })
      commit()
    },

    async acceptOffer(donationId, user): Promise<OfferOutcome> {
      const d = state.donations.find((x) => x.id === donationId)
      if (!d?.dispatch) return 'gone'
      if (d.status !== 'available' || !isOfferedTo(dispatchState(d, now()), user.uid)) return 'gone'

      d.status = 'reserved'
      d.requestCount++
      d.dispatch.acceptedBy = user.uid
      d.dispatch.acceptedByName = user.name
      state.requests.push({
        id: uid(),
        donationId: d.id,
        donationTitle: d.title,
        donationCategory: d.category,
        donorId: d.donorId,
        donorName: d.donorName,
        recipientId: user.uid,
        recipientName: user.name,
        pickupAddress: d.location,
        message: 'Accepted via priority dispatch',
        status: 'approved',
        viaDispatch: true,
        createdAt: now(),
      })
      bumpReliability(user.uid, true, d.id, 'accepted')
      commit()
      return 'accepted'
    },

    async passOffer(donationId, id): Promise<OfferOutcome> {
      const d = state.donations.find((x) => x.id === donationId)
      if (!d?.dispatch) return 'gone'
      const s = dispatchState(d, now())
      if (!isOfferedTo(s, id)) return 'gone'
      d.dispatch.offerIndex = s.index + 1
      d.dispatch.offerStartedAt = now()
      d.dispatch.declinedBy.push(id)
      bumpReliability(id, false, d.id, 'passed')
      commit()
      return 'passed'
    },

    async recordTimedOut(donationId, id) {
      bumpReliability(id, false, donationId, 'timed_out')
      commit()
    },
  }
}
