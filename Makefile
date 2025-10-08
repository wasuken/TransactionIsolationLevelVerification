.PHONY: up down clean logs mysql shell verify test-dirty test-non-repeatable test-phantom test-all test-serializable

up:
	docker-compose up -d
	@echo "⏳ Waiting for MySQL 8.4 to be ready..."
	@until docker exec isolation-test-mysql84 mysqladmin ping -h localhost --silent; do sleep 1; done
	@echo "✅ MySQL is ready"

down:
	docker-compose down

clean:
	docker-compose down -v
	rm -f general.log

logs:
	docker-compose logs -f mysql

mysql:
	docker exec -it isolation-test-mysql84 mysql -utestuser -ptestpass testdb

shell:
	docker exec -it isolation-test-mysql84 bash

verify-auth:
	@echo "=== Testing Authentication ==="
	@docker exec isolation-test-mysql84 mysql -utestuser -ptestpass -e "SELECT USER(), @@version;"

# 環境検証
verify:
	@echo "=== MySQL Version ==="
	@docker exec isolation-test-mysql84 mysql -V
	@echo "\n=== Current Isolation Level ==="
	@docker exec isolation-test-mysql84 mysql -utestuser -ptestpass testdb -e "SELECT @@transaction_isolation;"
	@echo "\n=== Lock Wait Timeout ==="
	@docker exec isolation-test-mysql84 mysql -utestuser -ptestpass testdb -e "SELECT @@innodb_lock_wait_timeout;"

# 分離レベル確認（プロシージャ経由）
check-isolation:
	@docker exec isolation-test-mysql84 mysql -utestuser -ptestpass testdb -e "CALL show_isolation_level();"

# ロック状況確認
check-locks:
	@docker exec isolation-test-mysql84 mysql -utestuser -ptestpass testdb -e "CALL show_locks();"

test-dirty:
	@bash scripts/dirty-read.sh

test-non-repeatable:
	@bash scripts/non-repeatable.sh

test-phantom:
	@bash scripts/phantom.sh

test-serializable:
	@bash scripts/serializable.sh

test-all: test-dirty test-non-repeatable test-phantom test-serializable
	@echo ""
	@echo "======================================"
	@echo "✅ All isolation level tests completed"
	@echo "======================================"

session-a:
	@echo "Session A ready. Set isolation: SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;"
	@docker exec -it $(DB_CONTAINER) mysql -u$(DB_USER) -p$(DB_PASS) $(DB_NAME)

session-b:
	@echo "Session B ready."
	@docker exec -it $(DB_CONTAINER) mysql -u$(DB_USER) -p$(DB_PASS) $(DB_NAME)

# 新規: Pythonテスト用
test-shell:
	@echo "=== Python Test Shell ==="
	@echo "Usage: pytest test_dirty_read.py -v"
	@docker exec -it isolation-test-runner bash

pytest:
	@docker exec isolation-test-runner pytest -v

pytest-watch:
	@docker exec isolation-test-runner pytest -v --color=yes --tb=short -x

# デバッグ用
inspect-network:
	@docker network inspect isolation-test_default | grep -A 5 '"Containers"'
