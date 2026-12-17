BEGIN;
CREATE SCHEMA variant_14;
SET LOCAL search_path TO variant_14, public;

CREATE TABLE authors (
    author_id integer GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_authors PRIMARY KEY,
    full_name varchar(150) NOT NULL,
    country varchar(80)
);

CREATE TABLE editions (
    edition_id integer GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_editions PRIMARY KEY,
    title varchar(250) NOT NULL,
    isbn varchar(17) NOT NULL CONSTRAINT uq_editions_isbn UNIQUE,
    publication_year smallint NOT NULL,
    publisher varchar(150) NOT NULL,
    CONSTRAINT chk_editions_year CHECK (publication_year BETWEEN 1450 AND 2100)
);

CREATE TABLE edition_authors (
    edition_id integer NOT NULL,
    author_id integer NOT NULL,
    author_order smallint NOT NULL DEFAULT 1,
    CONSTRAINT pk_edition_authors PRIMARY KEY (edition_id, author_id),
    CONSTRAINT fk_edition_authors_edition FOREIGN KEY (edition_id)
        REFERENCES editions(edition_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_edition_authors_author FOREIGN KEY (author_id)
        REFERENCES authors(author_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT uq_edition_authors_order UNIQUE (edition_id, author_order),
    CONSTRAINT chk_edition_authors_order CHECK (author_order > 0)
);

CREATE TABLE copies (
    copy_id integer GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_copies PRIMARY KEY,
    edition_id integer NOT NULL,
    inventory_no varchar(30) NOT NULL CONSTRAINT uq_copies_inventory UNIQUE,
    acquired_on date NOT NULL DEFAULT CURRENT_DATE,
    retired_on date,
    CONSTRAINT fk_copies_edition FOREIGN KEY (edition_id)
        REFERENCES editions(edition_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_copies_retired CHECK (retired_on >= acquired_on)
);

CREATE TABLE readers (
    reader_id integer GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_readers PRIMARY KEY,
    card_no varchar(20) NOT NULL CONSTRAINT uq_readers_card UNIQUE,
    full_name varchar(150) NOT NULL,
    email varchar(254) CONSTRAINT uq_readers_email UNIQUE,
    registered_on date NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE employees (
    employee_id integer GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_employees PRIMARY KEY,
    personnel_no varchar(20) NOT NULL CONSTRAINT uq_employees_personnel UNIQUE,
    full_name varchar(150) NOT NULL,
    job_title varchar(80) NOT NULL
);

CREATE TABLE loans (
    loan_id integer GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_loans PRIMARY KEY,
    copy_id integer NOT NULL,
    reader_id integer NOT NULL,
    employee_id integer NOT NULL,
    issued_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    due_at timestamptz NOT NULL,
    returned_at timestamptz,
    CONSTRAINT fk_loans_copy FOREIGN KEY (copy_id)
        REFERENCES copies(copy_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_loans_reader FOREIGN KEY (reader_id)
        REFERENCES readers(reader_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_loans_employee FOREIGN KEY (employee_id)
        REFERENCES employees(employee_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_loans_due CHECK (due_at > issued_at),
    CONSTRAINT chk_loans_return CHECK (returned_at >= issued_at)
);

CREATE TABLE reservations (
    reservation_id integer GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_reservations PRIMARY KEY,
    edition_id integer NOT NULL,
    reader_id integer NOT NULL,
    reserved_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    closed_at timestamptz,
    status varchar(12) NOT NULL DEFAULT 'active',
    CONSTRAINT fk_reservations_edition FOREIGN KEY (edition_id)
        REFERENCES editions(edition_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_reservations_reader FOREIGN KEY (reader_id)
        REFERENCES readers(reader_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_reservations_status CHECK (status IN ('active', 'fulfilled', 'cancelled')),
    CONSTRAINT chk_reservations_closed CHECK (
        (status = 'active' AND closed_at IS NULL) OR
        (status <> 'active' AND closed_at IS NOT NULL AND closed_at >= reserved_at)
    )
);

CREATE TABLE fines (
    fine_id integer GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_fines PRIMARY KEY,
    loan_id integer NOT NULL CONSTRAINT uq_fines_loan UNIQUE,
    amount numeric(10,2) NOT NULL,
    reason varchar(150) NOT NULL,
    assessed_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    paid_at timestamptz,
    CONSTRAINT fk_fines_loan FOREIGN KEY (loan_id)
        REFERENCES loans(loan_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_fines_amount CHECK (amount > 0),
    CONSTRAINT chk_fines_paid CHECK (paid_at >= assessed_at)
);

-- Поиск изданий по автору и названию.
CREATE INDEX ix_edition_authors_author ON edition_authors(author_id);
CREATE INDEX ix_editions_title ON editions(title);
-- Экземпляры выбранного издания.
CREATE INDEX ix_copies_edition ON copies(edition_id);
-- История экземпляра, читателя и сотрудника.
CREATE INDEX ix_loans_copy ON loans(copy_id);
CREATE INDEX ix_loans_reader ON loans(reader_id, issued_at);
CREATE INDEX ix_loans_employee ON loans(employee_id);
-- Только одна незакрытая выдача экземпляра, включая конкурентные вставки.
CREATE UNIQUE INDEX uq_loans_active_copy ON loans(copy_id) WHERE returned_at IS NULL;
-- Поиск просроченных незакрытых выдач.
CREATE INDEX ix_loans_active_due ON loans(due_at) WHERE returned_at IS NULL;
-- Очередь резервирования издания и история читателя.
CREATE INDEX ix_reservations_edition ON reservations(edition_id, reserved_at);
CREATE INDEX ix_reservations_reader ON reservations(reader_id);
-- Один активный резерв выбранного издания на читателя.
CREATE UNIQUE INDEX uq_reservations_active ON reservations(reader_id, edition_id) WHERE status = 'active';
-- Список неоплаченных штрафов по дате начисления.
CREATE INDEX ix_fines_unpaid ON fines(assessed_at) WHERE paid_at IS NULL;
COMMIT;
