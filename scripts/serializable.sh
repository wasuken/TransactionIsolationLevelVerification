#!/bin/bash
source "$(dirname $0)/common.sh"

echo "========================================"
echo "SERIALIZABLE Test"
echo "========================================"

echo -e "\n### Test 1: SELECT がロックを取得 ###"
reset_data

{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
SELECT '1. Session A: SELECT (acquires lock)' AS '--- Step ---';
SELECT * FROM accounts WHERE name = 'Alice';
SQL
    sleep 3
    cat <<'SQL'
SELECT '3. Session A: Commit' AS '--- Step ---';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" &

sleep 1

{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
SELECT '2. Session B: Try UPDATE (blocked)' AS '--- Step ---';
UPDATE accounts SET balance = 2000.00 WHERE name = 'Alice';
SELECT '4. Session B: UPDATE succeeded after A committed' AS '--- Step ---';
COMMIT;
SQL
} | timeout 6 docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" || echo "⏱ Timeout: SELECT blocked UPDATE"

wait

echo -e "\n### Test 2: Write Skew 防止 ###"
echo "制約: Alice + Bob の合計 >= 2000 を維持"
reset_data

echo -e "\n--- REPEATABLE READ (失敗例) ---"

{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;
START TRANSACTION;
SELECT 'A1. Check total' AS '--- Step ---';
SELECT SUM(balance) as total FROM accounts WHERE name IN ('Alice', 'Bob');
SQL
    sleep 2
    cat <<'SQL'
SELECT 'A2. Withdraw from Alice' AS '--- Step ---';
UPDATE accounts SET balance = balance - 1500 WHERE name = 'Alice';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" &

sleep 0.5

{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;
START TRANSACTION;
SELECT 'B1. Check total' AS '--- Step ---';
SELECT SUM(balance) as total FROM accounts WHERE name IN ('Alice', 'Bob');
SQL
    sleep 2
    cat <<'SQL'
SELECT 'B2. Withdraw from Bob' AS '--- Step ---';
UPDATE accounts SET balance = balance - 1500 WHERE name = 'Bob';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning"

wait

echo -e "\n結果: 制約違反（合計が0になる）"
docker exec -i $DB_CONTAINER mysql $DB_NAME -e "SELECT name, balance, (SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob')) as total FROM accounts WHERE name IN ('Alice', 'Bob');" 2>&1 | grep -v "Warning"

echo -e "\n--- SERIALIZABLE (成功例) ---"
reset_data

{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
SELECT 'A1. Check total (locks range)' AS '--- Step ---';
SELECT SUM(balance) as total FROM accounts WHERE name IN ('Alice', 'Bob');
SQL
    sleep 3
    cat <<'SQL'
SELECT 'A2. Withdraw from Alice' AS '--- Step ---';
UPDATE accounts SET balance = balance - 1500 WHERE name = 'Alice';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" &

sleep 0.5

{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
SELECT 'B1. Try check total (blocked)' AS '--- Step ---';
SELECT SUM(balance) as total FROM accounts WHERE name IN ('Alice', 'Bob');
UPDATE accounts SET balance = balance - 1500 WHERE name = 'Bob';
COMMIT;
SQL
} | timeout 6 docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" || echo "⏱ Timeout: Write Skew prevented"

wait

echo -e "\n結果: 制約が守られる"
show_data "ADMIN"

echo -e "\n### Test 3: デッドロック ###"
reset_data

echo "Session A: Alice→Bob / Session B: Bob→Alice"

{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
UPDATE accounts SET balance = balance + 100 WHERE name = 'Alice';
SELECT SLEEP(2);
UPDATE accounts SET balance = balance + 100 WHERE name = 'Bob';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" &

sleep 0.5

{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;
UPDATE accounts SET balance = balance + 100 WHERE name = 'Bob';
SELECT SLEEP(2);
UPDATE accounts SET balance = balance + 100 WHERE name = 'Alice';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" || echo "💀 Deadlock detected"

wait

echo -e "\n=== SERIALIZABLE まとめ ==="
echo "✅ SELECTが共有ロック取得"
echo "✅ Write Skew防止"
echo "❌ デッドロックリスク増"
