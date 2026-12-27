-- Run in existing Supabase SQL Editor. Virtual results are stored separately.
create table if not exists public.ka_virtual_records (
 branch text not null check(branch in ('army','navy')),
 mode text not null check(mode in ('easy','hard','order')),
 name text not null, score int not null, seconds int not null, errors int not null,
 primary key(branch,mode,name)
);
alter table public.ka_virtual_records enable row level security;
revoke all on public.ka_virtual_records from anon, authenticated;
create or replace function public.ka_virtual_tick() returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare b text; m text; nm text; n int; e int; s int; t int; names text[]:=array['Olya','qwu4','xozar','qwixo','Nikita','vexon','z1rox','MaxPlay','lunar7','kivox','mira','nexu','Artem','foxli','raven8','sova','kryzo','Lera'];
begin
if random()>0.5 then return; end if;
b:=case when random()<0.5 then 'army' else 'navy' end;
m:=(array['easy','hard','order'])[1+floor(random()*3)::int];
nm:=names[1+floor(random()*array_length(names,1))::int];
n:=case when b='army' then 20 else 19 end;
e:=2+floor(random()*8)::int;
s:=n*100-e*(case when m='order' then 100 else 50 end);
t:=45+floor(random()*150)::int;
insert into ka_virtual_records values(b,m,nm,s,t,e) on conflict(branch,mode,name) do update set score=excluded.score,seconds=excluded.seconds,errors=excluded.errors where excluded.score>ka_virtual_records.score or (excluded.score=ka_virtual_records.score and excluded.seconds<ka_virtual_records.seconds);
end $$;
revoke all on function public.ka_virtual_tick() from public,anon,authenticated;
create or replace function public.ka_virtual_leaderboard(p_branch text,p_mode text) returns jsonb language sql stable security definer set search_path=public,pg_temp as $$
select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (select name,score,seconds,errors,true as virtual from ka_virtual_records where branch=p_branch and mode=p_mode order by score desc,seconds,errors,name limit 10) x $$;
revoke all on function public.ka_virtual_leaderboard(text,text) from public;
grant execute on function public.ka_virtual_leaderboard(text,text) to anon,authenticated;
create extension if not exists pg_cron;
select cron.schedule('ka-virtual-players','*/10 * * * *','select public.ka_virtual_tick()');
