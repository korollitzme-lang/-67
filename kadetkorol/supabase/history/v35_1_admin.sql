-- V35.1: virtual participant administration; no simulated leaderboard results.
begin;
create table if not exists public.ka35_bots(id uuid primary key default gen_random_uuid(), name text not null unique, skill integer not null default 2 check(skill between 1 and 3), enabled boolean not null default true);
alter table public.ka35_bots enable row level security;
revoke all on public.ka35_bots from public,anon,authenticated;
insert into public.ka35_bots(name) select name from (select name from public.ka_virtual_records union select name from public.ka_virtual_flags) q where name is not null on conflict(name) do nothing;
create or replace function public.ka35_read(p_view text,p_search text,p_page integer) returns jsonb language plpgsql security definer set search_path='' as $$
declare items jsonb; n bigint; people bigint; bots bigint;
begin
if auth.uid() is null or public.ka_is_admin() is distinct from true then raise exception 'Access denied'; end if;
select count(*) into people from auth.users;
select count(*) into bots from public.ka35_bots;
if p_view='people' then
select count(*) into n from auth.users u where split_part(u.email,'@',1) ilike '%'||coalesce(p_search,'')||'%';
select coalesce(jsonb_agg(public.ka35_person(q.id)),'[]') into items from (select u.id from auth.users u where split_part(u.email,'@',1) ilike '%'||coalesce(p_search,'')||'%' order by u.email,u.id limit 20 offset greatest(p_page,0)*20) q;
elsif p_view='history' then
select count(*) into n from public.ka35_log l where l.target_name ilike '%'||coalesce(p_search,'')||'%';
select coalesce(jsonb_agg(to_jsonb(q)),'[]') into items from (select * from public.ka35_log l where l.target_name ilike '%'||coalesce(p_search,'')||'%' order by at_time desc limit 20 offset greatest(p_page,0)*20) q;
elsif p_view='bots' then
select count(*) into n from public.ka35_bots b where b.name ilike '%'||coalesce(p_search,'')||'%';
select coalesce(jsonb_agg(to_jsonb(b)||jsonb_build_object('active',false,'collision',exists(select 1 from auth.users u where lower(split_part(u.email,'@',1))=lower(b.name)),'games',0,'last_game',null,'records',(select coalesce(jsonb_agg(to_jsonb(r)),'[]') from (select branch,mode,score,seconds,errors from public.ka_virtual_records where name=b.name union all select 'flags',mode,score,seconds,0 from public.ka_virtual_flags where name=b.name) r))),'[]') into items from (select * from public.ka35_bots where name ilike '%'||coalesce(p_search,'')||'%' order by name limit 20 offset greatest(p_page,0)*20) b;
else raise exception 'Unknown view'; end if;
return jsonb_build_object('items',items,'total',n,'size',20,'people',people,'bots',bots,'active',0,'scheduled',false,'settings',jsonb_build_object('cap',0,'running',false,'min_minutes',10,'max_minutes',30));
end $$;
-- Keep original reward handler intact; install wrapper only once.
do $$ begin
if to_regprocedure('public.ka35_change_rewards(uuid,text,uuid,jsonb)') is null then
alter function public.ka35_change(uuid,text,uuid,jsonb) rename to ka35_change_rewards;
end if; end $$;
revoke all on function public.ka35_change_rewards(uuid,text,uuid,jsonb) from public,anon,authenticated;
create or replace function public.ka35_change(p_request uuid,p_action text,p_target uuid,p_data jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare b public.ka35_bots%rowtype; nm text; sk integer; en boolean; changes jsonb;
begin
if auth.uid() is null or public.ka_is_admin() is distinct from true then raise exception 'Access denied'; end if;
if p_action='reward' then return public.ka35_change_rewards(p_request,p_action,p_target,p_data); end if;
if p_action not in ('bot_create','bot_edit','bot_remove') then raise exception 'Only virtual participant management is available'; end if;
perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_request::text,0));
if exists(select 1 from public.ka35_log where request=p_request) then return jsonb_build_object('ok',true); end if;
lock table public.ka35_bots in share row exclusive mode;
if p_action<>'bot_create' then
select * into b from public.ka35_bots where id=p_target for update;
if not found then raise exception 'Participant not found'; end if;
if jsonb_build_array(b.name,b.skill,b.enabled) is distinct from p_data->'expected' then raise exception 'Refresh and retry'; end if;
end if;
if p_action='bot_remove' then
nm:=b.name;
delete from public.ka_virtual_records where name=b.name;
delete from public.ka_virtual_flags where name=b.name;
delete from public.ka35_bots where id=b.id;
changes:=jsonb_build_object('name',jsonb_build_array(b.name,null));
else
nm:=p_data->>'name'; sk:=(p_data->>'skill')::integer; en:=(p_data->>'enabled')::boolean;
if nm is null or nm !~ '^[A-Za-z0-9_-]{3,24}$' or sk is null or sk not between 1 and 3 or en is null then raise exception 'Invalid participant'; end if;
if exists(select 1 from public.ka35_bots q where lower(q.name)=lower(nm) and q.id is distinct from p_target) or exists(select 1 from auth.users u where lower(split_part(u.email,'@',1))=lower(nm)) then raise exception 'Name already taken'; end if;
if p_action='bot_create' then insert into public.ka35_bots(name,skill,enabled) values(nm,sk,en);
else
if en is distinct from b.enabled then raise exception 'Leaderboard visibility changes are not supported in this patch'; end if;
update public.ka_virtual_records set name=nm where name=b.name;
update public.ka_virtual_flags set name=nm where name=b.name;
update public.ka35_bots set name=nm,skill=sk where id=b.id;
end if;
changes:=jsonb_build_object('name',jsonb_build_array(b.name,nm),'skill',jsonb_build_array(b.skill,sk));
end if;
insert into public.ka35_log(request,actor_name,target_name,action,changes) values(p_request,public.ka35_person(auth.uid())->>'name',nm,p_action,changes);
return jsonb_build_object('ok',true,'changes',changes);
end $$;
revoke all on function public.ka35_read(text,text,integer),public.ka35_change(uuid,text,uuid,jsonb) from public,anon;
grant execute on function public.ka35_read(text,text,integer),public.ka35_change(uuid,text,uuid,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
