#!/bin/bash

DB_CONTAINER="isolation-test-mysql84"
DB_USER="testuser"
DB_PASS="testpass"
DB_NAME="testdb"

# MySQL実行ヘルパー
mysql_exec() {
    local session_name=$1
    shift
    local sql="$@"

    echo "[$session_name] $sql"
    docker exec -i $DB_CONTAINER mysql -u$DB_USER -p$DB_PASS $DB_NAME -e "$sql"
}

# 分離レベル設定
set_isolation() {
    local session=$1
    local level=$2
    mysql_exec $session "SET SESSION TRANSACTION ISOLATION LEVEL $level;"
}

# テーブルリセット
reset_data() {
    echo "=== Resetting Data ==="
    mysql_exec "ADMIN" "TRUNCATE accounts;"
    mysql_exec "ADMIN" "INSERT INTO accounts (name, balance) VALUES ('Alice', 1000.00), ('Bob', 2000.00), ('Charlie', 1500.00);"
}

# 現在のデータ表示
show_data() {
    local session=$1
    mysql_exec $session "SELECT * FROM accounts ORDER BY id;"
}

# 分離レベル確認
show_isolation() {
    local session=$1
    mysql_exec $session "SELECT @@transaction_isolation;"
}

# ロック状況確認
show_locks() {
    mysql_exec "ADMIN" "SELECT object_name, lock_type, lock_mode, lock_status, lock_data FROM performance_schema.data_locks;"
}
