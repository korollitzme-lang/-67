-- Run in existing Supabase SQL Editor. Independent of existing rankings.
create table if not exists public.ka_order_rounds(id uuid primary key default gen_random_uuid(), uid uuid not null, branch text not null, started timestamptz not null default clock_timestamp(), finished boolean not null default false);
create table if not exists public.ka_order_records(uid uuid not null, branch text not null, name text not null, score int not null, seconds int not null, errors int not null, primary key(uid,branch));
alter table public.ka_order_rounds enable row level security;
alter table public.ka_order_records enable row level security;
create or replace function public.ka_order_start(p_branch text) returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare rid uuid; n int; q jsonb; begin
if auth.uid() is null or p_branch not in ('army','navy') then raise exception 'Invalid request'; end if;
n:=case when p_branch='army' then 20 else 19 end;
insert into ka_order_rounds(uid,branch) values(auth.uid(),p_branch) returning id into rid;
select jsonb_agg(i order by random()) into q from generate_series(0,n-1) i;
return jsonb_build_object('id',rid,'questions',q); end $$;
create or replace function public.ka_order_finish(p_id uuid,p_order jsonb) returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare r ka_order_rounds%rowtype; n int; e int; t int; sc int; nm text; begin
select * into r from ka_order_rounds where id=p_id and uid=auth.uid() and not finished for update;
if not found then raise exception 'Invalid round'; end if;
n:=case when r.branch='army' then 20 else 19 end;
if jsonb_typeof(p_order)<>'array' or jsonb_array_length(p_order)<>n then raise exception 'Invalid order'; end if;
if (select count(distinct v::int) from jsonb_array_elements_text(p_order) v where v::int between 0 and n-1)<>n then raise exception 'Invalid permutation'; end if;
select count(*) into e from jsonb_array_elements_text(p_order) with ordinality a(v,i) where v::int<>i-1;
t:=greatest(0,floor(extract(epoch from clock_timestamp()-r.started))::int); sc:=(n-e)*100; nm:=split_part(auth.jwt()->>'email','@',1);
update ka_order_rounds set finished=true where id=p_id;
insert into ka_order_records values(r.uid,r.branch,nm,sc,t,e) on conflict(uid,branch) do update set score=excluded.score,seconds=excluded.seconds,errors=excluded.errors,name=excluded.name where excluded.score>ka_order_records.score or (excluded.score=ka_order_records.score and excluded.seconds<ka_order_records.seconds);
return jsonb_build_object('result',jsonb_build_object('score',sc,'seconds',t,'errors',e)); end $$;
create or replace function public.ka_order_leaderboard(p_branch text) returns jsonb language sql security definer set search_path=public,pg_temp as $$ select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (select name,score,seconds,errors from ka_order_records where branch=p_branch order by score desc,seconds asc,name limit 10) x $$;
revoke all on function public.ka_order_start(text),public.ka_order_finish(uuid,jsonb),public.ka_order_leaderboard(text) from public;
grant execute on function public.ka_order_start(text),public.ka_order_finish(uuid,jsonb),public.ka_order_leaderboard(text) to authenticated;
