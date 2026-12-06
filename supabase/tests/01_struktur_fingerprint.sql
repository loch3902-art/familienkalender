-- Vergleicht die Struktur zweier Projekte: in beiden ausführen, Ergebnisse müssen gleich sein.
-- Liest nur Katalogdaten, keine Inhalte.
with parts as (
  select 'column' k, table_name||'.'||column_name||':'||data_type||':'||is_nullable||':'||coalesce(column_default,'')||':'||coalesce(is_identity,'') v
    from information_schema.columns where table_schema='public'
  union all select 'constraint', conrelid::regclass::text||'.'||conname||':'||pg_get_constraintdef(oid)
    from pg_constraint where connamespace='public'::regnamespace
  union all select 'index', indexdef from pg_indexes where schemaname='public'
  union all select 'policy', tablename||'.'||policyname||':'||cmd||':'||roles::text||':'||coalesce(qual,'')||':'||coalesce(with_check,'')
    from pg_policies where schemaname='public'
  union all select 'function', p.proname||':'||md5(pg_get_functiondef(p.oid))||':'||coalesce(p.proacl::text,'')
    from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f'
      and p.proname not like 'http%' and p.proname not like '%net%'
  union all select 'grant', c.relname||':'||a.grantee::regrole::text||':'||a.privilege_type
    from pg_class c, aclexplode(c.relacl) a where c.relnamespace='public'::regnamespace and c.relkind='r'
  union all select 'rls', c.relname||':'||c.relrowsecurity
    from pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r'
  union all select 'realtime', schemaname||'.'||tablename from pg_publication_tables where pubname='supabase_realtime'
)
select k, count(*) anzahl, md5(string_agg(v, '|' order by v)) fingerprint from parts group by k order by k;
