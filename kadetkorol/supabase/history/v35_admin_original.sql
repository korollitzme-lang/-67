-- Кадет Король • v35 • обновление существующей базы v34
-- Запустить целиком один раз в SQL Editor из проекта игры.
-- Существующие права определяет только public.ka_is_admin().
begin;

do $$
begin
  if to_regprocedure('public.ka_is_admin()') is null then
    raise exception 'Нужна функция ka_is_admin() из базы игры. Проверьте проект Supabase.';
  end if;
end $$;

create schema if not exists ka35;
revoke all on schema ka35 from public, anon, authenticated;
create table if not exists public.ka_xp(uid uuid primary key,total bigint not null default 0);
create table if not exists public.ka_royal(uid uuid primary key,coins integer not null default 0,
  last_claim date,owned text[] not null default '{}',equipped text);
alter table public.ka_royal add column if not exists pass_claimed integer[] not null default '{}';
alter table public.ka_royal enable row level security;
alter table public.ka_xp enable row level security;
revoke insert, update, delete, truncate on public.ka_xp,public.ka_royal from public,anon,authenticated;

create table if not exists ka35.looks(
  uid uuid primary key references auth.users(id) on delete cascade,
  title text not null default '' check (char_length(title)<=60 and title !~ '[[:cntrl:]]'),
  nick_color text not null default '#ffe2a0' check(nick_color ~ '^#[0-9a-f]{6}$'),
  title_color text not null default '#95e3d2' check(title_color ~ '^#[0-9a-f]{6}$'),
  pass_to integer not null default 0 check(pass_to between 0 and 50)
);
create table if not exists ka35.history(
  seq bigint generated always as identity primary key,
  at_time timestamptz not null default clock_timestamp(),
  actor uuid not null, actor_name text not null, request_id uuid not null,
  action text not null, target uuid, target_name text not null, payload jsonb not null,
  changes jsonb not null, unique(actor,request_id)
);
create table if not exists ka35.bots(
  id uuid primary key default gen_random_uuid(), position bigint generated always as identity unique,
  name text not null check(name ~ '^[A-Za-z0-9_-]{3,24}$'),
  skill integer not null default 2 check(skill between 1 and 3),
  enabled boolean not null default true,
  games bigint not null default 0, last_game timestamptz
);
create unique index if not exists ka35_bot_names on ka35.bots(lower(name));
create table if not exists ka35.bests(
  bot uuid references ka35.bots(id) on delete cascade,
  branch text not null, mode text not null, score integer not null, seconds integer not null,
  errors integer not null, stamp timestamptz, primary key(bot,branch,mode)
);
create table if not exists ka35.settings(
  singleton boolean primary key default true check(singleton),
  running boolean not null default true, cap integer not null default 60 check(cap between 0 and 500),
  min_minutes integer not null default 5 check(min_minutes between 1 and 1440),
  max_minutes integer not null default 20 check(max_minutes between min_minutes and 1440),
  next_game timestamptz not null default clock_timestamp()+interval '5 minutes',
  last_tick timestamptz, imported boolean not null default false
);

insert into ka35.settings(singleton) values(true) on conflict do nothing;
alter table ka35.looks enable row level security;
alter table ka35.history enable row level security;
alter table ka35.bots enable row level security;
alter table ka35.bests enable row level security;
alter table ka35.settings enable row level security;
revoke all on all tables in schema ka35 from public, anon, authenticated;
revoke all on all sequences in schema ka35 from public, anon, authenticated;

-- Только логины игры. В интерфейс не передаются адреса и поля авторизации.
create or replace view ka35.players as
  select u.id as uid, lower(split_part(u.email,'@',1)) as name, u.created_at
    from auth.users u where lower(u.email) ~ '^[a-z0-9_-]{3,24}@players[.]example[.]com$';
create or replace view ka35.active as
  select b.* from ka35.bots b where b.enabled
    and not exists(select 1 from ka35.players a where a.name=lower(b.name))
    order by b.position limit (select cap from ka35.settings where singleton);

create or replace function ka35.check_admin() returns void
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  if auth.uid() is null or public.ka_is_admin() is not true then
    raise exception 'Нужны права администратора.' using errcode='42501';
  end if;
end $$;

create or replace function ka35.player_info(p_uid uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('uid',a.uid,'name',a.name,'xp',coalesce(x.total,0),
    'coins',coalesce(r.coins,0),'frame',coalesce(r.equipped,''),'owned',coalesce(r.owned,'{}'::text[]),
    'title',coalesce(l.title,''),'nick_color',coalesce(l.nick_color,'#ffe2a0'),
    'title_color',coalesce(l.title_color,'#95e3d2'),'pass_to',coalesce(l.pass_to,0),
    'claimed',coalesce(r.last_claim=current_date,false))
  from ka35.players a left join public.ka_royal r using(uid)
  left join public.ka_xp x using(uid) left join ka35.looks l using(uid) where a.uid=p_uid
$$;

create or replace function public.ka35_me() returns jsonb
language sql stable security definer set search_path = '' as $$
  select ka35.player_info(auth.uid())
$$;

create or replace function public.ka35_styles(p_names text[]) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(a.name,jsonb_build_object('title',l.title,'nick_color',l.nick_color,
      'title_color',l.title_color)), '{}'::jsonb)
  from ka35.players a join ka35.looks l using(uid)
  where auth.uid() is not null and a.name=any(p_names[1:20])
$$;

-- Учитываем уровни пропуска, открытые вручную. Ранее полученные награды остаются полученными.
create or replace function public.ka_pass_state() returns integer[]
language sql stable security definer set search_path = '' as $$
  select coalesce((select pass_claimed from public.ka_royal where uid=auth.uid()),'{}'::integer[])
$$;

-- Выданную рамку можно выбрать снова. Эксклюзивные рамки нельзя купить.
create or replace function public.ka_royal_item(p_item text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  who uuid:=auth.uid(); price int; saved public.ka_royal%rowtype;
begin
  if who is null or p_item is null or p_item not in ('gold','ice','violet','royal','aurora','eclipse') then
    raise exception 'Неизвестная рамка.';
  end if;
  insert into public.ka_royal(uid) values(who) on conflict do nothing;
  select * into strict saved from public.ka_royal where uid=who for update;
  if p_item=any(saved.owned) then
    update public.ka_royal set equipped=p_item where uid=who;
    return;
  end if;
  price:=case p_item when 'gold' then 100 when 'ice' then 150 when 'violet' then 250 end;
  if price is null then raise exception 'Сначала получите эту рамку в награду.'; end if;
  if saved.coins<price then raise exception 'Недостаточно монет.'; end if;
  update public.ka_royal set equipped=p_item,owned=array_append(owned,p_item),coins=coins-price where uid=who;
end $$;

create or replace function public.ka_pass_claim(p_level integer) returns void
language plpgsql security definer set search_path = '' as $$
declare
  who uuid:=auth.uid(); reward int; item text;
begin
  if who is null or p_level is null or p_level not between 1 and 50 then
    raise exception 'Некорректная ступень.';
  end if;
  insert into public.ka_royal(uid) values(who) on conflict do nothing;
  perform 1 from public.ka_royal where uid=who for update;
  if coalesce((select total from public.ka_xp where uid=who),0)<p_level*200
    and coalesce((select pass_to from ka35.looks where uid=who),0)<p_level then
    raise exception 'Недостаточно XP';
  end if;
  reward:=case when p_level%10=0 then 500 else 50+p_level*10 end;
  item:=case p_level when 10 then 'ice' when 20 then 'violet' when 30 then 'gold' when 50 then 'royal' end;
  update public.ka_royal set coins=coins+reward,pass_claimed=array_append(pass_claimed,p_level),
    owned=case when item is not null and not (item=any(owned)) then array_append(owned,item) else owned end
    where uid=who and not (p_level=any(pass_claimed));
  if not found then raise exception 'Награда уже получена'; end if;
end $$;

-- Новый результат симуляции. Формула соответствует штрафам в каждой игре.
create or replace function ka35.play(p_bot uuid,p_branch text,p_mode text,p_seed boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  ability int; n int; mistakes int; points int; duration int; top_score boolean;
  difficulty float; now_at timestamptz:=clock_timestamp();
begin
  select skill into strict ability from ka35.bots where id=p_bot for update;
  n:=case when p_branch='navy' then 19 else 20 end;
  difficulty:=case p_mode when 'hard' then 1.3 when 'order' then 1.15 else 1 end;
  mistakes:=least(n-1,floor((random()+random())*3.1*difficulty + (3-ability)*2)::int);
  if p_branch='flags' then
    points:=n-mistakes;
    duration:=round(20+random()*38+(3-ability)*12+mistakes*2)::int;
  elsif p_mode='order' then
    if mistakes=1 then mistakes:=2; end if;
    points:=(n-mistakes)*100;
    duration:=round(28+random()*60+(3-ability)*20+mistakes*3)::int;
  else
    points:=n*100-mistakes*50;
    duration:=round((21+random()*36+(3-ability)*12+mistakes*2.7)*difficulty)::int;
  end if;
  insert into ka35.bests as old (bot,branch,mode,score,seconds,errors,stamp)
  values(p_bot,p_branch,p_mode,points,duration,mistakes,case when not p_seed then now_at end)
  on conflict(bot,branch,mode) do update set score=excluded.score,seconds=excluded.seconds,
    errors=excluded.errors, stamp=excluded.stamp
    where (excluded.score,-excluded.seconds,-excluded.errors)>(old.score,-old.seconds,-old.errors);
  top_score:=found;
  if not p_seed then
    update ka35.bots set games=games+1,last_game=now_at where id=p_bot;
  end if;
  return jsonb_build_object('branch',p_branch,'mode',p_mode,'score',points,'seconds',duration,
     'errors',mistakes,'best',top_score);
end $$;

-- Импортируем из v34 один раз. Исходные виртуальные таблицы сохраняются.
do $$
declare
  entry record; idx int; attempt int; branch_key text; mode_key text;
  defaults text[]:=array['Olya','qwu4','xozar','qwixo','Nikita','vexon','z1rox','MaxPlay','lunar7','kivox','mira','nexu','Artem','foxli','raven8','sova','kryzo','Lera','Neon','vortex','ArtemX','Kira','Pixel','Riko','Maks','Vega','Nova','Sasha','qwix7','Luna','Dima','Nika','Zefir','Kairo','Rex','Milo','Yuki','Astra','Frost','Vlad','Alina','Runa','Koda','Tima','Lime','Echo','Zora','Nox','Aero','Mika','Sirius','Kvant','Rift','Kleo','Dani','Tori','Vito','Nero','Ari','Ksenia'];
begin
  if not (select imported from ka35.settings where singleton for update) then
    insert into ka35.bots(name,skill) select nm,1+((i-1)%3)::int from unnest(defaults)
      with ordinality as n(nm,i) order by i on conflict do nothing;
    if to_regclass('public.ka_virtual_records') is not null then
      insert into ka35.bots(name) select distinct name from public.ka_virtual_records
        where name ~ '^[A-Za-z0-9_-]{3,24}$' on conflict do nothing;
      insert into ka35.bests(bot,branch,mode,score,seconds,errors)
        select b.id,v.branch,v.mode,v.score,v.seconds,v.errors from public.ka_virtual_records v
        join ka35.bots b on lower(b.name)=lower(v.name)
        where not (v.name in ('Olya','qwu4','xozar') and v.seconds between 100 and 179
          and v.errors=case when v.mode='order' then 3 else 6 end
          and v.score=case when v.branch='army' then 1700 else 1600 end)
        on conflict do nothing;
    end if;
    if to_regclass('public.ka_virtual_flags') is not null then
      insert into ka35.bots(name) select distinct name from public.ka_virtual_flags
        where name ~ '^[A-Za-z0-9_-]{3,24}$' on conflict do nothing;
      insert into ka35.bests(bot,branch,mode,score,seconds,errors)
        select b.id,'flags',v.mode,v.score,v.seconds,20-v.score from public.ka_virtual_flags v
        join ka35.bots b on lower(b.name)=lower(v.name) on conflict do nothing;
    end if;
    for idx in 0..7 loop
      branch_key:=(array['army','navy','flags'])[1+idx/3];
      mode_key:=(array['easy','hard','order','easy','hard','order','country','image'])[1+idx];
      for entry in select b.id from ka35.bots b
        where b.name=any(case when idx<6 then defaults[1:4] else array['qwixo','Neon','Vega','Lera'] end)
        and not exists (select 1 from ka35.bests s where s.bot=b.id and s.branch=branch_key and s.mode=mode_key)
        order by b.position loop
        for attempt in 1..12 loop
          perform ka35.play(entry.id,branch_key,mode_key,true);
          exit when not exists(select 1 from ka35.bests a join ka35.bests b
             on a.branch=b.branch and a.mode=b.mode and a.bot<>b.bot
             where a.bot=entry.id and a.branch=branch_key and a.mode=mode_key
               and (a.score=b.score or a.seconds=b.seconds)) or attempt=12;
          delete from ka35.bests where bot=entry.id and branch=branch_key and mode=mode_key;
        end loop;
      end loop;
    end loop;
    update ka35.settings set imported=true where singleton;
  end if;
end $$;


create or replace function public.ka_virtual_tick() returns void
language plpgsql security definer set search_path = '' as $$
declare
  opts ka35.settings%rowtype; participant uuid; idx int;
begin
  select * into opts from ka35.settings where singleton for update skip locked;
  if not found or not opts.running or opts.next_game>clock_timestamp() then return; end if;
  select id into participant from ka35.active order by random() limit 1;
  if participant is not null then
    idx:=floor(random()*8)::int;
    perform ka35.play(participant,(array['army','navy','flags'])[1+idx/3],
       (array['easy','hard','order','easy','hard','order','country','image'])[1+idx]);
  end if;
  update ka35.settings set last_tick=clock_timestamp(),next_game=clock_timestamp()+
    make_interval(mins=>min_minutes+floor(random()*(max_minutes-min_minutes+1))::int) where singleton;
end $$;

create or replace function public.ka_virtual_leaderboard(p_branch text,p_mode text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by score desc,seconds,errors,name),'[]'::jsonb) from (
    select b.name,s.score,s.seconds,s.errors,true as virtual from ka35.bests s join ka35.active b on b.id=s.bot
    where s.branch=p_branch and s.mode=p_mode order by s.score desc,s.seconds,s.errors,b.name limit 10
  ) x
$$;
create or replace function public.ka_virtual_flags_top(p_mode text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select public.ka_virtual_leaderboard('flags',p_mode)
$$;

create or replace function ka35.scheduler_ok() returns boolean language plpgsql
security definer set search_path = '' as $$
begin
  if to_regclass('cron.job') is null then return false; end if;
  return exists(select 1 from cron.job where jobname='ka-virtual-players' and active
      and schedule='* * * * *' and command='select public.ka_virtual_tick()');
exception when insufficient_privilege or undefined_table or invalid_schema_name then return false;
end $$;

create or replace function public.ka35_read(p_view text,p_search text default '',p_page integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  needle text:=lower(left(btrim(coalesce(p_search,'')),60));
  page_size int:=8; offst int; total_count bigint; items jsonb; extra jsonb:='{}';
begin
  perform ka35.check_admin();
  if p_page is null or p_page not between 0 and 1000000 then raise exception 'Неверная страница.'; end if;
  offst:=page_size*p_page;
  if p_view='people' then
    select count(*) into total_count from ka35.players where strpos(name,needle)>0;
    select coalesce(jsonb_agg(ka35.player_info(x.uid) order by x.exact_hit desc,x.created_at desc,x.uid),'[]')
      into items from (select uid,created_at,name=needle as exact_hit from ka35.players
        where strpos(name,needle)>0 order by exact_hit desc,created_at desc,uid limit page_size offset offst) x;
  elsif p_view='bots' then
    select count(*) into total_count from ka35.bots where strpos(lower(name),needle)>0;
    select coalesce(jsonb_agg(to_jsonb(t) order by t.position),'[]') into items from (
      select b.*,exists(select 1 from ka35.active a where a.id=b.id) as active,
        exists(select 1 from ka35.players a where a.name=lower(b.name)) as collision,
        (select coalesce(jsonb_agg(to_jsonb(s)-'bot' order by s.branch,s.mode),'[]') from ka35.bests s
          where s.bot=b.id) as records
      from ka35.bots b where strpos(lower(b.name),needle)>0 order by b.position limit page_size offset offst
    ) t;
    select jsonb_build_object('settings',to_jsonb(s)-'imported'-'singleton','scheduled',ka35.scheduler_ok())
      into extra from ka35.settings s where singleton;
  elsif p_view='history' then
    select count(*) into total_count from ka35.history
      where strpos(lower(target_name),needle)>0 or strpos(lower(actor_name),needle)>0;
    select coalesce(jsonb_agg(to_jsonb(h) order by seq desc),'[]') into items from (
      select seq,at_time,actor_name,target_name,action,changes,left(payload->>'note',160) as note
      from ka35.history where strpos(lower(target_name),needle)>0 or strpos(lower(actor_name),needle)>0
      order by seq desc limit page_size offset offst
    ) h;
  else
    raise exception 'Неизвестный раздел.';
  end if;
  return jsonb_build_object('total',total_count,'items',items,'size',page_size,'page',p_page,
    'people',(select count(*) from ka35.players),'bots',(select count(*) from ka35.bots),
    'active',(select count(*) from ka35.active))||extra;
end $$;

-- Только администратор может вызвать административную операцию. Один идентификатор на подтверждение.
create or replace function public.ka35_change(p_request uuid,p_action text,p_target uuid,p_data jsonb)
returns jsonb language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  who uuid:=auth.uid(); actor_label text; label text; old_data jsonb; new_data jsonb;
  delta_coins bigint; delta_xp bigint; frame_id text; t text; nc text; tc text; pt int;
  changeset jsonb; prior ka35.history%rowtype; sim ka35.bots%rowtype;
  setting ka35.settings%rowtype; p_enabled boolean; s int; item_id uuid; result jsonb;
  min_m int; max_m int; cap_n int; idx int; bot_login text;
begin
  perform ka35.check_admin();
  if p_request is null or p_action is null or jsonb_typeof(p_data) is distinct from 'object'
    or octet_length(p_data::text)>8192 or char_length(coalesce(p_data->>'note',''))>160 then
    raise exception 'Некорректный запрос.';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(who::text||p_request::text,35));
  select * into prior from ka35.history where actor=who and request_id=p_request;
  if found then
    if row(prior.action,prior.target,prior.payload) is distinct from row(p_action,p_target,p_data) then
      raise exception 'Этот номер уже использован для другой операции.';
    end if;
    return jsonb_build_object('ok',true,'repeated',true,'changes',prior.changes);
  end if;
  select name into actor_label from ka35.players where uid=who;
  actor_label:=coalesce(actor_label,'Администратор');
  if p_action='reward' then
    select name into label from ka35.players where uid=p_target for share;
    if not found then raise exception 'Игрок не найден. Обновите список.'; end if;
    insert into public.ka_royal(uid) values(p_target) on conflict do nothing;
    perform 1 from public.ka_royal where uid=p_target for update;
    insert into public.ka_xp(uid) values(p_target) on conflict do nothing;
    perform 1 from public.ka_xp where uid=p_target for update;
    old_data:=ka35.player_info(p_target);
    if (old_data-'claimed') is distinct from ((p_data->'expected')-'claimed') then
      raise exception 'Профиль изменился. Обновите список и проверьте значения ещё раз.';
    end if;
    if coalesce(p_data->>'coins','') !~ '^-?[0-9]{1,10}$' or coalesce(p_data->>'xp','') !~ '^-?[0-9]{1,10}$'
       or coalesce(p_data->>'pass_to','') !~ '^[0-9]{1,2}$' then
      raise exception 'Укажите целые значения монет, XP и ступени.';
    end if;
    delta_coins:=(p_data->>'coins')::bigint; delta_xp:=(p_data->>'xp')::bigint;
    t:=btrim(p_data->>'title'); nc:=lower(p_data->>'nick_color'); tc:=lower(p_data->>'title_color');
    frame_id:=p_data->>'frame'; pt:=(p_data->>'pass_to')::int;
    if t is null or length(t)>60 or t ~ '[[:cntrl:]]' or t ~ U&'[\202A-\202E\2066-\2069]' then
      raise exception 'Титул должен помещаться в одну строку до 60 символов.';
    end if;
    if nc is null or tc is null or nc !~ '^#[0-9a-f]{6}$' or tc !~ '^#[0-9a-f]{6}$'
      or frame_id is null or frame_id not in ('','gold','violet','ice','royal','aurora','eclipse') or pt not between 0 and 50 then
      raise exception 'Проверьте цвет, рамку и ступень пропуска.';
    end if;
    if (old_data->>'coins')::bigint + delta_coins not between 0 and 2000000000
      or (old_data->>'xp')::bigint + delta_xp not between 0 and 9999999999 then
      raise exception 'Проверьте баланс. Нельзя списать больше, чем есть у игрока.';
    end if;
    update public.ka_royal set coins=coins+delta_coins, equipped=nullif(frame_id,''),
      owned=case when frame_id<>'' and not(frame_id=any(owned)) then array_append(owned,frame_id)
        else owned end where uid=p_target;
    update public.ka_xp set total=total+delta_xp where uid=p_target;
    insert into ka35.looks(uid,title,nick_color,title_color,pass_to) values(p_target,t,nc,tc,pt)
      on conflict (uid) do update set title=excluded.title,nick_color=excluded.nick_color,
        title_color=excluded.title_color,pass_to=excluded.pass_to;
    new_data:=ka35.player_info(p_target);
    select jsonb_object_agg(k,jsonb_build_array(old_data->k,new_data->k)) into changeset
      from unnest(array['coins','xp','title','nick_color','title_color','frame','pass_to']) k
      where old_data->k is distinct from new_data->k;
    if changeset is null then raise exception 'Нет изменений для сохранения.'; end if;
  elsif p_action in ('bot_create','bot_edit','bot_remove','bot_play','schedule') then
    select * into strict setting from ka35.settings where singleton for update;
    if p_action='schedule' then
      label:='Расписание';
      min_m:=(p_data->>'min_minutes')::int; max_m:=(p_data->>'max_minutes')::int;
      cap_n:=(p_data->>'cap')::int; p_enabled:=(p_data->>'running')::boolean;
      if min_m not between 1 and 1440 or max_m not between min_m and 1440 or cap_n not between 0 and 500
        or p_enabled is null or min_m is null or max_m is null or cap_n is null then
        raise exception 'Укажите лимит от 0 до 500 и интервал от 1 до 1440 минут.';
      end if;
      if p_data->'expected' is distinct from jsonb_build_array(setting.running,setting.cap,setting.min_minutes,setting.max_minutes)
        then raise exception 'Расписание изменилось. Обновите список.'; end if;
      update ka35.settings set cap=cap_n, running=p_enabled, min_minutes=min_m, max_minutes=max_m,
        next_game=clock_timestamp()+make_interval(mins=>min_m) where singleton;
      changeset:=jsonb_build_object('running',jsonb_build_array(setting.running,p_enabled),
        'cap',jsonb_build_array(setting.cap,cap_n),'min_minutes',jsonb_build_array(setting.min_minutes,min_m),
        'max_minutes',jsonb_build_array(setting.max_minutes,max_m));
    else
      if p_action<>'bot_create' then
        select * into sim from ka35.bots where id=p_target for update;
        if not found then raise exception 'Участник уже удалён.'; end if;
        label:=sim.name;
        if p_data->'expected' is distinct from jsonb_build_array(sim.name,sim.skill,sim.enabled) then
          raise exception 'Данные изменились. Обновите список.';
        end if;
      end if;
      if p_action in ('bot_create','bot_edit') then
        bot_login:=btrim(p_data->>'name'); s:=(p_data->>'skill')::int; p_enabled:=(p_data->>'enabled')::boolean;
        if bot_login is null or bot_login !~ '^[A-Za-z0-9_-]{3,24}$' or s not between 1 and 3
          or s is null or p_enabled is null then raise exception 'Проверьте ник и сложность.'; end if;
        if (sim.name is distinct from bot_login and exists(select 1 from ka35.players where name=lower(bot_login)))
          or exists(select 1 from ka35.bots where lower(name)=lower(bot_login) and id is distinct from sim.id) then
          raise exception 'Такой ник уже занят.';
        end if;
        if p_action='bot_create' then
          if p_target is not null or (select count(*) from ka35.bots)>=500 then raise exception 'Лимит 500 участников.'; end if;
          insert into ka35.bots(name,skill,enabled) values(bot_login,s,p_enabled) returning id into item_id;
          label:=bot_login;
        else
          update ka35.bots set name=bot_login,skill=s,enabled=p_enabled where id=sim.id;
        end if;
        changeset:=jsonb_build_object('name',jsonb_build_array(sim.name,bot_login),
          'skill',jsonb_build_array(sim.skill,s),'enabled',jsonb_build_array(sim.enabled,p_enabled));
      elsif p_action='bot_remove' then
        delete from ka35.bots where id=sim.id;
        changeset:=jsonb_build_object('name',jsonb_build_array(label,null));
      else
        if not exists(select 1 from ka35.active where id=p_target) then
          raise exception 'Участник выключен, вне лимита или его ник занят игроком.'; end if;
        idx:=(p_data->>'game')::int;
        if idx is null or idx not between 0 and 7 then raise exception 'Выберите режим.'; end if;
        result:=ka35.play(p_target,(array['army','navy','flags'])[1+idx/3],
          (array['easy','hard','order','easy','hard','order','country','image'])[1+idx]);
        changeset:=jsonb_build_object('round',result);
      end if;
    end if;
  elsif p_action in ('block','unblock','reset','delete','clear') then
    if p_action='clear' then
      label:='Рейтинги погон';
      perform public.ka_admin_clear();
      perform public.ka_branch_admin_clear();
    else
      select name into label from ka35.players where uid=p_target;
      if not found or p_target=who or label is distinct from p_data->>'name' then
        raise exception 'Проверьте выбранный аккаунт.';
      end if;
      perform public.ka_admin_action(p_uid=>p_target,p_action=>p_action);
      if p_action='reset' then perform public.ka_branch_admin_reset(p_uid=>p_target); end if;
    end if;
    changeset:='{}';
  else
    raise exception 'Неизвестное действие.';
  end if;
  insert into ka35.history(actor,actor_name,request_id,action,target,target_name,payload,changes)
    values(who,actor_label,p_request,p_action,p_target,label,p_data,changeset);
  return jsonb_build_object('ok',true,'changes',changeset);
end $$;

revoke all on all functions in schema ka35 from public, anon, authenticated;
revoke all on all tables in schema ka35 from public,anon,authenticated;
revoke all on function public.ka_virtual_tick() from public, anon, authenticated;
revoke all on function public.ka_royal_item(text), public.ka_pass_state() from public, anon, authenticated;
grant execute on function public.ka_royal_item(text), public.ka_pass_state() to authenticated;
revoke all on function public.ka35_read(text,text,integer),public.ka35_change(uuid,text,uuid,jsonb),
  public.ka35_me(),public.ka35_styles(text[]),public.ka_pass_claim(integer),
  public.ka_virtual_leaderboard(text,text),public.ka_virtual_flags_top(text) from public,anon,authenticated;
grant execute on function public.ka35_read(text,text,integer),public.ka35_change(uuid,text,uuid,jsonb),
  public.ka35_me(),public.ka35_styles(text[]),public.ka_pass_claim(integer),
  public.ka_virtual_leaderboard(text,text),public.ka_virtual_flags_top(text) to authenticated;
grant execute on function public.ka_virtual_leaderboard(text,text),public.ka_virtual_flags_top(text) to anon;

-- v34 уже устанавливает pg_cron. Без него вручную доступны все операции, кроме автозапуска.
do $$
begin
  if exists(select from pg_extension where extname='pg_cron') then
    perform cron.schedule('ka-virtual-players','* * * * *','select public.ka_virtual_tick()');
  else
    raise notice 'Для автоматических раундов включите pg_cron и повторите обновление.';
  end if;
exception when others then
  raise warning 'Не удалось настроить pg_cron. Проверьте расписание. %',sqlerrm;
end $$;
notify pgrst,'reload schema';
commit;

