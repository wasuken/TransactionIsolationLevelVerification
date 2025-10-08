import pytest
import threading
import time
from utils.db import set_isolation_level, get_account_balance


def test_dirty_read_occurs(db_sessions):
    """READ UNCOMMITTED でダーティリードが発生することを確認"""
    conn_a, conn_b = db_sessions
    cursor_a = conn_a.cursor()
    cursor_b = conn_b.cursor()

    # Session A: READ UNCOMMITTED
    set_isolation_level(conn_a, "READ UNCOMMITTED")
    cursor_a.execute("START TRANSACTION")

    # Session B: 更新（未コミット）
    cursor_b.execute("START TRANSACTION")
    cursor_b.execute("UPDATE accounts SET balance = 5000.00 WHERE name = 'Alice'")

    # Session A: ダーティリード確認
    balance = get_account_balance(conn_a, "Alice")
    assert balance == 5000.00, "Should read uncommitted data (dirty read)"

    # Session B: ロールバック
    conn_b.rollback()

    # Session A: 元の値に戻る
    balance = get_account_balance(conn_a, "Alice")
    assert balance == 1000.00, "Should see original value after rollback"

    conn_a.commit()


# tests/test_dirty_read.py の該当箇所のみ修正
def test_dirty_read_prevented(db_sessions):
    """READ COMMITTED 以上ではダーティリードが防止されることを確認"""
    conn_a, conn_b = db_sessions
    cursor_a = conn_a.cursor()
    cursor_b = conn_b.cursor()

    set_isolation_level(conn_a, "READ COMMITTED")
    cursor_a.execute("START TRANSACTION")

    cursor_b.execute("START TRANSACTION")
    cursor_b.execute("UPDATE accounts SET balance = 5000.00 WHERE name = 'Alice'")

    balance = get_account_balance(conn_a, "Alice")
    assert balance == 1000.00, "Should NOT read uncommitted data"

    conn_b.commit()

    # READ COMMITTEDでは他のコミット後に新しい値が読める（正常）
    balance = get_account_balance(conn_a, "Alice")
    assert balance == 5000.00, "Should see committed value (READ COMMITTED allows this)"

    conn_a.commit()
