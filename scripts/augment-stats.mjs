import {readFileSync, writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const dir='Sources/MayhemCore/Resources/'
const {version, champions, augments}=JSON.parse(readFileSync(dir+'catalog.json'))
const patch=version.split('.').slice(0,2).join('.')
const snapshot={version, champions:{}}
let count=0
for(const {id} of champions) {
  const slug=id.toLowerCase()
  const html=readFileSync(process.argv[2]+'/'+slug+'.html','utf8')
  assert(html.includes('ARAM: Mayhem Build Patch '+patch+':') && html.includes('/lol/modes/aram-mayhem/'+slug+'/augments'),slug)
  const data=[...html.matchAll(/self\.__next_f\.push\((\[1,.*?\])\)<\/script>/gs)].map(m=>JSON.parse(m[1])[1]).join('')
  const line=data.split('\n').find(l=>l.includes('"performance":') && l.includes('"popular":') && l.includes('"rarity":'))
  assert(line,id)
  const table=JSON.parse(line.slice(line.indexOf(':')+1))[3].data
  const rows={}
  for(const {name,tier,popular,rarity} of table){
    if(!name || !(popular>0)) continue
    const title=name.trim()
    if(!augments.some(a=>a.name===title && a.rarity===({1:'Silver',4:'Gold',8:'Prismatic'})[rarity])) continue
    assert(Number.isInteger(tier)&&tier>=0&&tier<=5&&Number.isFinite(popular))
    rows[title]={tier,popular}
  }
  assert(Object.keys(rows).length>0,id)
  count+=Object.keys(rows).length
  snapshot.champions[id]=rows
}
console.log(champions.length,count)
writeFileSync(dir+'augment-stats.json',JSON.stringify(snapshot)+'\n')
