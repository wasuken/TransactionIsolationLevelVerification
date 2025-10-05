#!/bin/bash
source "$(dirname $0)/common.sh"

echo "========================================"
echo "Phantom Read Test (REPEATABLE READ)"
echo "========================================"

reset_data

echo -e "\n### Session A: 範囲検索 ###"
set_isolation "Session-A" "REPEATABLE READ"
mysql_exec "Session-A" "START TRANSACTION;"
mysql_exec "Session-A" "SELECT * FROM accounts WHERE balance >= 1000 ORDER BY id;"

echo -e "\n### Session B: 新規行を追加 ###"
mysql_exec "Session-B" "START TRANSACTION;"
mysql_exec "Session-B" "INSERT INTO accounts (name, balance) VALUES ('Dave', 1200.00);"
mysql_exec "Session-B" "COMMIT;"

echo -e "\n### Session A: 同じ範囲検索を再実行 ###"
echo "期待（MySQL InnoDB）: Daveは見えない（Next-Key Lockで防止）"
mysql_exec "Session-A" "SELECT * FROM accounts WHERE balance >= 1000 ORDER BY id;"

mysql_exec "Session-A" "COMMIT;"

echo -e "\n### 検証: SERIALIZABLEとの違い ###"
reset_data

set_isolation "Session-A" "SERIALIZABLE"
mysql_exec "Session-A" "START TRANSACTION;"
mysql_exec "Session-A" "SELECT * FROM accounts WHERE balance >= 1000 ORDER BY id;"

echo -e "\n### Session B: INSERTを試みる ###"
echo "期待: ロック待ちまたはタイムアウト"
timeout 3 docker exec -i $DB_CONTAINER mysql -u$DB_USER -p$DB_PASS $DB_NAME -e \
    "SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE; START TRANSACTION; INSERT INTO accounts (name, balance) VALUES ('Dave', 1200.00);" \
    2>&1 || echo "⏱ Timeout: SERIALIZABLE がロックした"

mysql_exec "Session-A" "COMMIT;"
