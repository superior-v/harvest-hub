import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import { LocateFixed, MapPin, Send } from 'lucide-react'
import { useCallback, useEffect, useId, useMemo, useRef, useState, type FormEvent, type ReactNode } from 'react'
import { useNavigate } from 'react-router-dom'
import { DispatchPreview, type DispatchView } from '../../components/post/DispatchPreview'
import { MAX_PHOTOS, PhotoSection } from '../../components/post/PhotoSection'
import { PostSuccess } from '../../components/post/PostSuccess'
import { RescuePreview, SafeWindowHero, SafetyNotes, type ShelfEstimate } from '../../components/post/SafeWindow'
import { SummaryBar, SummaryCard, type SummaryData } from '../../components/post/Summary'
import {
  HOUR,
  resolvePreparedAt,
  type Analysis,
  type Outcome,
  type Photo,
  type Prepared,
  type Route,
} from '../../components/post/shared'
import { categoryIcon } from '../../components/rescue'
import { useToast } from '../../components/Toast'
import { Button, Card, Chip, Eyebrow, Field, inputClass, Reveal } from '../../components/ui'
import { useSession } from '../../data/hooks'
import {
  ALL_CATEGORIES,
  ALLERGEN_TAGS,
  DIETARY_TAGS,
  FARMER_CATEGORIES,
  FOOD_CATEGORIES,
  GOODS_CATEGORIES,
  type User,
} from '../../data/types'
import { now, useClockOffset } from '../../lib/clock'
import { buildDispatch, DISPATCH_BELOW_HOURS, MAX_QUEUE, parsePortions, windowSecondsFor } from '../../lib/dispatch'
import { rankRecipients, type Match } from '../../lib/matching'
import { HIGH_CONFIDENCE } from '../../lib/ml/freshness'
import { isFarmerCategory, isFood, planRescue } from '../../lib/rescue'
import { predictShelfLife, STORAGE_LABEL, type Storage } from '../../lib/shelfLife'

const CONDITIONS = ['Fresh / New', 'Like New', 'Good', 'Fair']
const STORAGES = Object.keys(STORAGE_LABEL) as Storage[]
const PREPARED_PRESETS = [
  { hoursAgo: 0, label: 'Just now' },
  { hoursAgo: 1, label: '1 h ago' },
  { hoursAgo: 2, label: '2 h ago' },
  { hoursAgo: 4, label: '4 h ago' },
]
const CATEGORY_GROUPS: { label: string; items: readonly string[] }[] = [
  { label: 'Food', items: FOOD_CATEGORIES },
  { label: 'Goods', items: GOODS_CATEGORIES },
  { label: 'For farmers', items: FARMER_CATEGORIES },
]

type FieldKey = 'title' | 'description' | 'quantity' | 'address' | 'phone'
const FIELD_LABEL: Record<FieldKey, string> = {
  title: 'title',
  description: 'description',
  quantity: 'quantity',
  address: 'address',
  phone: 'phone',
}

interface Loc {
  lat: number
  lng: number
  source: 'account' | 'device'
}

export default function PostDonation() {
  const navigate = useNavigate()
  const [formKey, setFormKey] = useState(0)
  const [outcome, setOutcome] = useState<Outcome | null>(null)

  return (
    <main className="mx-auto max-w-6xl px-4 sm:px-6">
      {outcome ? (
        <PostSuccess
          outcome={outcome}
          onView={() => navigate('/app')}
          onAgain={() => {
            setOutcome(null)
            setFormKey((k) => k + 1)
            window.scrollTo(0, 0)
          }}
        />
      ) : (
        <PostForm
          key={formKey}
          onPosted={(o) => {
            setOutcome(o)
            window.scrollTo(0, 0)
          }}
        />
      )}
    </main>
  )
}

function Section({
  title,
  subtitle,
  children,
  bare,
}: {
  title: string
  subtitle?: string
  children: ReactNode
  /** Render without the card, for sections that bring their own panel. */
  bare?: boolean
}) {
  const id = useId()
  const head = (
    <div className={bare ? 'mb-4' : 'mb-5'}>
      <h2 id={id} className="text-xl font-bold tracking-tight text-ink">
        {title}
      </h2>
      {subtitle && <p className="mt-1 max-w-[65ch] text-sm leading-relaxed text-slate">{subtitle}</p>}
    </div>
  )
  return (
    <section aria-labelledby={id}>
      {bare ? (
        <>
          {head}
          {children}
        </>
      ) : (
        <Card className="p-5 sm:p-6">
          {head}
          {children}
        </Card>
      )}
    </section>
  )
}

function ChipGroup({ label, children }: { label: string; children: ReactNode }) {
  return (
    <fieldset>
      <legend className="mb-2 block text-sm font-semibold text-ink">{label}</legend>
      <div className="flex flex-wrap gap-2">{children}</div>
    </fieldset>
  )
}

const toggle = (list: string[], item: string) =>
  list.includes(item) ? list.filter((t) => t !== item) : [...list, item]

function PostForm({ onPosted }: { onPosted: (o: Outcome) => void }) {
  const { store, user } = useSession()
  const toast = useToast()
  const offset = useClockOffset()

  // ── form state ──
  const [photos, setPhotos] = useState<Photo[]>([])
  const [analysis, setAnalysis] = useState<Analysis>({ status: 'idle' })
  const [title, setTitle] = useState('')
  const [description, setDescription] = useState('')
  const [quantity, setQuantity] = useState('')
  const [category, setCategory] = useState<string>('Food')
  const [condition, setCondition] = useState(CONDITIONS[0])
  const [dietaryTags, setDietaryTags] = useState<string[]>([])
  const [allergenTags, setAllergenTags] = useState<string[]>([])
  const [prepared, setPrepared] = useState<Prepared>({ kind: 'preset', hoursAgo: 0 })
  const [storage, setStorage] = useState<Storage>('room')
  const [address, setAddress] = useState('')
  const [phone, setPhone] = useState('')
  const [loc, setLoc] = useState<Loc | null>(() =>
    user?.lat !== undefined && user.lng !== undefined ? { lat: user.lat, lng: user.lng, source: 'account' } : null,
  )
  const [geo, setGeo] = useState<'idle' | 'locating' | 'denied' | 'unavailable'>('idle')
  const [errors, setErrors] = useState<Partial<Record<FieldKey, string>>>({})
  const [submitting, setSubmitting] = useState(false)

  // ── derived model state ──
  const [estimate, setEstimate] = useState<ShelfEstimate | null>(null)
  const [estimating, setEstimating] = useState(false)
  const [recipients, setRecipients] = useState<User[] | null>(null)
  const [matches, setMatches] = useState<Match[] | null>(null)

  const titleRef = useRef(title)
  titleRef.current = title

  // Load the models in the background once the page is up.
  useEffect(() => {
    const t = setTimeout(() => {
      void import('../../lib/ml/runtime').then((m) => m.warmUp(['classifier', 'freshness', 'shelfLife', 'dispatch']))
    }, 300)
    return () => clearTimeout(t)
  }, [])

  useEffect(() => {
    let live = true
    store
      ?.listRecipients()
      .then((list) => live && setRecipients(list))
      .catch(() => live && setRecipients([]))
    return () => {
      live = false
    }
  }, [store])

  // ── photos ──
  const photosRef = useRef(photos)
  photosRef.current = photos
  useEffect(() => () => photosRef.current.forEach((p) => URL.revokeObjectURL(p.url)), [])

  const addPhotos = useCallback(
    (files: File[]) => {
      const images = files.filter((f) => f.type.startsWith('image/'))
      if (images.length < files.length) toast.warning('Only image files can be added.')
      const room = MAX_PHOTOS - photosRef.current.length
      if (images.length > room) toast.info(`Up to ${MAX_PHOTOS} photos. The extra ones were left out.`)
      const added = images.slice(0, Math.max(0, room)).map((file) => ({
        id: `${now()}-${Math.random().toString(36).slice(2, 8)}`,
        file,
        url: URL.createObjectURL(file),
      }))
      if (added.length) setPhotos((list) => [...list, ...added].slice(0, MAX_PHOTOS))
    },
    [toast],
  )

  const removePhoto = (id: string) =>
    setPhotos((list) => {
      const gone = list.find((p) => p.id === id)
      if (gone) URL.revokeObjectURL(gone.url)
      return list.filter((p) => p.id !== id)
    })

  // The first photo is the one analysed. Runs again if a different photo
  // becomes first, and clears when there is none.
  const firstPhoto = photos[0]
  const analysisRun = useRef(0)
  useEffect(() => {
    const run = ++analysisRun.current
    if (!firstPhoto) {
      setAnalysis({ status: 'idle' })
      return
    }
    setAnalysis({ status: 'analysing' })
    void (async () => {
      try {
        const [{ classifyImage }, { analyzeFreshness }] = await Promise.all([
          import('../../lib/ml/classifier'),
          import('../../lib/ml/freshness'),
        ])
        const bitmap = await createImageBitmap(firstPhoto.file)
        let classification, freshness
        try {
          classification = await classifyImage(bitmap)
          freshness = await analyzeFreshness(bitmap, classification)
        } finally {
          bitmap.close()
        }
        if (analysisRun.current !== run) return

        let filledCategory: string | null = null
        let filledTitle: string | null = null
        if (classification?.isConfident) {
          if ((ALL_CATEGORIES as readonly string[]).includes(classification.category)) {
            filledCategory = classification.category
            setCategory(classification.category)
          }
          if (!titleRef.current.trim()) {
            filledTitle = `${classification.itemName} donation`
            setTitle(filledTitle)
            setErrors((e) => ({ ...e, title: undefined }))
          }
        }
        setAnalysis({ status: 'done', classification, freshness, filledCategory, filledTitle })
      } catch {
        if (analysisRun.current === run) setAnalysis({ status: 'error' })
      }
    })()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [firstPhoto?.id])

  // ── safe window ──
  const food = isFood(category)
  const verdict = analysis.status === 'done' ? analysis.freshness : null
  const spoiled = food && !!verdict && verdict.isSpoiled && verdict.confidence >= HIGH_CONFIDENCE
  const visuallyFresh = spoiled ? false : verdict && !verdict.isSpoiled ? true : undefined
  const detectedItem =
    analysis.status === 'done' && analysis.classification?.isConfident ? analysis.classification.itemName : ''
  const itemName = `${detectedItem} ${title}`.trim()

  const shelfInput = useCallback(
    (t: number) => ({
      category,
      itemName,
      preparedAt: resolvePreparedAt(prepared, t),
      storage,
      visuallyFresh,
      now: t,
    }),
    [category, itemName, prepared, storage, visuallyFresh],
  )

  const shelfRun = useRef(0)
  useEffect(() => {
    const run = ++shelfRun.current
    if (!food) {
      setEstimate(null)
      setEstimating(false)
      return
    }
    setEstimating(true)
    const timer = setTimeout(async () => {
      const t = now()
      try {
        const life = await predictShelfLife(shelfInput(t))
        if (shelfRun.current !== run) return
        setEstimate({ life, at: t })
      } catch {
        // keep the previous estimate
      } finally {
        if (shelfRun.current === run) setEstimating(false)
      }
    }, 250)
    return () => clearTimeout(timer)
  }, [food, shelfInput, offset])

  const plan = useMemo(
    () =>
      food && estimate?.life.isPerishable
        ? planRescue({
            category,
            safeUntil: estimate.life.safeUntil,
            dietaryTags,
            allergenTags,
            spoiled,
            now: estimate.at,
          })
        : null,
    [food, estimate, category, dietaryTags, allergenTags, spoiled],
  )

  // ── who gets it first ──
  const safeHours = estimate && !spoiled ? estimate.life.hoursRemaining : 0
  const dispatchable = food && !spoiled && !!estimate && !!loc && safeHours > 0 && safeHours < DISPATCH_BELOW_HOURS
  const portions = parsePortions(quantity)

  const matchRun = useRef(0)
  useEffect(() => {
    const run = ++matchRun.current
    if (!dispatchable || !loc || !recipients) {
      setMatches(null)
      return
    }
    const timer = setTimeout(async () => {
      try {
        const ranked = await rankRecipients({
          donorLat: loc.lat,
          donorLng: loc.lng,
          category,
          safeHours,
          portions,
          recipients,
        })
        if (matchRun.current === run) setMatches(ranked)
      } catch {
        if (matchRun.current === run) setMatches([])
      }
    }, 250)
    return () => clearTimeout(timer)
  }, [dispatchable, loc, recipients, category, safeHours, portions])

  const queued = useMemo(() => (matches ?? []).filter((m) => m.reachesInTime).slice(0, MAX_QUEUE), [matches])

  const dispatchView: DispatchView = spoiled
    ? { kind: 'spoiled' }
    : !estimate
      ? { kind: 'loading' }
      : safeHours <= 0
        ? { kind: 'expired' }
        : safeHours >= DISPATCH_BELOW_HOURS
          ? { kind: 'longWindow', hours: safeHours }
          : !loc
            ? { kind: 'noLocation' }
            : !matches
              ? { kind: 'loading' }
              : { kind: 'queue', matches, windowSec: windowSecondsFor(safeHours), sample: store?.mode === 'demo' }

  const route: Route = !food
    ? isFarmerCategory(category)
      ? { kind: 'farmers' }
      : { kind: 'board', reason: 'Any NGO nearby can request it.' }
    : spoiled
      ? { kind: 'compost' }
      : !estimate
        ? { kind: 'pending' }
        : safeHours <= 0
          ? { kind: 'farmers' }
          : safeHours >= DISPATCH_BELOW_HOURS
            ? { kind: 'board', reason: 'Safe for 12 hours or more, so any NGO nearby can request it.' }
            : !loc
              ? { kind: 'board', reason: 'No pickup location, so nearby NGOs cannot be ranked.' }
              : !matches
                ? { kind: 'pending' }
                : queued.length === 0
                  ? { kind: 'board', reason: 'No NGO can reach it before the safe time ends.' }
                  : {
                      kind: 'dispatch',
                      first: queued[0].name,
                      others: queued.slice(1).map((m) => m.name),
                      windowSec: windowSecondsFor(safeHours),
                    }

  // ── location ──
  const locate = () => {
    if (!('geolocation' in navigator)) {
      setGeo('unavailable')
      return
    }
    setGeo('locating')
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setLoc({ lat: pos.coords.latitude, lng: pos.coords.longitude, source: 'device' })
        setGeo('idle')
      },
      (err) => setGeo(err.code === err.PERMISSION_DENIED ? 'denied' : 'unavailable'),
      { timeout: 10_000, maximumAge: 60_000 },
    )
  }

  // ── submit ──
  const values: Record<FieldKey, string> = { title, description, quantity, address, phone }
  const missing = (Object.keys(values) as FieldKey[]).filter((k) => !values[k].trim()).map((k) => FIELD_LABEL[k])

  const validate = () => {
    const e: Partial<Record<FieldKey, string>> = {}
    if (!title.trim()) e.title = 'Give the donation a short title.'
    if (!description.trim()) e.description = 'Describe what is being donated.'
    if (!quantity.trim()) e.quantity = 'Say how much there is, for example "40 portions".'
    if (!address.trim()) e.address = 'Enter where it can be collected.'
    if (!phone.trim()) e.phone = 'Enter a number the collector can call.'
    else if (phone.replace(/\D/g, '').length < 7) e.phone = 'That phone number looks too short.'
    return e
  }

  const clearError = (k: FieldKey) => errors[k] && setErrors((e) => ({ ...e, [k]: undefined }))

  const submit = async (ev: FormEvent) => {
    ev.preventDefault()
    if (submitting) return
    const found = validate()
    setErrors(found)
    const firstBad = (Object.keys(found) as FieldKey[])[0]
    if (firstBad) {
      toast.error('Some details are missing. Check the highlighted fields.')
      const el = document.getElementById(`post-${firstBad}`)
      el?.scrollIntoView({ block: 'center', behavior: 'smooth' })
      el?.focus({ preventScroll: true })
      return
    }
    if (!store || !user) {
      toast.error('You are signed out. Sign in again to post.')
      return
    }

    setSubmitting(true)
    try {
      // Work everything out again at the moment of posting, so the stored
      // times do not depend on how long the form was open.
      const t = now()
      const life = food ? await predictShelfLife(shelfInput(t)) : null
      const rescue =
        food && life?.isPerishable
          ? (planRescue({ category, safeUntil: life.safeUntil, dietaryTags, allergenTags, spoiled, now: t }) ?? undefined)
          : undefined
      const hours = rescue ? (rescue.safeUntil - t) / HOUR : 0

      let dispatch
      if (rescue && !spoiled && loc && hours > 0 && hours < DISPATCH_BELOW_HOURS) {
        const ranked = await rankRecipients({
          donorLat: loc.lat,
          donorLng: loc.lng,
          category,
          safeHours: hours,
          portions,
          recipients: recipients ?? (await store.listRecipients()),
        })
        dispatch = buildDispatch(ranked.filter((m) => m.reachesInTime), hours, t) ?? undefined
      }

      await store.createDonation(
        {
          donorId: user.uid,
          donorName: user.name,
          donorPhone: phone.trim(),
          title: title.trim(),
          description: description.trim(),
          category,
          condition,
          quantity: quantity.trim(),
          location: address.trim(),
          latitude: loc?.lat,
          longitude: loc?.lng,
          imageUrls: [],
          cookedAt: food ? resolvePreparedAt(prepared, t) : undefined,
          dietaryTags: food ? dietaryTags : [],
          allergenTags: food ? allergenTags : [],
          rescue,
          dispatch,
        },
        photos.map((p) => p.file),
      )

      onPosted({
        title: title.trim(),
        route: dispatch
          ? {
              kind: 'dispatch',
              first: dispatch.queue[0].name,
              others: dispatch.queue.slice(1).map((c) => c.name),
              windowSec: dispatch.windowSec,
            }
          : rescue && (spoiled || hours <= 0)
            ? spoiled
              ? { kind: 'compost' }
              : { kind: 'farmers' }
            : isFarmerCategory(category)
              ? { kind: 'farmers' }
              : { kind: 'board', reason: '' },
      })
    } catch {
      toast.error('Could not post the donation. Check your connection and try again.')
      setSubmitting(false)
    }
  }

  const summary: SummaryData = {
    photoUrl: photos[0]?.url,
    title: title.trim(),
    category,
    quantity: quantity.trim(),
    address: address.trim(),
    tags: food ? [...dietaryTags, ...allergenTags] : [],
    food,
    spoiled,
    estimate,
    route,
    missing,
  }

  const bad = (k: FieldKey) => clsx(inputClass, errors[k] && '!border-bad')

  return (
    <form onSubmit={submit} noValidate className="pt-6 pb-36 lg:pt-10 lg:pb-16">
      <Reveal immediate y={10}>
        <header className="mb-6 lg:mb-8">
          <h1 className="text-3xl font-extrabold tracking-tight text-ink sm:text-4xl">Post a donation</h1>
          <p className="mt-2 max-w-[65ch] text-[15px] leading-relaxed text-slate">
            Start with a photo and the form fills in what it can. The safe time and who is asked first update as you
            type.
          </p>
        </header>
      </Reveal>

      <div className="grid gap-8 lg:grid-cols-[minmax(0,1fr)_340px] xl:grid-cols-[minmax(0,1fr)_370px]">
        <div className="min-w-0 space-y-6">
          <Section title="Photo" subtitle="Optional, but it saves typing and lets the freshness check run.">
            <PhotoSection
              photos={photos}
              analysis={analysis}
              onAdd={addPhotos}
              onRemove={removePhoto}
              onUseSuggestion={setCategory}
            />
          </Section>

          <Section title="Details">
            <div className="space-y-5">
              <Field label="Title" htmlFor="post-title" error={errors.title}>
                <input
                  id="post-title"
                  className={bad('title')}
                  value={title}
                  maxLength={80}
                  placeholder="e.g. Vegetable biryani from lunch service"
                  aria-invalid={!!errors.title}
                  onChange={(e) => {
                    setTitle(e.target.value)
                    clearError('title')
                  }}
                />
              </Field>

              <Field label="Description" htmlFor="post-description" error={errors.description}>
                <textarea
                  id="post-description"
                  className={clsx(bad('description'), '!h-28 resize-y py-3 leading-relaxed')}
                  value={description}
                  maxLength={600}
                  placeholder="What it is, how it is packed, anything the collector should know."
                  aria-invalid={!!errors.description}
                  onChange={(e) => {
                    setDescription(e.target.value)
                    clearError('description')
                  }}
                />
              </Field>

              <Field
                label="Quantity"
                htmlFor="post-quantity"
                error={errors.quantity}
                hint="In your own words. A number of portions helps match an NGO of the right size."
              >
                <input
                  id="post-quantity"
                  className={clsx(bad('quantity'), 'sm:max-w-xs')}
                  value={quantity}
                  maxLength={60}
                  placeholder="e.g. 40 portions"
                  aria-invalid={!!errors.quantity}
                  onChange={(e) => {
                    setQuantity(e.target.value)
                    clearError('quantity')
                  }}
                />
              </Field>

              <fieldset>
                <legend className="mb-2 block text-sm font-semibold text-ink">Category</legend>
                <div className="space-y-3" data-testid="categories">
                  {CATEGORY_GROUPS.map((g) => (
                    <div key={g.label} className="flex flex-col gap-1.5 sm:flex-row sm:items-start sm:gap-3">
                      <Eyebrow className="w-24 shrink-0 text-muted sm:pt-2.5">{g.label}</Eyebrow>
                      <div className="flex flex-wrap gap-2">
                        {g.items.map((c) => (
                          <Chip key={c} selected={category === c} onClick={() => setCategory(c)} icon={categoryIcon(c)}>
                            {c}
                          </Chip>
                        ))}
                      </div>
                    </div>
                  ))}
                </div>
              </fieldset>

              <ChipGroup label="Condition">
                {CONDITIONS.map((c) => (
                  <Chip key={c} selected={condition === c} onClick={() => setCondition(c)}>
                    {c}
                  </Chip>
                ))}
              </ChipGroup>

              <AnimatePresence initial={false}>
                {food && (
                  <motion.div
                    key="food-fields"
                    initial={{ opacity: 0, height: 0 }}
                    animate={{ opacity: 1, height: 'auto' }}
                    exit={{ opacity: 0, height: 0 }}
                    transition={{ duration: 0.25, ease: [0.25, 1, 0.5, 1] }}
                    className="overflow-hidden"
                  >
                    <div className="space-y-5 border-t border-line pt-5">
                      <ChipGroup label="Dietary">
                        {DIETARY_TAGS.map((t) => (
                          <Chip key={t} selected={dietaryTags.includes(t)} onClick={() => setDietaryTags((l) => toggle(l, t))}>
                            {t}
                          </Chip>
                        ))}
                      </ChipGroup>
                      <ChipGroup label="Allergens">
                        {ALLERGEN_TAGS.map((t) => (
                          <Chip
                            key={t}
                            selected={allergenTags.includes(t)}
                            onClick={() => setAllergenTags((l) => toggle(l, t))}
                            activeClass="bg-warn border-warn text-white"
                          >
                            {t}
                          </Chip>
                        ))}
                      </ChipGroup>

                      <div className="grid gap-5 md:grid-cols-2">
                        <ChipGroup label="Prepared">
                          {PREPARED_PRESETS.map((p) => (
                            <Chip
                              key={p.hoursAgo}
                              selected={prepared.kind === 'preset' && prepared.hoursAgo === p.hoursAgo}
                              onClick={() => setPrepared({ kind: 'preset', hoursAgo: p.hoursAgo })}
                            >
                              {p.label}
                            </Chip>
                          ))}
                          <label
                            className={clsx(
                              'tabular inline-flex h-9 items-center gap-2 rounded-full border pr-1 pl-3.5 text-sm font-semibold transition',
                              prepared.kind === 'time' ? 'border-leaf bg-dew text-leaf' : 'border-line bg-white text-ink',
                            )}
                          >
                            At
                            <input
                              type="time"
                              aria-label="Time it was prepared"
                              value={prepared.kind === 'time' ? prepared.value : ''}
                              onChange={(e) =>
                                setPrepared(
                                  e.target.value ? { kind: 'time', value: e.target.value } : { kind: 'preset', hoursAgo: 0 },
                                )
                              }
                              className="h-7 rounded-full bg-transparent px-1.5 text-sm focus:outline-none"
                            />
                          </label>
                        </ChipGroup>
                        <ChipGroup label="Storage">
                          {STORAGES.map((s) => (
                            <Chip key={s} selected={storage === s} onClick={() => setStorage(s)}>
                              {STORAGE_LABEL[s]}
                            </Chip>
                          ))}
                        </ChipGroup>
                      </div>
                    </div>
                  </motion.div>
                )}
              </AnimatePresence>
            </div>
          </Section>

          {food && (
            <Section
              bare
              title="Safe window"
              subtitle="How long this stays safe for people, from what you entered above. It sets everything that follows."
            >
              <SafeWindowHero estimate={estimate} busy={estimating} spoiled={spoiled} />
              {estimate && plan && (
                <Card className="mt-4 space-y-5 p-5 sm:p-6">
                  {!spoiled && (
                    <div className="border-b border-line pb-5">
                      <SafetyNotes life={estimate.life} />
                    </div>
                  )}
                  <RescuePreview plan={plan} at={estimate.at} spoiled={spoiled} />
                </Card>
              )}
            </Section>
          )}

          <Section title="Pickup">
            <div className="space-y-5">
              <Field label="Address" htmlFor="post-address" error={errors.address}>
                <input
                  id="post-address"
                  className={bad('address')}
                  value={address}
                  maxLength={160}
                  autoComplete="street-address"
                  placeholder="e.g. Ekkatuthangal, Chennai"
                  aria-invalid={!!errors.address}
                  onChange={(e) => {
                    setAddress(e.target.value)
                    clearError('address')
                  }}
                />
              </Field>
              <Field label="Phone" htmlFor="post-phone" error={errors.phone} hint="Shown to the NGO or farmer who collects.">
                <input
                  id="post-phone"
                  type="tel"
                  inputMode="tel"
                  autoComplete="tel"
                  className={clsx(bad('phone'), 'sm:max-w-xs')}
                  value={phone}
                  maxLength={20}
                  placeholder="e.g. +91 90000 00000"
                  aria-invalid={!!errors.phone}
                  onChange={(e) => {
                    setPhone(e.target.value)
                    clearError('phone')
                  }}
                />
              </Field>

              <div>
                <p className="mb-2 text-sm font-semibold text-ink">Location</p>
                <div className="flex flex-col gap-3 rounded-2xl bg-mist p-4 sm:flex-row sm:items-center sm:justify-between">
                  <p className="flex min-w-0 gap-2.5 text-sm leading-relaxed text-slate" data-testid="location-status">
                    <MapPin className={clsx('mt-0.5 size-4.5 shrink-0', loc ? 'text-leaf' : 'text-muted')} />
                    <span>
                      {loc ? (
                        <>
                          <span className="font-semibold text-ink">
                            {loc.source === 'device' ? "Using this device's location" : 'Using the location saved on your account'}
                          </span>
                          <span className="tabular block text-muted">
                            {loc.lat.toFixed(4)}, {loc.lng.toFixed(4)}
                          </span>
                        </>
                      ) : (
                        <>
                          <span className="font-semibold text-ink">No location set</span>
                          <span className="block">Used only to find the nearest NGOs.</span>
                        </>
                      )}
                    </span>
                  </p>
                  <Button
                    type="button"
                    variant="outline"
                    icon={LocateFixed}
                    loading={geo === 'locating'}
                    onClick={locate}
                    className="shrink-0"
                  >
                    Use my location
                  </Button>
                </div>
                <p aria-live="polite" className="text-sm text-warn">
                  {geo === 'denied' && (
                    <span className="mt-2 block">
                      Location permission was denied.{' '}
                      {loc ? 'Still using the previous location.' : 'Allow it in your browser settings and try again.'}
                    </span>
                  )}
                  {geo === 'unavailable' && (
                    <span className="mt-2 block">
                      Could not get a location from this device. {loc && 'Still using the previous location.'}
                    </span>
                  )}
                </p>
              </div>
            </div>
          </Section>

          {food && (
            <Section
              title="Who gets it first"
              subtitle="Food with under 12 safe hours is offered to the best-placed NGOs one at a time, on a short timer."
            >
              <DispatchPreview view={dispatchView} />
            </Section>
          )}

          <div className="hidden items-center justify-between gap-6 lg:flex">
            <p className="max-w-[48ch] text-sm text-muted">
              Posting makes the listing live straight away. Recipients see your address and phone number.
            </p>
            <Button type="submit" size="lg" icon={Send} loading={submitting} className="shrink-0">
              {submitting ? 'Posting' : 'Post donation'}
            </Button>
          </div>
        </div>

        <aside className="hidden lg:block" aria-label="Summary">
          <div className="sticky top-24">
            <SummaryCard data={summary} />
          </div>
        </aside>
      </div>

      {/* Mobile: compact summary above the submit button. */}
      <div className="fixed inset-x-0 bottom-0 z-30 border-t border-line bg-white/95 px-4 pt-2.5 pb-[max(0.75rem,env(safe-area-inset-bottom))] backdrop-blur-md lg:hidden">
        <SummaryBar data={summary} />
        <Button type="submit" block icon={Send} loading={submitting} className="mt-2.5 !h-12">
          {submitting ? 'Posting' : 'Post donation'}
        </Button>
      </div>
    </form>
  )
}
