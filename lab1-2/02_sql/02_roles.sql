BEGIN;
CREATE ROLE variant_14_owner NOLOGIN;
CREATE ROLE variant_14_rw NOLOGIN;
CREATE ROLE variant_14_ro NOLOGIN;

CREATE USER variant_14_admin WITH PASSWORD 'LibraryOwner_14_demo' IN ROLE variant_14_owner;
CREATE USER variant_14_writer WITH PASSWORD 'LibraryWriter_14_demo' IN ROLE variant_14_rw;
CREATE USER variant_14_reader WITH PASSWORD 'LibraryReader_14_demo' IN ROLE variant_14_ro;

ALTER SCHEMA variant_14 OWNER TO variant_14_owner;
DO $$
DECLARE t record;
BEGIN
    FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'variant_14' LOOP
        EXECUTE format('ALTER TABLE variant_14.%I OWNER TO variant_14_owner', t.tablename);
    END LOOP;
END $$;

REVOKE CONNECT, TEMPORARY ON DATABASE course_db FROM PUBLIC;
GRANT CONNECT ON DATABASE course_db TO variant_14_owner, variant_14_rw, variant_14_ro;
REVOKE ALL ON SCHEMA variant_14 FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA variant_14 FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA variant_14 FROM PUBLIC;
GRANT USAGE ON SCHEMA variant_14 TO variant_14_rw, variant_14_ro;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA variant_14 TO variant_14_rw;
GRANT SELECT ON ALL TABLES IN SCHEMA variant_14 TO variant_14_ro;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA variant_14 TO variant_14_rw;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA variant_14 TO variant_14_ro;

ALTER DEFAULT PRIVILEGES FOR ROLE variant_14_owner IN SCHEMA variant_14
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO variant_14_rw;
ALTER DEFAULT PRIVILEGES FOR ROLE variant_14_owner IN SCHEMA variant_14
    GRANT SELECT ON TABLES TO variant_14_ro;
ALTER DEFAULT PRIVILEGES FOR ROLE variant_14_owner IN SCHEMA variant_14
    GRANT USAGE, SELECT ON SEQUENCES TO variant_14_rw;
ALTER DEFAULT PRIVILEGES FOR ROLE variant_14_owner IN SCHEMA variant_14
    GRANT SELECT ON SEQUENCES TO variant_14_ro;

ALTER ROLE variant_14_admin SET search_path = variant_14, public;
ALTER ROLE variant_14_writer SET search_path = variant_14, public;
ALTER ROLE variant_14_reader SET search_path = variant_14, public;
COMMIT;
