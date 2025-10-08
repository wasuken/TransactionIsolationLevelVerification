import pytest
import threading
import time
from utils.db import set_isolation_level, get_account_balance

def test_non_repeatable_read_occurs(db_sessions):
    """READ COMMITTED で非再現読み取りが発生することを確認"""
    conn_a, conn_b = db_sessions
    cursor_a = conn_a.cursor()
    cursor_b = conn_b.cursor()
    
    # Session A: READ COMMITTED
    set_isolation_level(conn_a, "READ COMMITTED")
    cursor_a.execute("START TRANSACTION")
    
    # First read
    balance_1 = get_account_balance(conn_a, "Alice")
    assert balance_1 == 1000.00
    
    # Session B: 更新してコミット
    cursor_b.execute("START TRANSACTION")
    cursor_b.execute("UPDATE accounts SET balance = 1500.00 WHERE name = 'Alice'")
    conn_b.commit()
    
    # Second read - 異なる値が読める（Non-repeatable read）
    balance_2 = get_account_balance(conn_a, "Alice")
    assert balance_2 == 1500.00, "Should see new committed value (non-repeatable)"
    assert balance_1 != balance_2, "Values should differ"
    
    conn_a.commit()

def test_repeatable_read_prevents(db_sessions):
    """REPEATABLE READ で非再現読み取りが防止されることを確認"""
    conn_a, conn_b = db_sessions
    cursor_a = conn_a.cursor()
    cursor_b = conn_b.cursor()
    
    # Session A: REPEATABLE READ
    set_isolation_level(conn_a, "REPEATABLE READ")
    cursor_a.execute("START TRANSACTION")
    
    # First read
    balance_1 = get_account_balance(conn_a, "Alice")
    assert balance_1 == 1000.00
    
    # Session B: 更新してコミット
    cursor_b.execute("START TRANSACTION")
    cursor_b.execute("UPDATE accounts SET balance = 1500.00 WHERE name = 'Alice'")
    conn_b.commit()
    
    # Second read - 同じ値（Repeatable）
    balance_2 = get_account_balance(conn_a, "Alice")
    assert balance_2 == 1000.00, "Should see snapshot value (repeatable)"
    assert balance_1 == balance_2, "Values should be identical"
    
    conn_a.commit()
