USE shopdb;
CREATE VIEW v_order_totals AS
  SELECT o.order_id, o.customer_id, SUM(i.qty * i.unit_price) AS total
  FROM orders o JOIN order_items i ON i.order_id = o.order_id
  GROUP BY o.order_id, o.customer_id;
CREATE SQL SECURITY INVOKER VIEW v_active_customers AS
  SELECT customer_id, full_name, is_active FROM customers WHERE is_active = 1
  WITH CHECK OPTION;
CREATE VIEW v_mysql_funcs AS
  SELECT customer_id, IFNULL(prefs,'none') AS prefs_txt,
         DATE_FORMAT(created_at,'%Y-%m-%d') AS created_day,
         IF(is_active=1,'Y','N') AS active_flag
  FROM customers;

DELIMITER //
CREATE FUNCTION fn_add_tax(p DECIMAL(10,2)) RETURNS DECIMAL(10,2) DETERMINISTIC
BEGIN
  RETURN p * 1.18;
END//
CREATE FUNCTION fn_order_total(p_order BIGINT) RETURNS DECIMAL(12,2) READS SQL DATA
BEGIN
  DECLARE v_total DECIMAL(12,2);
  SELECT IFNULL(SUM(qty * unit_price),0) INTO v_total FROM order_items WHERE order_id = p_order;
  RETURN v_total;
END//
CREATE PROCEDURE sp_add_log(IN p_text VARCHAR(200))
BEGIN
  INSERT INTO audit_log (detail) VALUES (p_text);
END//
CREATE PROCEDURE sp_count_products(OUT p_cnt INT)
BEGIN
  SELECT COUNT(*) INTO p_cnt FROM products;
END//
CREATE PROCEDURE sp_handler_signal(IN p_qty INT)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  IF p_qty < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Negative quantity';
  END IF;
END//
CREATE PROCEDURE sp_cursor()
BEGIN
  DECLARE done INT DEFAULT 0;
  DECLARE v_name VARCHAR(100);
  DECLARE c CURSOR FOR SELECT name FROM products;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;
  OPEN c;
  r: LOOP
    FETCH c INTO v_name;
    IF done = 1 THEN LEAVE r; END IF;
    INSERT INTO audit_log (detail) VALUES (v_name);
  END LOOP;
  CLOSE c;
END//
CREATE PROCEDURE sp_result_set()
BEGIN
  SELECT sku, name FROM products;
END//
CREATE PROCEDURE sp_last_id(OUT p_id BIGINT)
BEGIN
  INSERT INTO audit_log (detail) VALUES ('x');
  SET p_id = LAST_INSERT_ID();
END//
CREATE TRIGGER trg_products_bi BEFORE INSERT ON products FOR EACH ROW
BEGIN
  SET NEW.sku = UPPER(NEW.sku);
END//
CREATE TRIGGER trg_items_ai AFTER INSERT ON order_items FOR EACH ROW
BEGIN
  UPDATE products SET qty = qty - NEW.qty WHERE product_id = NEW.product_id;
END//
CREATE EVENT ev_purge_audit ON SCHEDULE EVERY 1 DAY
  DO DELETE FROM audit_log WHERE audit_id < 0//
DELIMITER ;

CREATE ROLE IF NOT EXISTS 'app_read';
GRANT SELECT ON shopdb.* TO 'app_read';
CREATE USER IF NOT EXISTS 'report_user'@'%' IDENTIFIED BY 'Report2026';
GRANT 'app_read' TO 'report_user'@'%';
