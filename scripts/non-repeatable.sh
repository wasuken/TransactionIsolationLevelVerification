#!/bin/bash
source "$(dirname $0)/common.sh"

echo "========================================"
echo "Non-Repeatable Read Test (READ COMMITTED)"
echo "========================================"

reset_data

echo -e "\n起動中..."

# Session A
{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;
SELECT '1. First Read' AS '--- Step ---';
SELECT * FROM accounts WHERE name = 'Alice';
SQL
    sleep 2
    cat <<'SQL'
SELECT '2. Second Read (Non-Repeatable?)' AS '--- Step ---';
SELECT * FROM accounts WHERE name = 'Alice';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" &

sleep 1

# Session B
{
    cat <<'SQL'
START TRANSACTION;
SELECT '--- Session B: Updating & Commit ---' AS step;
UPDATE accounts SET balance = 1500.00 WHERE name = 'Alice';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning"

wait

echo -e "\n=== 比較: REPEATABLE READ なら？ ==="
reset_data

# Session A (REPEATABLE READ)
{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;
START TRANSACTION;
SELECT '1. First Read' AS '--- Step ---';
SELECT * FROM accounts WHERE name = 'Alice';
SQL
    sleep 2
    cat <<'SQL'
SELECT '2. Second Read (Repeatable!)' AS '--- Step ---';
SELECT * FROM accounts WHERE name = 'Alice';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" &

sleep 1

# Session B
{
    cat <<'SQL'
START TRANSACTION;
UPDATE accounts SET balance = 1500.00 WHERE name = 'Alice';
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning"

wait

echo -e "\n=== Final State ==="
show_data "ADMIN"
