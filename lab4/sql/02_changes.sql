BEGIN;
INSERT INTO app.products(product_id, sku, name, price, stock)
VALUES (4, 'SKU-004', 'Док-станция', 12800.00, 7);
UPDATE app.products SET price = 2400.00, stock = 12, updated_at = now()
WHERE product_id = 2;
DELETE FROM app.products WHERE product_id = 3;
COMMIT;
