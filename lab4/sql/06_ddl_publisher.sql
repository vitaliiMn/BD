CREATE TABLE app.audit_notes (
    note_id integer PRIMARY KEY,
    note_text text NOT NULL
);
INSERT INTO app.audit_notes VALUES (1, 'Проверка DDL');
TABLE app.audit_notes;
