import pytest
from utils.db import set_isolation_level, execute_query


def test_phantom_prevented_by_innodb(db_sessions):
    """MySQL InnoDB の REPEATABLE READ でファントムリードが防止されることを確認"""
    conn_a, conn_b = db_sessions
    cursor_a = conn_a.cursor()
    cursor_b = conn_b.cursor()

    # Session A: REPEATABLE READ
    set_isolation_level(conn_a, "REPEATABLE READ")
    cursor_a.execute("START TRANSACTION")

    # First range query
    rows_1 = execute_query(
        conn_a, "SELECT * FROM accounts WHERE balance >= 1000 ORDER BY id"
    )
    count_1 = len(rows_1)
    assert count_1 == 3  # Alice, Bob, Charlie

    # Session B: 新しい行を挿入
    cursor_b.execute("START TRANSACTION")
    cursor_b.execute("INSERT INTO accounts (name, balance) VALUES ('Dave', 1200.00)")
    conn_b.commit()

    # Second range query - ファントムは見えない（Next-Key Lock）
    rows_2 = execute_query(
        conn_a, "SELECT * FROM accounts WHERE balance >= 1000 ORDER BY id"
    )
    count_2 = len(rows_2)
    assert count_2 == count_1, "Should NOT see phantom row (InnoDB Next-Key Lock)"

    conn_a.commit()

    # コミット後は見える
    cursor_a.execute("START TRANSACTION")
    rows_3 = execute_query(
        conn_a, "SELECT * FROM accounts WHERE balance >= 1000 ORDER BY id"
    )
    assert len(rows_3) == 4  # Dave が追加されている
    conn_a.commit()
