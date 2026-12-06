import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import { ArrowRight, HandHeart, Tractor, Users, type LucideIcon } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import { Logo } from '../components/AppShell'
import { useToast } from '../components/Toast'
import { Avatar, Button, Eyebrow, Field, inputClass, Reveal } from '../components/ui'
import { useSession } from '../data/hooks'
import type { Role, User } from '../data/types'
import { ROLE_LABEL } from '../lib/format'

const ROLE_INFO: Record<Role, { icon: LucideIcon; title: string; blurb: string; avatar: string; ring: string }> = {
  donor: {
    icon: HandHeart,
    title: 'Donor',
    blurb: 'Post surplus food and goods',
    avatar: 'bg-leaf text-white',
    ring: 'hover:border-leaf',
  },
  recipient: {
    icon: Users,
    title: 'NGO',
    blurb: 'Answer offers, request pickups',
    avatar: 'bg-wave text-white',
    ring: 'hover:border-wave',
  },
  farmer: {
    icon: Tractor,
    title: 'Farmer',
    blurb: 'Collect feed and compost',
    avatar: 'bg-earth text-white',
    ring: 'hover:border-earth',
  },
}

const PERSONA_NOTE: Record<string, string> = {
  'donor-lakshmi': 'Has a live offer going out right now',
  'ngo-marina': 'Holds the first offer: answer it before the timer ends',
  'ngo-guindy': 'Second in the queue',
  'ngo-adyar': 'Third in the queue',
  'farmer-velu': 'Sees food that has moved to feed and compost',
}

function friendlyError(e: unknown): string {
  const msg = e instanceof Error ? e.message : String(e)
  if (/invalid-credential|wrong-password|user-not-found/.test(msg)) return 'That email and password do not match an account.'
  if (/email-already-in-use/.test(msg)) return 'An account with that email already exists. Log in instead.'
  if (/weak-password/.test(msg)) return 'Choose a password with at least 6 characters.'
  if (/invalid-email/.test(msg)) return 'Enter a valid email address.'
  if (/network/.test(msg)) return 'Could not reach the server. Check your connection and try again.'
  return msg.replace(/^Firebase: /, '')
}

export default function Login() {
  const { store, user, ready } = useSession()
  const navigate = useNavigate()
  const location = useLocation()
  const toast = useToast()
  const from = (location.state as { from?: string } | null)?.from ?? '/app'

  const [mode, setMode] = useState<'login' | 'signup'>('login')
  const [name, setName] = useState('')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [role, setRole] = useState<Role>('donor')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  // Already signed in (or just signed in): go where they were headed.
  useEffect(() => {
    if (ready && user) navigate(from, { replace: true })
  }, [ready, user, from, navigate])

  const demo = store?.mode === 'demo'
  const personas: User[] = demo ? store.personas() : []

  async function submit(e: FormEvent) {
    e.preventDefault()
    if (!store) return
    setError(null)
    // The demo form only ever creates an account; sample accounts are
    // entered from the list above.
    const action = demo ? 'signup' : mode
    if (action === 'signup' && !name.trim()) return setError('Enter your name or organisation.')
    if (!email.includes('@')) return setError('Enter a valid email address.')
    if (!demo && password.length < 6) return setError('Enter your password (at least 6 characters).')
    setBusy(true)
    try {
      if (action === 'login') await store.signIn(email, password)
      else await store.signUp(name, email, password, role)
    } catch (err) {
      setError(friendlyError(err))
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="grid min-h-dvh lg:grid-cols-[5fr_6fr]">
      {/* Brand panel */}
      <div className="furrows relative flex flex-col justify-between bg-gradient-to-br from-forest to-deep px-6 py-8 text-white sm:px-10 lg:py-10">
        <Logo light />
        <Reveal immediate className="my-10 max-w-md lg:my-0">
          <Eyebrow className="text-wheat">Food has a deadline</Eyebrow>
          <h1 className="mt-3 text-4xl leading-[1.05] font-bold tracking-tight sm:text-5xl">
            Get it to someone before the clock runs out.
          </h1>
          <p className="mt-4 text-[15px] leading-relaxed text-white/75">
            Post surplus food and HarvestHub offers it to the nearest NGO that can reach it in time. What people
            cannot use goes on to farmers as feed, then compost.
          </p>
        </Reveal>
        <p className="hidden text-xs text-white/50 lg:block">
          <Link to="/" className="underline-offset-2 hover:text-white hover:underline">
            Back to the overview
          </Link>
        </p>
      </div>

      {/* Sign-in panel */}
      <div className="flex items-center justify-center px-5 py-10 sm:px-10">
        <div className="w-full max-w-md">
          {demo && (
            <Reveal immediate delay={0.05}>
              <h2 className="text-2xl font-bold tracking-tight">Step into a sample account</h2>
              <p className="mt-1.5 text-sm leading-relaxed text-slate">
                This is a demo with invented organisations. Pick one to see the app from their side; you can switch
                at any time from the account menu.
              </p>
              <ul className="mt-5 space-y-2.5">
                {personas.map((p, i) => {
                  const info = ROLE_INFO[p.role]
                  return (
                    <motion.li
                      key={p.uid}
                      initial={{ opacity: 0, y: 10 }}
                      animate={{ opacity: 1, y: 0 }}
                      transition={{ delay: 0.1 + i * 0.05, duration: 0.35 }}
                    >
                      <button
                        type="button"
                        onClick={() => {
                          store.switchPersona(p.uid)
                          toast.success(`Viewing as ${p.name}`)
                        }}
                        className={clsx(
                          'group flex w-full items-center gap-3.5 rounded-2xl border border-line bg-white p-3.5 text-left shadow-card transition duration-150 active:scale-[0.99]',
                          info.ring,
                        )}
                      >
                        <Avatar name={p.name} className={clsx('!size-11', info.avatar)} />
                        <span className="min-w-0 flex-1">
                          <span className="flex items-center gap-2">
                            <span className="truncate font-semibold">{p.name}</span>
                            <span className="shrink-0 rounded-md bg-mist px-1.5 py-0.5 text-[11px] font-bold text-slate">
                              {ROLE_LABEL[p.role]}
                            </span>
                          </span>
                          <span className="mt-0.5 block text-[13px] text-slate">{PERSONA_NOTE[p.uid] ?? info.blurb}</span>
                        </span>
                        <ArrowRight className="size-4.5 shrink-0 text-faint transition group-hover:translate-x-0.5 group-hover:text-ink" />
                      </button>
                    </motion.li>
                  )
                })}
              </ul>
              <div className="my-7 flex items-center gap-3 text-xs text-muted">
                <span className="h-px flex-1 bg-line" />
                or create your own demo account
                <span className="h-px flex-1 bg-line" />
              </div>
            </Reveal>
          )}

          {!demo && (
            <div className="mb-6">
              <h2 className="text-2xl font-bold tracking-tight">{mode === 'login' ? 'Welcome back' : 'Join HarvestHub'}</h2>
              <p className="mt-1.5 text-sm text-slate">
                {mode === 'login' ? 'Log in with the account you use in the mobile app.' : 'One account works here and in the mobile app.'}
              </p>
            </div>
          )}

          {/* Login / sign up switch */}
          {!demo && (
            <div className="relative mb-5 grid grid-cols-2 rounded-xl bg-mist p-1 text-sm font-semibold">
              <motion.span
                layout
                className={clsx('absolute inset-y-1 w-[calc(50%-4px)] rounded-lg bg-white shadow-card', mode === 'login' ? 'left-1' : 'left-[calc(50%+0px)]')}
                transition={{ type: 'spring', stiffness: 500, damping: 40 }}
              />
              {(['login', 'signup'] as const).map((m) => (
                <button
                  key={m}
                  type="button"
                  onClick={() => {
                    setMode(m)
                    setError(null)
                  }}
                  className={clsx('relative z-10 h-10 rounded-lg transition-colors', mode === m ? 'text-forest' : 'text-muted')}
                >
                  {m === 'login' ? 'Log in' : 'Sign up'}
                </button>
              ))}
            </div>
          )}

          <form onSubmit={submit} className="space-y-4" noValidate>
            <AnimatePresence initial={false}>
              {(mode === 'signup' || demo) && (
                <motion.div
                  key="name"
                  initial={{ opacity: 0, height: 0 }}
                  animate={{ opacity: 1, height: 'auto' }}
                  exit={{ opacity: 0, height: 0 }}
                  className="overflow-hidden"
                >
                  <Field label="Name or organisation" htmlFor="name">
                    <input id="name" className={inputClass} value={name} onChange={(e) => setName(e.target.value)} autoComplete="organization" />
                  </Field>
                </motion.div>
              )}
            </AnimatePresence>
            <Field label="Email" htmlFor="email">
              <input id="email" type="email" className={inputClass} value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" />
            </Field>
            {!demo && (
              <Field label="Password" htmlFor="password">
                <input
                  id="password"
                  type="password"
                  className={inputClass}
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  autoComplete={mode === 'login' ? 'current-password' : 'new-password'}
                />
              </Field>
            )}

            {(mode === 'signup' || demo) && (
              <fieldset>
                <legend className="mb-1.5 text-sm font-semibold">I am a</legend>
                <div className="grid grid-cols-3 gap-2">
                  {(Object.keys(ROLE_INFO) as Role[]).map((r) => {
                    const info = ROLE_INFO[r]
                    const Icon = info.icon
                    const selected = role === r
                    return (
                      <button
                        key={r}
                        type="button"
                        aria-pressed={selected}
                        onClick={() => setRole(r)}
                        className={clsx(
                          'flex flex-col items-center gap-1.5 rounded-xl border px-2 py-3 text-center transition duration-150 active:scale-[0.97]',
                          selected ? 'border-ink bg-white shadow-card' : 'border-line bg-white/60 text-slate hover:border-slate/40',
                        )}
                      >
                        <span className={clsx('flex size-9 items-center justify-center rounded-lg', info.avatar)}>
                          <Icon className="size-4.5" />
                        </span>
                        <span className="text-sm font-semibold">{info.title}</span>
                        <span className="text-[11px] leading-tight text-muted">{info.blurb}</span>
                      </button>
                    )
                  })}
                </div>
              </fieldset>
            )}

            {error && (
              <p role="alert" className="rounded-xl bg-bad-pale px-3.5 py-2.5 text-sm font-medium text-bad">
                {error}
              </p>
            )}

            <Button
              type="submit"
              block
              size="lg"
              loading={busy}
              trailingIcon={ArrowRight}
            >
              {demo ? 'Create demo account' : mode === 'login' ? 'Log in' : 'Create account'}
            </Button>
          </form>

          <p className="mt-6 text-center text-xs text-muted lg:hidden">
            <Link to="/" className="underline underline-offset-2">
              Back to the overview
            </Link>
          </p>
        </div>
      </div>
    </div>
  )
}
