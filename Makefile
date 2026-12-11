.PHONY: up down logs build test api native release

up:
	docker compose up -d --build

down:
	docker compose down

logs:
	docker compose logs -f

build:
	docker compose build

test:
	cd backend && go test -v ./...
	cd backend && go vet ./...

api:
	curl -fsS http://localhost:8081/api/health 2>/dev/null || curl -fsS http://localhost:8080/api/health

native:
	./start_native.sh

release:
	./scripts/build-release.sh
