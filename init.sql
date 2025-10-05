-- testuserの権限設定（docker-compose.ymlで作成されるが権限が不足する場合がある）
GRANT ALL PRIVILEGES ON testdb.* TO 'testuser'@'%';
FLUSH PRIVILEGES;

-- テーブル作成
CREATE TABLE IF NOT EXISTS accounts (
    id INT PRIMARY KEY AUTO_INCREMENT,
    name VARCHAR(50) NOT NULL,
    balance DECIMAL(10,2) NOT NULL,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 初期データ
INSERT INTO accounts (name, balance) VALUES 
    ('Alice', 1000.00),
    ('Bob', 2000.00),
    ('Charlie', 1500.00);

-- 分離レベル確認用プロシージャ
DELIMITER //
CREATE PROCEDURE show_isolation_level()
BEGIN
    SELECT @@transaction_isolation AS current_isolation_level,
           @@global.transaction_isolation AS global_isolation_level;
END//
DELIMITER ;

-- ロック状態確認用プロシージャ
DELIMITER //
CREATE PROCEDURE show_locks()
BEGIN
    SELECT * FROM performance_schema.data_locks;
END//
DELIMITER ;
