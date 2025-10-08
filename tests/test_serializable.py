import pytest
import threading
import time
import mysql.connector.errors
from utils.db import set_isolation_level, execute_query

# tests/test_serializable.py の該当箇所のみ修正
import mysql.connector.errors  # ← import確認


def test_select_blocks_update(db_sessions):
    """SERIALIZABLE で SELECT が UPDATE をブロックすることを確認"""
    conn_a, conn_b = db_sessions
    cursor_a = conn_a.cursor()
    cursor_b = conn_b.cursor()

    set_isolation_level(conn_a, "SERIALIZABLE")
    cursor_a.execute("START TRANSACTION")
    execute_query(conn_a, "SELECT * FROM accounts WHERE name = 'Alice'")

    set_isolation_level(conn_b, "SERIALIZABLE")
    cursor_b.execute("START TRANSACTION")

    blocked = False
    try:
        cursor_b.execute("SET SESSION innodb_lock_wait_timeout = 1")
        cursor_b.execute("UPDATE accounts SET balance = 2000.00 WHERE name = 'Alice'")
    except mysql.connector.errors.DatabaseError as e:
        if e.errno == 1205:
            blocked = True

    assert blocked, "UPDATE should be blocked by SELECT in SERIALIZABLE"

    conn_a.commit()
    conn_b.rollback()


def test_write_skew_prevented(db_sessions, admin_conn):
    """SERIALIZABLE で Write Skew が防止されることを確認"""
    conn_a, conn_b = db_sessions

    results = {"a_success": False, "b_success": False, "errors": []}

    def session_a():
        try:
            cursor = conn_a.cursor()
            set_isolation_level(conn_a, "SERIALIZABLE")
            cursor.execute("START TRANSACTION")

            cursor.execute(
                "SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob')"
            )
            total = cursor.fetchone()[0]

            if total >= 2000:
                time.sleep(0.1)
                cursor.execute(
                    "UPDATE accounts SET balance = balance - 1500 WHERE name = 'Alice'"
                )
                conn_a.commit()
                results["a_success"] = True
        except mysql.connector.errors.InternalError as e:  # ← キャッチして記録
            results["errors"].append(("A", e.errno))
            conn_a.rollback()
        except mysql.connector.errors.OperationalError as e:
            results["errors"].append(("A", e.errno))
            conn_a.rollback()

    def session_b():
        try:
            cursor = conn_b.cursor()
            set_isolation_level(conn_b, "SERIALIZABLE")
            cursor.execute("START TRANSACTION")

            cursor.execute(
                "SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob')"
            )
            total = cursor.fetchone()[0]

            if total >= 2000:
                time.sleep(0.1)
                cursor.execute(
                    "UPDATE accounts SET balance = balance - 1500 WHERE name = 'Bob'"
                )
                conn_b.commit()
                results["b_success"] = True
        except mysql.connector.errors.InternalError as e:  # ← キャッチ
            results["errors"].append(("B", e.errno))
            conn_b.rollback()
        except mysql.connector.errors.OperationalError as e:
            results["errors"].append(("B", e.errno))
            conn_b.rollback()

    t_a = threading.Thread(target=session_a)
    t_b = threading.Thread(target=session_b)

    t_a.start()
    time.sleep(0.05)
    t_b.start()

    t_a.join()
    t_b.join()

    # どちらか一方だけが成功
    assert not (results["a_success"] and results["b_success"]), (
        "Both sessions should NOT succeed"
    )

    # デッドロックまたはタイムアウトが発生したことを確認
    assert len(results["errors"]) > 0, "Should have encountered deadlock or timeout"

    cursor = admin_conn.cursor()
    cursor.execute("SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob')")
    final_total = float(cursor.fetchone()[0])
    assert final_total >= 500.00
