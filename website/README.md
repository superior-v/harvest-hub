# HarvestHub website

The web version of HarvestHub: a landing page and a working app for donors,
NGOs and farmers. It shares its rules, its data model and its ML models with
the Flutter app in the parent folder.

## Run it

```
npm install
npm run dev
```

`npm run dev` and `npm run build` first run `scripts/sync-assets.mjs`, which
copies the TFLite models from `../assets/ml`, the LiteRT WebAssembly runtime
from `node_modules`, and the logo into `public/`. Those copies are git-ignored.

Other commands: `npm test` (unit tests), `npm run build`, `npm run preview`.

## Demo mode and real data

With no configuration the site runs in **demo mode**: invented sample
organisations and donations, stored in this browser's localStorage. The
account menu switches between a donor, three NGOs and a farmer, and the bar at
the top can skip the clock forward to watch an offer pass down the queue or
food move from people to animal feed to compost. Open two windows to play
donor and NGO side by side; they stay in sync.

To use the real Firestore project, copy `.env.example` to `.env.local` and
fill it in. You need to register a **Web app** in the Firebase console first;
the Android key from `google-services.json` is not meant for browsers. The
Firebase backend (`src/data/firebaseStore.ts`) reads and writes the same
collections and fields as the mobile app.

## How it is organised

```
src/lib/rescue.ts      rescue cascade: people, animal feed, compost
src/lib/dispatch.ts    timed offers passed down a queue of NGOs
src/lib/matching.ts    ranks NGOs with the dispatch model + real reliability
src/lib/shelfLife.ts   shelf-life model plus food-safety rules
src/lib/ml/            the TFLite models, run in the browser with LiteRT
src/lib/clock.ts       the app clock (shiftable in demo mode)
src/data/              types, the Store interface, demo and Firebase backends
src/components/        UI kit, dispatch/rescue pieces, app shell
src/pages/             landing page, login, and the app screens
```

`rescue.ts`, `dispatch.ts`, `matching.ts`, `shelfLife.ts` and the ML gating
mirror the Dart files in `lib/core/services/`. If you change a rule in one
app, change it in the other. `src/lib/ml/classTable.ts` is generated from the
Dart classifier and should be regenerated, not edited.

## The models

All four models run on the visitor's device; photos are never uploaded for
analysis.

- **Item classifier**: a general ImageNet classifier mapped to donation
  categories. It is not a food-specific model.
- **Freshness**: knows only apples, bananas and oranges, so it is only
  consulted when the classifier confirms one of those.
- **Shelf life** and **dispatch**: small tabular models. Food-safety rules
  always override the shelf-life model. The dispatch model was trained on
  simulated scenarios.

The browser runtime needs fixed input shapes, so `sync-assets.mjs` pins the
web copies of the models to a batch size of one. The originals are untouched.
