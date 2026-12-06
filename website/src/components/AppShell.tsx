import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import { ChevronDown, ClipboardList, FastForward, FlaskConical, Home, LogOut, PlusCircle, RotateCcw } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { Link, NavLink, Outlet, useNavigate } from 'react-router-dom'
import { useSession } from '../data/hooks'
import type { User } from '../data/types'
import { advanceClock, resetClock, useClockOffset } from '../lib/clock'
import { duration, ROLE_LABEL, ROLE_THEME } from '../lib/format'
import { Avatar } from './ui'

export function Logo({ light, compact }: { light?: boolean; compact?: boolean }) {
  return (
    <Link to="/" className="flex items-center gap-2.5" aria-label="HarvestHub home">
      <img src="/app-icon.png" alt="" className="size-9 rounded-[10px]" />
      <span
        className={clsx(
          'font-display text-xl font-extrabold tracking-tight',
          light ? 'text-white' : 'text-ink',
          // In the app header the wordmark gives way to the nav on narrow phones.
          compact && 'hidden min-[440px]:inline',
        )}
      >
        Harvest<span className="text-wheat">Hub</span>
      </span>
    </Link>
  )
}

const AVATAR: Record<User['role'], string> = {
  donor: 'bg-leaf text-white',
  recipient: 'bg-wave text-white',
  farmer: 'bg-earth text-white',
}

/** Account menu. In demo mode it doubles as the "view as" switcher. */
function AccountMenu() {
  const { store, user } = useSession()
  const navigate = useNavigate()
  const [open, setOpen] = useState(false)
  const ref = useRef<HTMLDivElement>(null)

  useEffect(() => {
    if (!open) return
    const close = (e: MouseEvent) => !ref.current?.contains(e.target as Node) && setOpen(false)
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && setOpen(false)
    document.addEventListener('mousedown', close)
    document.addEventListener('keydown', esc)
    return () => {
      document.removeEventListener('mousedown', close)
      document.removeEventListener('keydown', esc)
    }
  }, [open])

  if (!store || !user) return null
  const personas = store.personas()

  return (
    <div ref={ref} className="relative">
      <button
        type="button"
        onClick={() => setOpen((o) => !o)}
        aria-expanded={open}
        aria-haspopup="menu"
        className="flex items-center gap-2 rounded-full border border-line bg-white py-1 pr-2.5 pl-1 transition hover:border-slate/40"
      >
        <Avatar name={user.name} className={clsx('!size-8 text-xs', AVATAR[user.role])} />
        <span className="hidden max-w-36 truncate text-sm font-semibold sm:block">{user.name}</span>
        <ChevronDown className={clsx('size-4 text-muted transition-transform', open && 'rotate-180')} />
      </button>

      <AnimatePresence>
        {open && (
          <motion.div
            role="menu"
            initial={{ opacity: 0, y: -6, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: -4, scale: 0.98 }}
            transition={{ duration: 0.16 }}
            className="absolute right-0 z-50 mt-2 w-72 origin-top-right rounded-2xl border border-line bg-white p-2 shadow-lift"
          >
            {personas.length > 0 && (
              <>
                <p className="px-3 pt-2 pb-1.5 text-[11px] font-bold tracking-[0.12em] text-muted uppercase">View as</p>
                {personas.map((p) => (
                  <button
                    key={p.uid}
                    type="button"
                    role="menuitemradio"
                    aria-checked={p.uid === user.uid}
                    onClick={() => {
                      store.switchPersona(p.uid)
                      setOpen(false)
                      navigate('/app')
                    }}
                    className={clsx(
                      'flex w-full items-center gap-3 rounded-xl px-3 py-2 text-left transition',
                      p.uid === user.uid ? 'bg-mist' : 'hover:bg-mist/60',
                    )}
                  >
                    <Avatar name={p.name} className={clsx('!size-8 text-xs', AVATAR[p.role])} />
                    <span className="min-w-0">
                      <span className="block truncate text-sm font-semibold">{p.name}</span>
                      <span className="block text-xs text-muted">{ROLE_LABEL[p.role]}</span>
                    </span>
                  </button>
                ))}
                <div className="my-2 h-px bg-line" />
              </>
            )}
            <button
              type="button"
              role="menuitem"
              onClick={async () => {
                await store.signOut()
                navigate('/')
              }}
              className="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-semibold text-bad hover:bg-bad-pale"
            >
              <LogOut className="size-4.5" /> Sign out
            </button>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  )
}

/**
 * Demo-only strip: says the data is sample data, and lets a visitor move the
 * clock forward to watch an offer pass on or food move down the cascade.
 */
function DemoBar() {
  const { store } = useSession()
  const offset = useClockOffset()
  if (store?.mode !== 'demo') return null

  const jump = (label: string, ms: number) => (
    <button
      type="button"
      onClick={() => advanceClock(ms)}
      className="rounded-full bg-white/12 px-2.5 py-1 font-semibold transition hover:bg-white/22 active:scale-95"
    >
      {label}
    </button>
  )

  return (
    <div className="bg-ink text-white">
      <div className="mx-auto flex max-w-6xl flex-wrap items-center gap-x-4 gap-y-1.5 px-4 py-2 text-xs sm:px-6">
        <span className="flex items-center gap-1.5 font-semibold text-wheat">
          <FlaskConical className="size-3.5" /> Demo
        </span>
        <span className="text-white/70">Sample data, stored only in this browser.</span>
        <span className="ml-auto flex flex-wrap items-center gap-1.5">
          <FastForward className="size-3.5 text-white/60" />
          <span className="mr-0.5 text-white/60">Skip ahead</span>
          {jump('+2 min', 2 * 60_000)}
          {jump('+1 h', 3_600_000)}
          {jump('+6 h', 6 * 3_600_000)}
          {offset > 0 && (
            <button
              type="button"
              onClick={resetClock}
              className="tabular flex items-center gap-1 rounded-full bg-wheat px-2.5 py-1 font-bold text-ink transition active:scale-95"
            >
              <RotateCcw className="size-3" /> {duration(offset)} ahead
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              resetClock()
              store.resetDemo()
            }}
            className="rounded-full px-2 py-1 text-white/60 underline-offset-2 hover:text-white hover:underline"
          >
            Reset data
          </button>
        </span>
      </div>
    </div>
  )
}

export default function AppShell() {
  const { user } = useSession()
  if (!user) return null
  const theme = ROLE_THEME[user.role]

  const links =
    user.role === 'donor'
      ? [
          { to: '/app', label: 'Home', icon: Home, end: true },
          { to: '/app/post', label: 'Post', icon: PlusCircle, end: false },
          { to: '/app/requests', label: 'Requests', icon: ClipboardList, end: false },
        ]
      : [
          { to: '/app', label: 'Board', icon: Home, end: true },
          { to: '/app/requests', label: 'My pickups', icon: ClipboardList, end: false },
        ]

  return (
    <div className="min-h-dvh bg-paper">
      <DemoBar />
      <header className="sticky top-0 z-40 border-b border-line bg-paper/85 backdrop-blur-md">
        <div className="mx-auto flex h-16 max-w-6xl items-center gap-2 px-4 sm:gap-4 sm:px-6">
          <Logo compact />
          <nav className="flex min-w-0 items-center gap-1 sm:ml-2" aria-label="Main">
            {links.map(({ to, label, icon: Icon, end }) => (
              <NavLink
                key={to}
                to={to}
                end={end}
                className={({ isActive }) =>
                  clsx(
                    'flex h-10 items-center gap-2 rounded-xl px-3 text-sm font-semibold transition',
                    isActive ? [theme.soft, theme.text] : 'text-slate hover:bg-mist hover:text-ink',
                  )
                }
              >
                <Icon className="size-4.5" />
                <span className="hidden sm:inline">{label}</span>
              </NavLink>
            ))}
          </nav>
          <div className="ml-auto shrink-0">
            <AccountMenu />
          </div>
        </div>
      </header>
      <Outlet />
    </div>
  )
}
