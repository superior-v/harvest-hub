import clsx from 'clsx'
import { AnimatePresence, motion } from 'motion/react'
import { CircleHelp, ImagePlus, Leaf, Loader2, Recycle, ScanSearch, TriangleAlert, X } from 'lucide-react'
import { useState, type DragEvent } from 'react'
import { HIGH_CONFIDENCE, SUPPORTED_ITEMS } from '../../lib/ml/freshness'
import { Pill } from '../ui'
import type { Analysis, Photo } from './shared'

export const MAX_PHOTOS = 3

const pct = (v: number) => `${Math.round(v * 100)}%`

function Row({
  icon: Icon,
  iconClass,
  children,
}: {
  icon: typeof Leaf
  iconClass: string
  children: React.ReactNode
}) {
  return (
    <div className="flex gap-3">
      <Icon className={clsx('mt-0.5 size-5 shrink-0', iconClass)} />
      <div className="min-w-0 text-sm leading-relaxed text-slate">{children}</div>
    </div>
  )
}

function Results({
  analysis,
  onUseSuggestion,
}: {
  analysis: Analysis
  onUseSuggestion: (category: string) => void
}) {
  if (analysis.status === 'idle') return null

  if (analysis.status === 'analysing') {
    return (
      <div className="flex items-center gap-3 text-sm font-semibold text-ink">
        <Loader2 className="size-5 shrink-0 animate-spin text-leaf" />
        <span>
          Analysing the photo
          <span className="block text-xs font-normal text-muted">
            The models run in this browser. The photo is not sent anywhere for this.
          </span>
        </span>
      </div>
    )
  }

  if (analysis.status === 'error') {
    return (
      <Row icon={TriangleAlert} iconClass="text-warn">
        <p className="font-semibold text-ink">The photo check could not run.</p>
        <p>Nothing was filled in. Enter the details below by hand.</p>
      </Row>
    )
  }

  const { classification: c, freshness: f, filledCategory, filledTitle } = analysis
  const spoiled = !!f && f.isSpoiled && f.confidence >= HIGH_CONFIDENCE

  return (
    <div className="space-y-3.5">
      {!c && (
        <Row icon={CircleHelp} iconClass="text-muted">
          <p className="font-semibold text-ink">Could not recognise this photo, so nothing was filled in.</p>
        </Row>
      )}

      {c && c.isConfident && (
        <Row icon={ScanSearch} iconClass="text-leaf">
          <p className="flex flex-wrap items-center gap-x-2 gap-y-1 font-semibold text-ink">
            Detected: {c.itemName}
            <Pill tone="green">{pct(c.confidence)} confident</Pill>
          </p>
          <p>
            {filledCategory ? `Category set to ${filledCategory}.` : `Looks like ${c.category}.`}
            {filledTitle && ` Title filled in as "${filledTitle}".`} Change either below if it is wrong.
          </p>
        </Row>
      )}

      {c && !c.isConfident && (
        <Row icon={CircleHelp} iconClass="text-wheat-deep">
          <p className="flex flex-wrap items-center gap-x-2 gap-y-1 font-semibold text-ink">
            Possibly {c.itemName}
            <Pill tone="grey">{pct(c.confidence)} confident</Pill>
          </p>
          <p>
            Not sure enough to fill anything in.{' '}
            <button
              type="button"
              onClick={() => onUseSuggestion(c.category)}
              className="font-semibold text-leaf underline underline-offset-2 hover:text-deep"
            >
              Use {c.category}
            </button>
          </p>
        </Row>
      )}

      {f && !spoiled && (
        <Row icon={f.isSpoiled ? TriangleAlert : Leaf} iconClass={f.isSpoiled ? 'text-warn' : 'text-leaf'}>
          <p className="flex flex-wrap items-center gap-x-2 gap-y-1 font-semibold text-ink">
            {f.isSpoiled ? 'May be past its best' : f.title}
            <Pill tone={f.isSpoiled ? 'amber' : 'green'}>{pct(f.confidence)} confident</Pill>
          </p>
          <p>
            {f.isSpoiled
              ? `The visual check saw possible decay (${f.fruit}) but is not sure enough to act on it. Check the food before posting.`
              : f.description}
          </p>
        </Row>
      )}

      {f && spoiled && (
        <div className="rounded-xl bg-clay-pale p-3.5">
          <Row icon={Recycle} iconClass="text-earth">
            <p className="flex flex-wrap items-center gap-x-2 gap-y-1 font-semibold text-ink">
              {f.title}
              <Pill tone="earth">{pct(f.confidence)} confident</Pill>
            </p>
            <p>
              The photo shows visible decay ({f.fruit}). This will be offered to farmers for compost, not to people.
            </p>
          </Row>
        </div>
      )}

      {!f && c?.isPerishable && (
        <Row icon={CircleHelp} iconClass="text-muted">
          <p>Freshness not assessed. The visual check only covers {SUPPORTED_ITEMS}.</p>
        </Row>
      )}
    </div>
  )
}

export function PhotoSection({
  photos,
  analysis,
  onAdd,
  onRemove,
  onUseSuggestion,
}: {
  photos: Photo[]
  analysis: Analysis
  onAdd: (files: File[]) => void
  onRemove: (id: string) => void
  onUseSuggestion: (category: string) => void
}) {
  const [over, setOver] = useState(false)
  const full = photos.length >= MAX_PHOTOS

  const drop = (e: DragEvent) => {
    e.preventDefault()
    setOver(false)
    if (!full) onAdd([...e.dataTransfer.files])
  }

  return (
    <div>
      <div className="flex flex-wrap gap-3">
        <AnimatePresence initial={false} mode="popLayout">
          {photos.map((p, i) => (
            <motion.div
              key={p.id}
              layout
              initial={{ opacity: 0, scale: 0.9 }}
              animate={{ opacity: 1, scale: 1 }}
              exit={{ opacity: 0, scale: 0.9 }}
              transition={{ duration: 0.2 }}
              className="relative size-24 shrink-0 sm:size-28"
            >
              <img
                src={p.url}
                alt={`Photo ${i + 1} of the donation`}
                className="size-full rounded-2xl border border-line object-cover"
              />
              {i === 0 && photos.length > 1 && (
                <span className="absolute bottom-1.5 left-1.5 rounded-md bg-ink/75 px-1.5 py-0.5 text-[10px] font-bold text-white">
                  Analysed
                </span>
              )}
              <button
                type="button"
                onClick={() => onRemove(p.id)}
                aria-label={`Remove photo ${i + 1}`}
                className="absolute -top-2.5 -right-2.5 flex size-11 items-center justify-center rounded-full"
              >
                <span className="flex size-7 items-center justify-center rounded-full bg-ink text-white shadow-card transition hover:bg-bad">
                  <X className="size-4" />
                </span>
              </button>
            </motion.div>
          ))}
        </AnimatePresence>

        {!full && (
          <label
            onDragOver={(e) => {
              e.preventDefault()
              setOver(true)
            }}
            onDragLeave={() => setOver(false)}
            onDrop={drop}
            className={clsx(
              'flex cursor-pointer items-center gap-4 rounded-2xl border-2 border-dashed px-5 transition duration-150',
              'focus-within:border-leaf focus-within:ring-2 focus-within:ring-leaf/20',
              photos.length === 0 ? 'min-h-32 flex-1 basis-full py-5' : 'h-24 min-w-40 flex-1 sm:h-28',
              over ? 'border-leaf bg-dew' : 'border-line bg-paper hover:border-leaf/50 hover:bg-dew/50',
            )}
          >
            <input
              type="file"
              accept="image/*"
              multiple
              className="sr-only"
              data-testid="photo-input"
              onChange={(e) => {
                onAdd([...(e.target.files ?? [])])
                e.target.value = ''
              }}
            />
            <span className="flex size-12 shrink-0 items-center justify-center rounded-xl bg-dew text-leaf">
              <ImagePlus className="size-6" />
            </span>
            <span className="min-w-0">
              <span className="block text-[15px] font-semibold text-ink">
                {photos.length === 0 ? 'Add a photo' : 'Add another'}
              </span>
              <span className="block text-sm text-muted">
                {photos.length === 0
                  ? 'Drop one here or choose a file. Up to 3. The first photo is checked to fill in the category and title.'
                  : `${MAX_PHOTOS - photos.length} more allowed`}
              </span>
            </span>
          </label>
        )}
      </div>

      <div aria-live="polite">
        <AnimatePresence initial={false}>
          {analysis.status !== 'idle' && (
            <motion.div
              key="results"
              initial={{ opacity: 0, height: 0 }}
              animate={{ opacity: 1, height: 'auto' }}
              exit={{ opacity: 0, height: 0 }}
              transition={{ duration: 0.25, ease: [0.25, 1, 0.5, 1] }}
              className="overflow-hidden"
            >
              <div className="mt-4 rounded-2xl bg-mist p-4" data-testid="analysis">
                <Results analysis={analysis} onUseSuggestion={onUseSuggestion} />
              </div>
            </motion.div>
          )}
        </AnimatePresence>
      </div>
    </div>
  )
}
