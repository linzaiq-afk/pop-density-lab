# pop-density-lab

Учебная лабораторная работа по плотности населения: сравнение стран и городов,
историческая динамика 1960–2026, калькулятор плотности и экспорт в CSV.

Поддерживает **два режима запуска**:
1. **Standalone Go (рекомендуется для быстрого старта и VPS)** — один бинарник со встроенным фронтендом на порту `:8081`, без Docker и без сторонних зависимостей.
2. **Docker Compose + Hydrogen (H2O)** — H2O отдаёт статику на `:8080` и проксирует `/api/*` в Go-бэкенд.

![Скриншот лаборатории](docs/preview.png)

## Быстрый старт (без Docker и без установки Go)

Самый простой способ — скачать готовый бинарник из раздела [Releases](https://github.com/linzaiq-afk/pop-density-lab/releases/latest) (фронтенд уже зашит внутрь файла).

### Windows — запуск в один клик

1. Скачайте `pop-density-lab-windows-amd64.exe` со страницы [Releases](https://github.com/linzaiq-afk/pop-density-lab/releases/latest).
2. Запустите файл двойным щелчком (при предупреждении SmartScreen нажмите «Подробнее» → «Выполнить в любом случае»).
3. Браузер автоматически откроет <http://localhost:8081>.

> Если вы склонировали репозиторий на Windows, можно просто дважды нажать по файлу `start.bat` в корне проекта — он сам запустит приложение (через `go run` или готовый `.exe`) и откроет браузер.

### Linux / VPS — установка одной командой (systemd-сервис)

Скрипт скачивает готовый бинарник для вашей архитектуры (`amd64` или `arm64`), ставит его в `/usr/local/bin/pop-density-lab`, создаёт и запускает `systemd`-сервис `pop-density-lab` на порту `8081` и при активном UFW открывает порт `8081/tcp`:

```bash
curl -fsSL https://raw.githubusercontent.com/linzaiq-afk/pop-density-lab/main/install.sh | sudo bash
```

Если нужен другой порт (например, `9090`):

```bash
curl -fsSL https://raw.githubusercontent.com/linzaiq-afk/pop-density-lab/main/install.sh | sudo PORT=9090 bash
```

После установки сайт сразу доступен по адресу `http://<IP-сервера>:8081`.

### Linux / macOS — ручной запуск из бинарника

```bash
# Пример для Linux x86_64 (для macOS Apple Silicon — pop-density-lab-darwin-arm64)
curl -fsSLO https://github.com/linzaiq-afk/pop-density-lab/releases/latest/download/pop-density-lab-linux-amd64
chmod +x pop-density-lab-linux-amd64
./pop-density-lab-linux-amd64
```

Откройте <http://localhost:8081>. Добавить флаг `-open`, чтобы сразу открыть браузер, или `-addr :9090` для смены порта.

## Запуск из исходников без Docker (нужен Go 1.22+)

Теперь в `backend/go.mod` указан **Go 1.22**, поэтому на Ubuntu 24.04 / Debian подходит стандартный пакет `sudo apt install -y golang-go`, а папку `frontend/` бэкенд находит автоматически (задавать `STATIC_DIR` вручную больше не нужно).

### 1. Клонировать репозиторий

```bash
git clone https://github.com/linzaiq-afk/pop-density-lab.git
cd pop-density-lab
```

### 2. Запустить одной командой

Linux / macOS:

```bash
./start_native.sh
```

Windows (двойной щелчок по `start.bat` или в PowerShell):

```powershell
.\start.bat
```

Или напрямую через `go run`:

```bash
cd backend
go run .
```

Откройте <http://localhost:8081>. Доступные флаги и переменные окружения:
- `LISTEN_ADDR` или `-addr` — адрес и порт прослушивания (по умолчанию `:8081`);
- `STATIC_DIR` или `-static` — путь к папке со статикой (по умолчанию определяется автоматически: `./frontend`, `../frontend` или встроенные ресурсы; `none` отключает раздачу статики);
- `-open` — автоматически открыть браузер после старта сервера.

## Запуск в Docker Compose (Go + Hydrogen)

Если нужен полный стек с reverse proxy Hydrogen (H2O):

```bash
git clone https://github.com/linzaiq-afk/pop-density-lab.git
cd pop-density-lab
docker compose up -d --build
```

- Приложение: <http://localhost:8080>
- API: <http://localhost:8080/api/entities>
- Проверка: <http://localhost:8080/api/health>

```bash
docker compose ps            # статус контейнеров (ожидается healthy)
docker compose down          # остановить
docker compose up -d         # запустить без пересборки
```

Подробная инструкция для Linux (systemd, UFW, Nginx + HTTPS, H2O без Docker и частые ошибки) — в файле [`docs/RUN_LINUX.md`](docs/RUN_LINUX.md).

## Стек и архитектура

| Слой | Технология |
| --- | --- |
| REST API и standalone-сервер | Go 1.22+, только стандартная библиотека (`net/http`, `embed`) |
| Reverse proxy (в Docker-режиме) | Hydrogen / H2O (HTTP/2) |
| Frontend | HTML + CSS + vanilla JS, Chart.js 4 (локально, без CDN) |
| Оркестрация (опционально) | Docker Compose |

```text
Standalone-режим (:8081)               Docker-режим (:8080 -> :8081)
┌────────────────────────────┐         ┌──────────────────┐     :8081 ┌────────────┐
│ Go backend                 │         │ Hydrogen (H2O)   │ ────────► │ Go backend │
│ /api/* + встроенный UI     │         │ / → frontend     │           │ /api/*     │
└────────────────────────────┘         │ /api/* → proxy   │           └────────────┘
                                       └──────────────────┘
```

## API

| Метод | Путь | Описание |
| --- | --- | --- |
| `GET` | `/api/health` | Состояние сервиса |
| `GET` | `/api/meta` | Годы, количество стран и городов |
| `GET` | `/api/entities` | Все объекты с историей |
| `GET` | `/api/entities?type=city` | Только города (`country` — страны) |
| `GET` | `/api/entities?q=Москва` | Поиск по названию или стране |
| `GET` | `/api/entities/{id}` | Один объект, например `/api/entities/msk` |

Пример ответа:

```json
{
  "id": "msk",
  "name": "Москва",
  "type": "city",
  "country": "Россия",
  "history": [
    {
      "year": 2026,
      "population": 13250000,
      "area_km2": 2561.5,
      "density": 5172.75
    }
  ]
}
```

Плотность считается на бэкенде по формуле `ρ = N / S` (чел./км², с округлением до сотых).

## Структура проекта

```text
pop-density-lab/
├── install.sh              # установка standalone + systemd на Linux в 1 команду
├── start_native.sh         # быстрый локальный запуск на Linux/macOS без Docker
├── start.bat               # запуск в один клик на Windows
├── Makefile                # команды test, native, release, up/down
├── docker-compose.yml
├── scripts/
│   └── build-release.sh    # кросс-компиляция релизных бинарников в dist/
├── docs/
│   ├── RUN_LINUX.md
│   └── preview.png
├── hydrogen/
│   ├── Dockerfile          # сборка H2O из исходников
│   └── h2o.conf            # статика + reverse proxy
├── backend/
│   ├── Dockerfile
│   ├── go.mod              # Go 1.22+ (совместим с Ubuntu 24.04)
│   ├── main.go             # HTTP-сервер, API, авто-поиск статики и -open
│   ├── static_disk.go      # раздача frontend с диска (обычная сборка)
│   ├── static_embed.go     # встроенный frontend для релизных бинарников
│   ├── data.go             # датасет и расчёт плотности
│   ├── data_test.go
│   └── main_test.go
└── frontend/
    ├── index.html
    ├── style.css
    ├── app.js
    └── vendor/
        └── chart.umd.min.js
```

## Разработка, тесты и сборка релиза

```bash
make test        # запустить тесты и go vet в backend/
make native      # запустить локально без Docker на :8081
make release     # собрать релизные бинарники под Linux/Windows/macOS в dist/
```

## Данные и интерфейс

Датасет демонстрационный: 8 стран и 9 городов за 1960, 1980, 2000, 2020 и 2026 годы. Из-за расширения административных границ (например, Новая Москва в 2012 году) плотность может снижаться при росте населения — это ожидаемое поведение модели.

Интерфейс включает:
- фильтр по странам/городам и поиск;
- выбор произвольного набора объектов на графике + линейная/логарифмическая шкала;
- сводную таблицу с приростом плотности за 1960–2026 (клик по строке добавляет объект на график);
- калькулятор `ρ = N / S` с подстановкой данных объекта;
- экспорт текущей выборки в CSV (Excel-совместимый, с BOM).

## Troubleshooting

- **При `go run` или `go build` раньше была ошибка `go.mod requires go >= 1.23`:** исправлено — теперь используется `go 1.22`, подходит стандартный `apt install golang-go`.
- **Порт 8081 (или 8080 в Docker) занят:** запустите с другим портом: `LISTEN_ADDR=:9090 ./pop-density-lab` или `./pop-density-lab -addr :9090` (для Docker поменяйте `ports` в `docker-compose.yml`).
- **Сайт не открывается с другого устройства по IP сервера:** проверьте `ufw allow 8081/tcp` (или `8080/tcp` для Docker) и правила Security Group в панели облачного провайдера.
- **Нет папки `frontend/` рядом с бинарником:** релизные бинарники из Releases уже содержат `frontend/` внутри себя (`//go:embed`) и работают из любой папки без дополнительных файлов.
