// Input is JSON Lines: [championID, {meta: {title: grade}, mob: {title: grade}}]
// Use the current patch's champion Mayhem tables only, never regular ARAM.
import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const base='Sources/MayhemCore/Resources/'
const {champions,augments,version}=JSON.parse(readFileSync(base+'catalog.json'))
const key=s=>s.toLowerCase().replace(/^quest: /,'').replace(/[^a-z0-9]/g,'')
const titles=new Map(augments.map(a=>[key(a.name),a.name]))
const grades={}
for(const line of readFileSync(process.argv[2],'utf8').trim().split('\n')){
  const [id,sources]=JSON.parse(line)
  assert(champions.some(c=>c.id===id)&&!grades[id])
  grades[id]={}
  for(const source of ['meta','mob']){
    const result={}
    for(const [name,tier] of Object.entries(sources[source]??{})){
      const title=titles.get(key(name))
      if(title && ['S+','S','A'].includes(tier)) result[title]=tier
    }
    if(Object.keys(result).length) grades[id][source]=result
  }
}
for(const src of ['meta','mob']){
  const rows=Object.values(grades).filter(x=>x[src])
  console.log(src,rows.length,rows.reduce((n,g)=>n+Object.keys(g[src]).length,0))
  assert(rows.length>150)
}
writeFileSync(base+'rankings.json',JSON.stringify({version,grades})+'\n')
