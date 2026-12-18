export type PrivacyMode = 'public' | 'friends' | 'ghost';

const BASE32 = '0123456789bcdefghjkmnpqrstuvwxyz';

/**
 * Encodes coordinates into a base32 geohash string of given precision.
 * Precision 6 corresponds to ~1.2km x 0.6km cells (neighborhood level).
 */
export function encodeGeohash(lat: number, lng: number, precision = 6): string {
  let idx = 0;
  let bit = 0;
  let evenBit = true;
  let geohash = '';
  let latMin = -90;
  let latMax = 90;
  let lngMin = -180;
  let lngMax = 180;

  while (geohash.length < precision) {
    if (evenBit) {
      const lngMid = (lngMin + lngMax) / 2;
      if (lng >= lngMid) {
        idx = idx * 2 + 1;
        lngMin = lngMid;
      } else {
        idx = idx * 2;
        lngMax = lngMid;
      }
    } else {
      const latMid = (latMin + latMax) / 2;
      if (lat >= latMid) {
        idx = idx * 2 + 1;
        latMin = latMid;
      } else {
        idx = idx * 2;
        latMax = latMid;
      }
    }
    evenBit = !evenBit;

    if (++bit === 5) {
      geohash += BASE32.charAt(idx);
      bit = 0;
      idx = 0;
    }
  }
  return geohash;
}

/**
 * Snaps coordinates to a coarse grid (~radiusMeters) so exact user locations
 * are never stored or broadcast on the public map (Privacy by Design).
 */
export function blurCoordinates(
  lat: number,
  lng: number,
  radiusMeters = 600,
): { lat: number; lng: number; geohash: string } {
  const latStep = radiusMeters / 111_320;
  const blurredLat = Math.round(lat / latStep) * latStep;

  const cosLat = Math.max(Math.cos((blurredLat * Math.PI) / 180), 0.1);
  const lngStep = radiusMeters / (111_320 * cosLat);
  const blurredLng = Math.round(lng / lngStep) * lngStep;

  return {
    lat: Number(blurredLat.toFixed(5)),
    lng: Number(blurredLng.toFixed(5)),
    geohash: encodeGeohash(blurredLat, blurredLng, 6),
  };
}

/**
 * Returns true if the user is under 18 in the current calendar year.
 */
export function isMinor(birthYear: number, currentYear = new Date().getFullYear()): boolean {
  return currentYear - birthYear < 18;
}

/**
 * Enforces minor safety rule: users under 18 cannot set visibility to 'public'.
 */
export function sanitizePrivacyMode(requested: PrivacyMode, birthYear: number): PrivacyMode {
  if (isMinor(birthYear) && requested === 'public') {
    return 'friends';
  }
  return requested;
}

export interface SafeZone {
  zone_id?: string;
  label: string;
  lat: number;
  lng: number;
  radius_meters: number;
}

/**
 * Computes Haversine distance in meters between two WGS84 coordinates.
 */
export function haversineMeters(
  lat1: number,
  lng1: number,
  lat2: number,
  lng2: number,
): number {
  const R = 6_371_000;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/**
 * Returns the first safe zone containing (lat, lng), or null if none match.
 */
export function findContainingSafeZone(
  lat: number,
  lng: number,
  zones: SafeZone[],
): SafeZone | null {
  for (const zone of zones) {
    if (haversineMeters(lat, lng, zone.lat, zone.lng) <= zone.radius_meters) {
      return zone;
    }
  }
  return null;
}
