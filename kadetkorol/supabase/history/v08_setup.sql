-- King Arthur V8. Запустить в SQL Editor нового отдельного проекта Supabase.
begin;
create schema if not exists ka_private;
revoke all on schema ka_private from public, anon, authenticated;
create table if not exists ka_private.rounds (
  id uuid primary key default gen_random_uuid(),
  uid uuid not null references auth.users(id) on delete cascade,
  started timestamptz not null default clock_timestamp(),
  questions integer[] not null,
  unique(uid)
);
create table if not exists ka_private.records (
  uid uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  score integer not null check (score between 0 and 2000),
  seconds integer not null check (seconds between 12 and 3600),
  errors integer not null check (errors between 0 and 40),
  created_at timestamptz not null default clock_timestamp()
);
alter table ka_private.rounds enable row level security;
alter table ka_private.records enable row level security;
revoke all on all tables in schema ka_private from public, anon, authenticated;

create or replace function public.ka_leaderboard()
returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(to_jsonb(r) order by r.score desc,r.seconds,r.errors,r.created_at,r.name),'[]'::jsonb)
 from (select name,score,seconds,errors,created_at from ka_private.records
       order by score desc,seconds,errors,created_at,name limit 10) r;
$$;

-- Only the signed-in account may start and finish its own round.
create or replace function public.ka_start()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); mail text; q integer[]; rid uuid; old_start timestamptz;
begin
 select email into mail from auth.users where id=u;
 if u is null or mail is null or mail !~ '^[a-z0-9_-]{3,24}@players\.example\.com$' then
   raise exception 'Войди в игровой аккаунт.';
 end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text,0));
 select started into old_start from ka_private.rounds where uid=u;
 if old_start is not null and clock_timestamp()-old_start < interval '2 seconds' then
   raise exception 'Повтори через пару секунд.';
 end if;
 select array_agg(i order by random()) into q from generate_series(0,19) as t(i);
 insert into ka_private.rounds(uid,questions) values(u,q)
 on conflict(uid) do update set id=gen_random_uuid(), questions=excluded.questions, started=clock_timestamp()
 returning id into rid;
 return jsonb_build_object('id',rid,'questions',to_jsonb(q));
end;
$$;

create or replace function public.ka_finish(p_id uuid,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); mail text; nickname text; rr ka_private.rounds%rowtype;
 a jsonb; v jsonb; idx integer; n integer; x integer; seen integer[];
 points integer := 0; mistakes integer := 0; elapsed integer; improved boolean; affected integer;
begin
 select email into mail from auth.users where id=u;
 if u is null or mail is null or mail !~ '^[a-z0-9_-]{3,24}@players\.example\.com$' then
   raise exception 'Войди в игровой аккаунт.';
 end if;
 nickname := split_part(mail,'@',1);
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text,0));
 select * into rr from ka_private.rounds where id=p_id and uid=u for update;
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
 insert into ka_private.records as old(uid,name,score,seconds,errors)
 values(u,nickname,points,elapsed,mistakes)
 on conflict(uid) do update set name=excluded.name,score=excluded.score,seconds=excluded.seconds,errors=excluded.errors,created_at=clock_timestamp()
 where (-excluded.score,excluded.seconds,excluded.errors)<(-old.score,old.seconds,old.errors);
 get diagnostics affected = row_count;
 improved := affected>0;
 delete from ka_private.rounds where id=p_id and uid=u;
 return jsonb_build_object('result',jsonb_build_object('score',points,'seconds',elapsed,'errors',mistakes), 'improved',improved,'records',public.ka_leaderboard());
end;
$$;
revoke all on function public.ka_leaderboard() from public, anon, authenticated;
revoke all on function public.ka_start() from public, anon, authenticated;
revoke all on function public.ka_finish(uuid,jsonb) from public, anon, authenticated;
grant execute on function public.ka_leaderboard() to anon, authenticated;
grant execute on function public.ka_start() to authenticated;
grant execute on function public.ka_finish(uuid,jsonb) to authenticated;
commit;
