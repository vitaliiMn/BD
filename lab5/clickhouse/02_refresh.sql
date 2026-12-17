INSERT INTO analytics.fact_orders
    (order_id, customer_id, product_id, category,
     quantity, revenue, ordered_at, status, loaded_at)
SELECT
    o.order_id,
    o.customer_id,
    o.product_id,
    p.category,
    o.quantity,
    CAST(o.quantity * o.unit_price AS Decimal(18, 2)) AS revenue,
    o.ordered_at,
    o.status,
    now64(6) AS loaded_at
FROM analytics.pg_orders AS o
INNER JOIN analytics.pg_products AS p
    ON o.product_id = p.product_id;

INSERT INTO analytics.mart_daily_category
    (order_date, category, orders_cnt, items_sold, revenue, loaded_at)
SELECT
    toDate(ordered_at) AS order_date,
    category,
    uniqExact(order_id) AS orders_cnt,
    toUInt64(sum(quantity)) AS items_sold,
    CAST(sum(revenue) AS Decimal(18, 2)) AS revenue,
    now64(6) AS loaded_at
FROM analytics.fact_orders FINAL
WHERE status = 'paid'
GROUP BY order_date, category;
