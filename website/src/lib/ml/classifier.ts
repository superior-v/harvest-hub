import { CATEGORY_OF, DISPLAY_NAME } from './classTable'
import { imageToInput, infer, loadLabels } from './runtime'

export interface Classification {
  itemName: string
  category: string
  isPerishable: boolean
  /** Share of the model's probability that falls in `category` (0–1). */
  confidence: number
  rawLabel: string
  /** False means "a suggestion only": the form must not be changed. */
  isConfident: boolean
}

/** Category share needed before the app acts on a prediction. */
export const CONFIDENT = 0.45
/** Below this the prediction is noise and nothing is returned. */
export const MINIMUM = 0.2

const PERISHABLE = new Set(['Raw Produce', 'Cooked Meals', 'Food'])

/**
 * The label file carries a leading "background" line the model does not
 * predict. Without correcting for it every prediction is read one label off
 * (a banana comes out as "pineapple").
 */
export function labelOffset(labels: string[], outputLength: number): number {
  return labels.length === outputLength + 1 && labels[0]?.toLowerCase() === 'background' ? 1 : 0
}

function toProbabilities(out: Float32Array): Float32Array {
  let sum = 0
  let allPositive = true
  for (const v of out) {
    sum += v
    if (v < 0) allPositive = false
  }
  if (allPositive && Math.abs(sum - 1) < 0.05) return out
  let max = -Infinity
  for (const v of out) if (v > max) max = v
  const exps = out.map((v) => Math.exp(v - max))
  const z = exps.reduce((a, b) => a + b, 0)
  return exps.map((e) => e / z)
}

function displayName(raw: string): string {
  const friendly = DISPLAY_NAME[raw.toLowerCase()]
  if (friendly) return friendly
  return raw
    .split(' ')
    .map((w) => (w ? w[0].toUpperCase() + w.slice(1) : ''))
    .join(' ')
}

/**
 * Turns class probabilities into a donation category by summing probability
 * per category, so "pizza 30%, burrito 22%, potpie 12%" is a confident
 * "Cooked Meals" even though no single class dominates.
 */
export function interpret(
  probabilities: ArrayLike<number>,
  labels: string[],
  offset: number,
): Classification | null {
  const mass = new Map<string, number>()
  const best = new Map<string, number>()

  for (let i = 0; i < probabilities.length; i++) {
    const label = labels[i + offset]
    if (!label) continue
    const category = CATEGORY_OF[label.toLowerCase()]
    if (!category) continue
    const p = probabilities[i]
    mass.set(category, (mass.get(category) ?? 0) + p)
    const b = best.get(category)
    if (b === undefined || p > probabilities[b]) best.set(category, i)
  }

  let winner: string | null = null
  let winnerMass = 0
  for (const [category, m] of mass) {
    if (m > winnerMass) {
      winner = category
      winnerMass = m
    }
  }
  if (!winner || winnerMass < MINIMUM) return null

  const rawLabel = labels[best.get(winner)! + offset]
  const confidence = Math.min(1, winnerMass)
  return {
    itemName: displayName(rawLabel),
    category: winner,
    isPerishable: PERISHABLE.has(winner),
    confidence,
    rawLabel,
    isConfident: confidence >= CONFIDENT,
  }
}

let labelsPromise: Promise<string[]> | null = null

/** Classifies a photo. Averages the full frame with a centre crop. */
export async function classifyImage(image: ImageBitmap): Promise<Classification | null> {
  labelsPromise ??= loadLabels('labels.txt')
  const labels = await labelsPromise
  // MobileNetV2 expects pixels in [-1, 1].
  const scale = (v: number) => v / 127.5 - 1
  const views = [imageToInput(image, scale), imageToInput(image, scale, 0.75)]

  let summed: Float32Array | null = null
  for (const view of views) {
    const probs = toProbabilities(await infer('classifier', view, [1, 224, 224, 3]))
    if (!summed) summed = Float32Array.from(probs)
    else for (let i = 0; i < summed.length; i++) summed[i] += probs[i]
  }
  const avg = summed!.map((p) => p / views.length)
  return interpret(avg, labels, labelOffset(labels, avg.length))
}
