SET client_min_messages = warning;
SET search_path = shopdb, public;
DROP TABLE IF EXISTS public.score;
CREATE TABLE public.score (no serial, feature text, result text);

-- check(feature, result_if_ok, sql returning true/false). Every test is rolled back.
CREATE OR REPLACE FUNCTION public.chk(f text, ok text, q text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE r boolean := false;
BEGIN
  BEGIN
    EXECUTE q INTO r;
    RAISE EXCEPTION USING ERRCODE = 'P9999';   -- undo any test data
  EXCEPTION
    WHEN SQLSTATE 'P9999' THEN NULL;
    WHEN query_canceled OR others THEN r := false;
  END;
  INSERT INTO public.score(feature, result) VALUES (f, CASE WHEN r THEN ok ELSE 'NOT AUTO' END);
END $$;

-- same, for statements that must be CALLed or must change data first
CREATE OR REPLACE FUNCTION public.run(f text, ok text, stmt text, q text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE r boolean := false;
BEGIN
  BEGIN
    EXECUTE stmt;
    EXECUTE q INTO r;
    RAISE EXCEPTION USING ERRCODE = 'P9999';
  EXCEPTION
    WHEN SQLSTATE 'P9999' THEN NULL;
    WHEN query_canceled OR others THEN r := false;
  END;
  INSERT INTO public.score(feature, result) VALUES (f, CASE WHEN r THEN ok ELSE 'NOT AUTO' END);
END $$;

SET statement_timeout = '5s';   -- a badly converted loop must not hang the test

-- tables and types
SELECT chk('Tables + column comments','AUTO', $$SELECT col_description('shopdb.customers'::regclass,2) = 'Customer name'$$);
SELECT run('AUTO_INCREMENT -> sequence continues','AUTO', $$INSERT INTO audit_log(detail) VALUES ('t')$$, $$SELECT count(*)>0 FROM audit_log$$);
SELECT run('AUTO_INCREMENT after loaded rows','AUTO', $$INSERT INTO customers(full_name,email) VALUES ('t','t@t.in')$$, $$SELECT max(customer_id)=4 FROM customers$$);
SELECT chk('ENUM -> enum type','AUTO', $$SELECT udt_name='customers_status_t' FROM information_schema.columns WHERE table_schema='shopdb' AND table_name='customers' AND column_name='status'$$);
SELECT chk('SET -> text (values not enforced)','PARTIAL', $$SELECT prefs='email,sms' FROM customers WHERE customer_id=1$$);
SELECT chk('TINYINT(1) -> smallint (not boolean)','AUTO', $$SELECT is_active=1 FROM customers WHERE customer_id=1$$);
SELECT chk('UNSIGNED -> wider type (no range check)','PARTIAL', $$SELECT big_u=18446744073709551615 FROM type_zoo$$);
SELECT chk('JSON -> jsonb','CONFIG', $$SELECT profile->>'city'='Pune' FROM customers WHERE customer_id=1$$);
SELECT chk('TIME over 24h -> interval','CONFIG', $$SELECT dur_col='838:59:59'::interval FROM type_zoo$$);
SELECT chk('BINARY / VARBINARY / BLOB -> bytea','AUTO', $$SELECT blob_col='\x00ff10'::bytea AND vbin_col='\xdeadbeef'::bytea FROM type_zoo$$);
SELECT chk('BIT, YEAR, FLOAT, DATETIME(6)','AUTO', $$SELECT bit_col::text='10101010' AND year_col=2026 AND f_col=3.5 AND dt_col='2026-12-21 10:15:30.123456' FROM type_zoo$$);
SELECT chk('Unicode + emoji data','CONFIG', $$SELECT full_name LIKE '%🚀%' FROM customers WHERE customer_id=1$$);
SELECT chk('Zero date -> NULL','AUTO', $$SELECT birth_date IS NULL FROM customers WHERE customer_id=2$$);
SELECT chk('POINT -> native point','CONFIG', $$SELECT location[0]=80.27 FROM stores$$);
SELECT chk('Generated column (numeric)','AUTO', $$SELECT price_tax=1768.82 FROM products WHERE product_id=1$$);
SELECT chk('Generated column with a string literal','AUTO', $$SELECT label='SKU00001 - item' FROM zz_gen_text$$);
SELECT run('ON UPDATE CURRENT_TIMESTAMP','AUTO', $$UPDATE customers SET updated_at='2000-01-01', full_name='z' WHERE customer_id=1$$, $$SELECT updated_at>'2001-01-01' FROM customers WHERE customer_id=1$$);
SELECT chk('Case-insensitive collation','AUTO', $$SELECT count(*)=1 FROM customers WHERE email='asha@example.com'$$);
-- constraints and indexes
SELECT chk('Primary key','AUTO', $$SELECT count(*)=1 FROM pg_index WHERE indrelid='shopdb.products'::regclass AND indisprimary$$);
SELECT chk('Unique key','AUTO', $$SELECT count(*)=1 FROM pg_constraint WHERE conrelid='shopdb.customers'::regclass AND contype='u'$$);
SELECT chk('CHECK constraint','AUTO', $$SELECT count(*)=1 FROM pg_constraint WHERE conname='chk_price'$$);
SELECT chk('Foreign key + ON DELETE CASCADE','AUTO', $$SELECT confdeltype='c' FROM pg_constraint WHERE conname='fk_item_product'$$);
SELECT chk('Composite / DESC index','AUTO', $$SELECT to_regclass('shopdb.idx_qty_price') IS NOT NULL$$);
SELECT chk('Prefix index (becomes full column)','PARTIAL', $$SELECT to_regclass('shopdb.idx_name_prefix') IS NOT NULL$$);
SELECT chk('Functional index','AUTO', $$SELECT to_regclass('shopdb.idx_lower_name') IS NOT NULL$$);
SELECT chk('FULLTEXT -> GIN (query must be rewritten)','PARTIAL', $$SELECT to_regclass('shopdb.ft_name_desc') IS NOT NULL$$);
SELECT chk('SPATIAL -> GiST','AUTO', $$SELECT to_regclass('shopdb.sp_location') IS NOT NULL$$);
-- partitions
SELECT chk('RANGE partitions + rows','AUTO', $$SELECT count(*)=3 AND count(DISTINCT tableoid)=3 FROM orders$$);
SELECT chk('RANGE COLUMNS primary key','AUTO', $$SELECT count(*)=1 FROM pg_index WHERE indrelid='shopdb.orders'::regclass AND indisprimary$$);
SELECT chk('HASH partitions (row placement differs)','PARTIAL', $$SELECT count(*)=4 FROM access_log$$);
SELECT chk('LIST partitions + rows','AUTO', $$SELECT count(*)=2 AND count(DISTINCT tableoid)=2 FROM regions$$);
-- code
SELECT chk('View: join + aggregate','AUTO', $$SELECT count(*)=2 FROM v_order_totals$$);
SELECT chk('View: WITH CHECK OPTION kept','AUTO', $$SELECT check_option<>'NONE' FROM information_schema.views WHERE table_schema='shopdb' AND table_name='v_active_customers'$$);
SELECT chk('Function: simple','AUTO', $$SELECT fn_add_tax(100)=118$$);
SELECT chk('Function: SELECT INTO','AUTO', $$SELECT fn_order_total(1)=2998$$);
SELECT run('Procedure: simple DML','AUTO', $$CALL sp_add_log('hi')$$, $$SELECT count(*)>0 FROM audit_log WHERE detail='hi'$$);
SELECT run('Procedure: OUT parameter','AUTO', $$DO 'DECLARE c int; BEGIN CALL shopdb.sp_count_products(c); END'$$, $$SELECT true$$);
SELECT run('Procedure: HANDLER / SIGNAL','AUTO', $$CALL sp_handler_signal(1)$$, $$SELECT true$$);
SELECT run('Procedure: cursor loop','AUTO', $$CALL sp_cursor()$$, $$SELECT true$$);
SELECT run('Procedure: LAST_INSERT_ID','AUTO', $$CALL sp_last_id(NULL)$$, $$SELECT true$$);
SELECT run('Procedure: returns a result set','AUTO', $$CALL sp_result_set()$$, $$SELECT true$$);
SELECT run('Trigger: BEFORE INSERT','AUTO', $$INSERT INTO products(sku,name,price) VALUES ('abc','t',1)$$, $$SELECT count(*)=1 FROM products WHERE sku='ABC'$$);
SELECT run('Trigger: AFTER INSERT','AUTO', $$INSERT INTO order_items(order_id,product_id,qty,unit_price) VALUES (1,1,5,1)$$, $$SELECT qty=20 FROM products WHERE product_id=1$$);
-- server objects
SELECT chk('EVENT (scheduler)','AUTO', $$SELECT count(*)>0 FROM pg_proc WHERE proname='ev_purge_audit'$$);
SELECT chk('Users, roles, grants','AUTO', $$SELECT count(*)=2 FROM pg_roles WHERE rolname IN ('app_read','report_user')$$);
