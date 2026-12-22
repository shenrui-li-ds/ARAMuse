import {spawnSync} from 'node:child_process'
import assert from 'node:assert/strict'
const cards=['Magic Missile','Tank Engine','Critical Rhythm']
const game={activePlayer:{riotId:'player',currentGold:1200},allPlayers:[{riotId:'player',team:'ORDER',championName:'Jinx'}],gameData:{gameTime:42,gameMode:'KIWI'}}
const frame={lines:cards.map((text,i)=>({text,x:.31+i*.19,y:.41}))}
const commands=[{mode:'Demo'},{mode:'Manual',allies:['Aatrox'],offers:cards},{mode:'Live',game},frame,frame,
 {click:1,lines:[]},{lines:[]},{running:true,failed:true},{failed:true},{failed:true}]
const result=spawnSync(process.argv[2],[],{input:commands.map(x=>JSON.stringify(x)).join('\n')+'\n',encoding:'utf8'})
assert.equal(result.status,0,result.stderr || result.error?.message)
const rows=result.stdout.trim().split('\n').map(x=>JSON.parse(x))
assert.equal(rows.length,commands.length)
assert.equal(rows[0].allies[0],'Jinx')
assert.match(rows[0].buy,/./)
assert.equal(rows[1].allies[0],'Aatrox')
assert.equal(rows[2].gold,1200)
assert.equal(rows[3].offers[0],'')
assert.deepEqual(rows[4].offers,cards)
assert.deepEqual(rows[6].picks,['Tank Engine'])
assert.equal(rows[7].allies[0],'Jinx')
assert.equal(rows[9].allies[0],'')
console.log('Advisor smoke test passed')
