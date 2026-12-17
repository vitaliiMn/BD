CREATE SUBSCRIPTION products_sub
CONNECTION 'host=publisher port=5432 dbname=appdb user=replicator password=repl_pass'
PUBLICATION products_pub;
SELECT subname, subenabled, subslotname, subpublications
FROM pg_subscription;
