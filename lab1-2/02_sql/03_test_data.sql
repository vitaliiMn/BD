BEGIN;
SET LOCAL ROLE variant_14_owner;
SET LOCAL search_path TO variant_14, public;
SET LOCAL TIME ZONE 'UTC';

INSERT INTO authors(full_name, country) VALUES
    ('Лев Толстой', 'Россия'), ('Фёдор Достоевский', 'Россия'),
    ('Аркадий Стругацкий', 'Россия'), ('Борис Стругацкий', 'Россия');

INSERT INTO editions(title, isbn, publication_year, publisher) VALUES
    ('Анна Каренина', '9780000000019', 2020, 'Учебное издательство'),
    ('Преступление и наказание', '9780000000026', 2021, 'Учебное издательство'),
    ('Пикник на обочине', '9780000000033', 2022, 'Учебное издательство'),
    ('Трудно быть богом', '9780000000040', 2023, 'Учебное издательство');

INSERT INTO edition_authors(edition_id, author_id, author_order) VALUES
    (1,1,1), (2,2,1), (3,3,1), (3,4,2), (4,3,1), (4,4,2);

INSERT INTO copies(edition_id, inventory_no, acquired_on, retired_on) VALUES
    (1,'INV-001','2024-01-10',NULL), (1,'INV-002','2024-01-10',NULL),
    (2,'INV-003','2024-02-01',NULL), (3,'INV-004','2024-03-05',NULL),
    (3,'INV-005','2024-03-05',NULL), (4,'INV-006','2024-04-15','2025-01-10');

INSERT INTO readers(card_no, full_name, email, registered_on) VALUES
    ('R001','Иван Петров','ivan@example.test','2024-01-15'),
    ('R002','Мария Соколова','maria@example.test','2024-02-12'),
    ('R003','Анна Волкова','anna@example.test','2024-03-10'),
    ('R004','Олег Смирнов',NULL,'2024-04-01');

INSERT INTO employees(personnel_no, full_name, job_title) VALUES
    ('E001','Елена Иванова','Библиотекарь'), ('E002','Павел Орлов','Библиотекарь');

INSERT INTO loans(copy_id, reader_id, employee_id, issued_at, due_at, returned_at) VALUES
    (1,1,1,'2026-01-01 10:00+00','2026-01-15 10:00+00','2026-01-18 12:00+00'),
    (1,2,2,'2026-01-20 09:00+00','2026-02-03 09:00+00',NULL),
    (2,3,1,'2026-01-05 11:00+00','2026-01-19 11:00+00','2026-01-15 14:00+00'),
    (3,1,2,'2026-01-22 13:00+00','2026-02-05 13:00+00',NULL),
    (4,4,1,'2026-01-06 09:00+00','2026-01-20 09:00+00','2026-01-25 09:00+00'),
    (5,3,2,'2026-01-28 15:00+00','2026-02-11 15:00+00',NULL);

INSERT INTO reservations(edition_id, reader_id, reserved_at, closed_at, status) VALUES
    (1,3,'2026-01-18 09:00+00',NULL,'active'),
    (1,2,'2026-01-19 09:00+00','2026-01-20 09:00+00','fulfilled'),
    (2,4,'2026-01-23 09:00+00',NULL,'active'),
    (3,1,'2026-01-23 09:00+00','2026-01-25 10:00+00','cancelled');

INSERT INTO fines(loan_id, amount, reason, assessed_at, paid_at) VALUES
    (1,150.00,'Просрочка','2026-01-18 12:00+00','2026-01-19 10:00+00'),
    (5,250.00,'Просрочка','2026-01-25 09:00+00',NULL);

COMMIT;

-- Отдельные отрицательные проверки: ошибка ожидается, данные не меняются.
BEGIN;
SET LOCAL ROLE variant_14_owner;
SET LOCAL search_path TO variant_14, public;
DO $$
DECLARE c text;
BEGIN
    BEGIN
        INSERT INTO loans(copy_id,reader_id,employee_id,issued_at,due_at)
        VALUES (1,3,1,'2026-02-01 10:00+00','2026-02-15 10:00+00');
        RAISE EXCEPTION 'FAIL: duplicate active loan accepted';
    EXCEPTION WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS c = CONSTRAINT_NAME;
        IF c <> 'uq_loans_active_copy' THEN RAISE; END IF;
        RAISE NOTICE 'OK: duplicate active loan rejected (%)', c;
    END;
    BEGIN
        INSERT INTO fines(loan_id,amount,reason) VALUES (2,-1,'test');
        RAISE EXCEPTION 'FAIL: negative fine accepted';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS c = CONSTRAINT_NAME;
        IF c <> 'chk_fines_amount' THEN RAISE; END IF;
        RAISE NOTICE 'OK: negative fine rejected (%)', c;
    END;
    BEGIN
        INSERT INTO loans(copy_id,reader_id,employee_id,issued_at,due_at)
        VALUES (2,999999,1,'2026-02-02 10:00+00','2026-02-16 10:00+00');
        RAISE EXCEPTION 'FAIL: nonexistent reader accepted';
    EXCEPTION WHEN foreign_key_violation THEN
        GET STACKED DIAGNOSTICS c = CONSTRAINT_NAME;
        IF c <> 'fk_loans_reader' THEN RAISE; END IF;
        RAISE NOTICE 'OK: nonexistent reader rejected (%)', c;
    END;
    BEGIN
        INSERT INTO loans(copy_id,reader_id,employee_id,issued_at,due_at)
        VALUES (2,1,1,'2026-02-02 10:00+00','2026-02-01 10:00+00');
        RAISE EXCEPTION 'FAIL: invalid due date accepted';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS c = CONSTRAINT_NAME;
        IF c <> 'chk_loans_due' THEN RAISE; END IF;
        RAISE NOTICE 'OK: invalid due date rejected (%)', c;
    END;
    BEGIN
        INSERT INTO reservations(edition_id,reader_id) VALUES (1,3);
        RAISE EXCEPTION 'FAIL: duplicate active reservation accepted';
    EXCEPTION WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS c = CONSTRAINT_NAME;
        IF c <> 'uq_reservations_active' THEN RAISE; END IF;
        RAISE NOTICE 'OK: duplicate active reservation rejected (%)', c;
    END;
END $$;
ROLLBACK;

SELECT e.title, c.inventory_no, r.full_name, l.due_at
FROM variant_14.loans l
JOIN variant_14.copies c USING(copy_id)
JOIN variant_14.editions e USING(edition_id)
JOIN variant_14.readers r USING(reader_id)
WHERE l.returned_at IS NULL ORDER BY c.inventory_no;
