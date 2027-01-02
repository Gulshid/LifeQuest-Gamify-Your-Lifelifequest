-- Read-only setup checks. Expect PASS in every row.
with cfg as (select to_regprocedure('public.lifequest_social(text,text)') as fn)
select label,case when ok then 'PASS' else 'CHECK' end as result from cfg
cross join lateral (values
('Authenticated social endpoint',has_function_privilege('authenticated',fn,'execute')),
('Anonymous access denied',not has_function_privilege('anon',fn,'execute')),
('Private schema',not has_schema_privilege('authenticated',to_regnamespace('lq6'),'usage')),
('Seven protected tables',(select count(*)=7 from pg_class where relnamespace=to_regnamespace('lq6') and relkind='r' and relrowsecurity)),
('Contribution trigger',exists(select from pg_trigger where tgrelid=to_regclass('public.lifequest_saves') and tgname='guild_strike6' and tgenabled='O'))
) checks(label,ok);
