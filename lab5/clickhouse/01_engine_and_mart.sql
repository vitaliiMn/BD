CREATE DATABASE IF NOT EXISTS analytics;

CREATE TABLE IF NOT EXISTS analytics.pg_products
(
    product_id   Int32,
    product_name String,
    category     String,
    list_price   Decimal(12, 2)
)
ENGINE = PostgreSQL(
    'postgres:5432',
    'shop',
    'products',
    'clickhouse_reader',
    'clickhouse_pass',
    'app'
);

CREATE TABLE IF NOT EXISTS analytics.pg_orders
(
    order_id    Int32,
    customer_id Int32,
    product_id Int32,
    quantity    Int32,
    unit_price Decimal(12, 2),
    ordered_at DateTime,
    status      String
)
ENGINE = PostgreSQL(
    'postgres:5432',
    'shop',
    'orders',
    'clickhouse_reader',
    'clickhouse_pass',
    'app'
);

CREATE TABLE IF NOT EXISTS analytics.fact_orders
(
    order_id    Int32,
    customer_id Int32,
    product_id Int32,
    category    String,
    quantity    Int32,
    revenue     Decimal(18, 2),
    ordered_at DateTime,
    status      String,
    loaded_at   DateTime64(6)
)
ENGINE = ReplacingMergeTree(loaded_at)
PARTITION BY toYYYYMM(ordered_at)
ORDER BY order_id;

CREATE TABLE IF NOT EXISTS analytics.mart_daily_category
(
    order_date Date,
    category   String,
    orders_cnt UInt64,
    items_sold UInt64,
    revenue    Decimal(18, 2),
    loaded_at DateTime64(6)
)
ENGINE = ReplacingMergeTree(loaded_at)
PARTITION BY toYYYYMM(order_date)
ORDER BY (order_date, category);
