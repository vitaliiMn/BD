BEGIN;
SET LOCAL search_path TO variant_14, public;

-- Владелец: DDL и DML разрешены; создание ролей запрещено.
SET LOCAL ROLE variant_14_admin;
SELECT current_user, count(*) FROM authors;
SET LOCAL ROLE variant_14_owner;
CREATE TABLE access_probe (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    label text NOT NULL
);
SET LOCAL ROLE variant_14_admin;
INSERT INTO access_probe(label) VALUES ('owner');
ALTER TABLE access_probe ADD COLUMN detail text;
DO $$
BEGIN
    BEGIN
        EXECUTE 'CREATE ROLE variant_14_forbidden_probe';
        RAISE EXCEPTION 'FAIL: owner created role';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'OK: owner cannot create roles';
    END;
END $$;

-- RW: SELECT, INSERT, UPDATE, DELETE разрешены; DDL запрещён.
SET LOCAL ROLE variant_14_writer;
SELECT current_user, count(*) FROM editions;
INSERT INTO authors(full_name,country) VALUES ('Access probe','Test');
UPDATE authors SET country = 'Updated' WHERE full_name = 'Access probe'
RETURNING author_id, country;
DELETE FROM authors WHERE full_name = 'Access probe' RETURNING author_id;
INSERT INTO access_probe(label) VALUES ('writer') RETURNING id, label;
UPDATE access_probe SET detail = 'updated' WHERE label = 'writer' RETURNING id, detail;
DO $$
BEGIN
    BEGIN
        EXECUTE 'CREATE TABLE variant_14.forbidden_table(id integer)';
        RAISE EXCEPTION 'FAIL: writer created table';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'OK: writer cannot create tables';
    END;
    BEGIN
        EXECUTE 'ALTER TABLE variant_14.authors ADD COLUMN forbidden integer';
        RAISE EXCEPTION 'FAIL: writer altered table';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'OK: writer cannot alter tables';
    END;
END $$;

-- RO: SELECT разрешён, запись и DDL запрещены (включая будущие объекты).
SET LOCAL ROLE variant_14_reader;
SELECT current_user, count(*) FROM readers;
SELECT * FROM access_probe ORDER BY id;
DO $$
DECLARE q text;
BEGIN
    FOREACH q IN ARRAY ARRAY[
        'INSERT INTO variant_14.authors(full_name) VALUES (''forbidden'')',
        'UPDATE variant_14.authors SET country = ''forbidden''',
        'DELETE FROM variant_14.authors',
        'CREATE TABLE variant_14.forbidden_table(id integer)',
        'INSERT INTO variant_14.access_probe(label) VALUES (''forbidden'')',
        'SELECT nextval(''variant_14.access_probe_id_seq'')'
    ] LOOP
        BEGIN
            EXECUTE q;
            RAISE EXCEPTION 'FAIL: reader executed %', q;
        EXCEPTION WHEN insufficient_privilege THEN
            RAISE NOTICE 'OK: reader denied: %', q;
        END;
    END LOOP;
END $$;
SELECT current_user, last_value FROM access_probe_id_seq;

RESET ROLE;
SELECT rolname, rolcanlogin, rolsuper, rolcreaterole, rolcreatedb
FROM pg_roles WHERE rolname LIKE 'variant_14_%' ORDER BY rolname;
SELECT tablename, tableowner FROM pg_tables WHERE schemaname = 'variant_14' ORDER BY tablename;
SELECT sequencename, sequenceowner FROM pg_sequences WHERE schemaname = 'variant_14' ORDER BY sequencename;
ROLLBACK;

SELECT 'ACCESS CHECKS PASSED' AS result;
