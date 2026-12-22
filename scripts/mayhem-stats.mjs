// Input: saved English OP.GG /lol/modes/aram-mayhem/<slug>/items HTML.
import {readFileSync,writeFileSync,existsSync} from 'node:fs'
import assert from 'node:assert/strict'
const dir='Sources/MayhemCore/Resources/'
const {champions,version}=JSON.parse(readFileSync(dir+'catalog.json'))
const patch=version.split('.').slice(0,2).join('.')
const result={},missing=[]
for(const {name,id} of champions){
  const slug=id.toLowerCase()
  const file=process.argv[2]+'/'+slug+'.items'
  const html=existsSync(file)?readFileSync(file,'utf8'):''
  const path='/lol/modes/aram-mayhem/'+slug+'/items'
  if(!html.includes('ARAM: Mayhem Build Patch '+patch+':') || !html.includes(path)){
    missing.push(slug);continue
  }
  const data=[...html.matchAll(/self\.__next_f\.push\((\[1,.*?\])\)<\/script>/gs)].map(m=>JSON.parse(m[1])[1]).join('')
  const rows={}
  for(const m of data.matchAll(/"data":(\[\{"ids":.*?\}\]),"mode":"aram_mayhem"/g)){
    if (!JSON.parse(m[1]).every(row=>row.ids.length===1 && row.metaItem)) continue
    for(const {ids,play,win_rate,pick_rate,metaItem} of JSON.parse(m[1])){
      if(ids.length!==1 || metaItem?.id!==ids[0] || !Number.isInteger(play) || play<1) continue
      assert([win_rate,pick_rate].every(x=>Number.isFinite(x)&&x>=0&&x<=100))
      const key=ids[0]===223084?3084:ids[0]
      if(!rows[key] || play>rows[key].games) rows[key]={games:play,win:+win_rate.toFixed(2),pick:+pick_rate.toFixed(2)}
    }
  }
  if(Object.keys(rows).length) result[id]=rows
  else missing.push(slug)
}
console.log(Object.keys(result).length,'champions',Object.values(result).reduce((n,r)=>n+Object.keys(r).length,0),'rows',missing.join(' '))
if(!process.argv.includes('--check')){
  assert(Object.keys(result).length>=160)
  writeFileSync(dir+'mayhem-stats.json',JSON.stringify({version,champions:result},null,1)+'\n')
}
