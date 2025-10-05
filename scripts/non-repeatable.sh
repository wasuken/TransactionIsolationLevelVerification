#!/bin/bash
source "$(dirname $0)/common.sh"

echo "========================================"
echo "Non-Repeatable Read Test (READ COMMITTED)"
echo "========================================"

reset_data

echo -e "\n### Session A: READ COMMITTED で開始 ###"
set_isolation "Session-A" "READ COMMITTED"
mysql_exec "Session-A" "START TRANSACTION;"
show_data "Session-A"

echo -e "\n### Session B: Aliceの残高を更新してコミット ###"
set_isolation "Session-B" "READ COMMITTED"
mysql_exec "Session-B" "START TRANSACTION;"
mysql_exec "Session-B" "UPDATE accounts SET balance = 1500.00 WHERE name = 'Alice';"
mysql_exec "Session-B" "COMMIT;"

echo -e "\n### Session A: 同じクエリを再実行 ###"
echo "期待: 1500が見える（Non-Repeatable Read）"
show_data "Session-A"

mysql_exec "Session-A" "COMMIT;"

echo -e "\n=== 比較: REPEATABLE READ なら？ ==="
reset_data

set_isolation "Session-A" "REPEATABLE READ"
mysql_exec "Session-A" "START TRANSACTION;"
show_data "Session-A"

mysql_exec "Session-B" "START TRANSACTION;"
mysql_exec "Session-B" "UPDATE accounts SET balance = 1500.00 WHERE name = 'Alice';"
mysql_exec "Session-B" "COMMIT;"

echo "期待: 1000のまま（Repeatable Read保証）"
show_data "Session-A"
mysql_exec "Session-A" "COMMIT;"
