import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import http from 'node:http'
const db=new PGlite()
const u='00000000-0000-0000-0000-000000000001',other=u.slice(0,-1)+'2'
await db.exec(`create schema auth;create role authenticated;create role anon; create table auth.users(id uuid primary key); insert into auth.users values('${u}'),('${other}');create function auth.uid() returns uuid language sql as $$select current_setting('app.id')::uuid$$;set app.id='${u}';`)
await db.exec(fs.readFileSync("supabase/phase5.sql","utf8"))
await db.exec('set role authenticated')
const sync=async(id,p,a=u)=>(await db.query('select public.lifequest_sync($1,$2,$3) as result',[a,id,JSON.stringify(p)])).rows[0].result
await sync("init",{})
try{await sync("forbidden",{},other);throw Error('isolation failed')}catch(e){if(!e.message.includes('Account mismatch'))throw e}
await db.exec(`set app.id='${other}'`)
if((await db.query('select * from public.lifequest_saves')).rows.length)throw Error('RLS failed')
await db.exec(`set app.id='${u}'`)
console.log('RLS and RPC account checks passed. Listening on localhost port 17863.')
http.createServer(async(req,res)=>{let s='';for await (let b of req)s+=b;try{const [id,p]=JSON.parse(s);res.end(JSON.stringify(await sync(id,p)))}catch(e){console.log(e.message);res.end('null')}}).listen(17863,'127.0.0.1')
