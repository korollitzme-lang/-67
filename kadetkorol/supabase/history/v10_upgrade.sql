-- King Arthur V10: выполнить ОДИН РАЗ в существующем проекте после V9.
-- Существующие аккаунты, права, блокировки и лёгкие рекорды сохраняются.
begin;
create table if not exists ka_private.hard_rounds (
  id uuid primary key default gen_random_uuid(),
  uid uuid not null unique references auth.users(id) on delete cascade,
  started timestamptz not null default clock_timestamp(),
  questions integer[] not null
);
create table if not exists ka_private.hard_records (
  uid uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  score integer not null check (score between 0 and 2000),
  seconds integer not null check (seconds between 12 and 3600),
  errors integer not null check (errors between 0 and 40),
  created_at timestamptz not null default clock_timestamp()
);
alter table ka_private.hard_rounds enable row level security;
alter table ka_private.hard_records enable row level security;
revoke all on ka_private.hard_rounds,ka_private.hard_records from public, anon, authenticated;

create or replace function public.ka_hard_leaderboard()
returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(to_jsonb(r) order by r.score desc,r.seconds,r.errors,r.created_at,r.name),'[]'::jsonb)
 from (select name,score,seconds,errors,created_at from ka_private.hard_records r0
       where not exists(select 1 from ka_private.game_blocks b where b.uid=r0.uid)
       order by score desc,seconds,errors,created_at,name limit 10) r;
$$;

create or replace function public.ka_hard_start()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); mail text; q integer[]; rid uuid; old_start timestamptz;
begin
 select email into mail from auth.users where id=u;
 if u is null or mail is null or mail !~ '^[a-z0-9_-]{3,24}@players\.example\.com$' then
   raise exception 'Войди в игровой аккаунт.';
 end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text,0));
 if exists(select 1 from ka_private.game_blocks where uid=u) then raise exception 'Игрок заблокирован в рейтинговой игре.'; end if;
 select started into old_start from ka_private.hard_rounds where uid=u;
 if old_start is not null and clock_timestamp()-old_start < interval '2 seconds' then
   raise exception 'Повтори через пару секунд.';
 end if;
 select array_agg(i order by random()) into q from generate_series(0,19) as t(i);
 insert into ka_private.hard_rounds(uid,questions) values(u,q)
 on conflict(uid) do update set id=gen_random_uuid(), questions=excluded.questions, started=clock_timestamp()
 returning id into rid;
 return jsonb_build_object('id',rid,'questions',to_jsonb(q),'seed',left(rid::text,8));
end;
$$;

create or replace function public.ka_hard_finish(p_id uuid,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); mail text; nickname text; rr ka_private.hard_rounds%rowtype;
 a jsonb; v jsonb; idx integer; n integer; x integer; seen integer[];
 points integer := 0; mistakes integer := 0; elapsed integer; improved boolean; affected integer;
begin
 select email into mail from auth.users where id=u;
 if u is null or mail is null or mail !~ '^[a-z0-9_-]{3,24}@players\.example\.com$' then
   raise exception 'Войди в игровой аккаунт.';
 end if;
 nickname := split_part(mail,'@',1);
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text,0));
 if exists(select 1 from ka_private.game_blocks where uid=u) then raise exception 'Игрок заблокирован в рейтинговой игре.'; end if;
 select * into rr from ka_private.hard_rounds where id=p_id and uid=u for update;
 if not found then raise exception 'Раунд не найден или уже завершён.'; end if;
 if p_answers is null or jsonb_typeof(p_answers) is distinct from 'array' then raise exception 'Некорректные ответы.'; end if;
 if jsonb_array_length(p_answers)<>20 then raise exception 'Нужно пройти все 20 вопросов.'; end if;
 elapsed := floor(extract(epoch from clock_timestamp()-rr.started))::integer;
 if elapsed<12 or elapsed>3600 then raise exception 'Недопустимое время раунда.'; end if;
 for idx in 0..19 loop
   a := p_answers->idx;
   if jsonb_typeof(a) is distinct from 'array' then raise exception 'Некорректный ответ.'; end if;
   n := jsonb_array_length(a);
   if n<1 or n>3 then raise exception 'Некорректное число попыток.'; end if;
   seen := array[]::integer[];
   for v in select value from jsonb_array_elements(a) loop
     if jsonb_typeof(v) is distinct from 'number' or v::text !~ '^(0|[1-9][0-9]?)$' then raise exception 'Некорректный номер ответа.'; end if;
     x := (v::text)::integer;
     if x>19 or x=any(seen) then raise exception 'Некорректный номер ответа.'; end if;
     seen := array_append(seen,x);
   end loop;
   if seen[n]<>rr.questions[idx+1] then raise exception 'Ответы не соответствуют раунду.'; end if;
   mistakes := mistakes+n-1; points := points+(3-n)*50;
 end loop;
 insert into ka_private.hard_records as old(uid,name,score,seconds,errors)
 values(u,nickname,points,elapsed,mistakes)
 on conflict(uid) do update set name=excluded.name,score=excluded.score,seconds=excluded.seconds,errors=excluded.errors,created_at=clock_timestamp()
 where (-excluded.score,excluded.seconds,excluded.errors)<(-old.score,old.seconds,old.errors);
 get diagnostics affected = row_count;
 improved := affected>0;
 delete from ka_private.hard_rounds where id=p_id and uid=u;
 return jsonb_build_object('result',jsonb_build_object('score',points,'seconds',elapsed,'errors',mistakes), 'improved',improved,'records',public.ka_hard_leaderboard());
end;
$$;

create or replace function public.ka_admin_players(p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.ka_is_admin() then raise exception 'Недостаточно прав.' using errcode='42501'; end if;
  return coalesce((select jsonb_agg(to_jsonb(p) order by p.name,p.uid) from (
    select u.id as uid, split_part(u.email,'@',1) as name,
      (a.uid is not null) as admin, (b.uid is not null) as blocked,
      r.score,r.seconds,r.errors, h.score as hard_score,h.seconds as hard_seconds,h.errors as hard_errors
    from auth.users u left join ka_private.admins a on a.uid=u.id
    left join ka_private.game_blocks b on b.uid=u.id
    left join ka_private.records r on r.uid=u.id
    left join ka_private.hard_records h on h.uid=u.id
    where u.email ~ '^[a-z0-9_-]{3,24}@players\.example\.com$'
    order by name,u.id limit 100 offset greatest(coalesce(p_offset,0),0)
  ) p),'[]'::jsonb);
end;
$$;

create or replace function public.ka_admin_action(p_uid uuid,p_action text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.ka_is_admin() then raise exception 'Недостаточно прав.' using errcode='42501'; end if;
  if p_uid is null or p_action is null or p_action not in ('delete','reset','block','unblock') then raise exception 'Недопустимое действие.'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_uid::text,0));
  if p_uid=auth.uid() or exists(select 1 from ka_private.admins where uid=p_uid) then raise exception 'Аккаунт администратора защищён.'; end if;
  if not exists(select 1 from auth.users where id=p_uid and email ~ '^[a-z0-9_-]{3,24}@players\.example\.com$') then raise exception 'Игрок не найден.'; end if;
  if p_action='delete' then
    delete from auth.users where id=p_uid;
  elsif p_action='reset' then
    delete from ka_private.rounds where uid=p_uid;
    delete from ka_private.hard_rounds where uid=p_uid;
    delete from ka_private.records where uid=p_uid;
    delete from ka_private.hard_records where uid=p_uid;
  elsif p_action='block' then
    insert into ka_private.game_blocks(uid) values(p_uid) on conflict do nothing;
    delete from ka_private.rounds where uid=p_uid;
    delete from ka_private.hard_rounds where uid=p_uid;
  elsif p_action='unblock' then
    delete from ka_private.game_blocks where uid=p_uid;
  end if;
  return true;
end;
$$;

create or replace function public.ka_admin_clear()
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.ka_is_admin() then raise exception 'Недостаточно прав.' using errcode='42501'; end if;
  -- Заблокировать запись на время очистки, в том числе завершение текущих раундов.
  lock table ka_private.rounds in access exclusive mode;
  lock table ka_private.records in access exclusive mode;
  lock table ka_private.hard_rounds in access exclusive mode;
  lock table ka_private.hard_records in access exclusive mode;
  delete from ka_private.hard_rounds;
  delete from ka_private.hard_records;
  delete from ka_private.rounds;
  delete from ka_private.records;
  return true;
end;
$$;

-- Only the caller's own profile is returned; titles are cosmetic and derived from best scores.
create or replace function public.ka_v10_profile()
returns jsonb language sql stable security definer set search_path = '' as $$
 select jsonb_build_object(
 'easy',(select jsonb_build_object('score',score,'seconds',seconds,'errors',errors) from ka_private.records where uid=auth.uid()),
 'hard',(select jsonb_build_object('score',score,'seconds',seconds,'errors',errors) from ka_private.hard_records where uid=auth.uid())
 );
$$;
revoke all on function public.ka_hard_leaderboard() from public, anon, authenticated;
revoke all on function public.ka_hard_start() from public, anon, authenticated;
revoke all on function public.ka_hard_finish(uuid,jsonb) from public, anon, authenticated;
revoke all on function public.ka_v10_profile() from public, anon, authenticated;
grant execute on function public.ka_hard_leaderboard() to anon, authenticated;
grant execute on function public.ka_hard_start() to authenticated;
grant execute on function public.ka_hard_finish(uuid,jsonb) to authenticated;
grant execute on function public.ka_v10_profile() to authenticated;
notify pgrst, 'reload schema';
commit;
