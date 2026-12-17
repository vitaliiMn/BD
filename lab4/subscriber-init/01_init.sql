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
COMMIT;
