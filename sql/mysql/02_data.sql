USE shopdb;
SET NAMES utf8mb4;
SET time_zone = '+00:00';
SET SESSION sql_mode = '';   -- lab only: allows the legacy zero date

INSERT INTO customers (full_name,email,is_active,status,prefs,profile,birth_date) VALUES
 ('ஆஷா 🚀 Raman','Asha@Example.com',1,'gold','email,sms','{"city":"Pune"}','1990-05-14'),
 ('Vikram Das','vikram@example.com',0,'new',NULL,NULL,'0000-00-00'),
 ('Meena Iyer','meena@example.com',1,'blocked','push',NULL,NULL);
INSERT INTO products (sku,name,description,price,qty) VALUES
 ('SKU00001','Laptop Stand','Aluminium stand',1499.00,25),
 ('SKU00002','USB-C Hub','Seven port hub,\twith tab and \\ backslash',2299.50,40),
 ('SKU00003','Keyboard','Two\nlines',3999.00,10);
INSERT INTO type_zoo (tiny_u,medium_s,big_u,f_col,d_col,bit_col,bin_col,vbin_col,blob_col,year_col,dur_col,dt_col,note) VALUES
 (255,-8388608,18446744073709551615,3.5,2.718281828459,b'10101010',x'01020304',x'DEADBEEF',x'00FF10',2026,'838:59:59','2026-12-21 10:15:30.123456','தமிழ் text and emoji 🚀');
INSERT INTO stores (store_name,location) VALUES ('Chennai', ST_GeomFromText('POINT(80.27 13.08)'));
INSERT INTO orders (customer_id,order_date) VALUES (1,'2025-11-10'),(1,'2026-03-15'),(3,'2027-01-05');
INSERT INTO order_items (order_id,product_id,qty,unit_price) VALUES (1,1,2,1499.00),(2,2,1,2299.50);
INSERT INTO access_log (user_id,action) VALUES (1,'login'),(2,'view'),(3,'logout'),(4,'login');
INSERT INTO regions VALUES (1,'TN'),(2,'MH');
INSERT INTO zz_gen_text (id,sku) VALUES (1,'SKU00001');
