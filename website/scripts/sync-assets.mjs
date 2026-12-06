// Copies the things the site serves but does not own into public/:
//   - the four TFLite models and their label files, from the Flutter app's
//     assets (one source of truth for both apps)
//   - the LiteRT WebAssembly runtime, from node_modules
//   - the app logo
// Runs automatically before `npm run dev` and `npm run build`.
import { cpSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const repo = join(root, '..')
const pub = join(root, 'public')

const copies = [
  [join(repo, 'assets', 'ml'), join(pub, 'models')],
  [join(root, 'node_modules', '@litertjs', 'core', 'wasm'), join(pub, 'litert')],
  [join(repo, 'assets', 'images', 'logo.png'), join(pub, 'logo.png')],
  [join(repo, 'assets', 'images', 'app_logo.png'), join(pub, 'app-icon.png')],
]

for (const [from, to] of copies) {
  if (!existsSync(from)) {
    console.warn(`sync-assets: missing ${from}`)
    continue
  }
  mkdirSync(dirname(to), { recursive: true })
  cpSync(from, to, { recursive: true })
}
// The two tabular models were exported with a flexible batch size: their
// tensors are declared as [-1, N]. The browser runtime only accepts fixed
// shapes, so the web copies are pinned to a batch of one by rewriting each
// shape signature [-1, N] to [1, N]. The weights are untouched, and the
// originals in assets/ml (used by the mobile app) are not modified.
for (const name of [
  'harvest_hub_shelf_life_model.tflite',
  'harvest_hub_dispatch_model.tflite',
  'donation_classifier.tflite',
  'harvest_hub_freshness_model.tflite',
]) {
  const file = join(pub, 'models', name)
  if (!existsSync(file)) continue
  const buf = readFileSync(file)
  let patched = 0
  // A flatbuffer int32 vector of rank 2 to 4 that starts with -1 and whose
  // other dimensions are ordinary sizes: [-1, N] or [-1, H, W, C]. Weight
  // data cannot match this, because 0xFFFFFFFF is not a valid float weight.
  for (let i = 0; i + 8 <= buf.length; i += 4) {
    const rank = buf.readInt32LE(i)
    if (rank < 2 || rank > 4 || buf.readInt32LE(i + 4) !== -1) continue
    if (i + 4 + rank * 4 > buf.length) continue
    let plausible = true
    for (let d = 1; d < rank; d++) {
      const n = buf.readInt32LE(i + 4 + d * 4)
      if (n <= 0 || n > 4096) plausible = false
    }
    if (plausible) {
      buf.writeInt32LE(1, i + 4)
      patched++
    }
  }
  writeFileSync(file, buf)
  console.log(`sync-assets: pinned batch size in ${name} (${patched} tensors)`)
}

console.log('sync-assets: models, runtime and logo copied to public/')
