GRANT SELECT ON app.audit_notes TO replicator;
ALTER PUBLICATION products_pub ADD TABLE app.audit_notes;
SELECT schemaname, tablename FROM pg_publication_tables
WHERE pubname = 'products_pub' ORDER BY tablename;
