import pytest
import mysql.connector
import os

@pytest.fixture(scope="session")
def db_config():
    """データベース接続設定"""
    return {
        "host": os.getenv("DB_HOST", "mysql"),
        "port": int(os.getenv("DB_PORT", 3306)),
        "user": os.getenv("DB_USER", "testuser"),
        "password": os.getenv("DB_PASS", "testpass"),
        "database": os.getenv("DB_NAME", "testdb"),
        "autocommit": False
    }

@pytest.fixture
def db_sessions(db_config):
    """各テストで独立した2つのセッションを提供"""
    conn_a = mysql.connector.connect(**db_config)
    conn_b = mysql.connector.connect(**db_config)
    
    yield conn_a, conn_b
    
    # クリーンアップ
    try:
        conn_a.rollback()
        conn_b.rollback()
    except:
        pass
    finally:
        conn_a.close()
        conn_b.close()

@pytest.fixture
def admin_conn(db_config):
    """管理用接続（データリセット等）"""
    conn = mysql.connector.connect(**db_config)
    conn.autocommit = True
    yield conn
    conn.close()

@pytest.fixture(autouse=True)
def reset_data(admin_conn):
    """各テスト前にデータリセット"""
    cursor = admin_conn.cursor()
    cursor.execute("TRUNCATE accounts")
    cursor.execute("""
        INSERT INTO accounts (name, balance) 
        VALUES ('Alice', 1000.00), ('Bob', 2000.00), ('Charlie', 1500.00)
    """)
    cursor.close()
