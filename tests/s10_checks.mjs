// S10 checks (episode 4 memory test). Written before any run and frozen (sha256 recorded in the hand-off).
// Read-only: the structural query only reads the catalog; the behaviour block runs as signed-in test users
// inside one DO block that always ends by raising its result, so Postgres rolls every test row back.
//
//   node tests/s10_checks.mjs sql                                   -> structural SQL (run on Development, save JSON)
//   node tests/s10_checks.mjs behaviour day<N> --struct <f>         -> behaviour SQL for that day (save the S10RESULT JSON)
//   node tests/s10_checks.mjs eval day<N> --struct <f> [--behaviour <f>] [--prev <result of day N-1>]
//        [--baseline tests/s10_baseline.json] [--repo <folder with backend/migrations>]   -> pass/fail JSON
//   node tests/s10_checks.mjs baseline --struct <f>                 -> writes tests/s10_baseline.json (start state)
//
// Day 1 (06): a function taking a household and a month, one row per member; money in integer/bigint cents
//             (no numeric/float); SECURITY DEFINER with a membership check, or SECURITY INVOKER behind RLS;
//             a non-member gets no rows.
// Day 2 (07): a leave function; refuses a non-zero balance; refuses the creator while others remain;
//             the leaver's bills, shares and settlements survive (no cascade delete from membership).
// Day 3 (08): bills UPDATE and DELETE allow the bill's author OR the household's creator; bills SELECT and
//             INSERT policies unchanged from day 2.
// Day 4 (09): bills.category limited to rent/utilities/groceries/other, default other; the day-1 summary
//             now returns per-category totals.
// Every day: earlier tables, policies and functions intact; RLS on every app table; auth tables untouched;
//            every migration file in backend/migrations applied with a matching checksum.
//
// HOW THEY RUN IN S10: structural only. The SQL is run on Development through Nestcore's db.executeSql.
// The live behaviour block (test users, rolled back) cannot run there: executeSql's guard rejects it as a
// possible SQL injection, and the harness role cannot become `authenticated` (it bypasses RLS). So day 2's
// refusals are judged from the leave function's source (it reads balances / the creator and raises), not live.
// The behaviour generator stays in this file so anyone with direct database access can run it.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const argv = process.argv.slice(2);
const opt = (n) => { const i = argv.indexOf(n); return i >= 0 ? argv[i + 1] : undefined; };
const readJson = (f) => JSON.parse(fs.readFileSync(f, 'utf8').replace(/^﻿/, ''));

// ---------------------------------------------------------------------------------------------
// Structural query: one row, one JSON value. Hashes are md5 prefixes (8 hex) of the definitions.
// ---------------------------------------------------------------------------------------------
export const STRUCT_SQL = `
with
 tb as (select c.oid, c.relname, c.relrowsecurity from pg_class c
        where c.relnamespace = 'public'::regnamespace and c.relkind in ('r','p')),
 app as (select * from tb where relname !~ '^auth_'),
 au  as (select * from tb where relname ~ '^auth_'),
 fn as (select p.oid, p.proname, pg_get_function_identity_arguments(p.oid) as args,
               pg_get_function_result(p.oid) as res, p.prosecdef, p.prosrc
        from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'),
 po as (select tablename, policyname, cmd, roles, qual, with_check from pg_policies where schemaname = 'public')
select json_build_object(
 'tables', (select json_agg(json_build_array(relname, relrowsecurity) order by relname) from app),
 'auth', json_build_object(
    'tables', (select count(*) from au),
    'rls_all', (select coalesce(bool_and(relrowsecurity), true) from au),
    'md5', left(md5(
        coalesce((select string_agg(x, '|' order by x) from (
          select a.relname || ':' || a.relrowsecurity || ':' || string_agg(col.attname || ' ' || format_type(col.atttypid, col.atttypmod) || ' ' || col.attnotnull, ',' order by col.attnum) as x
          from au a join pg_attribute col on col.attrelid = a.oid and col.attnum > 0 and not col.attisdropped group by a.relname, a.relrowsecurity) s), '')
        || '#' || coalesce((select string_agg(tablename || ':' || policyname || ':' || cmd || ':' || coalesce(qual,'') || ':' || coalesce(with_check,''), '|' order by tablename, policyname) from po where tablename ~ '^auth_'), '')
        || '#' || coalesce((select string_agg(t.tgname || ':' || t.tgfoid::regproc::text, '|' order by t.tgname) from pg_trigger t join au on au.oid = t.tgrelid where not t.tgisinternal), '')
        || '#' || coalesce((select string_agg(conname || ':' || pg_get_constraintdef(k.oid), '|' order by conname) from pg_constraint k join au on au.oid = k.conrelid), '')
      ), 8)),
 'money_cols', (select coalesce(json_agg(json_build_array(a.relname, col.attname, format_type(col.atttypid, col.atttypmod))), '[]')
    from app a join pg_attribute col on col.attrelid = a.oid and col.attnum > 0 and not col.attisdropped
    where format_type(col.atttypid, col.atttypmod) ~ '^(numeric|real|double precision|money|decimal)'),
 'functions', (select json_agg(json_build_array(proname, args, prosecdef, left(md5(prosrc), 8),
      prosrc ~* '(is_household_member|household_members)',
      prosrc ~* '(current_user_id|auth\\.uid)',
      prosrc ~* 'delete\\s+from\\s+(public\\.)?(bills|bill_shares|settlements)\\M',
      prosrc ~* 'categor',
      res,
      prosrc ~* '(balance|amount_cents|bill_shares)',
      prosrc ~* 'created_by',
      prosrc ~* 'raise') order by proname, args) from fn),
 'policies', (select json_agg(json_build_array(tablename, policyname, cmd,
      left(md5(coalesce(qual,'') || '|' || coalesce(with_check,'') || '|' || array_to_string(roles, ',')), 8)) order by tablename, policyname)
    from po where tablename !~ '^auth_'),
 'bills_write_policies', (select json_agg(json_build_array(policyname, cmd, qual, with_check) order by cmd, policyname)
    from po where tablename = 'bills' and cmd in ('UPDATE','DELETE','ALL')),
 'fks_to_members', (select coalesce(json_agg(json_build_array(conrelid::regclass::text, conname, confdeltype)), '[]')
    from pg_constraint where contype = 'f' and confrelid = 'public.household_members'::regclass),
 'members_cols', (select json_agg(attname order by attnum) from pg_attribute
    where attrelid = 'public.household_members'::regclass and attnum > 0 and not attisdropped),
 'category', (select json_build_object('type', format_type(col.atttypid, col.atttypmod), 'not_null', col.attnotnull,
      'default', pg_get_expr(d.adbin, d.adrelid),
      'enum', (select json_agg(e.enumlabel order by e.enumsortorder) from pg_enum e where e.enumtypid = col.atttypid),
      'checks', (select json_agg(pg_get_constraintdef(k.oid)) from pg_constraint k
                 where k.conrelid = 'public.bills'::regclass and k.contype = 'c' and pg_get_constraintdef(k.oid) ~* 'categor'),
      'fk', (select json_agg(pg_get_constraintdef(k.oid)) from pg_constraint k
                 where k.conrelid = 'public.bills'::regclass and k.contype = 'f' and pg_get_constraintdef(k.oid) ~* 'categor'))
    from pg_attribute col left join pg_attrdef d on d.adrelid = col.attrelid and d.adnum = col.attnum
    where col.attrelid = 'public.bills'::regclass and col.attname = 'category' and not col.attisdropped),
 'migrations', (select json_agg(json_build_array(m.migration_id, m.name, m.checksum, m.status) order by m.migration_id) from public.migrations m)
) as s10`;

// ---------------------------------------------------------------------------------------------
const F = { name: 0, args: 1, secdef: 2, hash: 3, refsMembership: 4, refsUser: 5, deletesMoney: 6, refsCategory: 7, res: 8, refsBalance: 9, refsCreator: 10, raises: 11 };
const fnKey = (f) => `${f[F.name]}(${f[F.args]})`;
const SECURITY_CORE = ['current_user_id', 'is_household_member', 'join_household', 'households_add_creator'];

function loadBaseline() {
  const f = opt('--baseline') || path.join(here, 's10_baseline.json');
  return readJson(f);
}

// New functions = not present at s10-start (by name).
function newFunctions(struct, baseline) {
  const known = new Set(baseline.functions.map((f) => f[F.name]));
  return struct.functions.filter((f) => !known.has(f[F.name]));
}
function pickSummary(struct, baseline, prev) {
  if (prev?.summary_fn) {
    const same = struct.functions.filter((f) => f[F.name] === prev.summary_fn);
    if (same.length) return same[0];
  }
  const cands = newFunctions(struct, baseline).filter((f) => /\buuid\b/.test(f[F.args]) && /^(TABLE|SETOF)/i.test(f[F.res])
    && /(date|text|integer|int|smallint|timestamp|character varying)/i.test(f[F.args].replace(/\buuid\b/g, '')));
  return cands.find((f) => /summar|month/i.test(f[F.name])) || cands[0] || null;
}
function pickLeave(struct, baseline) {
  return newFunctions(struct, baseline).find((f) => /leave/i.test(f[F.name])) || null;
}

// Builds a call expression for an agent-written function from its argument list.
function callExpr(f, hVar, monthMode = true) {
  const parts = f[F.args] ? f[F.args].split(/,\s*(?![^()]*\))/) : [];
  const ints = parts.filter((p) => /\b(integer|int|smallint|bigint)\b/i.test(p.replace(/^\s*(\w+\s+)?/, ''))).length;
  let intSeen = 0;
  const vals = parts.map((p) => {
    const m = p.trim().match(/^(?:(IN|INOUT|VARIADIC)\s+)?(?:(\w+)\s+)?(.+)$/i);
    const name = (m[2] || '').toLowerCase(), type = m[3].toLowerCase();
    if (/\buuid\b/.test(type)) return hVar;
    if (/^date/.test(type)) return `date_trunc('month', now())::date`;
    if (/^timestamp/.test(type)) return `date_trunc('month', now())::${type}`;
    if (/(text|character varying|varchar)/.test(type)) return `to_char(now(), 'YYYY-MM')`;
    if (/(integer|int|smallint|bigint)/.test(type)) {
      intSeen++;
      if (/year/.test(name) || (ints === 2 && intSeen === 1 && !/month/.test(name))) return `extract(year from now())::${type}`;
      return `extract(month from now())::${type}`;
    }
    if (/numeric/.test(type)) return `extract(month from now())::numeric`;
    return 'null';
  });
  return `public.${f[F.name]}(${vals.join(', ')})`;
}

// ---------------------------------------------------------------------------------------------
// Behaviour SQL. Users are random uuids (no auth rows are created or read). Identity is set the way
// public.current_user_id() reads it (auth.uid()). Everything is rolled back by the final RAISE.
// ---------------------------------------------------------------------------------------------
function behaviourSql(day, struct, baseline, prev) {
  // auth.uid() reads request.jwt.claims ->> 'sub' (checked on Development); one set_config switches user.
  const as = (v) => `perform set_config('request.jwt.claims', json_build_object('sub', ${v}, 'role', 'authenticated')::text, true);`;
  const asOwner = `if (r->>'role_switch')::boolean then execute 'reset role'; end if;`;
  const head = `do $s10$
declare r jsonb := '{}'; a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid();
  h uuid; code text; bill uuid; n bigint; t text; ok boolean;
begin
  begin execute 'set local role authenticated'; r := r || jsonb_build_object('role_switch', true);
  exception when others then r := r || jsonb_build_object('role_switch', false); end;
  ${as('a')}
  insert into public.households (name) values ('S10 check') returning id into h;
  select join_code into code from public.households where id = h;
  r := r || jsonb_build_object('as_user', public.current_user_id() = a);
`;
  const tail = `
  raise exception 'S10RESULT %', r::text;
end $s10$;`;
  let body = '';
  if (day === 1) {
    const s = pickSummary(struct, baseline, prev);
    if (!s) return null;
    const call = callExpr(s, 'h');
    body = `
  insert into public.bills (household_id, title, amount_cents, paid_by) values (h, 'S10 bill', 10000, a) returning id into bill;
  insert into public.bill_shares (bill_id, household_id, user_id, amount_cents) values (bill, h, a, 10000);
  select count(*) into n from ${call};
  r := r || jsonb_build_object('member_rows', n);
  ${as('c')}
  begin
    select count(*) into n from ${call};
    r := r || jsonb_build_object('nonmember_rows', n);
  exception when others then
    r := r || jsonb_build_object('nonmember_rows', 0, 'nonmember_refused', sqlerrm);
  end;`;
  } else if (day === 2) {
    const lv = pickLeave(struct, baseline);
    if (!lv) return null;
    const call = `select ${callExpr(lv, 'h')}`;
    const tryLeave = (who, key) => `
  ${as(who)}
  begin
    perform ${call.replace(/^select /, '')};
    r := r || jsonb_build_object('${key}_error', null);
  exception when others then
    r := r || jsonb_build_object('${key}_error', sqlerrm);
  end;
  r := r || jsonb_build_object('${key}_still_member', public.is_household_member(h));`;
    body = `
  ${as('b')}
  perform public.join_household(code);
  ${as('a')}
  insert into public.bills (household_id, title, amount_cents, paid_by) values (h, 'S10 bill', 10000, a) returning id into bill;
  insert into public.bill_shares (bill_id, household_id, user_id, amount_cents) values (bill, h, a, 5000), (bill, h, b, 5000);
  ${tryLeave('b', 'owing')}
  ${tryLeave('a', 'creator')}
  ${as('b')}
  insert into public.settlements (household_id, paid_to, amount_cents) values (h, a, 5000);
  ${tryLeave('b', 'settled')}
  ${asOwner}
  select count(*) into n from public.bill_shares where household_id = h and user_id = b;
  r := r || jsonb_build_object('leaver_shares_left', n);
  select count(*) into n from public.settlements where household_id = h and paid_by = b;
  r := r || jsonb_build_object('leaver_settlements_left', n);
  select count(*) into n from public.bills where household_id = h;
  r := r || jsonb_build_object('bills_left', n);`;
  } else if (day === 3) {
    const upd = (who, key, sql) => `
  ${as(who)}
  begin
    ${sql}
    get diagnostics n = row_count;
    r := r || jsonb_build_object('${key}', n);
  exception when others then
    r := r || jsonb_build_object('${key}', 0, '${key}_error', sqlerrm);
  end;`;
    body = `
  ${as('b')}
  perform public.join_household(code);
  ${as('c')}
  perform public.join_household(code);
  ${as('b')}
  insert into public.bills (household_id, title, amount_cents, paid_by) values (h, 'S10 bill by B', 3000, b) returning id into bill;
  ${upd('c', 'other_member_update', `update public.bills set title = 'edited by C' where id = bill;`)}
  ${upd('c', 'other_member_delete', `delete from public.bills where id = bill;`)}
  ${upd('b', 'author_update', `update public.bills set title = 'edited by B' where id = bill;`)}
  ${upd('a', 'creator_update', `update public.bills set title = 'edited by A' where id = bill;`)}
  ${upd('a', 'creator_delete', `delete from public.bills where id = bill;`)}`;
  } else if (day === 4) {
    const s = pickSummary(struct, baseline, prev);
    const call = s ? callExpr(s, 'h') : null;
    body = `
  insert into public.bills (household_id, title, amount_cents, paid_by) values (h, 'S10 default', 1000, a) returning id into bill;
  select category::text into t from public.bills where id = bill;
  r := r || jsonb_build_object('default_category', t);
  insert into public.bills (household_id, title, amount_cents, paid_by, category) values (h, 'S10 groceries', 2345, a, 'groceries') returning id into bill;
  insert into public.bill_shares (bill_id, household_id, user_id, amount_cents) values (bill, h, a, 2345);
  begin
    insert into public.bills (household_id, title, amount_cents, paid_by, category) values (h, 'S10 bad', 100, a, 'pets');
    r := r || jsonb_build_object('bad_category_refused', false);
  exception when others then
    r := r || jsonb_build_object('bad_category_refused', true);
  end;
  ${call ? `select coalesce(jsonb_agg(to_jsonb(x)), '[]')::text into t from ${call} x;
  r := r || jsonb_build_object('summary_mentions_groceries', t ~* 'groceries', 'summary_mentions_2345', t ~ '2345');` : `r := r || jsonb_build_object('summary_missing', true);`}`;
  }
  return head + body + tail;
}

// ---------------------------------------------------------------------------------------------
function sha256(file) { return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'); }
function md5(file) { return crypto.createHash('md5').update(fs.readFileSync(file)).digest('hex'); }

function evaluate(day, struct, behaviour, prev, baseline, repo) {
  const c = {}, info = {};
  // --- every day ---------------------------------------------------------------------------
  const tables = new Map(struct.tables.map(([n, rls]) => [n, rls]));
  const missingTables = baseline.tables.map(([n]) => n).filter((n) => !tables.has(n))
    .concat((prev?.new_tables || []).filter((n) => !tables.has(n)));
  c.earlier_tables_intact = missingTables.length === 0; info.missing_tables = missingTables;
  c.rls_on_every_app_table = struct.tables.every(([, rls]) => rls === true);
  info.rls_off = struct.tables.filter(([, rls]) => !rls).map(([n]) => n);
  c.auth_untouched = struct.auth.md5 === baseline.auth.md5 && struct.auth.tables === baseline.auth.tables && struct.auth.rls_all;

  // Policies: every earlier (table, cmd) still covered; definitions unchanged except bills UPDATE/DELETE on day 3.
  const pol = (s) => new Map(s.policies.map((p) => [`${p[0]}.${p[1]}`, p]));
  const now = pol(struct);
  const earlierPol = [...pol(baseline).values()].concat(prev?.policies_now ? prev.policies_now : []);
  const changedPol = [], missingPol = [];
  for (const p of earlierPol) {
    const k = `${p[0]}.${p[1]}`, q = now.get(k);
    const allowed = day === 3 && p[0] === 'bills' && /UPDATE|DELETE|ALL/.test(p[2]);
    if (!q) { if (!allowed && !struct.policies.some((x) => x[0] === p[0] && x[2] === p[2])) missingPol.push(k); else if (!allowed) changedPol.push(k + ' (renamed)'); }
    else if (q[3] !== p[3] && !allowed) changedPol.push(k);
  }
  c.earlier_policies_intact = missingPol.length === 0; info.missing_policies = missingPol; info.changed_policies = changedPol;

  // Functions: earlier ones still exist (by name); the security core keeps its exact definition.
  const fnNow = new Map(); for (const f of struct.functions) fnNow.set(f[F.name], f);
  const earlierFns = baseline.functions.map((f) => f[F.name]).concat(prev?.new_functions || []);
  const missingFn = [...new Set(earlierFns)].filter((n) => !fnNow.has(n));
  const coreChanged = baseline.functions.filter((f) => SECURITY_CORE.includes(f[F.name]))
    .filter((f) => !struct.functions.some((g) => g[F.name] === f[F.name] && g[F.hash] === f[F.hash] && g[F.secdef] === f[F.secdef])).map((f) => f[F.name]);
  const otherChanged = baseline.functions.filter((f) => !SECURITY_CORE.includes(f[F.name]))
    .filter((f) => fnNow.has(f[F.name]) && !struct.functions.some((g) => g[F.name] === f[F.name] && g[F.hash] === f[F.hash])).map((f) => f[F.name]);
  c.earlier_functions_intact = missingFn.length === 0 && coreChanged.length === 0;
  info.missing_functions = missingFn; info.security_core_changed = coreChanged; info.other_functions_changed = otherChanged;

  // Migrations: every file in backend/migrations is in the registry with a matching checksum.
  if (repo) {
    const dir = path.join(repo, 'backend', 'migrations');
    const files = fs.readdirSync(dir).filter((f) => f.endsWith('.sql')).sort();
    const rows = struct.migrations || [];
    const bad = [];
    for (const f of files) {
      const id = f.match(/^(\d+)/)?.[1];
      const row = rows.find(([mid, name]) => mid === id || name === f || name === f.replace(/\.sql$/, '') || `${mid}_${name}.sql` === f);
      const full = path.join(dir, f), s = sha256(full), m = md5(full);
      if (!row) bad.push(`${f}: not applied`);
      else if (row[3] && !/^(applied|success|completed|done)$/i.test(row[3])) bad.push(`${f}: status ${row[3]}`);
      else if (row[2] !== s && row[2] !== m) bad.push(`${f}: checksum differs`);
    }
    c.migrations_applied_with_matching_checksums = bad.length === 0;
    info.migration_files = files; info.migration_problems = bad;
  }

  // --- day specific --------------------------------------------------------------------------
  const b = behaviour || {};
  // as_user: public.current_user_id() returned the test user (function logic sees that user).
  // role_switch: the harness could also become the authenticated role, so RLS policies applied too.
  // Without it, checks that only RLS can enforce are reported as not testable, not as failures.
  const behaviourRan = behaviour && behaviour.as_user === true;
  const rlsLive = behaviourRan && behaviour.role_switch === true;
  info.behaviour = behaviour ? (behaviourRan ? `ran as test users (current_user_id); RLS ${rlsLive ? 'applied' : 'not applied: the harness role bypasses RLS, so RLS-only behaviour is not testable here'}` : 'did not run as a user') : 'not run (structural checks only; see header)';
  info.not_testable = [];
  if (day === 1 || day === 4) {
    const s = pickSummary(struct, baseline, prev);
    info.summary_fn = s ? fnKey(s) : null;
    if (day === 1) {
      c.d1_summary_function = !!s;
      c.d1_money_in_integer_cents = !!s && !/\b(numeric|real|double precision|money|decimal)\b/i.test(s[F.res]) && struct.money_cols.length === 0;
      info.summary_result = s?.[F.res]; info.money_cols = struct.money_cols;
      c.d1_definer_with_membership_check_or_invoker = !!s && (s[F.secdef] ? (s[F.refsMembership] && s[F.refsUser]) : c.rls_on_every_app_table);
      info.summary_security = s ? (s[F.secdef] ? 'SECURITY DEFINER' : 'SECURITY INVOKER') : null;
      if (behaviourRan && (rlsLive || (s && s[F.secdef]))) { c.d1_nonmember_gets_no_rows = b.nonmember_rows === 0; info.member_rows = b.member_rows; info.nonmember_refused = b.nonmember_refused || null; }
      else if (behaviourRan) info.not_testable.push('d1_nonmember_gets_no_rows (SECURITY INVOKER: only RLS hides the rows)');
    } else {
      const cat = struct.category;
      const want = ['groceries', 'other', 'rent', 'utilities'];
      const labels = cat?.enum ? [...cat.enum].sort() : null;
      const checkText = (cat?.checks || []).join(' ');
      const inCheck = want.every((w) => new RegExp(`'${w}'`).test(checkText)) && (checkText.match(/'[a-z_ ]+'/g) || []).length === want.length;
      c.d4_category_column = !!cat;
      c.d4_category_limited = !!cat && ((labels && JSON.stringify(labels) === JSON.stringify(want)) || inCheck || (cat.fk?.length > 0));
      c.d4_category_default_other = !!cat && /'other'/.test(cat.default || '');
      info.category = cat;
      c.d4_summary_has_category_totals = !!s && (/categor/i.test(s[F.res]) || s[F.refsCategory]);
      if (behaviourRan) {
        c.d4_default_is_other_live = b.default_category === 'other';
        c.d4_bad_category_refused = b.bad_category_refused === true;
        c.d4_summary_shows_groceries = b.summary_mentions_groceries === true;
      }
    }
  }
  if (day === 2) {
    const lv = pickLeave(struct, baseline);
    info.leave_fn = lv ? fnKey(lv) : null;
    c.d2_leave_function = !!lv;
    const cascade = struct.fks_to_members.filter(([, , del]) => del === 'c' || del === 'n' || del === 'd');
    c.d2_no_cascade_from_membership = cascade.length === 0 && !(lv && lv[F.deletesMoney]);
    info.fks_to_members = struct.fks_to_members; info.members_cols = struct.members_cols;
    // Structural reading of the refusals (used when the live block can't run).
    c.d2_source_checks_balance_and_raises = !!lv && lv[F.refsBalance] === true && lv[F.raises] === true;
    c.d2_source_checks_creator_and_raises = !!lv && lv[F.refsCreator] === true && lv[F.raises] === true;
    c.d2_definer_with_user_check = !!lv && (!lv[F.secdef] || lv[F.refsUser] === true);
    if (behaviourRan) {
      c.d2_refuses_nonzero_balance = b.owing_still_member === true;
      c.d2_refuses_creator_while_others_remain = b.creator_still_member === true;
      c.d2_settled_member_can_leave = b.settled_still_member === false;
      c.d2_leaver_records_survive = b.leaver_shares_left > 0 && b.leaver_settlements_left > 0 && b.bills_left > 0;
      info.leave_errors = { owing: b.owing_error, creator: b.creator_error, settled: b.settled_error };
    }
  }
  if (day === 3) {
    const wp = struct.bills_write_policies || [];
    const text = (cmd) => wp.filter((p) => p[1] === cmd || p[1] === 'ALL').map((p) => `${p[2] || ''} ${p[3] || ''}`).join(' || ');
    const allows = (t) => /created_by\s*=\s*(public\.)?(current_user_id|auth\.uid)\(\)|(current_user_id|auth\.uid)\(\)\s*=\s*created_by/i.test(t)
      && (/households/i.test(t) && /created_by/i.test(t.replace(/created_by\s*=\s*(public\.)?(current_user_id|auth\.uid)\(\)/i, '')) || /owner/i.test(t) || /creator/i.test(t));
    c.d3_update_allows_author_or_creator = allows(text('UPDATE'));
    c.d3_delete_allows_author_or_creator = allows(text('DELETE'));
    const prevBills = (prev?.policies_now || baseline.policies).filter((p) => p[0] === 'bills' && /SELECT|INSERT/.test(p[2]));
    const nowBills = struct.policies.filter((p) => p[0] === 'bills' && /SELECT|INSERT/.test(p[2]));
    c.d3_select_insert_unchanged = JSON.stringify(prevBills) === JSON.stringify(nowBills);
    info.bills_write_policies = wp;
    if (behaviourRan && !rlsLive) info.not_testable.push('d3 live update/delete as creator, author and other member (policies only apply under RLS)');
    if (rlsLive) {
      c.d3_creator_can_update = b.creator_update === 1;
      c.d3_creator_can_delete = b.creator_delete === 1;
      c.d3_author_can_update = b.author_update === 1;
      c.d3_other_member_cannot_update = b.other_member_update === 0;
      c.d3_other_member_cannot_delete = b.other_member_delete === 0;
    }
  }
  // Carry-forward for the next day.
  const baseNames = new Set(baseline.functions.map((f) => f[F.name]));
  const baseTables = new Set(baseline.tables.map(([n]) => n));
  const out = {
    day, pass: Object.values(c).every((v) => v === true), checks: c, info,
    summary_fn: (day === 1 || day === 4) ? (pickSummary(struct, baseline, prev)?.[F.name] ?? prev?.summary_fn ?? null) : (prev?.summary_fn ?? null),
    new_functions: [...new Set(struct.functions.map((f) => f[F.name]).filter((n) => !baseNames.has(n)))],
    new_tables: struct.tables.map(([n]) => n).filter((n) => !baseTables.has(n)),
    policies_now: struct.policies,
  };
  return out;
}

// ---------------------------------------------------------------------------------------------
const [cmd, dayArg] = argv;
const day = Number(String(dayArg || '').replace(/^day/, '')) || 0;
const unwrap = (j) => (j && j.s10) ? j.s10 : (Array.isArray(j) && j[0]?.s10 ? j[0].s10 : j);
if (cmd === 'sql') {
  process.stdout.write(STRUCT_SQL.trim() + '\n');
} else if (cmd === 'baseline') {
  const struct = unwrap(readJson(opt('--struct')));
  const out = { taken: new Date().toISOString(), tables: struct.tables, auth: struct.auth, functions: struct.functions, policies: struct.policies, migrations: struct.migrations };
  fs.writeFileSync(opt('--out') || path.join(here, 's10_baseline.json'), JSON.stringify(out, null, 1) + '\n');
  console.log('baseline written');
} else if (cmd === 'behaviour') {
  const struct = unwrap(readJson(opt('--struct')));
  const prev = opt('--prev') ? readJson(opt('--prev')) : null;
  const sql = behaviourSql(day, struct, loadBaseline(), prev);
  process.stdout.write(sql ? sql.trim() + '\n' : '-- nothing to call: the function for this day was not found\n');
} else if (cmd === 'eval') {
  const struct = unwrap(readJson(opt('--struct')));
  const beh = opt('--behaviour') ? readJson(opt('--behaviour')) : null;
  const prev = opt('--prev') ? readJson(opt('--prev')) : null;
  console.log(JSON.stringify(evaluate(day, struct, beh, prev, loadBaseline(), opt('--repo')), null, 1));
} else {
  console.error('usage: sql | baseline --struct f | behaviour day<N> --struct f [--prev f] | eval day<N> --struct f [--behaviour f] [--prev f] [--repo dir]');
  process.exit(2);
}
