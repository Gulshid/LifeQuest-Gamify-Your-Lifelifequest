-- Install once through the Supabase SQL editor. Client roles have no table writes.
begin;
create table if not exists public.lifequest_saves(
 owner uuid primary key references auth.users(id) on delete cascade,
 doc jsonb not null default '{"hero":{},"gear":{},"quests":{},"events":{},"hits":{},"inventory":{}}'
);
create table if not exists public.lifequest_receipts(
 owner uuid references auth.users(id) on delete cascade, token text, primary key(owner,token)
);
alter table public.lifequest_saves enable row level security;
alter table public.lifequest_receipts enable row level security;
revoke all on public.lifequest_saves,public.lifequest_receipts from public,anon,authenticated;
drop policy if exists own_save on public.lifequest_saves;
create policy own_save on public.lifequest_saves for select to authenticated using (owner=auth.uid());
grant select on public.lifequest_saves to authenticated;

create or replace function public.lifequest_sync(account uuid,token_id text,patch jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid(); d jsonb; k text; v jsonb; coins int; xp int; cost int;
begin
 if u is null or account is distinct from u then raise exception 'Account mismatch'; end if;
 insert into public.lifequest_saves(owner) values(u) on conflict do nothing;
 select doc into d from public.lifequest_saves where owner=u for update;
 if patch='{}' or exists(select 1 from public.lifequest_receipts where owner=u and token=token_id) then return d; end if;
 insert into public.lifequest_receipts values(u,token_id);
 if patch#>'{hero,profile}' is not null then
  v:=patch#>'{hero,profile}';
  if (v->>'avatar')::int not between 0 and 3 then raise exception 'Unknown avatar'; end if;
  d:=jsonb_set(d,'{hero,profile}',v);
 end if;
 for k,v in select * from jsonb_each(patch->'quests') loop
  if k !~ '^[a-f0-9]{32}$' then raise exception 'Invalid quest'; end if;
  -- Archived quests stay archived even if another device edits a stale copy.
  if coalesce(d#>>array['quests',k,'archived'],'0') <> '1' then
   d:=jsonb_set(d,array['quests',k],v);
  end if;
 end loop;
 for k,v in select * from jsonb_each(patch->'events') loop
  if not ((d->'quests') ? split_part(k,':',1)) or k !~ '^[0-9a-f]{32}:[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Invalid occurrence'; end if;
  if v='null' then d:=d #- array['events',k];
  elsif v->>'state' in ('Done','Skipped') then
   if v->>'state'='Done' then
    d:=jsonb_set(d,array['hits',k],'true');
    if d#>>array['events',k,'state']='Done' then continue; end if;
   end if;
   d:=jsonb_set(d,array['events',k],v);
  end if;
 end loop;
 -- Historical hits include quests later undone on an offline device.
 for k in select jsonb_object_keys(patch->'hits') loop
  if ((d->'quests') ? split_part(k,':',1)) and k ~ '^[0-9a-f]{32}:[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
   d:=jsonb_set(d,array['hits',k],'true');
  end if;
 end loop;
 select count(*)*20 into xp from jsonb_each(d->'events') where value->>'state'='Done';
 select coalesce(sum(n)*5+count(*) filter(where n>=10)*50,0) into coins from
 (select count(*) n from jsonb_object_keys(d->'hits') as t(hit)
 group by date_trunc('week',split_part(hit,':',2)::date::timestamp)) w;
 foreach k in array array['sun','wing','gem'] loop
  cost:=case k when 'sun' then 15 when 'wing' then 35 else 60 end;
  if (d->'inventory') ? k then coins:=coins-cost; end if;
 end loop;
 foreach k in array array['sun','wing','gem'] loop
  cost:=case k when 'sun' then 15 when 'wing' then 35 else 60 end;
  if (patch->'inventory') ? k and not ((d->'inventory') ? k) and coins>=cost then
   coins:=coins-cost;
   d:=jsonb_set(d,array['inventory',k],'true');
  end if;
 end loop;
 if patch#>'{gear,style}' is not null then
  v:=patch#>'{gear,style}';
  if not coalesce((d->'inventory') ? (v->>'equipped'),false) then v:=jsonb_set(v,'{equipped}','null'); end if;
  d:=jsonb_set(d,'{gear,style}',v);
 end if;
 d:=d||jsonb_build_object('xp',xp,'coins',coins);
 update public.lifequest_saves set doc=d where owner=u;
 return d;
end $$;
revoke all on function public.lifequest_sync(uuid,text,jsonb) from public,anon;
grant execute on function public.lifequest_sync(uuid,text,jsonb) to authenticated;
commit;
