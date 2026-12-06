import clsx from 'clsx'
import { MotionConfig } from 'motion/react'
import { ArrowDown, ArrowRight } from 'lucide-react'
import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { Logo } from '../components/AppShell'
import { ButtonLink } from '../components/landing/bits'
import HeroClock from '../components/landing/HeroClock'
import HowItWorks from '../components/landing/HowItWorks'
import PhotoCheck from '../components/landing/PhotoCheck'
import Roles from '../components/landing/Roles'
import { SimProvider } from '../components/landing/SimContext'
import Simulator from '../components/landing/Simulator'
import { Eyebrow, Reveal } from '../components/ui'
import { useSession } from '../data/hooks'

const NAV = [
  { href: '#simulator', label: 'Simulator' },
  { href: '#how', label: 'How it works' },
  { href: '#photo-check', label: 'Photo check' },
]

const WRAP = 'mx-auto w-full max-w-6xl px-4 sm:px-6 lg:px-8'

function TopBar() {
  const [solid, setSolid] = useState(false)
  useEffect(() => {
    const onScroll = () => setSolid(window.scrollY > 16)
    onScroll()
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
  }, [])

  return (
    <header
      className={clsx(
        'fixed inset-x-0 top-0 z-40 border-b transition-[background-color,border-color,box-shadow] duration-300',
        solid ? 'border-white/10 bg-forest shadow-[0_6px_24px_rgb(0_0_0/0.18)]' : 'border-transparent bg-transparent',
      )}
    >
      <div className={clsx(WRAP, 'flex h-16 items-center justify-between gap-4')}>
        <Logo light />
        <nav aria-label="On this page" className="hidden items-center gap-1 md:flex">
          {NAV.map((item) => (
            <a
              key={item.href}
              href={item.href}
              className="rounded-lg px-3 py-2.5 text-sm font-semibold text-white/75 transition hover:bg-white/10 hover:text-white focus-visible:outline-wheat"
            >
              {item.label}
            </a>
          ))}
        </nav>
        <ButtonLink to="/app" variant="light" className="focus-visible:outline-wheat">
          Open the app
        </ButtonLink>
      </div>
    </header>
  )
}

export default function Landing() {
  const { store, user } = useSession()
  const demoLabel = user ? 'Go to your dashboard' : 'Try the demo'

  return (
    <MotionConfig reducedMotion="user">
      <SimProvider>
        <div className="overflow-x-clip bg-paper">
          <TopBar />

          <main>
            {/* Hero */}
            <section className="furrows relative bg-forest text-white">
              <div className={clsx(WRAP, 'grid items-center gap-12 pt-28 pb-16 sm:pt-32 lg:grid-cols-12 lg:gap-10 lg:pt-36 lg:pb-24')}>
                <div className="lg:col-span-5">
                  <Reveal immediate>
                    <Eyebrow className="text-sprout">Surplus food, on a timetable</Eyebrow>
                    <h1 className="mt-4 text-[2.6rem] leading-[1.03] font-extrabold tracking-tight sm:text-6xl lg:text-[3.6rem]">
                      Leftover food has a deadline. HarvestHub <span className="text-wheat">works the clock.</span>
                    </h1>
                  </Reveal>
                  <Reveal immediate delay={0.12}>
                    <p className="mt-6 max-w-[56ch] text-lg leading-relaxed text-white/80">
                      Post what you have left over. The app estimates how long it stays safe, then offers it to one
                      well-placed NGO at a time on a short timer. If the window for people closes, the same listing
                      goes on to farmers as animal feed, then as compost.
                    </p>
                  </Reveal>
                  <Reveal immediate delay={0.22}>
                    <div className="mt-8 flex flex-wrap gap-3">
                      <ButtonLink to="/app" size="lg" trailingIcon={ArrowRight} className="focus-visible:outline-white">
                        {demoLabel}
                      </ButtonLink>
                      <ButtonLink to="#simulator" variant="onDark" size="lg" icon={ArrowDown} className="focus-visible:outline-wheat">
                        Run the clock
                      </ButtonLink>
                    </div>
                  </Reveal>
                </div>

                <Reveal immediate delay={0.3} y={26} className="lg:col-span-7 lg:pl-10">
                  <HeroClock />
                </Reveal>
              </div>
            </section>

            {/* Simulator */}
            <section id="simulator" className="scroll-mt-16 py-16 sm:py-24">
              <div className={WRAP}>
                <div className="grid gap-4 lg:grid-cols-12 lg:items-end lg:gap-10">
                  <div className="lg:col-span-7">
                    <Eyebrow className="text-leaf">The simulator</Eyebrow>
                    <h2 className="mt-3 text-3xl leading-[1.1] font-extrabold tracking-tight text-ink sm:text-5xl">
                      Sixty hours of one donation. You hold the clock.
                    </h2>
                  </div>
                  <p className="max-w-[52ch] leading-relaxed text-slate lg:col-span-5 lg:pb-1.5">
                    Drag the time forward, or step in as the NGO holding the offer and answer it. This is not a
                    recording: each state is worked out by the app's own dispatch and rescue rules for the moment you
                    choose.
                  </p>
                </div>
                <div className="mt-8 sm:mt-10">
                  <Simulator />
                </div>
              </div>
            </section>

            {/* How it works */}
            <section id="how" className="scroll-mt-16 border-t border-line py-16 sm:py-24">
              <div className={WRAP}>
                <HowItWorks />
              </div>
            </section>

            {/* Photo check */}
            <section id="photo-check" className="scroll-mt-16 border-y border-line bg-white py-16 sm:py-24">
              <div className={WRAP}>
                <PhotoCheck />
              </div>
            </section>

            {/* Roles */}
            <section id="roles" className="scroll-mt-16 py-16 sm:py-24">
              <div className={WRAP}>
                <Roles />
              </div>
            </section>

            {/* Closing */}
            <section className="furrows bg-forest text-white">
              <div className={clsx(WRAP, 'grid gap-8 py-16 sm:py-20 lg:grid-cols-12 lg:items-end')}>
                <div className="lg:col-span-8">
                  <h2 className="text-4xl leading-[1.05] font-extrabold tracking-tight sm:text-5xl">
                    Post a donation and watch its clock start.
                  </h2>
                  <p className="mt-4 max-w-[58ch] text-lg leading-relaxed text-white/75">
                    {store?.mode === 'firebase'
                      ? 'Sign in as a donor, an NGO or a farmer and follow a listing from posting to pickup.'
                      : 'The demo lets you step in as a donor, an NGO or a farmer and follow the same listing from each side. It runs in your browser on invented data.'}
                  </p>
                </div>
                <div className="lg:col-span-4 lg:justify-self-end">
                  <ButtonLink to="/app" size="lg" trailingIcon={ArrowRight} className="focus-visible:outline-white">
                    {demoLabel}
                  </ButtonLink>
                </div>
              </div>
            </section>
          </main>

          <footer className="bg-ink text-white/60">
            <div className={clsx(WRAP, 'flex flex-col gap-5 py-8 sm:flex-row sm:items-center sm:justify-between')}>
              <div>
                <Logo light />
                <p className="mt-3 max-w-[60ch] text-sm leading-relaxed">
                  Demo data is invented; organisations shown are examples.
                </p>
              </div>
              <Link
                to="/app"
                className="inline-flex h-11 items-center gap-2 self-start rounded-lg text-sm font-semibold text-white hover:text-wheat focus-visible:outline-wheat sm:self-auto"
              >
                Open the app <ArrowRight className="size-4" />
              </Link>
            </div>
          </footer>
        </div>
      </SimProvider>
    </MotionConfig>
  )
}
