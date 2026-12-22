// Rebuild from the matching English Data Dragon item file and item sprites.
import {readFileSync, writeFileSync, copyFileSync} from 'node:fs'
import {join} from 'node:path'
import assert from 'node:assert/strict'
const base = process.argv[2]
const dest = 'Sources/MayhemCore/Resources'
const {data, version} = JSON.parse(readFileSync(join(base,'may-items.json')))
assert.equal(version, JSON.parse(readFileSync(join(dest,'catalog.json'))).version)
const items = Object.entries(data).filter(([id,a])=>a.maps['12'] && +id < 770000)
  .map(([id,a])=>({id:+id, name:a.name, cost:a.gold.total, buy:a.gold.purchasable && a.inStore !== false,
    parts:(a.from??[]).map(Number), tags:a.tags, sprite:a.image.sprite,x:a.image.x,y:a.image.y}))
for (const sprite of new Set(items.map(i=>i.sprite))) {
  assert(/^item\d+\.png$/.test(sprite))
  copyFileSync(join(base,'may-'+sprite),join(dest,sprite))
}
writeFileSync(join(dest,'items.json'), '[\n'+items.map(a=>JSON.stringify(a)).join(',\n')+'\n]\n')
console.log(items.length,version)
