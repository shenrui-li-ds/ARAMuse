// Run from the repository root. Stage in an isolated Swift package before promotion.
import fs from 'node:fs'
import {join,resolve} from 'node:path'
import {execFile,execFileSync} from 'node:child_process'
import {promisify} from 'node:util'
import assert from 'node:assert/strict'
const run=promisify(execFile)
const args=process.argv.slice(2)
const read=p=>JSON.parse(fs.readFileSync(p))
const res='Sources/MayhemCore/Resources', installed=read(res+'/catalog.json').version
const argsCurl=['-fsSL','--proto','=https','--max-time','35','--retry','1']
const riot='https://ddragon.leagueoflegends.com'
const version=JSON.parse((await run('curl',[...argsCurl,riot+'/api/versions.json'])).stdout)[0]
assert(/^\d+\.\d+\.\d+$/.test(version))
const [year,minor]=version.split('.')
const patch=(Number(year)+10)+'.'+minor
console.log('Installed',installed,'Riot',version,'Mayhem',patch)
const cache=resolve('.build/patches',version)
fs.mkdirSync(cache,{recursive:true})
const exists=fs.existsSync
assert(args.every(s=>['--auto','--refresh','--apply','--fresh'].includes(s)), 'Unknown update flag')
const refresh=args.includes('--refresh')
assert(!args.includes('--apply') || (refresh && !args.includes('--auto')), 'Use --refresh --apply')
const automatic=args.includes('--auto')
const stamp=join(cache,'validated')
if (!refresh && !(automatic && (!exists(stamp) || Date.now()-fs.statSync(stamp).mtimeMs>7*86400000))) process.exit(0)
const stage=join(cache,'stage')
const base=join(stage,res)
const raw=join(cache,'inputs')
const cmd=(file,...params)=>execFileSync(process.execPath,[resolve('scripts',file+'.mjs'),...params],{cwd:stage,stdio:'inherit'})
async function fetchFile(url,path) {
  assert(/^https:\/\/(ddragon\.leagueoflegends\.com|op\.gg|arampick\.com|arammayhem\.com)\//.test(url))
  fs.mkdirSync(resolve(path,'..'),{recursive:true})
  if(exists(path)&& Date.now()-fs.statSync(path).mtimeMs<6*3600000 && !args.includes('--fresh')) return
  await run('curl',[...argsCurl,'-o',path+'.partial',url])
  fs.renameSync(path+'.partial',path)
}
async function pool(jobs){
 await Promise.all(Array.from({length:3},async()=>{
   while(jobs.length){
     let [url,path]=jobs.shift()
     if(exists(path)&&Date.now()-fs.statSync(path).mtimeMs<6*3600000&&!args.includes('--fresh'))continue
     await fetchFile(url,path)
     await new Promise(r=>setTimeout(r,310))
   }
 }))
}
const lock=join(cache,'running')
fs.mkdirSync(lock)
try {
 fs.mkdirSync(stage,{recursive:true})
 for(const f of ['Sources','Tests','Package.swift']) {
   const target=join(stage,f)
   fs.rmSync(target,{recursive:true,force:true})
   fs.cpSync(f,target,{recursive:true})
 }
 const cdn=riot+'/cdn/'+version
 const api=cdn+'/data/en_US/'
 const op='https://op.gg/lol/modes/aram-mayhem'
 await pool([[api+'champion.json',raw+'/may-champs.json'],[api+'item.json',raw+'/may-items.json'],[op,raw+'/may-op.html']])
 const champs=Object.keys(read(raw+'/may-champs.json').data)
 assert(champs.length>=170 && champs.every(id=>/^[a-zA-Z0-9]+$/.test(id)))
 const sprites=new Set(['champs','items'].flatMap(f=>Object.values(read(raw+'/may-'+f+'.json').data).map(v=>v.image.sprite)))
 await pool([...sprites].map(s=>{
   assert(/^(champion|item)\d+\.png$/.test(s))
   return [cdn+'/img/sprite/'+s,raw+'/may-'+s.replace('champion','sprite')]
 }))
 cmd('catalog',raw)
 cmd('items',raw)
 console.log('Refreshing cooldowns and OP.GG data')
 await pool(champs.flatMap(id=>{
   const slug=id.toLowerCase()
   return [[api+'champion/'+id+'.json',raw+'/kit/'+id+'.json'],[op+'/'+slug+'/augments',raw+'/'+slug+'.html'],[op+'/'+slug+'/items',raw+'/'+slug+'.items']]
 }))
 cmd('cooldowns',raw+'/kit',raw+'/may-items.json')
 cmd('augment-stats',raw)
 cmd('mayhem-stats',raw)
 // Supplemental grades require a patch-stamped export. Never relabel old grades.
 if(exists(cache+'/grades.jsonl')){
   assert(read(cache+'/grades-version.json').version===version)
   cmd('rankings',cache+'/grades.jsonl')
 } else if(version!==installed) {
   fs.writeFileSync(base+'/rankings.json',JSON.stringify({version,grades:{}}))
   console.warn('No current extra grades. Review staged data before release.')
 }
 const data='https://arammayhem.com/data/v1/'
 await pool(['index','augments','combos'].map(f=>[data+(f==='index'?'':'latest/')+f+'.json',raw+'/'+f+'.json']))
 {
   const host='arampick'
   const root='https://'+host+'.com/'
   const sitemap=join(raw,host+'.com.xml')
   await fetchFile(root+'sitemap-0.xml',sitemap)
   const pattern=/^en\/(champions|guides)\/[a-z0-9-]+\/$/
   const urls=[...fs.readFileSync(sitemap,'utf8').matchAll(/<loc>(.*?)<\/loc>/g)].map(m=>m[1]).filter(u=>u.startsWith(root)&&pattern.test(u.slice(root.length)))
   assert(urls.length>150)
   fs.mkdirSync(join(raw,host),{recursive:true})
   fs.writeFileSync(join(raw,host+'.list'),JSON.stringify(urls.map(u=>u.split('/').at(-2))))
   console.log(host,urls.length,'pages')
   await pool(urls.map(u=>[u,join(raw,host,u.split('/').at(-2))]))
 }
 cmd('guides',raw)
 const pack=read(base+'/guides.json')
 assert(read(base+'/catalog.json').version===version && pack.version===version)
 assert(Object.keys(pack.routes).length===champs.length,'Missing champion guides')
 if(exists(res+'/guides.json')) {
   const old=read(res+'/guides.json')
   assert(pack.dataDate>=old.dataDate,'Older community export')
   assert(old.guides.every(slug=>pack.guides.includes(slug)), 'Check guide changes')
   for(const slug of pack.guides) if(!old.guides.includes(slug))console.warn('New guide to review:',slug)
 }
 if(exists(res+'/guides.json')) assert(pack.entries.length>=read(res+'/guides.json').entries.length*0.9,'Combo coverage dropped. Review before updating.')
 execFileSync('swift',['test'],{cwd:stage,stdio:'inherit'})
 fs.writeFileSync(stamp,new Date().toISOString())
 console.log('Validated',base)
 if(args.includes('--apply')){
   assert(!automatic,'Scheduled checks never modify active data')
   const backup=join(cache,'previous-'+Date.now())
   fs.renameSync(res,backup)
   try{fs.renameSync(base,res)}catch(e){fs.renameSync(backup,res);throw e}
   console.log('Updated sources. Previous resources:',backup,'Run ./scripts/build.sh to install.')
 }
} finally {fs.rmdirSync(lock)}
