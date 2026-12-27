create table if not exists public.ka_flags_rounds(id uuid primary key default gen_random_uuid(),uid uuid not null,mode text not null,questions jsonb not null,started timestamptz default clock_timestamp(),finished boolean default false);
create table if not exists public.ka_flags_records(uid uuid primary key,name text,score int,seconds int);
create table if not exists public.ka_xp(uid uuid primary key,total bigint not null default 0);
alter table public.ka_flags_rounds enable row level security;
alter table public.ka_flags_records enable row level security;
alter table public.ka_xp enable row level security;
create or replace function public.ka_flags_start(p_mode text) returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare pool text[]:=array['AW','AF','AO','AI','AX','AL','AD','AE','AR','AM','AS','AQ','TF','AG','AU','AT','AZ','BI','BE','BJ','BQ','BF','BD','BG','BH','BS','BA','BL','BY','BZ','BM','BO','BR','BB','BN','BT','BV','BW','CF','CA','CC','CH','CL','CN','CI','CM','CD','CG','CK','CO','KM','CV','CR','CU','CW','CX','KY','CY','CZ','DE','DJ','DM','DK','DO','DZ','EC','EG','ER','EH','ES','EE','ET','FI','FJ','FK','FR','FO','FM','GA','GB','GE','GG','GH','GI','GN','GP','GM','GW','GQ','GR','GD','GL','GT','GF','GU','GY','HK','HM','HN','HR','HT','HU','ID','IM','IN','IO','IE','IR','IQ','IS','IL','IT','JM','JE','JO','JP','KZ','KE','KG','KH','KI','KN','KR','KW','LA','LB','LR','LY','LC','LI','LK','LS','LT','LU','LV','MO','MF','MA','MC','MD','MG','MV','MX','MH','MK','ML','MT','MM','ME','MN','MP','MZ','MR','MS','MQ','MU','MW','MY','YT','NA','NC','NE','NF','NG','NI','NU','NL','NO','NP','NR','NZ','OM','PK','PA','PN','PE','PH','PW','PG','PL','PR','KP','PT','PY','PS','PF','QA','RE','RO','RU','RW','SA','SD','SN','SG','GS','SH','SJ','SB','SL','SV','SM','SO','PM','RS','SS','ST','SR','SK','SI','SE','SZ','SX','SC','SY','TC','TD','TG','TH','TJ','TK','TM','TL','TO','TT','TN','TR','TV','TW','TZ','UG','UA','UM','UY','US','UZ','VA','VC','VE','VG','VI','VN','VU','WF','WS','YE','ZA','ZM','ZW']; c text; opts jsonb; qs jsonb:='[]'; rid uuid; begin
if auth.uid() is null or p_mode not in ('country','image') then raise exception 'Invalid request'; end if;
for c in select x from unnest(pool) x order by random() limit 20 loop
select jsonb_agg(x order by random()) into opts from (select c as x union all select * from (select x from unnest(pool) x where x<>c order by random() limit 3) z) a;
qs:=qs||jsonb_build_array(jsonb_build_object('correct',c,'options',opts)); end loop;
insert into ka_flags_rounds(uid,mode,questions) values(auth.uid(),p_mode,qs) returning id into rid; return jsonb_build_object('id',rid,'questions',qs); end $$;
create or replace function public.ka_flags_finish(p_id uuid,p_answers jsonb) returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare r ka_flags_rounds%rowtype; sc int; t int; xp int; begin
select * into r from ka_flags_rounds where id=p_id and uid=auth.uid() and not finished for update; if not found then raise exception 'Invalid round'; end if;
if jsonb_typeof(p_answers)<>'array' or jsonb_array_length(p_answers)<>20 then raise exception 'Invalid answers'; end if;
t:=floor(extract(epoch from clock_timestamp()-r.started)); if t<10 or t>3600 then raise exception 'Invalid duration'; end if;
select count(*) into sc from generate_series(0,19) i where r.questions->i->>'correct'=p_answers->>i;
xp:=30+sc*10+case when sc=20 then 100 else 0 end;
update ka_flags_rounds set finished=true where id=p_id;
insert into ka_xp values(r.uid,xp) on conflict(uid) do update set total=ka_xp.total+excluded.total;
insert into ka_flags_records values(r.uid,split_part(auth.jwt()->>'email','@',1),sc,t) on conflict(uid) do update set score=excluded.score,seconds=excluded.seconds where excluded.score>ka_flags_records.score or (excluded.score=ka_flags_records.score and excluded.seconds<ka_flags_records.seconds);
return jsonb_build_object('score',sc,'seconds',t,'xp',xp); end $$;
create or replace function public.ka_xp_total() returns bigint language sql security definer set search_path=public,pg_temp as $$ select coalesce((select total from ka_xp where uid=auth.uid()),0) $$;
create or replace function public.ka_flags_top() returns jsonb language sql security definer set search_path=public,pg_temp as $$ select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select name,score,seconds from ka_flags_records order by score desc,seconds limit 10) x $$;
revoke all on function public.ka_flags_start(text),public.ka_flags_finish(uuid,jsonb),public.ka_xp_total(),public.ka_flags_top() from public;
grant execute on function public.ka_flags_start(text),public.ka_flags_finish(uuid,jsonb),public.ka_xp_total(),public.ka_flags_top() to authenticated;
