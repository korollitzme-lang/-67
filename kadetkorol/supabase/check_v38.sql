-- Только чтение. Сверка сигнатур из исходников V38 с каталогом PostgreSQL.
-- NULL в found_signature означает, что совпадение не найдено.
WITH expected(signature) AS (
  VALUES
    ('ka_is_admin()'),
    ('ka_admin_players(integer)'),
    ('ka_branch_start(text,text,integer)'),
    ('ka_branch_finish(uuid,jsonb,text,text,integer)'),
    ('ka_branch_profile(text)'),
    ('ka_branch_leaderboard(text,text)'),
    ('ka_order_start(text)'),
    ('ka_order_finish(uuid,jsonb)'),
    ('ka_order_leaderboard(text)'),
    ('ka_flags_start(text)'),
    ('ka_flags_finish(uuid,jsonb)'),
    ('ka_flags_top()'),
    ('ka_xp_total()'),
    ('ka_royal_state()'),
    ('ka_royal_daily()'),
    ('ka_royal_item(text)'),
    ('ka_pass_state()'),
    ('ka_pass_claim(integer)'),
    ('ka35_me()'),
    ('ka35_styles(text[])'),
    ('ka35_read(text,text,integer)'),
    ('ka35_change(uuid,text,uuid,jsonb)')
), matches AS (
  SELECT signature, pg_catalog.to_regprocedure('public.' || signature) AS proc
  FROM expected
)
SELECT signature AS expected_signature, proc::text AS found_signature,
       pg_catalog.has_function_privilege('authenticated', proc::oid, 'EXECUTE') AS authenticated_can_execute
FROM matches
ORDER BY proc IS NOT NULL, signature;
