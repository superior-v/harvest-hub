import { loadAndCompile, loadLiteRt, Tensor } from '@litertjs/core'

/**
 * Runs the app's TFLite models in the browser with LiteRT (WebAssembly).
 * These are the same .tflite files the mobile app ships; nothing leaves the
 * device. Models load on first use and are then kept.
 */
type Model = Awaited<ReturnType<typeof loadAndCompile>>

export type ModelName = 'classifier' | 'freshness' | 'shelfLife' | 'dispatch'

const FILES: Record<ModelName, string> = {
  classifier: '/models/donation_classifier.tflite',
  freshness: '/models/harvest_hub_freshness_model.tflite',
  shelfLife: '/models/harvest_hub_shelf_life_model.tflite',
  dispatch: '/models/harvest_hub_dispatch_model.tflite',
}

let runtime: Promise<unknown> | null = null
const models = new Map<ModelName, Promise<Model>>()

function ensureRuntime() {
  runtime ??= loadLiteRt('/litert/')
  return runtime
}

export function loadModel(name: ModelName): Promise<Model> {
  let m = models.get(name)
  if (!m) {
    m = ensureRuntime().then(() => loadAndCompile(FILES[name], { accelerator: 'wasm' }))
    // A failed load must not be cached, or one bad network blip breaks ML
    // for the rest of the session.
    m.catch(() => models.delete(name))
    models.set(name, m)
  }
  return m
}

/** Starts loading models in the background so the first prediction is fast. */
export function warmUp(names: ModelName[]) {
  names.forEach((n) => void loadModel(n).catch(() => {}))
}

/** Runs one model on one float32 input and returns its first output. */
export async function infer(name: ModelName, data: Float32Array, shape: number[]): Promise<Float32Array> {
  const model = await loadModel(name)
  const input = new Tensor(data, shape)
  try {
    const results = await model.run(input)
    try {
      // Copy out before freeing: the typed array is a view on wasm memory.
      return Float32Array.from(results[0].toTypedArray() as Float32Array)
    } finally {
      results.forEach((t) => t.delete())
    }
  } finally {
    input.delete()
  }
}

export async function loadLabels(file: string): Promise<string[]> {
  const res = await fetch(`/models/${file}`)
  if (!res.ok) throw new Error(`Could not load ${file}`)
  return (await res.text())
    .split('\n')
    .map((l) => l.trim())
    .filter(Boolean)
}

/**
 * Draws an image (optionally centre-cropped) to 224×224 and returns its RGB
 * pixels as floats, transformed by `scale` (0–255 in).
 */
export function imageToInput(
  image: CanvasImageSource & { width: number; height: number },
  scale: (v: number) => number,
  cropFraction = 1,
): Float32Array {
  const size = 224
  const canvas = document.createElement('canvas')
  canvas.width = size
  canvas.height = size
  const ctx = canvas.getContext('2d', { willReadFrequently: true })!
  let sx = 0
  let sy = 0
  let sw = image.width
  let sh = image.height
  if (cropFraction < 1) {
    const side = Math.min(image.width, image.height) * cropFraction
    sx = (image.width - side) / 2
    sy = (image.height - side) / 2
    sw = sh = side
  }
  ctx.drawImage(image, sx, sy, sw, sh, 0, 0, size, size)
  const { data } = ctx.getImageData(0, 0, size, size)
  const out = new Float32Array(size * size * 3)
  for (let i = 0, j = 0; i < data.length; i += 4) {
    out[j++] = scale(data[i])
    out[j++] = scale(data[i + 1])
    out[j++] = scale(data[i + 2])
  }
  return out
}

export async function fileToBitmap(file: Blob): Promise<ImageBitmap> {
  return createImageBitmap(file)
}
