import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'
import { getStore, type Store } from './store'
import type { Donation, PickupRequest, User } from './types'

interface Session {
  store: Store | null
  user: User | null
  /** False until the backend has reported whether anyone is signed in. */
  ready: boolean
}

const SessionContext = createContext<Session>({ store: null, user: null, ready: false })

export function SessionProvider({ children }: { children: ReactNode }) {
  const [store, setStore] = useState<Store | null>(null)
  const [user, setUser] = useState<User | null>(null)
  const [ready, setReady] = useState(false)

  useEffect(() => {
    let unsub = () => {}
    let cancelled = false
    getStore().then((s) => {
      if (cancelled) return
      setStore(s)
      unsub = s.subscribeUser((u) => {
        setUser(u)
        setReady(true)
      })
    })
    return () => {
      cancelled = true
      unsub()
    }
  }, [])

  const value = useMemo(() => ({ store, user, ready }), [store, user, ready])
  return <SessionContext.Provider value={value}>{children}</SessionContext.Provider>
}

export const useSession = () => useContext(SessionContext)

/** The backend. Only call inside routes rendered after the session is ready. */
export function useStore(): Store {
  const { store } = useContext(SessionContext)
  if (!store) throw new Error('Store is not ready yet')
  return store
}

/** All donations, newest first. `null` while the first load is in flight. */
export function useDonations(): Donation[] | null {
  const { store } = useSession()
  const [donations, setDonations] = useState<Donation[] | null>(null)
  useEffect(() => store?.subscribeDonations(setDonations), [store])
  return donations
}

/** Requests the signed-in user made, or (for donors) received. */
export function useRequests(): PickupRequest[] | null {
  const { store, user } = useSession()
  const [requests, setRequests] = useState<PickupRequest[] | null>(null)
  const uid = user?.uid
  const role = user?.role
  useEffect(() => {
    if (!store || !uid) {
      setRequests([])
      return
    }
    return store.subscribeRequests((all) =>
      setRequests(all.filter((r) => (role === 'donor' ? r.donorId === uid : r.recipientId === uid))),
    )
  }, [store, uid, role])
  return requests
}
