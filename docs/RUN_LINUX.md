# Запуск на Linux и без Docker

Подробная инструкция для сервера или домашней Linux-машины. Для запуска нужен
только этот репозиторий — публичного хостинга у проекта нет.

## Вариант 1. Docker (рекомендуется)

Проверено на Ubuntu 24.04. Для Debian команды аналогичны, для Fedora/Arch
используйте официальную установку Docker для вашего дистрибутива.

### 1. Установить Docker Engine и Compose

```bash
sudo apt update
sudo apt install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin
```

Разрешить запуск Docker без `sudo` (потребуется перелогиниться):

```bash
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
newgrp docker
docker run --rm hello-world
```

### 2. Склонировать и запустить

```bash
git clone https://github.com/linzaiq-afk/pop-density-lab.git
cd pop-density-lab
docker compose up -d --build
```

Первая сборка занимает несколько минут: Hydrogen/H2O компилируется из
исходников. Дальше слои берутся из кэша Docker.

### 3. Проверить

```bash
docker compose ps
curl -fsS http://localhost:8080/api/health
```

Ожидается:

```json
{"service":"pop-density-lab","status":"ok"}
```

Открыть в браузере:

- локально — <http://localhost:8080>
- с другого устройства — `http://<IP-сервера>:8080`

### 4. Открыть порт в firewall

Ubuntu/Debian с ufw:

```bash
sudo ufw allow 8080/tcp
sudo ufw status
```

Fedora/RHEL с firewalld:

```bash
sudo firewall-cmd --permanent --add-port=8080/tcp
sudo firewall-cmd --reload
```

Если сервер в облаке (Selectel, Timeweb, Yandex Cloud, AWS и т.п.), порт 8080
нужно также разрешить в security group / firewall панели провайдера.

### 5. Логи, остановка, обновление

```bash
docker compose logs -f            # все логи
docker compose logs -f hydrogen   # только H2O
docker compose down               # остановить
docker compose up -d              # запустить без пересборки

git pull                          # обновить код
docker compose up -d --build      # пересобрать
```

Контейнеры запускаются с `restart: unless-stopped`, поэтому после перезагрузки
сервера стенд поднимется сам, если служба Docker включена
(`sudo systemctl enable docker`).

### 6. Сменить порт

Если 8080 занят, отредактируйте `docker-compose.yml`:

```yaml
ports:
  - "9090:8080"
```

Затем:

```bash
docker compose up -d
```

Сайт будет доступен на `http://<IP>:9090`.

---

## Вариант 2. Без Docker (Go-сервер сам отдаёт статику)

В этом режиме Hydrogen не используется: Go-бэкенд отдаёт и API, и файлы
`frontend/`. Функциональность сайта полностью сохраняется.

### 1. Установить Go 1.23+

Сначала базовые утилиты, если их ещё нет:

```bash
sudo apt update
sudo apt install -y git curl ca-certificates
```

Официальный способ для Linux x86_64:

```bash
GO_VERSION=1.23.12
curl -fsSLO "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz"
sudo rm -rf /usr/local/go
sudo tar -C /usr/local -xzf "go${GO_VERSION}.linux-amd64.tar.gz"
echo 'export PATH=$PATH:/usr/local/go/bin' >> ~/.profile
source ~/.profile
go version
```

Для ARM-сервера замените `linux-amd64` на `linux-arm64`.

> В репозиториях Ubuntu 24.04 обычно Go 1.22, а `go.mod` требует 1.23+.
> Поэтому ставьте официальный архив с go.dev, а не `apt install golang-go`.

### 2. Склонировать и запустить

```bash
git clone https://github.com/linzaiq-afk/pop-density-lab.git
cd pop-density-lab/backend

STATIC_DIR=../frontend LISTEN_ADDR=:8081 go run .
```

Открыть <http://localhost:8081> или `http://<IP-сервера>:8081` (порт открыть
в firewall, как в варианте с Docker).

Остановить — `Ctrl+C`.

### 3. Собрать бинарник и запустить как службу

```bash
cd /opt
sudo git clone https://github.com/linzaiq-afk/pop-density-lab.git
sudo chown -R "$USER":"$USER" /opt/pop-density-lab
cd /opt/pop-density-lab/backend

CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o pop-density .
```

`chown` нужен, чтобы собирать бинарник без `sudo` и не засорять Go-кэш root-пользователя.

Проверить запуск:

```bash
STATIC_DIR=/opt/pop-density-lab/frontend LISTEN_ADDR=:8081 ./pop-density
```

Пример systemd-юнита `/etc/systemd/system/pop-density.service`:

```ini
[Unit]
Description=Population Density Lab (Go)
After=network.target

[Service]
Type=simple
User=www-data
WorkingDirectory=/opt/pop-density-lab/backend
Environment=LISTEN_ADDR=:8081
Environment=STATIC_DIR=/opt/pop-density-lab/frontend
ExecStart=/opt/pop-density-lab/backend/pop-density
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
```

```bash
sudo chown -R www-data:www-data /opt/pop-density-lab
sudo systemctl daemon-reload
sudo systemctl enable --now pop-density
sudo systemctl status pop-density
journalctl -u pop-density -f
```

Если в системе нет пользователя `www-data`, замените его в юните на `nobody`
или создайте отдельного пользователя:

```bash
sudo useradd --system --no-create-home --shell /usr/sbin/nologin popdensity
sudo chown -R popdensity:popdensity /opt/pop-density-lab
```

и укажите `User=popdensity`, `Group=popdensity` в `[Service]`.

### 4. Nginx как reverse proxy (необязательно)

Если нужен домен и порт 80/443, поставьте Nginx и проксируйте на Go:

```nginx
server {
    listen 80;
    server_name example.com;

    location / {
        proxy_pass http://127.0.0.1:8081;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

```bash
sudo nginx -t && sudo systemctl reload nginx
```

HTTPS удобнее всего добавить через Certbot:

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d example.com
```

---

## Вариант 3. Полный стек Hydrogen без Docker

Если нужен именно H2O/reverse proxy, но без контейнеров.

### 1. Собрать H2O

```bash
sudo apt update
sudo apt install -y git cmake make g++ pkg-config \
  libssl-dev zlib1g-dev libbrotli-dev ca-certificates

git clone --recurse-submodules https://github.com/h2o/h2o.git
cd h2o
mkdir -p build && cd build
cmake -DCMAKE_BUILD_TYPE=Release -DWITH_MRUBY=OFF ..
make -j"$(nproc)"
sudo make install
h2o --version
```

### 2. Запустить Go-бэкенд

```bash
cd /opt/pop-density-lab/backend
STATIC_DIR=/opt/pop-density-lab/frontend LISTEN_ADDR=:8081 ./pop-density
```

### 3. Конфиг H2O

Создайте `/etc/hydrogen/h2o.conf`:

```yaml
listen:
  port: 8080

server-name: hydrogen-pop-density

hosts:
  "default":
    paths:
      "/api":
        proxy.reverse.url: "http://127.0.0.1:8081/api"
        proxy.preserve-host: ON
      "/":
        file.dir: /opt/pop-density-lab/frontend
        file.index: [ "index.html" ]
        file.dirlisting: OFF

access-log: /dev/stdout
error-log: /dev/stderr
```

Важно: H2O срезает префикс `/api` перед проксированием, поэтому в
`proxy.reverse.url` путь `/api` обязателен.

Запуск:

```bash
sudo h2o -c /etc/hydrogen/h2o.conf
```

Проверка:

```bash
curl -fsS http://localhost:8080/api/health
```

Для автозапуска оберните команду в systemd-юнит по аналогии с Go-сервисом.

---

## Частые проблемы на Linux

**`permission denied while trying to connect to the Docker daemon`** — не
применилась группа `docker`. Выполните `newgrp docker` или перелогиньтесь.

**`bind: address already in use`** — порт 8080 занят. Проверьте:
`sudo ss -ltnp | grep 8080` и смените порт в `docker-compose.yml`.

**`502 Bad Gateway` / пустой API** — Go-контейнер не поднялся:
`docker compose logs go-backend`.

**Сайт не открывается с другого компьютера** — проверьте firewall и security
group облака, а также что открываете `http://IP:8080`, а не `localhost`.

**Долгая первая сборка** — это нормально: H2O компилируется из исходников.
Сборка Go-образа занимает секунды, H2O — несколько минут.
