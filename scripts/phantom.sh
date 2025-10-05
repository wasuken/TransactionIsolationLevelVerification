#!/bin/bash
source "$(dirname $0)/common.sh"

echo "========================================"
echo "Phantom Read Test (REPEATABLE READ)"
echo "========================================"

reset_data

echo -e "\n起動中..."

# Session A
{
    cat <<'SQL'
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;
START TRANSACTION;
SELECT '1. First Range Query' AS '--- Step ---';
SELECT * FROM accounts WHERE balance >= 1000 ORDER BY id;
SQL
    sleep 2
    cat <<'SQL'
SELECT '2. Second Range Query (Phantom?)' AS '--- Step ---';
SELECT * FROM accounts WHERE balance >= 1000 ORDER BY id;
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning" &

sleep 1

# Session B
{
    cat <<'SQL'
START TRANSACTION;
SELECT '--- Session B: Inserting New Row ---' AS step;
INSERT INTO accounts (name, balance) VALUES ('Dave', 1200.00);
COMMIT;
SQL
} | docker exec -i $DB_CONTAINER mysql $DB_NAME 2>&1 | grep -v "Warning"

wait

echo -e "\n=== MySQL InnoDB の挙動 ==="
echo "期待: Daveは見えない（Next-Key Lockで防止）"

echo -e "\n=== Final State ==="
show_data "ADMIN"
