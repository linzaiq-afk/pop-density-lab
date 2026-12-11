# Запуск на Linux и без Docker

Подробная инструкция для сервера (VPS) или домашней Linux-машины.

## Вариант 1. Установка в 1 команду без Docker (рекомендуется)

Этот способ устанавливает готовый standalone-бинарник `/usr/local/bin/pop-density-lab` (веб-интерфейс уже зашит внутрь, Go и Docker на сервере **не требуются**), создаёт `systemd`-службу `pop-density-lab` на порту `8081`, открывает порт в `ufw` (если активен) и проверяет `/api/health`.

```bash
curl -fsSL https://raw.githubusercontent.com/linzaiq-afk/pop-density-lab/main/install.sh | sudo bash
```

Чтобы указать другой порт:

```bash
curl -fsSL https://raw.githubusercontent.com/linzaiq-afk/pop-density-lab/main/install.sh | sudo PORT=9090 bash
```

Проверка и управление службой:

```bash
sudo systemctl status pop-density-lab
curl -fsS http://127.0.0.1:8081/api/health
journalctl -u pop-density-lab -n 30 --no-pager
sudo systemctl restart pop-density-lab
```

Открыть в браузере:
- локально: <http://localhost:8081>
- с другого устройства / телефона: `http://<IP-сервера>:8081`

Если сервер в облаке (Timeweb, Selectel, Yandex Cloud, AWS и т.п.), убедитесь, что порт `8081/tcp` разрешён также в Security Group панели провайдера.

---

## Вариант 2. Запуск и сборка из исходников без Docker (Go 1.22+)

Теперь `backend/go.mod` требует только **Go 1.22**, поэтому на Ubuntu 24.04 / Debian подходит стандартный пакет из `apt`:

```bash
sudo apt update
sudo apt install -y git curl ca-certificates golang-go
go version
```

### Быстрый запуск из репозитория

```bash
git clone https://github.com/linzaiq-afk/pop-density-lab.git
cd pop-density-lab
./start_native.sh
```

`start_native.sh` (и сам `backend/main.go`) автоматически находит папку `frontend/` — задавать `STATIC_DIR` вручную больше не нужно.

### Сборка standalone-бинарника из исходников + systemd

Если хочется собрать локально из исходников ровно такой же самодостаточный бинарник и поставить его как сервис:

```bash
git clone https://github.com/linzaiq-afk/pop-density-lab.git
cd pop-density-lab
sudo BUILD_FROM_SOURCE=1 ./install.sh
```

Либо вручную в релизную папку `dist/`:

```bash
./scripts/build-release.sh
sudo install -m 0755 dist/pop-density-lab-linux-amd64 /usr/local/bin/pop-density-lab
```

### Reverse proxy Nginx / Caddy для домена и HTTPS (необязательно)

Если нужен домен и HTTPS (`443`), достаточно проксировать трафик на `http://127.0.0.1:8081`.

Пример для Caddy (`/etc/caddy/Caddyfile`):

```caddyfile
example.com {
    reverse_proxy 127.0.0.1:8081
}
```

Пример для Nginx:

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
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d example.com
```

---

## Вариант 3. Docker Compose + Hydrogen (H2O)

Проверено на Ubuntu 24.04 и Debian 12. Нужны Docker Engine и Compose v2:

```bash
git clone https://github.com/linzaiq-afk/pop-density-lab.git
cd pop-density-lab
docker compose up -d --build
```

Первая сборка занимает несколько минут, так как Hydrogen/H2O компилируется из исходников.

Проверка и управление:

```bash
docker compose ps
curl -fsS http://localhost:8080/api/health
docker compose logs -f
docker compose down
```

Открыть порт `8080` в firewall при необходимости:

```bash
sudo ufw allow 8080/tcp
```

Если порт `8080` занят, замените `"8080:8080"` в `docker-compose.yml` на `"9090:8080"` и выполните `docker compose up -d`.

---

## Частые проблемы

- **`bind: address already in use`** — порт `8081` (или `8080`) уже занят другим сервисом. Проверьте `sudo ss -ltnp | grep 8081` и задайте другой порт (`PORT=9090` при установке или `LISTEN_ADDR=:9090` при запуске).
- **`go: go.mod requires go >= 1.23` на старой копии** — обновите репозиторий (`git pull`), в актуальной версии `main` используется `go 1.22`.
- **Сайт не открывается с другого компьютера** — проверьте `ufw status`, Security Group облака и то, что открываете `http://<IP>:8081`, а не `localhost`.
