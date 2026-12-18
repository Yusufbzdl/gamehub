import test from 'node:test';
import assert from 'node:assert/strict';
import {
  blurCoordinates,
  encodeGeohash,
  findContainingSafeZone,
  haversineMeters,
  isMinor,
  sanitizePrivacyMode,
} from '../src/utils/privacy';

test('blurCoordinates snaps nearby points to the same coarse grid', () => {
  const a = blurCoordinates(41.0082, 28.9784, 600);
  const b = blurCoordinates(41.0085, 28.9786, 600);
  assert.equal(a.lat, b.lat);
  assert.equal(a.lng, b.lng);
  assert.equal(a.geohash, b.geohash);
  assert.equal(a.geohash.length, 6);
});

test('encodeGeohash produces valid base32 string', () => {
  const hash = encodeGeohash(41.0082, 28.9784, 6);
  assert.match(hash, /^[0-9b-hjkmnp-z]{6}$/);
});

test('minor users cannot select public privacy mode', () => {
  assert.equal(isMinor(2012, 2026), true);
  assert.equal(isMinor(2000, 2026), false);
  assert.equal(sanitizePrivacyMode('public', 2012), 'friends');
  assert.equal(sanitizePrivacyMode('ghost', 2012), 'ghost');
  assert.equal(sanitizePrivacyMode('public', 2000), 'public');
});

test('findContainingSafeZone detects points inside safe zone radius', () => {
  const zones = [
    { label: 'Ev', lat: 41.0082, lng: 28.9784, radius_meters: 300 },
  ];
  assert.equal(findContainingSafeZone(41.0083, 28.9785, zones)?.label, 'Ev');
  assert.equal(findContainingSafeZone(41.0200, 28.9784, zones), null);
  assert.ok(haversineMeters(41.0082, 28.9784, 41.0082, 28.9784) === 0);
});
