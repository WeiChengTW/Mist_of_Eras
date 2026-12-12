import rows from '../data/landmark-index.json'
import { distanceMeters } from './coords'

/** App 內建的古蹟（landmarks.json 精簡版，由 scripts/sync_cms_stories.py index 產生）。 */
export type IndexedLandmark = {
  id: string
  name: string
  lat: number
  lng: number
  city?: string
  [key: string]: unknown
}

export const landmarkIndex = rows as IndexedLandmark[]
export const landmarkById = new Map(landmarkIndex.map((l) => [l.id, l]))

// ponytail: 線性掃描 3,550 筆，每次 <1ms；破十萬筆再改格點索引
export function nearbyLandmarks(lat: number, lng: number, radius = 200, excludeId?: string) {
  return landmarkIndex
    .filter((l) => l.id !== excludeId && Math.abs(l.lat - lat) < 0.01 && Math.abs(l.lng - lng) < 0.01)
    .map((l) => ({ ...l, distance: Math.round(distanceMeters({ lat, lng }, l)) }))
    .filter((l) => l.distance <= radius)
    .sort((a, b) => a.distance - b.distance)
}
