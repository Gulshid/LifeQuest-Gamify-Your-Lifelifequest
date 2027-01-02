import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'

const db=new PGlite()
const u='00000000-0000-0000-0000-000000000001',other=u.slice(0,-1)+'2'
await db.exec(`create schema auth;create role authenticated;create role anon; create table auth.users(id uuid primary key); insert into auth.users values('${u}'),('${other}');create function auth.uid() returns uuid language sql as $$select current_setting('app.id')::uuid$$;set app.id='${u}';`)
await db.exec(fs.readFileSync("tool/social/phase5_fixture.sql","utf8"))
import assert from 'node:assert/strict'
try{
const sql=fs.readFileSync('supabase/phase6.sql','utf8')
await db.exec(sql);await db.exec(sql)
for(const row of (await db.query(fs.readFileSync('supabase/check_phase6.sql','utf8'))).rows)assert.equal(row.result,'PASS',row.label)
const third=u.slice(0,-1)+'3',fourth=u.slice(0,-1)+'4'
await db.exec(`insert into auth.users values('${third}'),('${fourth}');set role authenticated`)
const call=async(who,action='view',val='')=>{
 await db.exec(`set app.id='${who}'`)
 return (await db.query('select public.lifequest_social($1,$2) as data',[action,val])).rows[0].data
}
await assert.rejects(db.exec('select * from lq6.player'))
const a=(await call(u,'profile','Nova')).me.tag
const b=(await call(other,'profile','Luna')).me.tag
await call(third,'profile','Moss')
await call(u,'request',b)
await assert.rejects(call(u,'accept',b))
assert.equal((await call(other,'accept',a)).friends[0].status,'Friends')
const code=(await call(u,'create','Sky')).guild.code
await call(u,'invite',b)
assert.ok((await call(other)).inbox[0].includes(code))
assert.equal((await call(other,'join',code)).guild.code,null)
await assert.rejects(call(other,'kick',a))
assert.equal((await call(third)).guild,null)
const today=new Date().toISOString().slice(0,10)
async function hit(id,n){
 await call(id)
 const patch={quests:{},events:{}}
 for(let i=0;i<5;i++){
 const q=String(n*5+i).padStart(32,'0')
 patch.quests[q]={title:'TOP SECRET',archived:0}
 patch.events[q+':'+today]={state:'Done'}
 }
 await db.query('select public.lifequest_sync($1,$2,$3)',[id,String(n),JSON.stringify(patch)])
}
await hit(u,1);await hit(u,1)
assert.equal((await call(other)).guild.damage,30)
assert.ok(!JSON.stringify(await call(other)).includes('TOP SECRET'))
await hit(other,1)
assert.equal((await call(u)).guild.damage,60)
await call(third,'join',code)
await call(fourth,'profile','Cedar')
await call(fourth,'join',code)
await hit(third,1)
await hit(fourth,1)
await hit(other,2)
for(const player of [u,other,third,fourth]){
 const state=await call(player)
 assert.equal(state.guild.damage,100)
 assert.equal(state.me.stars,1)
 assert.equal(state.guild.members[0].damage,30)
}
await db.exec("reset role; update lq6.damage set stamp=stamp-7;set role authenticated")
assert.equal((await call(u)).guild.damage,0)
await call(u,'kick',b)
assert.equal((await call(other)).guild,null)
await assert.rejects(call(other,'join',code))
await call(other,'block',a)
await assert.rejects(call(u,'request',b))
await assert.rejects(call(other,'join',(await call(u)).guild.code))
await call(other,'unblock',a)
await call(other,'join',(await call(u)).guild.code)
await call(other,'leave')
await call(u,'disband')
await db.exec('set role anon')
await assert.rejects(db.exec('select public.lifequest_social()'))
console.log('Social checks passed')
} catch(e){console.error(e.message,e.where);process.exitCode=1}finally{await db.close()}
