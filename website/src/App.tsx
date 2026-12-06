import { lazy, Suspense, useEffect, type ReactNode } from 'react'
import { BrowserRouter, Navigate, Route, Routes, useLocation } from 'react-router-dom'
import AppShell from './components/AppShell'
import { ToastProvider } from './components/Toast'
import { SessionProvider, useSession } from './data/hooks'
import Landing from './pages/Landing'

// The app itself is split from the landing page so a first-time visitor
// does not download the dashboards, and neither side downloads the models
// until a photo is analysed.
const Login = lazy(() => import('./pages/Login'))
const DonorHome = lazy(() => import('./pages/app/DonorHome'))
const Board = lazy(() => import('./pages/app/Board'))
const PostDonation = lazy(() => import('./pages/app/PostDonation'))
const Requests = lazy(() => import('./pages/app/Requests'))

function Splash() {
  return (
    <div className="flex min-h-dvh items-center justify-center bg-pine">
      <img src="/logo.png" alt="HarvestHub" className="size-24 animate-float" />
    </div>
  )
}

function RequireUser({ children }: { children: ReactNode }) {
  const { user, ready } = useSession()
  const location = useLocation()
  if (!ready) return <Splash />
  if (!user) return <Navigate to="/login" replace state={{ from: location.pathname }} />
  return <>{children}</>
}

/** Donors land on their dashboard; NGOs and farmers on the board. */
function RoleHome() {
  const { user } = useSession()
  return user?.role === 'donor' ? <DonorHome /> : <Board />
}

function DonorOnly({ children }: { children: ReactNode }) {
  const { user } = useSession()
  return user?.role === 'donor' ? <>{children}</> : <Navigate to="/app" replace />
}

function ScrollToTop() {
  const { pathname } = useLocation()
  useEffect(() => {
    // Braces matter: scrollTo returns a Promise in current Chrome, and an
    // effect may only return a clean-up function.
    window.scrollTo(0, 0)
  }, [pathname])
  return null
}

export default function App() {
  return (
    <SessionProvider>
      <ToastProvider>
        <BrowserRouter>
          <ScrollToTop />
          <Suspense fallback={<Splash />}>
            <Routes>
              <Route path="/" element={<Landing />} />
              <Route path="/login" element={<Login />} />
              <Route
                path="/app"
                element={
                  <RequireUser>
                    <AppShell />
                  </RequireUser>
                }
              >
                <Route index element={<RoleHome />} />
                <Route
                  path="post"
                  element={
                    <DonorOnly>
                      <PostDonation />
                    </DonorOnly>
                  }
                />
                <Route path="requests" element={<Requests />} />
              </Route>
              <Route path="*" element={<Navigate to="/" replace />} />
            </Routes>
          </Suspense>
        </BrowserRouter>
      </ToastProvider>
    </SessionProvider>
  )
}
