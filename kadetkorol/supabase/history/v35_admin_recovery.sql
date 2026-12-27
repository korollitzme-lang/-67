-- V35 recovery: player rewards and profile display. Existing records preserved.
begin;
create table if not exists public.ka35_profile_extra(uid uuid primary key references auth.users(id) on delete cascade,title text not null default '',nick_color text not null default '#ffe2a0',title_color text not null default '#ffe2a0',pass_to integer not null default 0);
create table if not exists public.ka35_log(request uuid primary key, actor_name text, target_name text, action text, changes jsonb, note text, at_time timestamptz default now());
alter table public.ka35_profile_extra enable row level security;
alter table public.ka35_log enable row level security;
revoke all on public.ka35_profile_extra,public.ka35_log from anon,authenticated;
create or replace function public.ka35_person(p_uid uuid) returns jsonb language sql stable security definer set search_path = '' as $$
select jsonb_build_object('uid',u.id,'name',split_part(u.email,'@',1),'coins',coalesce(r.coins,0),'xp',coalesce(x.total,0),'title',coalesce(e.title,''),'nick_color',coalesce(e.nick_color,'#ffe2a0'),'title_color',coalesce(e.title_color,'#ffe2a0'),'frame',coalesce(r.equipped,''),'pass_to',coalesce(e.pass_to,0)) from auth.users u left join public.ka_royal r on r.uid=u.id left join public.ka_xp x on x.uid=u.id left join public.ka35_profile_extra e on e.uid=u.id where u.id=p_uid;
$$;
revoke all on function public.ka35_person(uuid) from public,anon,authenticated;
create or replace function public.ka35_me() returns jsonb language sql stable security definer set search_path = '' as $$ select public.ka35_person(auth.uid()); $$;
create or replace function public.ka35_styles(p_names text[]) returns jsonb language sql stable security definer set search_path = '' as $$ select coalesce(jsonb_object_agg(lower(split_part(u.email,'@',1)),jsonb_build_object('title',e.title,'nick_color',e.nick_color,'title_color',e.title_color)),'{}'::jsonb) from auth.users u join public.ka35_profile_extra e on e.uid=u.id where auth.uid() is not null and lower(split_part(u.email,'@',1))=any(p_names); $$;
create or replace function public.ka35_read(p_view text,p_search text,p_page integer) returns jsonb language plpgsql security definer set search_path = '' as $$
declare items jsonb; n bigint; people bigint; bots bigint;
begin
if auth.uid() is null or public.ka_is_admin() is distinct from true then raise exception 'Access denied'; end if;
select count(*) into people from auth.users;
select count(distinct name) into bots from (select name from public.ka_virtual_records union select name from public.ka_virtual_flags) b;
if p_view='people' then
select count(*) into n from auth.users u where split_part(u.email,'@',1) ilike '%'||coalesce(p_search,'')||'%';
select coalesce(jsonb_agg(public.ka35_person(q.id)),'[]') into items from (select u.id from auth.users u where split_part(u.email,'@',1) ilike '%'||coalesce(p_search,'')||'%' order by u.email,u.id limit 20 offset greatest(p_page,0)*20) q;
elsif p_view='history' then
select count(*) into n from public.ka35_log l where l.target_name ilike '%'||coalesce(p_search,'')||'%';
select coalesce(jsonb_agg(to_jsonb(q)),'[]') into items from (select * from public.ka35_log l where l.target_name ilike '%'||coalesce(p_search,'')||'%' order by at_time desc limit 20 offset greatest(p_page,0)*20) q;
elsif p_view='bots' then raise exception 'Virtual player management is not installed in this recovery version';
else raise exception 'Unknown view'; end if;
return jsonb_build_object('items',items,'total',n,'size',20,'people',people,'bots',bots);
end $$;
create or replace function public.ka35_change(p_request uuid,p_action text,p_target uuid,p_data jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare oldp jsonb; newp jsonb; c bigint; x bigint; f text; t text; nc text; tc text; pt integer; changes jsonb; k text;
begin
if auth.uid() is null or public.ka_is_admin() is distinct from true then raise exception 'Access denied'; end if;
if p_action is distinct from 'reward' then raise exception 'Action not supported in this recovery version'; end if;
perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_request::text,0));
if exists(select 1 from public.ka35_log where request=p_request) then return jsonb_build_object('ok',true); end if;
perform 1 from auth.users where id=p_target for update;
if not found then raise exception 'Player not found'; end if;
perform 1 from public.ka_royal where uid=p_target for update;
perform 1 from public.ka_xp where uid=p_target for update;
oldp:=public.ka35_person(p_target);
if oldp is distinct from p_data->'expected' then raise exception 'Profile changed; refresh and retry'; end if;
c:=(oldp->>'coins')::bigint+(p_data->>'coins')::bigint; x:=(oldp->>'xp')::bigint+(p_data->>'xp')::bigint;
f:=p_data->>'frame'; t:=p_data->>'title'; nc:=p_data->>'nick_color'; tc:=p_data->>'title_color'; pt:=(p_data->>'pass_to')::integer;
if c is null or x is null or c not between 0 and 2000000000 or x not between 0 and 9999999999 or f is null or f not in ('','gold','ice','violet','royal','aurora','eclipse') or t is null or length(t)>60 or nc is null or nc !~ '^#[0-9a-fA-F]{6}$' or tc is null or tc !~ '^#[0-9a-fA-F]{6}$' or pt is null or pt not between 0 and 50 then raise exception 'Invalid reward'; end if;
insert into public.ka_royal(uid,coins,equipped) values(p_target,c::integer,f) on conflict(uid) do update set coins=excluded.coins,equipped=excluded.equipped;
if f<>'' then update public.ka_royal set owned=array_append(coalesce(owned,array[]::text[]),f) where uid=p_target and not (f=any(coalesce(owned,array[]::text[]))); end if;
insert into public.ka_xp(uid,total) values(p_target,x) on conflict(uid) do update set total=excluded.total;
insert into public.ka35_profile_extra values(p_target,t,nc,tc,pt) on conflict(uid) do update set title=excluded.title,nick_color=excluded.nick_color,title_color=excluded.title_color,pass_to=excluded.pass_to;
newp:=public.ka35_person(p_target); changes:='{}';
foreach k in array array['coins','xp','title','nick_color','title_color','frame','pass_to'] loop if oldp->k is distinct from newp->k then changes:=changes||jsonb_build_object(k,jsonb_build_array(oldp->k,newp->k)); end if; end loop;
insert into public.ka35_log(request,actor_name,target_name,action,changes,note) values(p_request,public.ka35_person(auth.uid())->>'name',oldp->>'name',p_action,changes,left(p_data->>'note',160));
return jsonb_build_object('ok',true,'changes',changes);
end $$;
revoke all on function public.ka35_me(),public.ka35_styles(text[]),public.ka35_read(text,text,integer),public.ka35_change(uuid,text,uuid,jsonb) from public,anon;
grant execute on function public.ka35_me(),public.ka35_styles(text[]),public.ka35_read(text,text,integer),public.ka35_change(uuid,text,uuid,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
