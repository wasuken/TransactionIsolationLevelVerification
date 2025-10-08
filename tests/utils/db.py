import mysql.connector
from typing import Any, List, Tuple
from contextlib import contextmanager

def execute_query(conn, query: str, params: Tuple = None) -> List[Any]:
    """クエリ実行ヘルパー"""
    cursor = conn.cursor()
    try:
        if params:
            cursor.execute(query, params)
        else:
            cursor.execute(query)
        
        if query.strip().upper().startswith("SELECT"):
            return cursor.fetchall()
        return []
    finally:
        cursor.close()

def set_isolation_level(conn, level: str):
    """分離レベル設定"""
    valid_levels = [
        "READ UNCOMMITTED",
        "READ COMMITTED", 
        "REPEATABLE READ",
        "SERIALIZABLE"
    ]
    
    if level not in valid_levels:
        raise ValueError(f"Invalid isolation level: {level}")
    
    cursor = conn.cursor()
    cursor.execute(f"SET SESSION TRANSACTION ISOLATION LEVEL {level}")
    cursor.close()

def get_account_balance(conn, name: str) -> float:
    """アカウント残高取得"""
    result = execute_query(
        conn, 
        "SELECT balance FROM accounts WHERE name = %s",
        (name,)
    )
    return float(result[0][0]) if result else None

@contextmanager
def transaction(conn, isolation_level: str = None):
    """トランザクションコンテキストマネージャ"""
    cursor = conn.cursor()
    try:
        if isolation_level:
            set_isolation_level(conn, isolation_level)
        cursor.execute("START TRANSACTION")
        yield conn
        conn.commit()
    except Exception as e:
        conn.rollback()
        raise e
    finally:
        cursor.close()
