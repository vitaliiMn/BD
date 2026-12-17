CREATE SCHEMA app;

CREATE TABLE app.customers (
    customer_id integer PRIMARY KEY,
    email       varchar(150) NOT NULL UNIQUE,
    full_name   varchar(150) NOT NULL
);

CREATE TABLE app.products (
    product_id   integer PRIMARY KEY,
    product_name text NOT NULL,
    category     text NOT NULL,
    list_price   numeric(12,2) NOT NULL
        CONSTRAINT chk_products_price_positive CHECK (list_price > 0)
);

CREATE TABLE app.orders (
    order_id    integer PRIMARY KEY,
    customer_id integer NOT NULL
        REFERENCES app.customers(customer_id),
    product_id integer NOT NULL
        REFERENCES app.products(product_id),
    quantity    integer NOT NULL
        CONSTRAINT chk_orders_quantity_positive CHECK (quantity > 0),
    unit_price numeric(12,2) NOT NULL
        CONSTRAINT chk_orders_price_positive CHECK (unit_price > 0),
    ordered_at timestamp NOT NULL,
    status      varchar(20) NOT NULL
        CONSTRAINT chk_orders_status CHECK (status IN ('paid', 'cancelled'))
);

INSERT INTO app.customers VALUES
    (1, 'anna@example.com', 'Анна Смирнова'),
    (2, 'boris@example.com', 'Борис Иванов'),
    (3, 'vera@example.com', 'Вера Петрова'),
    (4, 'gleb@example.com', 'Глеб Орлов');

INSERT INTO app.products VALUES
    (1, 'Ноутбук Альфа',          'Ноутбуки', 90000.00),
    (2, 'Мышь беспроводная',      'Периферия', 2500.00),
    (3, 'Клавиатура механическая', 'Периферия', 7500.00),
    (4, 'Монитор 24 дюйма',       'Мониторы',  18000.00),
    (5, 'Гарнитура офисная',      'Периферия', 6000.00);

INSERT INTO app.orders VALUES
    (1001, 1, 1, 1, 90000.00, '2026-01-10 10:00', 'paid'),
    (1002, 2, 2, 2, 2500.00, '2026-01-10 11:00', 'paid'),
    (1003, 3, 3, 1, 7500.00, '2026-01-11 12:00', 'paid'),
    (1004, 1, 4, 2, 18000.00, '2026-01-12 13:00', 'paid'),
    (1005, 4, 5, 1, 6000.00, '2026-01-12 14:00', 'cancelled'),
    (1006, 2, 2, 1, 2500.00, '2026-01-13 15:00', 'paid'),
    (1007, 3, 1, 1, 89000.00, '2026-01-14 16:00', 'paid'),
    (1008, 4, 3, 2, 7000.00, '2026-01-15 17:00', 'paid');

CREATE USER clickhouse_reader WITH PASSWORD 'clickhouse_pass';
GRANT CONNECT ON DATABASE shop TO clickhouse_reader;
GRANT USAGE ON SCHEMA app TO clickhouse_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA app TO clickhouse_reader;
ALTER DEFAULT PRIVILEGES IN SCHEMA app
    GRANT SELECT ON TABLES TO clickhouse_reader;
