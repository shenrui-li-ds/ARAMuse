// Import factual relationships only. Never evaluate page scripts or ingest guide prose.
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {join} from 'node:path'
const dir=process.argv[2], res='Sources/MayhemCore/Resources/'
const read=f=>JSON.parse(fs.readFileSync(f))
const {version,champions,augments}=read(res+'catalog.json')
const [year,minor]=version.split('.'), patch=(+year+10)+'.'+minor
const entities=s=>s.replace(/&(?:#39|apos|#x27);/gi,"'").replaceAll('&amp;','&').replaceAll('’',"'").trim()
const key=s=>entities(s).normalize('NFD').toLowerCase().replace(/^quest:\s*/,'').replace(/[^a-z0-9]/g,'')
const heroes=new Map(champions.flatMap(c=>[c.name,c.id].map(x=>[key(x),c])))
const cards=new Map(augments.map(c=>[key(c.name),c]))
const items=new Set(read(res+'items.json').filter(i=>i.buy && ![226668,228002,223069].includes(i.id)).map(i=>i.id))
const routes={},combos=[],singles={},seen=new Set(),rejected={},guides=[]
const reject=(reason,file)=>{(rejected[reason]??=[]).push(file)}
function *pages(host){
 const root=join(dir,host)
 const files=fs.existsSync(root+'.list')?read(root+'.list'):fs.readdirSync(root)
 for (const f of files.sort()){
   assert(/^[a-z0-9-]+$/.test(f))
   if(!fs.existsSync(join(root,f))){reject('missing',f);continue}
   const html=fs.readFileSync(join(root,f),'utf8').replace(/ data-astro-cid-\w+/g,'')
   if(html.match(/>Patch (\d+\.\d+)\b/i)?.[1]!==patch){reject('patch',f);continue}
   yield [f,html]
 }
}
for (const [f,html] of pages('arampick')){
 if(html.includes('class="concept"')===false){guides.push(f);continue}
 const c=heroes.get(key(html.match(/<h1>([^<]+)/)?.[1]??''))
 if(!c||c.id.toLowerCase()!==f){reject('champion',f);continue}
 for(const section of html.matchAll(/<section class="concept" id="(c\d+)">(.*?)<\/section>/gs)){
   const body=section[2]
   const types=[...body.matchAll(/href="\/en\/builds\/([a-z-]+)\//g)].map(m=>m[1])
   const shared=routes[c.name]?.find(b=>b.id===f+"-"+body.match(/class="same-build".*?href="#(c\d+)"/)?.[1])
   const path=shared?.items??[...body.matchAll(/src="\/img\/item\/(\d+)\.webp/g)].map(m=>+m[1]).filter(x=>items.has(x))
   const traps=[...(body.match(/Trap augments<\/b>(.*?)<\/p>/s)?.[1]??'').matchAll(/<a [^>]*>([^<]+)<\/a>/g)].map(m=>cards.get(key(m[1]))?.name).filter(Boolean)
   const likes=[]
   for(const group of body.matchAll(/<span class="rar \w+">(\w+)<\/span><ul>(.*?)<\/ul>/gs)){
     for(const m of group[2].matchAll(/<b>([^<]+)<\/b>/g)){
       const a=cards.get(key(m[1]))
       if(a?.rarity===group[1]&&!traps.includes(a.name))likes.push(a.name)
     }
   }
   const skill=shared?.skill??body.match(/class="sk-key k-([QWE])"/)?.[1]??''
   if(!path.length||!likes.length){reject('incomplete',f);continue}
   const name=entities(body.match(/<h2>(.*?)<\/h2>/)[1])
   ;(routes[c.name]??=[]).push({id:f+'-'+section[1],name,types,items:path,traps,likes,skill})
 }
}
// Data: arammayhem.com (CC BY 4.0). Join the unversioned combo rows
// to the same release's index and augment IDs, then check the OP.GG catalog.
const index=read(join(dir,'index.json')), pool=read(join(dir,'augments.json')), library=read(join(dir,'combos.json'))
assert(index.latestPatch===patch && pool.meta.patch===patch && index.releaseId &&
       index.releaseId===library.meta.releaseId && index.releaseId===pool.meta.releaseId)
const dataDate=pool.meta.statsDate
const aliases={}
for (const a of pool.rows) {
 const card=cards.get(key(a.name.en))
 if(card && !a.retiredPatch && card.rarity.toLowerCase()===a.rarity)aliases[a.augmentId]=card.name
}
for(const row of library.rows){
 const f=row.url.match(/^https:\/\/arammayhem\.com\/combo\/([a-z0-9-]+)\/$/)?.[1]
 const c=heroes.get(key(row.championId))
 const a=row.augmentIds.map((id,i)=>{
   const name=cards.get(key(row.augmentNames[i].en))?.name
   if(!name)return
   if(aliases[id]===name)return name
   // Recent additions can be absent from the pick-rate export. Require
   // a matching ID and current catalog name, never infer a partial combo.
   if(!pool.rows.some(x=>x.augmentId===id)&&key(id)===key(name)){aliases[id]=name;return name}
 })
 if(!f||!c||!a.length||a.includes(undefined)){reject('unknown',row.url);continue}
 if(a.length>4){reject('overFour',f);continue}
 const sig=c.id+'|'+a.slice().sort().join('|')
 if(seen.has(sig)||new Set(a).size!==a.length){reject('duplicate',f);continue}
 seen.add(sig)
 if(a.length===1){(singles[c.name]??=[]).push(a[0]);continue}
 combos.push({slug:f,hero:c.name,cards:a})
}
const all=Object.values(routes).flat()
const counts={patch,champions:Object.keys(routes).length,paths:all.length,traps:all.reduce((n,b)=>n+b.traps.length,0),combos:combos.length,heroes:new Set(combos.map(c=>c.hero)).size,singles:Object.values(singles).flat().length,guides}
console.log(counts,Object.fromEntries(Object.entries(rejected).map(([k,v])=>[k,v.length])))
fs.writeFileSync(join(dir,'report.json'),JSON.stringify({counts,rejected},null,2))
assert(counts.champions>=170 && counts.paths>=300 && counts.traps>=500 && counts.combos>100 && guides.length>=6)
fs.writeFileSync(res+'guides.json',JSON.stringify({version,patch,dataDate,aliases,routes,entries:combos,singles,guides,attribution:"Data: arammayhem.com",license:library.licenseUrl})+'\n')
