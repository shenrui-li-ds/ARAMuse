// Offline import. Never execute HTML or load a page in the app.
import { readFileSync, writeFileSync, copyFileSync } from 'node:fs'
import { strict as assert } from 'node:assert'
import { join } from 'node:path'

const source = process.argv[2]
const dest = 'Sources/MayhemCore/Resources'
const read = file => readFileSync(join(source, file), 'utf8')
const { version, data } = JSON.parse(read('may-champs.json'))
const champions = Object.values(data).map(({ name, id, tags, image, stats }) => ({
  name, id, tags, range: stats.attackrange, sprite: image.sprite, x: image.x, y: image.y
}))
const page = read('may-op.html')
assert(page.includes('/lol/'+version+'/champion/'), 'Patch mismatch')
const payload = [...page.matchAll(/self\.__next_f\.push\((\[1,.*?\])\)<\/script>/gs)]
  .map(m => JSON.parse(m[1])[1]).join('').split('\n').find(line => line.includes('"performance":') && line.includes('"rarity":'))
const table = JSON.parse(payload.slice(payload.indexOf(':')+1))[3].data
const augments = table.filter(a => a.rarity && a.name && a.name !== '???').map(a => {
  const rarity = ({1:'Silver', 4:'Gold', 8:'Prismatic'})[a.rarity]
  const featured = a.champion_ids.map(c=>data[Object.keys(data).find(k=>Number(data[k].key)===c.id)]?.name).filter(Boolean)
  assert(rarity && a.tier >= 0 && a.tier <= 5)
  return { name: a.name.trim(), rarity, tier:a.tier, featured }
})
assert(champions.length >= 170 && augments.length >= 245)
assert.equal(new Set(augments.map(a=>a.name)).size, augments.length)
for (const sprite of new Set(champions.map(c=>c.sprite))) {
  assert(/^champion\d+\.png$/.test(sprite))
  copyFileSync(join(source, sprite.replace('champion','may-sprite')),join(dest, sprite))
}
writeFileSync(join(dest, 'catalog.json'), JSON.stringify({ version, champions, augments }, null, 1)+'\n')
console.log(version,champions.length,'champions,',augments.length,'augments')
