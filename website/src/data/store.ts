import type { Donation, NewDonation, PickupRequest, RequestStatus, Role, User } from './types'

export type OfferOutcome = 'accepted' | 'passed' | 'gone' | 'failed'

/**
 * Everything the UI needs from a backend. Two implementations:
 *  - DemoStore: sample data in this browser, with switchable personas.
 *  - FirebaseStore: the same Firestore project the mobile app uses.
 */
export interface Store {
  readonly mode: 'demo' | 'firebase'

  // ── session ──
  subscribeUser(cb: (user: User | null) => void): () => void
  signIn(email: string, password: string): Promise<void>
  signUp(name: string, email: string, password: string, role: Role): Promise<void>
  signOut(): Promise<void>
  /** Demo only: the accounts a visitor can step into. */
  personas(): User[]
  switchPersona(uid: string): void
  resetDemo(): void

  // ── data ──
  subscribeDonations(cb: (donations: Donation[]) => void): () => void
  subscribeRequests(cb: (requests: PickupRequest[]) => void): () => void
  listRecipients(): Promise<User[]>
  createDonation(donation: NewDonation, images: Blob[]): Promise<string>
  requestDonation(donation: Donation, user: User, message: string): Promise<void>
  setRequestStatus(requestId: string, status: RequestStatus): Promise<void>
  saveLocation(uid: string, lat: number, lng: number): Promise<void>

  // ── dispatch ──
  acceptOffer(donationId: string, user: User): Promise<OfferOutcome>
  passOffer(donationId: string, uid: string): Promise<OfferOutcome>
  recordTimedOut(donationId: string, uid: string): Promise<void>
}

const env = import.meta.env
export const firebaseConfigured = Boolean(env.VITE_FIREBASE_API_KEY && env.VITE_FIREBASE_PROJECT_ID)

let instance: Promise<Store> | null = null

/** The backend in use: Firebase when it is configured, otherwise the demo. */
export function getStore(): Promise<Store> {
  instance ??= firebaseConfigured
    ? import('./firebaseStore').then((m) => m.createFirebaseStore())
    : import('./demoStore').then((m) => m.createDemoStore())
  return instance
}
