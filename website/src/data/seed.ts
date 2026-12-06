import { buildDispatch } from '../lib/dispatch'
import { planRescue } from '../lib/rescue'
import type { DispatchCandidate, Donation, PickupRequest, User } from './types'

/**
 * Sample data for demo mode. Every organisation and person here is invented.
 * Times are relative to the moment the demo is first opened, so there is
 * always a live offer and food at every stage of the rescue cascade.
 */
const MIN = 60_000
const HOUR = 60 * MIN

export const DEMO_USERS: User[] = [
  { uid: 'donor-lakshmi', name: 'Lakshmi Mess', email: 'kitchen@lakshmimess.example', role: 'donor', lat: 13.0213, lng: 80.204 },
  {
    uid: 'ngo-marina',
    name: 'Marina Community Kitchen',
    email: 'hello@marinakitchen.example',
    role: 'recipient',
    organizationType: 'Community kitchen',
    lat: 13.0331,
    lng: 80.2146,
    capacity: 120,
    dispatchOffers: 14,
    dispatchAccepts: 12,
  },
  {
    uid: 'ngo-guindy',
    name: 'Guindy Food Bank',
    email: 'desk@guindyfoodbank.example',
    role: 'recipient',
    organizationType: 'Food bank',
    lat: 13.0102,
    lng: 80.1859,
    capacity: 200,
    dispatchOffers: 9,
    dispatchAccepts: 8,
  },
  {
    uid: 'ngo-adyar',
    name: 'Adyar Night Shelter',
    email: 'team@adyarshelter.example',
    role: 'recipient',
    organizationType: 'Shelter',
    lat: 13.0067,
    lng: 80.2206,
    capacity: 60,
    dispatchOffers: 6,
    dispatchAccepts: 3,
  },
  { uid: 'farmer-velu', name: "Velu's Farm", email: 'velu@farm.example', role: 'farmer', lat: 12.9977, lng: 80.0972 },
]

const queue: DispatchCandidate[] = [
  { recipientId: 'ngo-marina', name: 'Marina Community Kitchen', score: 71.4, etaMinutes: 11, distanceKm: 1.74 },
  { recipientId: 'ngo-guindy', name: 'Guindy Food Bank', score: 66.9, etaMinutes: 12, distanceKm: 2.31 },
  { recipientId: 'ngo-adyar', name: 'Adyar Night Shelter', score: 48.2, etaMinutes: 13, distanceKm: 2.42 },
]

export function seedDonations(now: number): Donation[] {
  const donor = { donorId: 'donor-lakshmi', donorName: 'Lakshmi Mess', donorPhone: '+91 90000 00000' }
  const here = { location: 'Ekkatuthangal, Chennai', latitude: 13.0213, longitude: 80.204 }
  const base = { ...donor, ...here, imageUrls: [], requestCount: 0, status: 'available' as const, allergenTags: [] as string[] }

  const food = (
    id: string,
    title: string,
    category: string,
    quantity: string,
    description: string,
    postedAgo: number,
    safeFor: number,
    tags: string[] = ['Vegetarian'],
    opts: { spoiled?: boolean; condition?: string } = {},
  ): Donation => {
    const createdAt = now - postedAgo
    return {
      ...base,
      id,
      title,
      category,
      quantity,
      description,
      condition: opts.condition ?? 'Fresh / New',
      createdAt,
      cookedAt: category === 'Raw Produce' ? undefined : createdAt - 30 * MIN,
      dietaryTags: tags,
      rescue: planRescue({
        category,
        safeUntil: now + safeFor,
        dietaryTags: tags,
        spoiled: opts.spoiled,
        now: createdAt,
      })!,
    }
  }

  const biryani = food(
    'demo-biryani',
    'Vegetable biryani, 40 portions',
    'Cooked Meals',
    '40 portions',
    'Left over from a lunch order. Packed in two steel containers, still warm.',
    40_000,
    1.6 * HOUR,
  )
  biryani.dispatch = buildDispatch(queue, 1.6, now - 40_000)!

  const idli = food(
    'demo-idli',
    'Idli and sambar for 25',
    'Cooked Meals',
    '25 plates',
    'Breakfast surplus. Sambar in a sealed bucket.',
    50 * MIN,
    0.5 * HOUR,
  )
  idli.status = 'reserved'
  idli.requestCount = 1
  idli.dispatch = {
    ...buildDispatch(queue, 1.4, now - 50 * MIN)!,
    acceptedBy: 'ngo-guindy',
    acceptedByName: 'Guindy Food Bank',
    offerIndex: 1,
    declinedBy: ['ngo-marina'],
  }

  const goods = (id: string, title: string, category: string, quantity: string, description: string, postedAgo: number): Donation => ({
    ...base,
    id,
    title,
    category,
    quantity,
    description,
    condition: 'Good',
    createdAt: now - postedAgo,
    dietaryTags: [],
  })

  return [
    biryani,
    idli,
    food('demo-tomato', 'Tomatoes, 12 kg', 'Raw Produce', '12 kg', 'Ripe, a few soft ones. Two crates.', 3 * HOUR, 20 * HOUR),
    food('demo-bread', 'Sandwich bread, 30 loaves', 'Food', '30 loaves', 'Baked this morning, sealed in bags.', 2 * HOUR, 30 * HOUR),
    food('demo-curdrice', 'Curd rice, 15 portions', 'Cooked Meals', '15 portions', 'From last night. Kept covered at room temperature.', 5 * HOUR, -2 * HOUR),
    food('demo-greens', 'Spinach and coriander', 'Raw Produce', '8 bunches', 'Wilting but not spoiled.', 30 * HOUR, -6 * HOUR),
    food('demo-chicken', 'Chicken curry, 10 portions', 'Cooked Meals', '10 portions', 'Past its safe window.', 4 * HOUR, -1 * HOUR, ['Non-Veg']),
    food('demo-banana', 'Overripe bananas', 'Raw Produce', '6 kg', 'Flagged as spoiled by the photo check.', 20 * MIN, 0, ['Vegetarian'], {
      spoiled: true,
      condition: 'Fair',
    }),
    goods('demo-jackets', 'Winter jackets, assorted sizes', 'Clothes', '14 pieces', 'Washed and folded. Mostly adult sizes.', 26 * HOUR),
    goods('demo-books', 'School textbooks, classes 6 to 10', 'Books', '60 books', 'State board, last year’s edition.', 49 * HOUR),
    goods('demo-peels', 'Vegetable peels and trimmings', 'Organic Waste', '15 kg', 'Daily kitchen waste, no cooked food or meat.', 90 * MIN),
    goods('demo-seeds', 'Tomato and chilli seeds', 'Seeds', '40 packets', 'Saved from last season.', 70 * HOUR),
  ]
}

export function seedRequests(now: number): PickupRequest[] {
  return [
    {
      id: 'demo-req-idli',
      donationId: 'demo-idli',
      donationTitle: 'Idli and sambar for 25',
      donationCategory: 'Cooked Meals',
      donorId: 'donor-lakshmi',
      donorName: 'Lakshmi Mess',
      recipientId: 'ngo-guindy',
      recipientName: 'Guindy Food Bank',
      pickupAddress: 'Ekkatuthangal, Chennai',
      message: 'Accepted via priority dispatch',
      status: 'approved',
      viaDispatch: true,
      createdAt: now - 46 * MIN,
    },
  ]
}
