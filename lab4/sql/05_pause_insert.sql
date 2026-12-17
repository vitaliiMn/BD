INSERT INTO app.products(product_id, sku, name, price, stock)
VALUES (5, 'SKU-005', 'Веб-камера', 6900.00, 9);
SELECT product_id, sku, price, stock FROM app.products WHERE product_id = 5;
