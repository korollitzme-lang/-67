begin;
create or replace function public.ka_leaderboard()
returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(to_jsonb(r) order by r.score desc,r.seconds,r.errors,r.created_at,r.name),'[]'::jsonb)
 from (select r0.name,r0.score,r0.seconds,r0.errors,r0.created_at,
       exists(select 1 from ka_private.admins a where a.uid=r0.uid) as admin
       from ka_private.records r0
       where not exists(select 1 from ka_private.game_blocks b where b.uid=r0.uid)
       order by r0.score desc,r0.seconds,r0.errors,r0.created_at,r0.name limit 10) r;
$$;
revoke all on function public.ka_leaderboard() from public, anon, authenticated;
grant execute on function public.ka_leaderboard() to anon, authenticated;
create or replace function public.ka_hard_leaderboard()
returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(to_jsonb(r) order by r.score desc,r.seconds,r.errors,r.created_at,r.name),'[]'::jsonb)
 from (select r0.name,r0.score,r0.seconds,r0.errors,r0.created_at,
       exists(select 1 from ka_private.admins a where a.uid=r0.uid) as admin
       from ka_private.hard_records r0
       where not exists(select 1 from ka_private.game_blocks b where b.uid=r0.uid)
       order by r0.score desc,r0.seconds,r0.errors,r0.created_at,r0.name limit 10) r;
$$;
revoke all on function public.ka_hard_leaderboard() from public, anon, authenticated;
grant execute on function public.ka_hard_leaderboard() to anon, authenticated;
notify pgrst, 'reload schema';
commit;
