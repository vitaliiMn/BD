SELECT pid, usename, application_name, state, sync_state,
       sent_lsn, write_lsn, flush_lsn
FROM pg_stat_replication;
SELECT slot_name, slot_type, active, database, confirmed_flush_lsn
FROM pg_replication_slots;
