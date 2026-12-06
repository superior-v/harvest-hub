import { initializeApp } from 'firebase/app'
import {
  createUserWithEmailAndPassword,
  getAuth,
  onAuthStateChanged,
  signInWithEmailAndPassword,
  signOut as fbSignOut,
  updateProfile,
} from 'firebase/auth'
import {
  addDoc,
  arrayUnion,
  collection,
  doc,
  getDoc,
  getDocs,
  getFirestore,
  increment,
  limit,
  onSnapshot,
  orderBy,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  where,
  type DocumentData,
} from 'firebase/firestore'
import { getDownloadURL, getStorage, ref, uploadBytes } from 'firebase/storage'
import { dispatchState, isOfferedTo, remainingMs } from '../lib/dispatch'
import type { OfferOutcome, Store } from './store'
import type {
  DispatchFields,
  Donation,
  NewDonation,
  PickupRequest,
  RequestStatus,
  RescueFields,
  Role,
  User,
} from './types'

/**
 * Firestore backend. Reads and writes the same collections and field names
 * as the Flutter app (donations, requests, users, dispatch_events), so a
 * donation posted on the phone appears here and the other way round.
 */
const ms = (v: unknown): number | undefined =>
  v instanceof Timestamp ? v.toMillis() : typeof v === 'number' ? v : undefined
const ts = (v: number) => Timestamp.fromMillis(v)

function rescueFrom(raw: DocumentData | undefined): RescueFields | undefined {
  const safe = ms(raw?.safeUntil)
  const compost = ms(raw?.compostUntil)
  if (safe === undefined || compost === undefined) return undefined
  return { safeUntil: safe, feedUntil: ms(raw?.feedUntil) ?? null, compostUntil: compost }
}

function dispatchFrom(raw: DocumentData | undefined): DispatchFields | undefined {
  if (!raw || !Array.isArray(raw.queue) || raw.queue.length === 0) return undefined
  const started = ms(raw.offerStartedAt)
  if (started === undefined) return undefined
  return {
    queue: raw.queue,
    queueIds: raw.queueIds ?? raw.queue.map((c: { recipientId: string }) => c.recipientId),
    windowSec: raw.windowSec ?? 300,
    offerIndex: raw.offerIndex ?? 0,
    offerStartedAt: started,
    declinedBy: raw.declinedBy ?? [],
    acceptedBy: raw.acceptedBy ?? null,
    acceptedByName: raw.acceptedByName ?? null,
  }
}

function donationFrom(id: string, d: DocumentData): Donation {
  return {
    id,
    donorId: d.donorId ?? '',
    donorName: d.donorName ?? '',
    donorPhone: d.donorPhone,
    title: d.title ?? 'Untitled',
    description: d.description ?? '',
    category: d.category ?? 'Other',
    condition: d.condition ?? '',
    quantity: d.quantity ?? '',
    location: d.location ?? '',
    latitude: d.latitude ?? undefined,
    longitude: d.longitude ?? undefined,
    imageUrls: d.imageUrls ?? [],
    status: d.status ?? 'available',
    createdAt: ms(d.createdAt) ?? Date.now(),
    cookedAt: ms(d.cookedAt),
    dietaryTags: d.dietaryTags ?? [],
    allergenTags: d.allergenTags ?? [],
    requestCount: d.requestCount ?? 0,
    // Donations posted before the cascade existed carry only an expiry date;
    // the UI treats those as outside the cascade.
    rescue: rescueFrom(d.rescue),
    dispatch: dispatchFrom(d.dispatch),
  }
}

function requestFrom(id: string, r: DocumentData): PickupRequest {
  return {
    id,
    donationId: r.donationId ?? '',
    donationTitle: r.donationTitle ?? '',
    donationCategory: r.donationCategory ?? 'Other',
    donorId: r.donorId ?? '',
    donorName: r.donorName ?? '',
    recipientId: r.recipientId ?? '',
    recipientName: r.recipientName ?? '',
    pickupAddress: r.pickupAddress ?? '',
    message: r.message ?? '',
    status: r.status === 'accepted' ? 'approved' : (r.status ?? 'pending'),
    viaDispatch: r.viaDispatch ?? false,
    createdAt: ms(r.createdAt) ?? Date.now(),
  }
}

function userFrom(uid: string, u: DocumentData | undefined, fallbackName = 'Member'): User {
  return {
    uid,
    name: u?.name ?? fallbackName,
    email: u?.email,
    role: (u?.role as Role) ?? 'recipient',
    lat: u?.latitude ?? undefined,
    lng: u?.longitude ?? undefined,
    capacity: u?.capacity ?? undefined,
    organizationType: u?.organizationType,
    dispatchOffers: u?.dispatchOffers ?? 0,
    dispatchAccepts: u?.dispatchAccepts ?? 0,
  }
}

export function createFirebaseStore(): Store {
  const env = import.meta.env
  const app = initializeApp({
    apiKey: env.VITE_FIREBASE_API_KEY,
    authDomain: env.VITE_FIREBASE_AUTH_DOMAIN ?? `${env.VITE_FIREBASE_PROJECT_ID}.firebaseapp.com`,
    projectId: env.VITE_FIREBASE_PROJECT_ID,
    storageBucket: env.VITE_FIREBASE_STORAGE_BUCKET,
    appId: env.VITE_FIREBASE_APP_ID,
  })
  const auth = getAuth(app)
  const db = getFirestore(app)
  const storage = getStorage(app)
  const donations = collection(db, 'donations')
  const requests = collection(db, 'requests')
  const users = collection(db, 'users')

  let current: User | null = null

  async function logEvent(donationId: string, recipientId: string, outcome: string, extra: DocumentData = {}) {
    // Best-effort: neither write may break the action the user took.
    try {
      await addDoc(collection(db, 'dispatch_events'), {
        donationId,
        recipientId,
        outcome,
        ...extra,
        createdAt: serverTimestamp(),
      })
    } catch (e) {
      console.warn('dispatch event not logged', e)
    }
    try {
      await setDoc(
        doc(users, recipientId),
        { dispatchOffers: increment(1), ...(outcome === 'accepted' ? { dispatchAccepts: increment(1) } : {}) },
        { merge: true },
      )
    } catch (e) {
      console.warn('reliability not updated', e)
    }
  }

  return {
    mode: 'firebase',

    subscribeUser(cb) {
      return onAuthStateChanged(auth, async (fbUser) => {
        if (!fbUser) {
          current = null
          cb(null)
          return
        }
        let data: DocumentData | undefined
        try {
          data = (await getDoc(doc(users, fbUser.uid))).data()
        } catch {
          // profile unreadable: fall back to what Auth knows
        }
        current = userFrom(fbUser.uid, { email: fbUser.email, ...data }, fbUser.displayName ?? 'Member')
        cb(current)
      })
    },
    async signIn(email, password) {
      await signInWithEmailAndPassword(auth, email.trim(), password)
    },
    async signUp(name, email, password, role) {
      const cred = await createUserWithEmailAndPassword(auth, email.trim(), password)
      await updateProfile(cred.user, { displayName: name.trim() })
      await setDoc(
        doc(users, cred.user.uid),
        {
          uid: cred.user.uid,
          email: email.trim(),
          name: name.trim(),
          role,
          createdAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
          totalDonations: 0,
          totalRequests: 0,
          impactPoints: 0,
          isActive: true,
        },
        { merge: true },
      )
    },
    async signOut() {
      await fbSignOut(auth)
    },
    personas: () => [],
    switchPersona() {},
    resetDemo() {},

    subscribeDonations(cb) {
      return onSnapshot(query(donations, orderBy('createdAt', 'desc'), limit(150)), (snap) =>
        cb(snap.docs.map((d) => donationFrom(d.id, d.data({ serverTimestamps: 'estimate' })))),
      )
    },
    subscribeRequests(cb) {
      // A user's requests are the ones they made or the ones made to them.
      const uid = current?.uid
      if (!uid) {
        cb([])
        return () => {}
      }
      const field = current?.role === 'donor' ? 'donorId' : 'recipientId'
      return onSnapshot(query(requests, where(field, '==', uid)), (snap) =>
        cb(
          snap.docs
            .map((d) => requestFrom(d.id, d.data({ serverTimestamps: 'estimate' })))
            .sort((a, b) => b.createdAt - a.createdAt),
        ),
      )
    },
    async listRecipients() {
      const snap = await getDocs(query(users, where('role', '==', 'recipient')))
      return snap.docs.map((d) => userFrom(d.id, d.data()))
    },

    async createDonation(donation: NewDonation, images) {
      const imageUrls: string[] = []
      for (const [i, image] of images.entries()) {
        const path = `donations/${donation.donorId}/${Date.now()}_${i}.jpg`
        const snap = await uploadBytes(ref(storage, path), image)
        imageUrls.push(await getDownloadURL(snap.ref))
      }
      const { rescue, dispatch, cookedAt, ...rest } = donation
      const added = await addDoc(donations, {
        ...rest,
        latitude: donation.latitude ?? null,
        longitude: donation.longitude ?? null,
        imageUrls,
        status: 'available',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        views: 0,
        requestCount: 0,
        isActive: true,
        cookedAt: cookedAt ? ts(cookedAt) : null,
        // The mobile app reads these two for its countdown badges.
        expiryDate: rescue ? ts(rescue.safeUntil) : null,
        pickupDeadline: rescue ? ts(rescue.safeUntil) : null,
        ...(rescue
          ? {
              rescue: {
                safeUntil: ts(rescue.safeUntil),
                feedUntil: rescue.feedUntil === null ? null : ts(rescue.feedUntil),
                compostUntil: ts(rescue.compostUntil),
              },
            }
          : {}),
        ...(dispatch ? { dispatch: { ...dispatch, offerStartedAt: ts(dispatch.offerStartedAt) } } : {}),
      })
      await updateDoc(doc(users, donation.donorId), { totalDonations: increment(1) }).catch(() => {})
      return added.id
    },

    async requestDonation(donation, user, message) {
      const existing = await getDocs(
        query(requests, where('recipientId', '==', user.uid), where('donationId', '==', donation.id)),
      )
      if (existing.docs.some((d) => ['pending', 'approved', 'accepted'].includes(d.data().status))) {
        throw new Error('You have already requested this donation.')
      }
      await addDoc(requests, {
        recipientId: user.uid,
        recipientName: user.name,
        recipientEmail: user.email ?? '',
        donorId: donation.donorId,
        donorName: donation.donorName,
        donationId: donation.id,
        donationTitle: donation.title,
        donationCategory: donation.category,
        pickupAddress: donation.location,
        message,
        status: 'pending',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        isActive: true,
      })
      await updateDoc(doc(donations, donation.id), { requestCount: increment(1) }).catch(() => {})
    },

    async setRequestStatus(requestId, status: RequestStatus) {
      const reqRef = doc(requests, requestId)
      await updateDoc(reqRef, { status, responseDate: serverTimestamp(), updatedAt: serverTimestamp() })
      const donationId = (await getDoc(reqRef)).data()?.donationId as string | undefined
      if (!donationId) return
      const next = status === 'approved' ? 'reserved' : status === 'completed' ? 'completed' : null
      if (next) await updateDoc(doc(donations, donationId), { status: next, updatedAt: serverTimestamp() })
    },

    async saveLocation(uid, lat, lng) {
      await setDoc(
        doc(users, uid),
        { latitude: lat, longitude: lng, locationUpdatedAt: serverTimestamp() },
        { merge: true },
      ).catch(() => {})
    },

    async acceptOffer(donationId, user): Promise<OfferOutcome> {
      try {
        let logged: DocumentData = {}
        const outcome = await runTransaction(db, async (tx) => {
          const dRef = doc(donations, donationId)
          const snap = await tx.get(dRef)
          if (!snap.exists()) return 'gone' as const
          const d = donationFrom(snap.id, snap.data())
          const t = Date.now()
          const state = dispatchState(d, t)
          if (d.status !== 'available' || !isOfferedTo(state, user.uid)) return 'gone' as const
          logged = {
            score: state.current?.score ?? null,
            features: state.current?.features ?? {},
            respondedInSec: state.windowSec - Math.round(remainingMs(state, t) / 1000),
          }
          tx.update(dRef, {
            status: 'reserved',
            'dispatch.acceptedBy': user.uid,
            'dispatch.acceptedByName': user.name,
            'dispatch.acceptedAt': serverTimestamp(),
            requestCount: increment(1),
            updatedAt: serverTimestamp(),
          })
          tx.set(doc(requests), {
            recipientId: user.uid,
            recipientName: user.name,
            recipientEmail: user.email ?? '',
            donorId: d.donorId,
            donorName: d.donorName,
            donationId,
            donationTitle: d.title,
            donationCategory: d.category,
            pickupAddress: d.location,
            message: 'Accepted via priority dispatch',
            status: 'approved',
            viaDispatch: true,
            createdAt: serverTimestamp(),
            updatedAt: serverTimestamp(),
            responseDate: serverTimestamp(),
            isActive: true,
          })
          return 'accepted' as const
        })
        if (outcome === 'accepted') await logEvent(donationId, user.uid, 'accepted', logged)
        return outcome
      } catch (e) {
        console.error('acceptOffer failed', e)
        return 'failed'
      }
    },

    async passOffer(donationId, uid): Promise<OfferOutcome> {
      try {
        let logged: DocumentData = {}
        const outcome = await runTransaction(db, async (tx) => {
          const dRef = doc(donations, donationId)
          const snap = await tx.get(dRef)
          if (!snap.exists()) return 'gone' as const
          const d = donationFrom(snap.id, snap.data())
          const t = Date.now()
          const state = dispatchState(d, t)
          if (!isOfferedTo(state, uid)) return 'gone' as const
          logged = { score: state.current?.score ?? null, features: state.current?.features ?? {} }
          tx.update(dRef, {
            'dispatch.offerIndex': state.index + 1,
            'dispatch.offerStartedAt': ts(t),
            'dispatch.declinedBy': arrayUnion(uid),
            updatedAt: serverTimestamp(),
          })
          return 'passed' as const
        })
        if (outcome === 'passed') await logEvent(donationId, uid, 'passed', logged)
        return outcome
      } catch (e) {
        console.error('passOffer failed', e)
        return 'failed'
      }
    },

    async recordTimedOut(donationId, uid) {
      await logEvent(donationId, uid, 'timed_out')
    },
  }
}
