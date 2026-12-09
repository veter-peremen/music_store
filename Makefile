.PHONY: help setup deploy start stop restart status migrate rollback test test-coverage test-db-setup test-db-clean test-db-migrate test-db-rollback lint lint-fix format audit quality verify
.DEFAULT_GOAL := help

BACKUP_FILE ?= backup.sql
RESTORE_PROJECT ?=
export BACKUP_FILE RESTORE_PROJECT

.PHONY: container-check container-up container-stop container-down container-restart container-status container-logs container-migrate container-backup container-restore
container-check:
	@bash scripts/container-check.sh

container-up: container-check
	docker compose up -d --build

container-stop: container-check
	docker compose stop

container-down: container-check
	docker compose down

container-restart: container-check
	docker compose restart

container-status:
	docker compose ps -a

container-logs:
	docker compose logs --tail=100

container-migrate: container-check
	docker compose run --rm --no-deps app ./node_modules/.bin/knex migrate:latest

container-backup:
	@bash scripts/container-backup.sh

container-restore: container-check
	@bash scripts/container-restore.sh


TEST_DB_NAME ?= music_store_test
DB_USER ?= ozzy
NODE_ENV_TEST = test
RESULTS_DIR := test-res

help:
	@echo "Контейнеры:"
	@echo "  container-check    - полная проверка в изолированном окружении"
	@echo "  container-up       - сборка и запуск"
	@echo "  container-stop     - остановка контейнеров"
	@echo "  container-down     - удаление контейнеров без удаления тома"
	@echo "  container-restart  - перезапуск"
	@echo "  container-status   - состояние контейнеров"
	@echo "  container-logs     - последние 100 строк журналов"
	@echo "  container-migrate  - применение миграций"
	@echo "  container-backup   - дамп БД (BACKUP_FILE=backup.sql)"
	@echo "  container-restore  - восстановление в новый проект (RESTORE_PROJECT=имя BACKUP_FILE=файл)"
	@echo ""
	@echo "setup    			- первоначальная настройка проекта"
	@echo "deploy      			- деплой последней версии main"
	@echo "start      			- запуск"
	@echo "stop      			- остановка"
	@echo "restart      		- перезапуск"
	@echo "status      			- просмотр статуса"
	@echo "migrate				- провести миграцию"
	@echo "rollback 			- откат миграции"
	@echo "test 				- запуск теста"
	@echo "test-coverage 		- анализ покрытия тестирования"
	@echo "test-db-setup 		- создание тестовой базы"
	@echo "test-db-clean 		- очистка тестовой базы"
	@echo "test-db-migrate 		- провести миграцию на тестовую базу"
	@echo "test-db-rollback 	- откат миграции на тестовой базе"
	@echo "lint 				- линт-тест кода"
	@echo "lint-fix 			- линт-тест с исправлениями"
	@echo "format				- проверка формата кода"
	@echo "audit				- проверка уязвимостей зависимостей npm"
	@echo "quality				- проверка качества"
	@echo "verify				- полная проверка"

setup:
	@echo "первичная настройка начата"
	git clone https://github.com/veter-peremen/music_store/ .
	npm install
	@test -f .env || (cp .env.example .env && echo "конфиг создан!")

deploy:
	@test -f ./deploy.sh || (echo "скрипт deploy.sh не найден!" && exit 1)
	@echo "деплой запущен"
	./deploy.sh

start:
	sudo systemctl start music-store
	@echo "сервер запущен"

stop:
	sudo systemctl stop music-store
	@echo "сервер остановлен"

restart:
	sudo systemctl restart music-store
	@echo "сервер перезагружен"

status:
	sudo systemctl status music-store

migrate:
	npx knex migrate:latest

rollback:
	npx knex migrate:rollback

test: 
	@echo "запускаем тесты"
	NODE_ENV=$(NODE_ENV_TEST) DB_NAME=$(TEST_DB_NAME) npm test

test-coverage: 
	@echo "тесты coverage запущены, отчет составляется"
	NODE_ENV=$(NODE_ENV_TEST) DB_NAME=$(TEST_DB_NAME) npm run test:coverage
	@echo "отчет доступен в папке coverage/lcov-report/index.html"

test-db-setup:
	@echo "🛠️  Проверяем и создаем тестовую базу данных '$(TEST_DB_NAME)'..."
	@sudo -u postgres psql -tc "SELECT 1 FROM pg_database WHERE datname = '$(TEST_DB_NAME)'" | grep -q 1 || \
		(sudo -u postgres psql -c "CREATE DATABASE $(TEST_DB_NAME) OWNER $(DB_USER);" && \
		sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE $(TEST_DB_NAME) TO $(DB_USER);")
	@echo "миграции на тестовой базе проведены"
	NODE_ENV=$(NODE_ENV_TEST) DB_NAME=$(TEST_DB_NAME) npx knex migrate:latest
	@echo "тестовая база готова"

test-db-clean:
	npm run db:test:clean

test-db-migrate:
	npm run db:test:migrate

test-db-rollback:
	npm run db:test:migrate:rollback

lint:
	npm run lint

lint-fix:
	npm run lint:fix

format:
	npm run format:check

audit:
	npm audit

quality:
	npm run lint
	npm run format:check
	npm audit

verify:
	@mkdir -p $(RESULTS_DIR)
	@TIMESTAMP=$$(date +%Y%m%d_%H%M%S); \
	FILE="$(RESULTS_DIR)/test_result_$$TIMESTAMP.txt"; \
	export FORCE_COLOR=1; \
	$(MAKE) quality 2>&1 | tee $$FILE; \
	$(MAKE) test-coverage 2>&1 | tee -a $$FILE; \
	echo ""; \
	echo "результаты сохранены в $$FILE"

