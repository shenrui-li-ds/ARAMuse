// Use a matching Data Dragon champion/<id>.json directory and en_US/item.json.
import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const dir='Sources/MayhemCore/Resources/'
const read=f=>JSON.parse(readFileSync(f))
const {champions,version}=read(dir+'catalog.json')
const items=read(process.argv[3])
assert.equal(items.version,version)
const spells={}, haste={}
for(const {id} of champions){
 const doc=read(process.argv[2]+'/'+id+'.json')
 assert.equal(doc.version,version)
 const kit=doc.data[id].spells
 assert.equal(kit.length,4)
 spells[id]=kit.map(x=>x.cooldown)
}
for(const {id} of read(dir+'items.json')){
 const desc=items.data[id]?.description??''
 const flat=Number(desc.match(/<attention>(\d+)<\/attention> Ability Haste/)?.[1]??0)
 const ult=Number(desc.match(/Gain (\d+) Ultimate Ability Haste/)?.[1]??0)
 if(flat||ult) haste[id]=[flat,ult]
}
writeFileSync(dir+'cooldowns.json',JSON.stringify({version,spells,haste})+'\n')
