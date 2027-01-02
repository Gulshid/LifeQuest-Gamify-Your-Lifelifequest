-- Apply after phase5.sql. Only the authenticated RPC is exposed.
begin;
create schema if not exists lq6;
revoke all on schema lq6 from public,anon,authenticated;
create table if not exists lq6.guild(
 id uuid primary key default gen_random_uuid(), leader uuid unique references auth.users on delete cascade,
 title text not null, invite text unique default replace(gen_random_uuid()::text,'-',''));
create table if not exists lq6.player(
 uid uuid primary key references auth.users on delete cascade, tag text unique default left(replace(gen_random_uuid()::text,'-',''),16),
 nickname text not null, team uuid references lq6.guild on delete set null);
create table if not exists lq6.friend(
 sender uuid references lq6.player on delete cascade,recipient uuid references lq6.player on delete cascade,accepted boolean default false,
 primary key(sender,recipient));
create unique index if not exists pair6 on lq6.friend(least(sender,recipient),greatest(sender,recipient));
create table if not exists lq6.blocked(
 actor uuid references lq6.player on delete cascade, target uuid references lq6.player on delete cascade,primary key(actor,target));
create table if not exists lq6.damage(
 team uuid,uid uuid references lq6.player on delete cascade,stamp date,hits int,primary key(team,uid,stamp));
create table if not exists lq6.award(
 uid uuid references lq6.player on delete cascade,week date,primary key(uid,week));
create table if not exists lq6.inbox(
 id bigint generated always as identity primary key,uid uuid references lq6.player on delete cascade,body text);
revoke all on all tables in schema lq6 from public,anon,authenticated;
do $$ declare t text; begin
 foreach t in array array['guild','player','friend','blocked','damage','award','inbox'] loop
 execute format('alter table lq6.%I enable row level security',t);
 end loop;
end $$;

-- Only newly synced strikes contribute. The save row lock serializes one player's devices.
create or replace function lq6.strike() returns trigger language plpgsql security definer set search_path='' as $$
declare g uuid; today date:=(now() at time zone 'UTC')::date;
 monday date:=date_trunc('week',today::timestamp)::date; n int; total int;
begin
 if new.doc->'hits' is not distinct from old.doc->'hits' then return new; end if;
 select team into g from lq6.player where uid=new.owner;
 if g is null then return new; end if;
 perform 1 from lq6.guild where id=g for update;
 if not exists(select 1 from lq6.player where uid=new.owner and team=g) then return new; end if;
 select coalesce(sum(hits),0) into total from lq6.damage where team=g and stamp between monday and monday+6;
 select least(10-total,3-(select coalesce(sum(hits),0)::int from lq6.damage where uid=new.owner and stamp=today),count(*)::int)
 into n from jsonb_object_keys(new.doc->'hits') as t(k)
 where not ((old.doc->'hits') ? k) and split_part(k,':',2) between monday::text and (monday+6)::text;
 if n<=0 then return new; end if;
 insert into lq6.damage values(g,new.owner,today,n) on conflict(team,uid,stamp) do update set hits=lq6.damage.hits+excluded.hits;
 if total+n=10 then
 with winners as (
 insert into lq6.award select uid,monday from lq6.player p where team=g and exists(
 select 1 from lq6.damage d where d.uid=p.uid and d.team=g and stamp between monday and monday+6)
 on conflict do nothing returning uid)
 insert into lq6.inbox(uid,body) select uid,'Victory! You earned a Storm Star.' from winners;
 end if;
 return new;
end $$;
drop trigger if exists guild_strike6 on public.lifequest_saves;
create trigger guild_strike6 after update of doc on public.lifequest_saves for each row execute function lq6.strike();

create or replace function public.lifequest_social(action text default 'view',val text default '')
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); v uuid; g uuid; boss uuid; me text; label text; code text:=lower(btrim(val));
 monday date:=date_trunc('week',now() at time zone 'UTC')::date; result jsonb;
begin
 if u is null then raise exception 'Sign in first'; end if;
 if action<>'view' then perform pg_advisory_xact_lock(684602); end if;
 if action in ('profile','create') and (val is null or length(btrim(val)) not between 2 and 24 or val ~ '[[:cntrl:]]') then raise exception 'Use 2 to 24 characters'; end if;
 if action='profile' then
 insert into lq6.player(uid,nickname) values(u,btrim(val)) on conflict(uid) do update set nickname=excluded.nickname;
 end if;
 select team,nickname into g,me from lq6.player where uid=u;
 if me is null then return '{"setup":true}'; end if;
 if g is not null and action<>'view' then select leader into boss from lq6.guild where id=g for update; end if;
 if action in ('request','accept','remove','block','unblock','kick','invite') then
 select uid,nickname into v,label from lq6.player where tag=code;
 if v is null or v=u then raise exception 'Invalid player code'; end if;
 if action not in ('unblock','block') and exists(select 1 from lq6.blocked where (actor=u and target=v) or (actor=v and target=u)) then raise exception 'Player unavailable'; end if;
 end if;
 case action
 when 'request' then
 insert into lq6.friend(sender,recipient) values(u,v) on conflict do nothing;
 if not found then raise exception 'Already friends or request pending'; end if;
 insert into lq6.inbox(uid,body) values(v,me||' sent a friend request.');
 when 'accept' then
 update lq6.friend set accepted=true where sender=v and recipient=u and not accepted;
 if not found then raise exception 'No pending request'; end if;
 insert into lq6.inbox(uid,body) values(v,me||' accepted your request.');
 when 'remove','block' then
 delete from lq6.friend where (sender=u and recipient=v) or (sender=v and recipient=u);
 if action='block' then
 insert into lq6.blocked values(u,v) on conflict do nothing;
 if exists(select 1 from lq6.player where uid=v and team=g) then
 update lq6.player set team=null where uid=case when boss=u then v else u end;
 end if;
 end if;
 when 'unblock' then delete from lq6.blocked where actor=u and target=v;
 when 'create' then
 if g is not null then raise exception 'Leave your current guild first'; end if;
 insert into lq6.guild(leader,title) values(u,btrim(val)) returning id into g;
 update lq6.player set team=g where uid=u;
 when 'join' then
 if g is not null then raise exception 'Leave your current guild first'; end if;
 select id into g from lq6.guild where invite=code for update;
 if g is null or exists(select 1 from lq6.blocked b join lq6.player p on p.team=g and
 ((b.actor=u and b.target=p.uid) or (b.actor=p.uid and b.target=u))) then raise exception 'Invite unavailable'; end if;
 if (select count(*) from lq6.player where team=g)>=12 then raise exception 'Guild is full'; end if;
 insert into lq6.inbox(uid,body) select uid,me||' joined your guild.' from lq6.player where team=g;
 update lq6.player set team=g where uid=u;
 when 'leave' then
 if boss=u then raise exception 'Leader must disband the guild'; end if;
 update lq6.player set team=null where uid=u;
 when 'kick','rotate','disband','invite' then
 if boss is distinct from u then raise exception 'Leader only'; end if;
 if action='invite' then
 if not exists(select 1 from lq6.friend where accepted and ((sender=u and recipient=v) or (sender=v and recipient=u))) then raise exception 'Friends only'; end if;
 insert into lq6.inbox(uid,body) select v,me||' invited you to '||title||'. Join with code '||invite from lq6.guild where id=g;
 elsif action='disband' then
 insert into lq6.inbox(uid,body) select uid,'Your guild was disbanded.' from lq6.player where team=g;
 delete from lq6.guild where id=g;
 else
 if action='kick' then
 update lq6.player set team=null where team=g and uid=v;
 if not found then raise exception 'Member unavailable'; end if;
 insert into lq6.inbox(uid,body) values(v,'You were removed from the guild.');
 end if;
 update lq6.guild set invite=replace(gen_random_uuid()::text,'-','') where id=g;
 end if;
 when 'clear' then delete from lq6.inbox where uid=u;
 when 'profile','view' then null;
 else raise exception 'Unknown action';
 end case;

 -- A single statement reads membership and the visible data together.
 with people as (
 select p.uid,p.team,jsonb_build_object('tag',p.tag,'name',p.nickname,'stars',(select count(*) from lq6.award a where a.uid=p.uid)) as card
 from lq6.player p),
 mine as (select * from people where uid=u),
 scores as (select uid,team,sum(hits)*10 as points from lq6.damage where stamp between monday and monday+6 group by uid,team)
 select jsonb_build_object(
 'me',m.card,'week',monday,
 'guild',(select jsonb_build_object('name',title,'leader',leader=u,'code',case when leader=u then invite end,
 'damage',(select coalesce(sum(points),0) from scores where team=m.team),
 'members',(select jsonb_agg(p.card||jsonb_build_object('damage',coalesce(s.points,0),'leader',p.uid=leader) order by s.points desc nulls last,p.uid)
 from people p left join scores s on s.uid=p.uid and s.team=p.team where p.team=m.team))
 from lq6.guild where id=m.team),
 'friends',coalesce((select jsonb_agg(p.card||jsonb_build_object('status',case when accepted then 'Friends' when recipient=u then 'Incoming' else 'Sent' end))
 from lq6.friend f join people p on p.uid=case when sender=u then recipient else sender end where u in(sender,recipient)),'[]'),
 'blocked',coalesce((select jsonb_agg(jsonb_build_object('name',p.card->>'name','tag',p.card->>'tag')) from lq6.blocked b join people p on p.uid=b.target where actor=u),'[]'),
 'inbox',coalesce((select jsonb_agg(body) from (select body from lq6.inbox where uid=u order by id desc limit 30) recent),'[]')
 ) into result from mine m;
 return result;
end $$;
revoke all on function public.lifequest_social(text,text) from public,anon;
grant execute on function public.lifequest_social(text,text) to authenticated;
commit;
