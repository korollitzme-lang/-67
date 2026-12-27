-- V21: repair branch leaderboards and restore legacy records.
-- Run in the EXISTING Supabase project (V9/V10 base), before deploying V21.
-- No account deletion; existing branch data and admin roles are preserved.
begin;
-- Require the existing account/admin schema; do not silently create a fresh project.
do $$
begin
 if to_regclass('ka_private.admins') is null
    or to_regclass('ka_private.game_blocks') is null
    or to_regprocedure('public.ka_is_admin()') is null then
  raise exception 'Сначала нужны таблицы и функции прежнего проекта V9/V10. Выполните V21 в том же Supabase, что использовался ранее.';
 end if;
end $$;
create table if not exists ka_private.branch_rounds (
  id uuid primary key default gen_random_uuid(),
  uid uuid not null references auth.users(id) on delete cascade,
  branch text not null check (branch in ('army','navy')),
  mode text not null check (mode in ('easy','hard')),
  started timestamptz not null default clock_timestamp(),
  questions integer[] not null,
  unique(uid,branch,mode)
);
create table if not exists ka_private.branch_records (
  uid uuid not null references auth.users(id) on delete cascade,
  branch text not null check (branch in ('army','navy')),
  mode text not null check (mode in ('easy','hard')),
  name text not null,
  score integer not null check (score between 0 and 2000),
  seconds integer not null check (seconds between 12 and 3600),
  errors integer not null check (errors between 0 and 40),
  created_at timestamptz not null default clock_timestamp(),
  primary key(uid,branch,mode)
);
alter table ka_private.branch_rounds enable row level security;
alter table ka_private.branch_records enable row level security;
revoke all on ka_private.branch_rounds,ka_private.branch_records from public,anon,authenticated;

-- Import legacy records once. Legacy tables have no branch field:
-- restore them under army, without changing any Navy entries.
create table if not exists ka_private.migration_history (
 migration text primary key,
 applied_at timestamptz not null default clock_timestamp()
);
alter table ka_private.migration_history enable row level security;
revoke all on ka_private.migration_history from public,anon,authenticated;
do $$
begin
 insert into ka_private.migration_history(migration)
 values ('v21_import_legacy_army') on conflict do nothing;
 if found then
  if to_regclass('ka_private.records') is not null then
   insert into ka_private.branch_records as old(uid,branch,mode,name,score,seconds,errors,created_at)
   select r.uid,'army','easy',r.name,r.score,r.seconds,r.errors,r.created_at
   from ka_private.records r join auth.users u on u.id=r.uid
   on conflict(uid,branch,mode) do update set
    name=excluded.name,score=excluded.score,seconds=excluded.seconds,errors=excluded.errors,created_at=excluded.created_at
   where (-excluded.score,excluded.seconds,excluded.errors)<(-old.score,old.seconds,old.errors);
  end if;
  if to_regclass('ka_private.hard_records') is not null then
   insert into ka_private.branch_records as old(uid,branch,mode,name,score,seconds,errors,created_at)
   select r.uid,'army','hard',r.name,r.score,r.seconds,r.errors,r.created_at
   from ka_private.hard_records r join auth.users u on u.id=r.uid
   on conflict(uid,branch,mode) do update set
    name=excluded.name,score=excluded.score,seconds=excluded.seconds,errors=excluded.errors,created_at=excluded.created_at
   where (-excluded.score,excluded.seconds,excluded.errors)<(-old.score,old.seconds,old.errors);
  end if;
 end if;
end $$;


create or replace function public.ka_branch_leaderboard(p_branch text,p_mode text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
 if p_branch is null or p_branch not in ('army','navy') or p_mode is null or p_mode not in ('easy','hard') then raise exception 'Недопустимое направление или режим.'; end if;
 return coalesce((select jsonb_agg(to_jsonb(r) order by r.score desc,r.seconds,r.errors,r.created_at,r.name)
  from (select x.name,x.score,x.seconds,x.errors,x.created_at,
    exists(select 1 from ka_private.admins a where a.uid=x.uid) as admin from ka_private.branch_records x
   where x.branch=p_branch and x.mode=p_mode
   and not exists(select 1 from ka_private.game_blocks b where b.uid=x.uid)
   order by score desc,seconds,errors,created_at,name limit 10) r),'[]'::jsonb);
end; $$;

create or replace function public.ka_branch_profile(p_branch text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
 if p_branch is null or p_branch not in ('army','navy') then raise exception 'Недопустимое направление.'; end if;
 return jsonb_build_object(
  'easy',(select jsonb_build_object('score',score,'seconds',seconds,'errors',errors) from ka_private.branch_records where uid=auth.uid() and branch=p_branch and mode='easy'),
  'hard',(select jsonb_build_object('score',score,'seconds',seconds,'errors',errors) from ka_private.branch_records where uid=auth.uid() and branch=p_branch and mode='hard'));
end; $$;

create or replace function public.ka_branch_start(p_branch text,p_mode text,p_count integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); mail text; q integer[]; rid uuid; old_start timestamptz;
begin
 if p_branch is null or p_branch not in ('army','navy') or p_mode is null or p_mode not in ('easy','hard') or p_count is distinct from (case when p_branch='army' then 20 else 19 end) then raise exception 'Некорректные параметры игры.'; end if;
 select email into mail from auth.users where id=u;
 if u is null or mail is null or mail !~ '^[a-z0-9_-]{3,24}@players\.example\.com$' then raise exception 'Войди в игровой аккаунт.'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text||p_branch||p_mode,0));
 if exists(select 1 from ka_private.game_blocks where uid=u) then raise exception 'Игрок заблокирован в рейтинговой игре.'; end if;
 select started into old_start from ka_private.branch_rounds where uid=u and branch=p_branch and mode=p_mode;
 if old_start is not null and clock_timestamp()-old_start<interval '2 seconds' then raise exception 'Повтори через пару секунд.'; end if;
 if p_mode='hard' then select array_agg(i order by random()) into q from generate_series(0,p_count-1) t(i);
 else select array_agg(i order by i) into q from generate_series(0,p_count-1) t(i); end if;
 insert into ka_private.branch_rounds(uid,branch,mode,questions) values(u,p_branch,p_mode,q)
 on conflict(uid,branch,mode) do update set id=gen_random_uuid(),questions=excluded.questions,started=clock_timestamp()
 returning id into rid;
 return jsonb_build_object('id',rid,'questions',to_jsonb(q),'seed',left(rid::text,8));
end; $$;

create or replace function public.ka_branch_finish(p_id uuid,p_answers jsonb,p_branch text,p_mode text,p_count integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); mail text; nickname text; rr ka_private.branch_rounds%rowtype; a jsonb; v jsonb; idx integer; n integer; x integer; seen integer[];
 points integer:=0; mistakes integer:=0; elapsed integer; improved boolean; affected integer; recs jsonb;
begin
 if p_branch is null or p_branch not in ('army','navy') or p_mode is null or p_mode not in ('easy','hard') or p_count is distinct from (case when p_branch='army' then 20 else 19 end) then raise exception 'Некорректные параметры игры.'; end if;
 select email into mail from auth.users where id=u;
 if u is null or mail is null or mail !~ '^[a-z0-9_-]{3,24}@players\.example\.com$' then raise exception 'Войди в игровой аккаунт.'; end if;
 nickname:=split_part(mail,'@',1);
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text||p_branch||p_mode,0));
 if exists(select 1 from ka_private.game_blocks where uid=u) then raise exception 'Игрок заблокирован в рейтинговой игре.'; end if;
 select * into rr from ka_private.branch_rounds where id=p_id and uid=u and branch=p_branch and mode=p_mode for update;
 if not found then raise exception 'Раунд не найден или уже завершён.'; end if;
 if p_answers is null or jsonb_typeof(p_answers) is distinct from 'array' or jsonb_array_length(p_answers)<>p_count or cardinality(rr.questions)<>p_count then raise exception 'Нужно пройти все вопросы.'; end if;
 elapsed:=floor(extract(epoch from clock_timestamp()-rr.started))::integer;
 if elapsed<12 or elapsed>3600 then raise exception 'Недопустимое время раунда.'; end if;
 for idx in 0..p_count-1 loop
  a:=p_answers->idx;
  if jsonb_typeof(a) is distinct from 'array' then raise exception 'Некорректный ответ.'; end if;
  n:=jsonb_array_length(a); if n<1 or n>3 then raise exception 'Некорректное число попыток.'; end if;
  seen:=array[]::integer[];
  for v in select value from jsonb_array_elements(a) loop
   if jsonb_typeof(v) is distinct from 'number' or v::text !~ '^(0|[1-9][0-9]?)$' then raise exception 'Некорректный номер ответа.'; end if;
   x:=(v::text)::integer; if x>=p_count or x=any(seen) then raise exception 'Некорректный номер ответа.'; end if;
   seen:=array_append(seen,x);
  end loop;
  mistakes:=mistakes+n-1; if seen[n]=rr.questions[idx+1] then points:=points+(3-n)*50; else raise exception 'Ответы не соответствуют раунду.'; end if;
 end loop;
 insert into ka_private.branch_records as old(uid,branch,mode,name,score,seconds,errors)
 values(u,p_branch,p_mode,nickname,points,elapsed,mistakes)
 on conflict(uid,branch,mode) do update set name=excluded.name,score=excluded.score,seconds=excluded.seconds,errors=excluded.errors,created_at=clock_timestamp()
 where (-excluded.score,excluded.seconds,excluded.errors)<(-old.score,old.seconds,old.errors);
 get diagnostics affected=row_count; improved:=affected>0;
 delete from ka_private.branch_rounds where id=p_id and uid=u;
 select public.ka_branch_leaderboard(p_branch,p_mode) into recs;
 return jsonb_build_object('result',jsonb_build_object('score',points,'seconds',elapsed,'errors',mistakes),'improved',improved,'records',recs);
end; $$;


create or replace function public.ka_branch_admin_reset(p_uid uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
 if not public.ka_is_admin() then raise exception 'Недостаточно прав.' using errcode='42501'; end if;
 if p_uid is null or p_uid=auth.uid() or exists(select 1 from ka_private.admins where uid=p_uid) then raise exception 'Аккаунт администратора защищён.'; end if;
 delete from ka_private.branch_rounds where uid=p_uid;
 delete from ka_private.branch_records where uid=p_uid;
 return true;
end; $$;
create or replace function public.ka_branch_admin_clear()
returns boolean language plpgsql security definer set search_path = '' as $$
begin
 if not public.ka_is_admin() then raise exception 'Недостаточно прав.' using errcode='42501'; end if;
 lock table ka_private.branch_rounds in access exclusive mode;
 lock table ka_private.branch_records in access exclusive mode;
 delete from ka_private.branch_rounds;
 delete from ka_private.branch_records;
 return true;
end; $$;

revoke all on function public.ka_branch_admin_reset(uuid),public.ka_branch_admin_clear() from public,anon,authenticated;
grant execute on function public.ka_branch_admin_reset(uuid),public.ka_branch_admin_clear() to authenticated;
revoke all on function public.ka_branch_leaderboard(text,text),public.ka_branch_profile(text),public.ka_branch_start(text,text,integer),public.ka_branch_finish(uuid,jsonb,text,text,integer) from public,anon,authenticated;
grant execute on function public.ka_branch_leaderboard(text,text) to anon,authenticated;
grant execute on function public.ka_branch_profile(text) to authenticated;
grant execute on function public.ka_branch_start(text,text,integer) to authenticated;
grant execute on function public.ka_branch_finish(uuid,jsonb,text,text,integer) to authenticated;
notify pgrst,'reload schema';
commit;
