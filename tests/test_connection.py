import mysql.connector
import os

def test_connection_basic():
    """基本的な接続テスト"""
    conn = mysql.connector.connect(
        host=os.getenv("DB_HOST", "mysql"),
        port=int(os.getenv("DB_PORT", 3306)),
        user=os.getenv("DB_USER", "testuser"),
        password=os.getenv("DB_PASS", "testpass"),
        database=os.getenv("DB_NAME", "testdb")
    )
    
    cursor = conn.cursor()
    cursor.execute("SELECT COUNT(*) FROM accounts")
    count = cursor.fetchone()[0]
    
    assert count == 3, f"Expected 3 accounts, got {count}"
    
    cursor.close()
    conn.close()

def test_initial_data(admin_conn):
    """初期データ確認"""
    cursor = admin_conn.cursor()
    cursor.execute("SELECT name, balance FROM accounts ORDER BY name")
    rows = cursor.fetchall()
    
    expected = [
        ('Alice', 1000.00),
        ('Bob', 2000.00),
        ('Charlie', 1500.00)
    ]
    
    assert len(rows) == 3
    for actual, expected_row in zip(rows, expected):
        assert actual[0] == expected_row[0]
        assert float(actual[1]) == expected_row[1]
    
    cursor.close()
