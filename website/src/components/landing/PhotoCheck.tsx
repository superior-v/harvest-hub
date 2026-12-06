import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import {
  CircleCheck,
  CircleDashed,
  CircleHelp,
  ImageUp,
  Loader2,
  PencilLine,
  RefreshCw,
  ShieldCheck,
  Sparkles,
  TriangleAlert,
  WandSparkles,
} from 'lucide-react'
import { useEffect, useId, useRef, useState, type DragEvent } from 'react'
import type { Classification } from '../../lib/ml/classifier'
import type { Freshness } from '../../lib/ml/freshness'
import { categoryIcon } from '../rescue'
import { Button, Eyebrow, Pill } from '../ui'

/**
 * "Try the photo check": the app's two image models, running on the
 * visitor's own photo in their browser. The ML modules are imported only
 * when a photo is chosen, so the landing page does not carry them.
 */
type Step = 'load' | 'classify' | 'freshness'

type Phase =
  | { kind: 'idle' }
  | { kind: 'working'; step: Step }
  | {
      kind: 'done'
      item: Classification | null
      freshness: Freshness | null
      supported: string
      threshold: number
    }
  | { kind: 'error'; message: string }

const STEP_LABEL: Record<Step, string> = {
  load: 'Loading the models into your browser',
  classify: 'Working out what is in the photo',
  freshness: 'Checking freshness',
}
const STEP_ORDER: Step[] = ['load', 'classify', 'freshness']

/** Classifier labels for the three fruits the freshness model covers (used only to word the explanation). */
const FRESHNESS_FRUIT_LABELS = new Set(['granny smith', 'banana', 'orange'])

function Row({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="py-3.5">
      <dt className="text-xs font-bold tracking-[0.08em] text-muted uppercase">{label}</dt>
      <dd className="mt-1.5 min-w-0 text-[15px] leading-relaxed text-ink">{children}</dd>
    </div>
  )
}

export default function PhotoCheck() {
  const [phase, setPhase] = useState<Phase>({ kind: 'idle' })
  const [preview, setPreview] = useState<string | null>(null)
  const [dragOver, setDragOver] = useState(false)
  const inputId = useId()
  const run = useRef(0)

  useEffect(() => () => void (preview && URL.revokeObjectURL(preview)), [preview])

  const analyse = async (file: File | undefined | null) => {
    if (!file) return
    if (!file.type.startsWith('image/')) {
      setPhase({ kind: 'error', message: 'That file is not an image. Choose a photo (JPEG, PNG or WebP).' })
      return
    }
    const id = ++run.current
    const current = () => run.current === id
    setPreview(URL.createObjectURL(file))
    setPhase({ kind: 'working', step: 'load' })
    let bitmap: ImageBitmap | null = null
    try {
      const [classifier, freshnessModule] = await Promise.all([
        import('../../lib/ml/classifier'),
        import('../../lib/ml/freshness'),
      ])
      bitmap = await createImageBitmap(file)
      if (!current()) return
      setPhase({ kind: 'working', step: 'classify' })
      const item = await classifier.classifyImage(bitmap)
      if (!current()) return
      setPhase({ kind: 'working', step: 'freshness' })
      const freshness = await freshnessModule.analyzeFreshness(bitmap, item)
      if (!current()) return
      setPhase({
        kind: 'done',
        item,
        freshness,
        supported: freshnessModule.SUPPORTED_ITEMS,
        threshold: classifier.CONFIDENT,
      })
    } catch (err) {
      console.error(err)
      if (current()) {
        setPhase({
          kind: 'error',
          message:
            'The check could not run. Either the photo could not be read or the models did not load. Check your connection and try again.',
        })
      }
    } finally {
      bitmap?.close()
    }
  }

  const reset = () => {
    run.current++
    setPreview(null)
    setPhase({ kind: 'idle' })
  }

  const onDrop = (e: DragEvent) => {
    e.preventDefault()
    setDragOver(false)
    void analyse(e.dataTransfer.files[0])
  }

  return (
    <div className="grid gap-10 lg:grid-cols-12 lg:gap-14">
      <div className="lg:col-span-5">
        <Eyebrow className="text-leaf">Try the photo check</Eyebrow>
        <h2 className="mt-3 text-3xl leading-[1.1] font-extrabold tracking-tight text-ink sm:text-4xl">
          Run the app's models on your own photo.
        </h2>
        <p className="mt-4 max-w-[52ch] leading-relaxed text-slate">
          When a donor adds a photo, two small models look at it on the device. Pick a photo of food and the same two
          models run here, in this browser tab.
        </p>

        <p className="mt-6 flex max-w-[52ch] gap-3 rounded-2xl bg-dew p-4 text-sm leading-relaxed text-forest">
          <ShieldCheck className="mt-0.5 size-5 shrink-0 text-leaf" />
          <span>
            <strong className="font-semibold">Your photo never leaves your device.</strong> The models are downloaded to
            your browser and run there. Nothing is uploaded.
          </span>
        </p>

        <h3 className="mt-8 text-base font-bold tracking-tight text-ink">What these models are, plainly</h3>
        <ul className="mt-3 max-w-[52ch] space-y-3 text-sm leading-relaxed text-slate">
          <li>
            <strong className="font-semibold text-ink">The item model is a general image classifier.</strong> It knows
            about a thousand everyday things and we map the food ones onto donation categories. It will name a pizza or
            a banana. It was not trained on regional dishes, so a biryani may come back as something else or as nothing.
          </li>
          <li>
            <strong className="font-semibold text-ink">The freshness model knows three fruits:</strong> apples, bananas
            and oranges, fresh or rotten. It has no answer for "something else", so the app only lets it speak when the
            first model agrees the photo shows one of those fruits.
          </li>
          <li>Either way the donor stays in charge of the form. The models suggest; they do not decide.</li>
        </ul>
      </div>

      <div className="lg:col-span-7">
        <div className="overflow-hidden rounded-3xl border border-line bg-white shadow-card">
          {phase.kind === 'idle' || (phase.kind === 'error' && !preview) ? (
            <label
              htmlFor={inputId}
              onDragOver={(e) => {
                e.preventDefault()
                setDragOver(true)
              }}
              onDragLeave={() => setDragOver(false)}
              onDrop={onDrop}
              className={clsx(
                'm-3 flex min-h-80 cursor-pointer flex-col items-center justify-center rounded-2xl border-2 border-dashed px-6 py-12 text-center transition duration-150 sm:m-4',
                'focus-within:border-leaf focus-within:ring-2 focus-within:ring-leaf/30 hover:border-leaf hover:bg-dew/50',
                dragOver ? 'border-leaf bg-dew' : 'border-line bg-paper',
              )}
            >
              <input
                id={inputId}
                type="file"
                accept="image/*"
                className="sr-only"
                onChange={(e) => void analyse(e.target.files?.[0])}
              />
              <span className="flex size-16 items-center justify-center rounded-2xl bg-white text-leaf shadow-card">
                <ImageUp className="size-7" strokeWidth={1.75} />
              </span>
              <span className="mt-5 font-display text-xl font-bold tracking-tight text-ink">
                Drop a photo of food here
              </span>
              <span className="mt-1.5 max-w-xs text-sm leading-relaxed text-slate">
                or choose one from your device. A single fruit, a vegetable or a plated dish works best.
              </span>
              <span className="mt-5 inline-flex h-11 items-center gap-2 rounded-xl bg-leaf px-5 text-[15px] font-semibold text-white shadow-[0_6px_16px_rgb(47_125_77/0.3)]">
                Choose a photo
              </span>
              {phase.kind === 'error' && (
                <span role="alert" className="mt-5 flex max-w-sm items-start gap-2 text-left text-sm font-medium text-bad">
                  <TriangleAlert className="mt-0.5 size-4 shrink-0" />
                  {phase.message}
                </span>
              )}
            </label>
          ) : (
            <div className="grid sm:grid-cols-[minmax(0,14rem)_1fr]">
              <div className="relative bg-mist">
                {preview && (
                  <img src={preview} alt="The photo you chose" className="aspect-square size-full max-h-72 object-cover sm:max-h-none sm:min-h-full" />
                )}
              </div>

              <div className="min-w-0 p-5 sm:p-6" aria-live="polite">
                <AnimatePresence mode="wait" initial={false}>
                  {phase.kind === 'working' && (
                    <motion.div key="working" initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} transition={{ duration: 0.2 }}>
                      <Eyebrow>Running on your device</Eyebrow>
                      <ol className="mt-4 space-y-3.5">
                        {STEP_ORDER.map((step) => {
                          const at = STEP_ORDER.indexOf(phase.step)
                          const i = STEP_ORDER.indexOf(step)
                          return (
                            <li
                              key={step}
                              className={clsx(
                                'flex items-center gap-3 text-[15px]',
                                i === at ? 'font-semibold text-ink' : i < at ? 'text-slate' : 'text-faint',
                              )}
                            >
                              {i < at ? (
                                <CircleCheck className="size-5 shrink-0 text-leaf" />
                              ) : i === at ? (
                                <Loader2 className="size-5 shrink-0 animate-spin text-leaf" />
                              ) : (
                                <CircleDashed className="size-5 shrink-0" />
                              )}
                              {STEP_LABEL[step]}
                            </li>
                          )
                        })}
                      </ol>
                      <p className="mt-5 text-sm leading-relaxed text-muted">
                        The first run downloads a few megabytes of models and takes a few seconds. After that it is quick.
                      </p>
                    </motion.div>
                  )}

                  {phase.kind === 'error' && (
                    <motion.div key="error" role="alert" initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}>
                      <Pill tone="red" icon={TriangleAlert}>
                        Could not check this photo
                      </Pill>
                      <p className="mt-3 text-[15px] leading-relaxed text-slate">{phase.message}</p>
                    </motion.div>
                  )}

                  {phase.kind === 'done' && (
                    <motion.div
                      key="done"
                      initial={{ opacity: 0, y: 10 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0 }}
                      transition={{ duration: 0.3, ease: [0.25, 1, 0.5, 1] }}
                    >
                      <Result {...phase} />
                    </motion.div>
                  )}
                </AnimatePresence>

                {phase.kind !== 'working' && (
                  <Button variant="outline" icon={RefreshCw} className="mt-5" onClick={reset}>
                    Try another photo
                  </Button>
                )}
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  )
}

function Result({
  item,
  freshness,
  supported,
  threshold,
}: {
  item: Classification | null
  freshness: Freshness | null
  supported: string
  threshold: number
}) {
  const pct = (v: number) => `${Math.round(v * 100)}%`

  if (!item) {
    return (
      <>
        <Pill tone="grey" icon={CircleHelp}>
          Nothing recognised
        </Pill>
        <h3 className="mt-3 text-2xl leading-tight font-bold tracking-tight text-ink">The model has no confident guess</h3>
        <p className="mt-2 text-[15px] leading-relaxed text-slate">
          No donation category reached even 20% of the model's probability, so the app would say nothing and leave the
          form for the donor to fill in.
        </p>
        <FreshnessBlock item={item} freshness={freshness} supported={supported} />
      </>
    )
  }

  const CategoryIcon = categoryIcon(item.category)
  return (
    <>
      <Eyebrow>Detected</Eyebrow>
      <h3 className="mt-1 text-3xl leading-tight font-extrabold tracking-tight text-ink">{item.itemName}</h3>
      <dl className="mt-3 divide-y divide-line border-y border-line">
        <Row label="Category">
          <span className="inline-flex items-center gap-2 font-semibold">
            <CategoryIcon className="size-4.5 text-leaf" />
            {item.category}
          </span>
        </Row>
        <Row label="Confidence">
          <div className="flex items-center gap-3">
            <span className="tabular font-display text-lg font-bold">{pct(item.confidence)}</span>
            <span className="relative h-2 min-w-0 flex-1 rounded-full bg-mist">
              <motion.span
                className={clsx('absolute inset-y-0 left-0 rounded-full', item.isConfident ? 'bg-leaf' : 'bg-warn')}
                initial={{ width: 0 }}
                animate={{ width: pct(item.confidence) }}
                transition={{ duration: 0.5, ease: [0.25, 1, 0.5, 1] }}
              />
              <span
                className="absolute -top-1 -bottom-1 w-0.5 rounded bg-ink/50"
                style={{ left: pct(threshold) }}
                title={`Needs ${pct(threshold)} to fill in the form`}
              />
            </span>
          </div>
          <p className="mt-1 text-xs text-muted">
            Share of the model's probability that falls in this category. The mark is the {pct(threshold)} it needs.
          </p>
        </Row>
        <Row label="In the app">
          {item.isConfident ? (
            <span className="flex gap-2">
              <WandSparkles className="mt-1 size-4 shrink-0 text-leaf" />
              <span>
                <strong className="font-semibold">Would fill in the form.</strong> Confident enough to set the item and
                category for the donor, who can still change them.
              </span>
            </span>
          ) : (
            <span className="flex gap-2">
              <PencilLine className="mt-1 size-4 shrink-0 text-warn" />
              <span>
                <strong className="font-semibold">Would only suggest it.</strong> Below {pct(threshold)}, the app shows
                this as a suggestion and leaves the form alone.
              </span>
            </span>
          )}
        </Row>
      </dl>
      <FreshnessBlock item={item} freshness={freshness} supported={supported} />
    </>
  )
}

function FreshnessBlock({
  item,
  freshness,
  supported,
}: {
  item: Classification | null
  freshness: Freshness | null
  supported: string
}) {
  if (freshness) {
    return (
      <div className={clsx('mt-4 rounded-2xl p-4', freshness.isSpoiled ? 'bg-bad-pale' : 'bg-dew')}>
        <p className={clsx('flex items-center gap-2 font-display text-lg font-bold', freshness.isSpoiled ? 'text-bad' : 'text-leaf')}>
          {freshness.isSpoiled ? <TriangleAlert className="size-5" /> : <Sparkles className="size-5" />}
          {freshness.title}
          <span className="tabular ml-auto text-sm font-bold">{Math.round(freshness.confidence * 100)}%</span>
        </p>
        <p className="mt-1 text-sm leading-relaxed text-slate">{freshness.description}</p>
      </div>
    )
  }
  return (
    <div className="mt-4 rounded-2xl bg-mist p-4">
      <p className="flex items-center gap-2 font-display text-lg font-bold text-ink">
        <CircleHelp className="size-5 text-muted" />
        Freshness not assessed
      </p>
      <p className="mt-1 text-sm leading-relaxed text-slate">
        {item?.isConfident && !FRESHNESS_FRUIT_LABELS.has(item.rawLabel.toLowerCase())
          ? `The freshness model only knows ${supported}. This looks like ${item.itemName.toLowerCase()}, so it stays silent rather than guess.`
          : item?.isConfident
            ? `This is one of the fruits the freshness model knows (${supported}), but it was not sure enough about this photo to call it fresh or spoiled.`
            : `The freshness model only knows ${supported}, and nothing confirmed that this photo shows one of them, so it gives no verdict.`}
      </p>
    </div>
  )
}
