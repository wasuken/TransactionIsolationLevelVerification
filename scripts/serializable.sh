#!/bin/bash
source "$(dirname $0)/common.sh"

echo "========================================"
echo "SERIALIZABLE Test"
echo "========================================"

reset_data

echo -e "\n### Test 1: SELECT ... FOR UPDATE の強制 ###"
echo "SERIALIZABLE では単純なSELECTが共有ロックを取得"

set_isolation "Session-A" "SERIALIZABLE"
mysql_exec "Session-A" "START TRANSACTION;"
mysql_exec "Session-A" "SELECT * FROM accounts WHERE name = 'Alice';"

echo -e "\n### Session B: 同じ行を更新しようとする ###"
set_isolation "Session-B" "SERIALIZABLE"
echo "期待: ロック待ちでタイムアウト（Session AのSELECTが共有ロックを保持）"
timeout 6 docker exec -i $DB_CONTAINER mysql -u$DB_USER -p$DB_PASS $DB_NAME <<EOF 2>&1 || echo "⏱ Timeout: SERIALIZABLE SELECT blocked UPDATE"
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
UPDATE accounts SET balance = 2000.00 WHERE name = 'Alice';
EOF

mysql_exec "Session-A" "COMMIT;"

echo -e "\n### Test 2: Phantom Read の完全防止 ###"
reset_data

set_isolation "Session-A" "SERIALIZABLE"
mysql_exec "Session-A" "START TRANSACTION;"
mysql_exec "Session-A" "SELECT * FROM accounts WHERE balance > 1000 ORDER BY id;"

echo -e "\n### Session B: 条件に合う新規行を挿入 ###"
echo "期待: INSERTがブロックされる（範囲全体にロック）"
timeout 6 docker exec -i $DB_CONTAINER mysql -u$DB_USER -p$DB_PASS $DB_NAME <<EOF 2>&1 || echo "⏱ Timeout: Range locked"
START TRANSACTION;
INSERT INTO accounts (name, balance) VALUES ('Dave', 1500.00);
COMMIT;
EOF

mysql_exec "Session-A" "COMMIT;"

echo -e "\n### Test 3: Write Skew（書き込みスキュー）###"
echo "制約: Alice + Bob の合計残高 >= 2000 を維持したい"
reset_data

# 初期状態: Alice=1000, Bob=2000 (合計3000)

set_isolation "Session-A" "REPEATABLE READ"
set_isolation "Session-B" "REPEATABLE READ"

echo -e "\n--- REPEATABLE READ の場合（失敗例）---"
mysql_exec "Session-A" "START TRANSACTION;"
mysql_exec "Session-B" "START TRANSACTION;"

# 両セッションが合計をチェック
mysql_exec "Session-A" "SELECT SUM(balance) as total FROM accounts WHERE name IN ('Alice', 'Bob');"
mysql_exec "Session-B" "SELECT SUM(balance) as total FROM accounts WHERE name IN ('Alice', 'Bob');"

# 両方とも「合計3000 → 1500引いてもOK」と判断
mysql_exec "Session-A" "UPDATE accounts SET balance = balance - 1500 WHERE name = 'Alice';"
sleep 1
mysql_exec "Session-B" "UPDATE accounts SET balance = balance - 1500 WHERE name = 'Bob';"

mysql_exec "Session-A" "COMMIT;"
mysql_exec "Session-B" "COMMIT;"

echo -e "\n期待: 制約違反（合計が0になる）"
mysql_exec "ADMIN" "SELECT name, balance, (SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob')) as total FROM accounts WHERE name IN ('Alice', 'Bob');"

echo -e "\n--- SERIALIZABLE の場合（成功例）---"
reset_data

set_isolation "Session-A" "SERIALIZABLE"
set_isolation "Session-B" "SERIALIZABLE"

mysql_exec "Session-A" "START TRANSACTION;"
mysql_exec "Session-B" "START TRANSACTION;"

mysql_exec "Session-A" "SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob');"
mysql_exec "Session-B" "SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob');"

mysql_exec "Session-A" "UPDATE accounts SET balance = balance - 1500 WHERE name = 'Alice';"

echo -e "\n### Session B: UPDATEを試みる ###"
echo "期待: Session AのSELECTが共有ロックを保持しているためブロック"
timeout 6 docker exec -i $DB_CONTAINER mysql -u$DB_USER -p$DB_PASS $DB_NAME <<EOF 2>&1 || echo "⏱ Timeout: Write Skew prevented"
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob');
UPDATE accounts SET balance = balance - 1500 WHERE name = 'Bob';
COMMIT;
EOF

mysql_exec "Session-A" "COMMIT;"

echo -e "\n最終状態: 制約が守られている"
show_data "ADMIN"

echo -e "\n### Test 4: デッドロック誘発 ###"
reset_data

echo "Session A: Alice→Bob の順で更新"
echo "Session B: Bob→Alice の順で更新"

(
    docker exec -i $DB_CONTAINER mysql -u$DB_USER -p$DB_PASS $DB_NAME <<EOF
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
UPDATE accounts SET balance = balance + 100 WHERE name = 'Alice';
SELECT SLEEP(2);
UPDATE accounts SET balance = balance + 100 WHERE name = 'Bob';
COMMIT;
EOF
) &

sleep 0.5

(
    docker exec -i $DB_CONTAINER mysql -u$DB_USER -p$DB_PASS $DB_NAME <<EOF 2>&1
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
UPDATE accounts SET balance = balance + 100 WHERE name = 'Bob';
SELECT SLEEP(2);
UPDATE accounts SET balance = balance + 100 WHERE name = 'Alice';
COMMIT;
EOF
) || echo "💀 Deadlock detected (expected)"

wait

echo -e "\n=== SERIALIZABLE まとめ ===\n"
echo "✅ 単純SELECTが共有ロックを取得"
echo "✅ Phantom Read完全防止"
echo "✅ Write Skew防止"
