import threading
import time
from typing import Callable

class LockMonitor:
    """ロック状態を定期的に監視"""
    
    def __init__(self, conn, interval: float = 0.1):
        self.conn = conn
        self.interval = interval
        self.stop_event = threading.Event()
        self.thread = None
        self.snapshots = []
    
    def start(self):
        """監視開始"""
        self.thread = threading.Thread(target=self._monitor, daemon=True)
        self.thread.start()
    
    def stop(self):
        """監視停止"""
        self.stop_event.set()
        if self.thread:
            self.thread.join()
    
    def _monitor(self):
        """監視ループ"""
        cursor = self.conn.cursor()
        while not self.stop_event.is_set():
            try:
                cursor.execute("""
                    SELECT object_name, lock_type, lock_mode, lock_status, lock_data
                    FROM performance_schema.data_locks
                """)
                locks = cursor.fetchall()
                self.snapshots.append({
                    "timestamp": time.time(),
                    "locks": locks
                })
            except:
                pass
            time.sleep(self.interval)
        cursor.close()
    
    def __enter__(self):
        self.start()
        return self
    
    def __exit__(self, *args):
        self.stop()

def wait_for_lock(conn, table_name: str = "accounts", timeout: float = 2.0) -> bool:
    """指定テーブルにロックがかかるまで待機"""
    cursor = conn.cursor()
    start = time.time()
    
    while time.time() - start < timeout:
        cursor.execute("""
            SELECT COUNT(*) FROM performance_schema.data_locks
            WHERE object_name = %s
        """, (table_name,))
        count = cursor.fetchone()[0]
        
        if count > 0:
            cursor.close()
            return True
        
        time.sleep(0.05)
    
    cursor.close()
    return False
