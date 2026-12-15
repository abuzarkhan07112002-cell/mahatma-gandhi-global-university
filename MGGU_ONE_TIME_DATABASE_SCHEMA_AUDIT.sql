-- MGGU ONE-TIME COMPLETE DATABASE SCHEMA + SECURITY AUDIT
-- READ ONLY: this query does not create, alter, update, or delete database objects or data.
-- Run in the intended Supabase project's SQL Editor only if a fresh live snapshot is needed.
-- Export the complete result as CSV and share it WITHOUT secrets or student data.
select object_type, object_name, details_json
from (
  select 'table_column'::text as object_type,
         c.table_name || '.' || c.column_name as object_name,
         jsonb_build_object(
           'table_schema', c.table_schema, 'table_name', c.table_name,
           'ordinal_position', c.ordinal_position, 'column_name', c.column_name,
           'data_type', c.data_type, 'udt_name', c.udt_name,
           'is_nullable', c.is_nullable, 'column_default', c.column_default,
           'character_maximum_length', c.character_maximum_length,
           'numeric_precision', c.numeric_precision, 'numeric_scale', c.numeric_scale
         ) as details_json
  from information_schema.columns c
  where c.table_schema in ('public','storage')

  union all
  select 'constraint', tc.table_schema || '.' || tc.table_name || '.' || tc.constraint_name,
         jsonb_build_object('schema',tc.table_schema,'table',tc.table_name,
           'constraint_name',tc.constraint_name,'constraint_type',tc.constraint_type,
           'definition',pg_get_constraintdef(pc.oid,true))
  from information_schema.table_constraints tc
  join pg_namespace pn on pn.nspname=tc.constraint_schema
  join pg_class pr on pr.relname=tc.table_name and pr.relnamespace=pn.oid
  join pg_constraint pc on pc.conrelid=pr.oid and pc.conname=tc.constraint_name
  where tc.constraint_schema in ('public','storage')

  union all
  select 'table_security', n.nspname || '.' || c.relname,
         jsonb_build_object('schema',n.nspname,'table',c.relname,
           'rls_enabled',c.relrowsecurity,'rls_forced',c.relforcerowsecurity,
           'owner',pg_get_userbyid(c.relowner))
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname in ('public','storage') and c.relkind in ('r','p')

  union all
  select 'table_grant', table_schema || '.' || table_name || '.' || grantee || '.' || privilege_type,
         jsonb_build_object('schema',table_schema,'table',table_name,'grantee',grantee,
           'privilege',privilege_type,'is_grantable',is_grantable)
  from information_schema.role_table_grants
  where table_schema in ('public','storage')

  union all
  select 'index', schemaname || '.' || tablename || '.' || indexname,
         jsonb_build_object('schema',schemaname,'table',tablename,'index_name',indexname,'definition',indexdef)
  from pg_indexes where schemaname in ('public','storage')

  union all
  select 'rls_policy', schemaname || '.' || tablename || '.' || policyname,
         jsonb_build_object('schema',schemaname,'table',tablename,'policy_name',policyname,
           'permissive',permissive,'roles',roles,'command',cmd,'using_expression',qual,'check_expression',with_check)
  from pg_policies where schemaname in ('public','storage')

  union all
  select 'trigger', event_object_schema || '.' || event_object_table || '.' || trigger_name,
         jsonb_build_object('schema',event_object_schema,'table',event_object_table,
           'trigger_name',trigger_name,'event_manipulation',event_manipulation,
           'action_timing',action_timing,'action_orientation',action_orientation,
           'action_statement',action_statement)
  from information_schema.triggers
  where trigger_schema in ('public','auth','storage')

  union all
  select 'function', p.oid::regprocedure::text,
         jsonb_build_object('schema',n.nspname,'name',p.proname,
           'identity_arguments',pg_get_function_identity_arguments(p.oid),
           'result_type',pg_get_function_result(p.oid),'security_definer',p.prosecdef,
           'volatility',p.provolatile,'language',l.lanname,'owner',pg_get_userbyid(p.proowner),
           'configuration',p.proconfig,'definition',pg_get_functiondef(p.oid))
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace join pg_language l on l.oid=p.prolang
  where n.nspname in ('public','auth','storage')
    and p.prokind in ('f','p')

  union all
  select 'function_grant', p.oid::regprocedure::text || '.' || coalesce(r.rolname,'PUBLIC') || '.' || a.privilege_type,
         jsonb_build_object('function',p.oid::regprocedure::text,
           'grantee',coalesce(r.rolname,'PUBLIC'),'privilege',a.privilege_type,
           'is_grantable',a.is_grantable)
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  cross join lateral aclexplode(coalesce(p.proacl, acldefault('f',p.proowner))) a
  left join pg_roles r on r.oid=a.grantee
  where n.nspname in ('public','auth','storage')

  union all
  select 'enum_type', n.nspname || '.' || t.typname,
         jsonb_build_object('schema',n.nspname,'type_name',t.typname,
           'labels',jsonb_agg(e.enumlabel order by e.enumsortorder))
  from pg_type t join pg_namespace n on n.oid=t.typnamespace
  join pg_enum e on e.enumtypid=t.oid
  where n.nspname='public' group by n.nspname,t.typname

  union all
  select 'storage_bucket', b.id,
         jsonb_build_object('id',b.id,'name',b.name,'public',b.public,
           'file_size_limit',b.file_size_limit,'allowed_mime_types',b.allowed_mime_types)
  from storage.buckets b
) audit
order by object_type, object_name;
