DROP DATABASE IF EXISTS shopdb;
CREATE DATABASE shopdb CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE shopdb;

CREATE TABLE customers (
  customer_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  full_name   VARCHAR(100) NOT NULL COMMENT 'Customer name',
  email       VARCHAR(150) NOT NULL,
  is_active   TINYINT(1) NOT NULL DEFAULT 1,
  status      ENUM('new','gold','blocked') NOT NULL DEFAULT 'new',
  prefs       SET('email','sms','push'),
  profile     JSON,
  birth_date  DATE,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uk_email (email)
) COMMENT='Customer master';

CREATE TABLE products (
  product_id  INT AUTO_INCREMENT PRIMARY KEY,
  sku         CHAR(8) NOT NULL,
  name        VARCHAR(100) NOT NULL,
  description TEXT,
  price       DECIMAL(10,2) NOT NULL,
  qty         SMALLINT NOT NULL DEFAULT 0,
  price_tax   DECIMAL(10,2) GENERATED ALWAYS AS (price * 1.18) STORED,
  CONSTRAINT chk_price CHECK (price > 0),
  KEY idx_qty_price (qty, price DESC),
  KEY idx_name_prefix (name(10)),
  KEY idx_lower_name ((LOWER(name))),
  FULLTEXT KEY ft_name_desc (name, description)
);

CREATE TABLE type_zoo (
  id INT AUTO_INCREMENT PRIMARY KEY,
  tiny_u TINYINT UNSIGNED, medium_s MEDIUMINT, big_u BIGINT UNSIGNED,
  f_col FLOAT, d_col DOUBLE, bit_col BIT(8),
  bin_col BINARY(4), vbin_col VARBINARY(16), blob_col BLOB,
  year_col YEAR, dur_col TIME, dt_col DATETIME(6), note LONGTEXT
);

CREATE TABLE stores (
  store_id INT AUTO_INCREMENT PRIMARY KEY,
  store_name VARCHAR(50) NOT NULL,
  location POINT NOT NULL SRID 0,
  SPATIAL KEY sp_location (location)
);

CREATE TABLE orders (
  order_id     BIGINT NOT NULL AUTO_INCREMENT,
  customer_id  INT UNSIGNED NOT NULL,
  order_date   DATE NOT NULL,
  PRIMARY KEY (order_id, order_date)
) PARTITION BY RANGE COLUMNS (order_date) (
  PARTITION p2025 VALUES LESS THAN ('2026-01-01'),
  PARTITION p2026 VALUES LESS THAN ('2027-01-01'),
  PARTITION pmax  VALUES LESS THAN (MAXVALUE));

CREATE TABLE order_items (
  item_id    BIGINT AUTO_INCREMENT PRIMARY KEY,
  order_id   BIGINT NOT NULL,
  product_id INT NOT NULL,
  qty        INT NOT NULL,
  unit_price DECIMAL(10,2) NOT NULL,
  CONSTRAINT fk_item_product FOREIGN KEY (product_id)
    REFERENCES products(product_id) ON DELETE CASCADE);

CREATE TABLE access_log (
  log_id  BIGINT NOT NULL AUTO_INCREMENT,
  user_id INT NOT NULL,
  action  VARCHAR(50),
  PRIMARY KEY (log_id, user_id)
) PARTITION BY HASH (user_id) PARTITIONS 4;

CREATE TABLE audit_log (
  audit_id BIGINT AUTO_INCREMENT PRIMARY KEY,
  detail VARCHAR(200));

CREATE TABLE zz_gen_text (
  id INT PRIMARY KEY,
  sku VARCHAR(10),
  label VARCHAR(30) GENERATED ALWAYS AS (CONCAT(sku,' - item')) VIRTUAL);

CREATE TABLE regions (
  id INT NOT NULL, region VARCHAR(10) NOT NULL,
  PRIMARY KEY (id, region)
) PARTITION BY LIST COLUMNS (region) (
  PARTITION p_south VALUES IN ('TN','KA'),
  PARTITION p_west  VALUES IN ('MH','GJ'));
