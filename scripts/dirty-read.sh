#!/bin/bash
source "$(dirname $0)/common.sh"

echo "========================================"
echo "Dirty Read Test (READ UNCOMMITTED)"
echo "========================================"

reset_data

echo -e "\n### Session A: READ UNCOMMITTED で開始 ###"
set_isolation "Session-A" "READ UNCOMMITTED"
mysql_exec "Session-A" "START TRANSACTION;"
show_data "Session-A"

echo -e "\n### Session B: Aliceの残高を更新（未コミット） ###"
set_isolation "Session-B" "READ UNCOMMITTED"
mysql_exec "Session-B" "START TRANSACTION;"
mysql_exec "Session-B" "UPDATE accounts SET balance = 5000.00 WHERE name = 'Alice';"

echo -e "\n### Session A: Dirty Read発生？ ###"
echo "期待: 更新後の5000が見える（Dirty Read）"
show_data "Session-A"

echo -e "\n### Session B: ROLLBACK ###"
mysql_exec "Session-B" "ROLLBACK;"

echo -e "\n### Session A: データ再確認 ###"
echo "期待: 元の1000に戻っている（読んだデータが消えた）"
show_data "Session-A"

mysql_exec "Session-A" "COMMIT;"

echo -e "\n### 最終状態 ###"
show_data "ADMIN"
