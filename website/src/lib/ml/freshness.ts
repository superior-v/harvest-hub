import { imageToInput, infer, loadLabels } from './runtime'

export interface Freshness {
  fruit: string
  isSpoiled: boolean
  confidence: number
  title: string
  description: string
}

/**
 * The freshness model knows exactly three fruits, each fresh or rotten, and
 * has no "something else" class: a pizza scores about 84% "rotten apple".
 * A verdict is only given when there is independent evidence the photo is
 * one of those fruits. Mirrors freshness_detector_service.dart.
 */
export const SUPPORTED_ITEMS = 'apples, bananas and oranges'

const FRUIT_FOR_ITEM_LABEL: Record<string, string> = {
  'granny smith': 'apple',
  banana: 'banana',
  orange: 'orange',
}

/** Confidence needed when the item classifier has confirmed the fruit. */
export const CONFIRMED = 0.6
/** Confidence needed when the item classifier could not identify the photo. */
export const UNCONFIRMED = 0.92
/** At or above this a verdict is acted on (condition, spoilage warning). */
export const HIGH_CONFIDENCE = 0.75

export function assess(
  probabilities: ArrayLike<number>,
  labels: string[],
  item?: { rawLabel: string; isConfident: boolean } | null,
): Freshness | null {
  const fresh: Record<string, number> = {}
  const rotten: Record<string, number> = {}
  for (let i = 0; i < probabilities.length && i < labels.length; i++) {
    const label = labels[i].toLowerCase()
    const fruit = label.includes('apple')
      ? 'apple'
      : label.includes('banana')
        ? 'banana'
        : label.includes('orange')
          ? 'orange'
          : null
    if (!fruit) continue
    const bucket = label.startsWith('rotten') ? rotten : fresh
    bucket[fruit] = (bucket[fruit] ?? 0) + probabilities[i]
  }

  let top: string | null = null
  let topMass = 0
  for (const fruit of new Set([...Object.keys(fresh), ...Object.keys(rotten)])) {
    const m = (fresh[fruit] ?? 0) + (rotten[fruit] ?? 0)
    if (m > topMass) {
      topMass = m
      top = fruit
    }
  }
  if (!top) return null

  const isSpoiled = (rotten[top] ?? 0) > (fresh[top] ?? 0)
  const confidence = isSpoiled ? rotten[top] : fresh[top]

  const confident = item?.isConfident ?? false
  const confirmed = confident ? FRUIT_FOR_ITEM_LABEL[item!.rawLabel.toLowerCase()] : undefined
  if (confident && !confirmed) return null // confidently something else
  if (confirmed) {
    if (confirmed !== top || confidence < CONFIRMED) return null
  } else if (confidence < UNCONFIRMED) {
    return null
  }

  const name = top[0].toUpperCase() + top.slice(1)
  return {
    fruit: name,
    isSpoiled,
    confidence,
    title: isSpoiled ? 'Spoilage detected' : 'Looks fresh',
    description: isSpoiled
      ? `Visible decay detected (${name}). Not suitable for people; it will be offered for compost instead.`
      : `${name} looks fresh in this photo.`,
  }
}

let labelsPromise: Promise<string[]> | null = null

export async function analyzeFreshness(
  image: ImageBitmap,
  item?: { rawLabel: string; isConfident: boolean } | null,
): Promise<Freshness | null> {
  // A confident "this is a pizza" settles it before the model even runs.
  if (item?.isConfident && !FRUIT_FOR_ITEM_LABEL[item.rawLabel.toLowerCase()]) return null
  labelsPromise ??= loadLabels('freshness_labels.txt')
  const labels = await labelsPromise
  // This model rescales internally, so it takes raw 0–255 pixels.
  const input = imageToInput(image, (v) => v)
  const out = await infer('freshness', input, [1, 224, 224, 3])
  return assess(out, labels, item)
}
