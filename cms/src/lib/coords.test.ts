// 執行：npx tsx src/lib/coords.test.ts
import assert from 'node:assert/strict'
import { distanceMeters, parseCoords } from './coords'

assert.deepEqual(parseCoords('https://www.google.com/maps/place/北門/@25.0476,121.5111,17z/data=!3d25.04765!4d121.51115'), { latitude: 25.04765, longitude: 121.51115 })
assert.deepEqual(parseCoords('https://www.google.com/maps/@25.0330,121.5654,15z'), { latitude: 25.033, longitude: 121.5654 })
assert.deepEqual(parseCoords('https://maps.google.com/?q=22.9908,120.2133'), { latitude: 22.9908, longitude: 120.2133 })
assert.deepEqual(parseCoords(' 25.04765, 121.51115 '), { latitude: 25.04765, longitude: 121.51115 })
assert.equal(parseCoords('臺北市中正區'), null)
assert.equal(parseCoords('99.1, 200.5'), null)
assert.ok(Math.abs(distanceMeters({ lat: 25.04765, lng: 121.51115 }, { lat: 25.04945, lng: 121.51115 }) - 200) < 2)
console.log('coords ok')
