import {spawnSync} from 'node:child_process'
import assert from 'node:assert/strict'

const cards = ['Magic Missile', 'Tank Engine', 'Critical Rhythm']
const replacement = ['Magic Missile', 'Tank Engine', 'Recursion']
const first = ['Lich Brain', 'First-Aid Kit', 'Bolstered']
const next = ['Back To Basics', 'Archmage', 'Eureka']
const game = {
  activePlayer: {riotId: 'player', currentGold: 1200},
  allPlayers: [{riotId: 'player', team: 'ORDER', championName: 'Jinx'}],
  gameData: {gameTime: 42, gameMode: 'KIWI'}
}
function frame(names) {
  return {lines: names.map((text,i) => ({text, x: .31 + i*.19, y: .41}))}
}
const commands = [
  {mode: 'Demo'}, {mode: 'Manual', allies: ['Aatrox'], offers: cards},
  {mode: 'Live', game}, frame(cards), frame(cards),
  frame(replacement), frame(replacement), {click: 2, lines: []}, {lines: []},
  {running: true, failed: true}, {failed: true}, {failed: true},
  {mode:'Demo'}, {choose:0}, {mode:'Demo',resetDemo:true},
  {mode:'Live',game}, frame(first), frame(first),
  {...frame(first),click:1}, {lines:[]}, {lines:[]},
  frame(cards), frame(cards), {...frame(replacement),click:2}, frame(replacement),
  {...frame(next),click:2},frame(next),{click:1,lines:[]},{lines:[]},
  frame(first),frame(first),{click:0,lines:[]},{pause:true},{lines:[]}
]
const result = spawnSync(process.argv[2], [], {
  input: commands.map(x=>JSON.stringify(x)).join('\n')+'\n',
  encoding: 'utf8', timeout: 60000
})
assert.equal(result.status, 0, result.stderr || result.error?.message)
const rows = result.stdout.trim().split('\n').map(x=>JSON.parse(x))
assert.equal(rows.length, commands.length)
assert.equal(rows[0].allies[0], 'Jinx')
assert.match(rows[0].buy, /./)
const demo = rows[0]
assert.deepEqual(demo.bag,[1038,1001])
assert.equal(demo.shopping.next,3144)
assert.equal(demo.shopping.price,600)
assert.deepEqual(demo.shopping.path,[3032,3031,3072])
assert.deepEqual(demo.shopping.targets.slice(0,3).map(t=>t.id),demo.shopping.path)
assert.ok(demo.shopping.targets.every(t=>t.reason.length>0 && t.rates.length>0))
assert.equal(demo.cards[0].shopping.remaining,1700)
assert.match(demo.shopping.rates,/win.*pick.*games/)
assert.ok(demo.cards.every(c=>c.shopping.path.length===3 && c.rarity==='Gold'))
assert.notEqual(demo.cards[0].shopping.path[0],demo.cards[1].shopping.path[0])
assert.equal(rows[1].allies[0], 'Aatrox')
assert.equal(rows[2].gold, 1200)
assert.equal(rows[3].offers[0], '')
assert.deepEqual(rows[4].offers, cards)
assert.deepEqual(rows[5].offers, cards)
assert.deepEqual(rows[6].offers, replacement)
assert.equal(rows[6].cards[2].odds, '')
assert.deepEqual(rows[8].picks, ['Recursion'])
assert.equal(rows[9].allies[0], 'Jinx')
assert.equal(rows[11].allies[0], '')
assert.deepEqual(rows[11].bag,[])
assert.deepEqual(rows[11].shopping,{})
assert.deepEqual(rows[13].picks,['Critical Rhythm'])
assert.deepEqual(rows[14].offers,demo.offers)
assert.deepEqual(rows[14].picks,[])
assert.deepEqual(rows[19].picks,[]) // one missing frame is insufficient
assert.deepEqual(rows[20].picks,['First-Aid Kit'])
assert.deepEqual(rows[24].picks,['First-Aid Kit']) // reroll
assert.deepEqual(rows[25].picks,['First-Aid Kit']) // unconfirmed next round
assert.deepEqual(rows[26].picks,['First-Aid Kit','Recursion'])
assert.deepEqual(rows[26].offers,next)
assert.deepEqual(rows[28].picks,['First-Aid Kit','Recursion','Archmage'])
assert.deepEqual(rows.at(-1).picks,rows[28].picks) // pause clears pending click
console.log('Advisor smoke test passed')

const four = ['Nightstalking', 'With Haste', 'Arcane Axiom', 'BEES!!!']
function fourFrame(names) {
  return {lines: names.map((text,i)=>({text,x:.213+i*.191,y:.41}))}
}
const rerolled = [...four.slice(0,3), 'Critical Rhythm']
const sequence = [{game}, fourFrame(four), fourFrame(four), fourFrame(rerolled), fourFrame(rerolled),
  {click:3,lines:[]}, {lines:[]}, frame(cards), frame(cards)]
const fourResult = spawnSync(process.argv[2], [], {
  input: sequence.map(x=>JSON.stringify(x)).join('\n')+'\n', encoding:'utf8', timeout:60000
})
assert.equal(fourResult.status,0,fourResult.stderr)
const fourRows = fourResult.stdout.trim().split('\n').map(x=>JSON.parse(x))
assert.deepEqual(fourRows[2].offers,four)
assert.equal(fourRows[2].cards.length,4)
assert.equal(fourRows[4].best,3)
assert.deepEqual(fourRows[6].picks,['Critical Rhythm'])
assert.deepEqual(fourRows[8].offers,cards)
console.log('Four-card detection, reroll and pick passed')
