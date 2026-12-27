alter table public.ka_royal add column if not exists pass_claimed integer[] not null default '{}';
create or replace function public.ka_pass_state() returns integer[] language sql security definer set search_path=public,pg_temp as $$ select coalesce((select pass_claimed from ka_royal where uid=auth.uid()),'{}'::integer[]) $$;
create or replace function public.ka_pass_claim(p_level integer) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare reward integer; item text; begin
if auth.uid() is null or p_level is null or p_level not between 1 and 50 then raise exception 'Invalid reward'; end if;
if coalesce((select total from ka_xp where uid=auth.uid()),0)<p_level*200 then raise exception 'Недостаточно XP'; end if;
insert into ka_royal(uid) values(auth.uid()) on conflict do nothing;
reward:=case when p_level%10=0 then 500 else 50+p_level*10 end;
item:=case p_level when 10 then 'ice' when 20 then 'violet' when 30 then 'gold' when 50 then 'royal' else null end;
update ka_royal set coins=coins+reward,pass_claimed=array_append(pass_claimed,p_level),owned=case when item is not null and not item=any(owned) then array_append(owned,item) else owned end where uid=auth.uid() and not p_level=any(pass_claimed);
if not found then raise exception 'Награда уже получена'; end if;
end $$;
revoke all on function public.ka_pass_state(),public.ka_pass_claim(integer) from public;
grant execute on function public.ka_pass_state(),public.ka_pass_claim(integer) to authenticated;

create or replace function public.ka_royal_item(p_item text) returns void language plpgsql security definer set search_path=public,pg_temp as $$ declare cost int; r ka_royal%rowtype; begin if auth.uid() is null then raise exception 'Login required'; end if; cost:=case p_item when 'gold' then 100 when 'ice' then 150 when 'violet' then 250 when 'royal' then 2147483647 else null end; if cost is null then raise exception 'Unknown item'; end if; insert into ka_royal(uid) values(auth.uid()) on conflict do nothing; select * into r from ka_royal where uid=auth.uid() for update; if p_item=any(r.owned) then update ka_royal set equipped=p_item where uid=r.uid; elsif p_item<>'royal' and r.coins>=cost then update ka_royal set coins=coins-cost,owned=array_append(owned,p_item),equipped=p_item where uid=r.uid; else raise exception 'Not enough coins'; end if; end $$;
