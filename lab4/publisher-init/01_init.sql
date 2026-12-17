BEGIN;
CREATE SCHEMA app;
CREATE TABLE app.products (
    product_id integer PRIMARY KEY,
    sku varchar(50) NOT NULL UNIQUE,
    name text NOT NULL,
    price numeric(12,2) NOT NULL CONSTRAINT chk_products_price_nonnegative CHECK (price >= 0),
    stock integer NOT NULL DEFAULT 0 CONSTRAINT chk_products_stock_nonnegative CHECK (stock >= 0),
    updated_at timestamp NOT NULL DEFAULT now()
);
INSERT INTO app.products(product_id, sku, name, price, stock) VALUES
    (1, 'SKU-001', 'Клавиатура', 4500.00, 10),
    (2, 'SKU-002', 'Мышь', 2200.00, 15),
    (3, 'SKU-003', 'Монитор', 17500.00, 5);
CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'repl_pass';
GRANT CONNECT ON DATABASE appdb TO replicator;
GRANT USAGE ON SCHEMA app TO replicator;
GRANT SELECT ON app.products TO replicator;
CREATE PUBLICATION products_pub FOR TABLE app.products;
COMMIT;
