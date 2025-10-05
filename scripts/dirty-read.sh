#!/bin/bash
source "$(dirname $0)/common.sh"

echo "========================================"
echo "Dirty Read Test (READ UNCOMMITTED)"
echo "========================================"

reset_data

# Session Aをバックグラウンドで起動
{
    echo "SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;"
    echo "START TRANSACTION;"
    echo "SELECT '=== Initial Read ===' AS step;"
    echo "SELECT * FROM accounts ORDER BY id;"
    sleep 2  # Session Bの更新を待つ
    echo "SELECT '=== After Update (Dirty Read?) ===' AS step;"
    echo "SELECT * FROM accounts ORDER BY id;"
    sleep 2  # Session BのROLLBACKを待つ
    echo "SELECT '=== After Rollback ===' AS step;"
    echo "SELECT * FROM accounts ORDER BY id;"
    echo "COMMIT;"
} | docker exec -i $DB_CONTAINER mysql $DB_NAME &

SESSION_A_PID=$!

sleep 0.5

# Session B: 更新→ROLLBACK
{
    echo "SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;"
    echo "START TRANSACTION;"
    sleep 1
    echo "SELECT '=== Session B: Updating ===' AS step;"
    echo "UPDATE accounts SET balance = 5000.00 WHERE name = 'Alice';"
    sleep 2
    echo "SELECT '=== Session B: Rolling Back ===' AS step;"
    echo "ROLLBACK;"
} | docker exec -i $DB_CONTAINER mysql $DB_NAME

wait $SESSION_A_PID

echo -e "\n### 最終状態（ROLLBACKされているべき） ###"
show_data "ADMIN"
