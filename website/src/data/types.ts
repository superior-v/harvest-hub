export type Role = 'donor' | 'recipient' | 'farmer'

export interface User {
  uid: string
  name: string
  email?: string
  role: Role
  /** NGOs only: where they are, how many people they feed, and how they have
   *  answered past dispatch offers. */
  lat?: number
  lng?: number
  capacity?: number
  organizationType?: string
  dispatchOffers?: number
  dispatchAccepts?: number
}

/** All times are epoch milliseconds. */
export interface RescueFields {
  safeUntil: number
  feedUntil: number | null
  compostUntil: number
}

export interface DispatchCandidate {
  recipientId: string
  name: string
  score: number
  etaMinutes: number
  distanceKm: number
  features?: Record<string, number>
}

export interface DispatchFields {
  queue: DispatchCandidate[]
  queueIds: string[]
  windowSec: number
  offerIndex: number
  offerStartedAt: number
  declinedBy: string[]
  acceptedBy: string | null
  acceptedByName: string | null
}

export type DonationStatus = 'available' | 'reserved' | 'completed'

export interface Donation {
  id: string
  donorId: string
  donorName: string
  donorPhone?: string
  title: string
  description: string
  category: string
  condition: string
  quantity: string
  location: string
  latitude?: number
  longitude?: number
  imageUrls: string[]
  status: DonationStatus
  createdAt: number
  cookedAt?: number
  dietaryTags: string[]
  allergenTags: string[]
  requestCount: number
  rescue?: RescueFields
  dispatch?: DispatchFields
}

export type NewDonation = Omit<Donation, 'id' | 'createdAt' | 'status' | 'requestCount'>

export type RequestStatus = 'pending' | 'approved' | 'rejected' | 'completed' | 'cancelled'

export interface PickupRequest {
  id: string
  donationId: string
  donationTitle: string
  donationCategory: string
  donorId: string
  donorName: string
  recipientId: string
  recipientName: string
  pickupAddress: string
  message: string
  status: RequestStatus
  viaDispatch?: boolean
  createdAt: number
}

export const FOOD_CATEGORIES = ['Food', 'Raw Produce', 'Cooked Meals'] as const
export const GOODS_CATEGORIES = ['Clothes', 'Books', 'Electronics', 'Furniture', 'Medicine', 'Other'] as const
export const FARMER_CATEGORIES = ['Organic Waste', 'Manure', 'Seeds'] as const
export const ALL_CATEGORIES = [...FOOD_CATEGORIES, ...GOODS_CATEGORIES, ...FARMER_CATEGORIES] as const

export const DIETARY_TAGS = ['Vegetarian', 'Non-Veg', 'Vegan', 'Halal', 'Gluten-Free', 'Dairy-Free']
export const ALLERGEN_TAGS = ['Contains Nuts', 'Contains Dairy', 'Contains Gluten', 'Contains Soy', 'Contains Seafood']
