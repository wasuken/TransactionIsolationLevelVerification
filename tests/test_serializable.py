import pytest
import threading
import time
import mysql.connector
from utils.db import set_isolation_level, execute_query

def test_select_blocks_update(db_sessions):
    """SERIALIZABLE で SELECT が UPDATE をブロックすることを確認"""
    conn_a, conn_b = db_sessions
    cursor_a = conn_a.cursor()
    cursor_b = conn_b.cursor()
    
    # Session A: SERIALIZABLE で SELECT
    set_isolation_level(conn_a, "SERIALIZABLE")
    cursor_a.execute("START TRANSACTION")
    execute_query(conn_a, "SELECT * FROM accounts WHERE name = 'Alice'")
    
    # Session B: UPDATE を試みる（ブロックされる）
    set_isolation_level(conn_b, "SERIALIZABLE")
    cursor_b.execute("START TRANSACTION")
    
    blocked = False
    try:
        # タイムアウトを短く設定
        cursor_b.execute("SET SESSION innodb_lock_wait_timeout = 1")
        cursor_b.execute("UPDATE accounts SET balance = 2000.00 WHERE name = 'Alice'")
    except mysql.connector.errors.OperationalError as e:
        if e.errno == 1205:  # Lock wait timeout
            blocked = True
    
    assert blocked, "UPDATE should be blocked by SELECT in SERIALIZABLE"
    
    conn_a.commit()
    conn_b.rollback()

def test_write_skew_prevented(db_sessions, admin_conn):
    """SERIALIZABLE で Write Skew が防止されることを確認"""
    conn_a, conn_b = db_sessions
    
    # 制約: Alice + Bob の合計 >= 2000 を維持
    results = {"a_success": False, "b_success": False}
    
    def session_a():
        try:
            cursor = conn_a.cursor()
            set_isolation_level(conn_a, "SERIALIZABLE")
            cursor.execute("START TRANSACTION")
            
            # 合計確認
            cursor.execute("SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob')")
            total = cursor.fetchone()[0]
            
            if total >= 2000:
                time.sleep(0.1)  # Session B に実行機会を与える
                cursor.execute("UPDATE accounts SET balance = balance - 1500 WHERE name = 'Alice'")
                conn_a.commit()
                results["a_success"] = True
        except mysql.connector.errors.OperationalError:
            conn_a.rollback()
    
    def session_b():
        try:
            cursor = conn_b.cursor()
            set_isolation_level(conn_b, "SERIALIZABLE")
            cursor.execute("START TRANSACTION")
            
            cursor.execute("SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob')")
            total = cursor.fetchone()[0]
            
            if total >= 2000:
                time.sleep(0.1)
                cursor.execute("UPDATE accounts SET balance = balance - 1500 WHERE name = 'Bob'")
                conn_b.commit()
                results["b_success"] = True
        except mysql.connector.errors.OperationalError:
            conn_b.rollback()
    
    # 並行実行
    t_a = threading.Thread(target=session_a)
    t_b = threading.Thread(target=session_b)
    
    t_a.start()
    time.sleep(0.05)  # Session A を先に開始
    t_b.start()
    
    t_a.join()
    t_b.join()
    
    # どちらか一方だけが成功するべき（両方成功すると制約違反）
    assert not (results["a_success"] and results["b_success"]), \
        "Both sessions should NOT succeed (would violate constraint)"
    
    # 最終残高確認
    cursor = admin_conn.cursor()
    cursor.execute("SELECT SUM(balance) FROM accounts WHERE name IN ('Alice', 'Bob')")
    final_total = float(cursor.fetchone()[0])
    assert final_total >= 500.00, "Constraint should be maintained"
