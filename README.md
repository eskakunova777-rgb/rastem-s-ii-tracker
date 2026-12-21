# Растем с ИИ · Задачи

[English version](README.en.md)

Трекер задач для проекта «Растем с ИИ»: владелец ставит и проверяет задачи, ИИ-ассистент выполняет их и сдаёт на проверку через API.

**Живой проект:** https://tracker.evskakunova-ai.ru (вход по логину, демо-доступ по запросу)

## Какую задачу решает

Задачи проекта были разбросаны по чатам с ИИ, Telegram и заметкам: закрытые числились открытыми, а что сдал ассистент и что ждёт проверки, было не видно. Трекер даёт одно место, где видны все задачи по направлениям, исполнитель, срок, результат и причина просрочки.

## Для кого

- **Владелец** ставит задачи, принимает результат, управляет пользователями, категориями и ключом API.
- **ИИ-ассистент** (Claude Code, Codex или любой агент) берёт задачи через API, меняет статус, пишет комментарии, прикладывает результат файлом или ссылкой и предлагает новые задачи (не больше 5 непринятых).

## Стек

Node.js 22 (встроенный `node:sqlite`), Express, чистый HTML/CSS/JS без фреймворков, Docker Compose, ночные резервные копии. Собран на вайбкодинге в Claude Code за три итерации.

## Скриншоты

| Доска | Карточка задачи | Телефон |
|---|---|---|
| ![Доска](images/01-board.png) | ![Карточка](images/02-task-card.png) | ![Телефон](images/03-mobile.png) |

ТЗ: `info/TZ.md`, протокол тестирования: `info/testing.md`.

## Запуск на компьютере

Нужен Node.js 22.5 или новее (используется встроенный `node:sqlite`).

```bash
npm install
cp .env.example .env.local   # впишите пароли владельца и ассистента
npm run dev                  # http://localhost:3000
npm test                     # автотесты на временной базе
```

Пароли из `.env.local` используются только при первом запуске, когда база пустая. Потом пароли меняются в профиле.

## Запуск в Docker

```bash
docker compose up -d --build
```

База и файлы лежат в томе `tracker-data` (`/data` внутри контейнера).

## Автодеплой на сервер (CI/CD)

Образ трекера собирается в GitHub Actions, хранится в GitHub Container Registry
(`ghcr.io/eskakunova777-rgb/rastem-s-ii-tracker`), а сервер только скачивает готовый образ.

```
feature/*  --PR-->  develop  --PR-->  main
                       |                |
               тесты, сборка,     тесты, сборка, образ :latest в ghcr.io,
             образ :develop       деплой по SSH, проверка сайта
```

Ветки (GitFlow):
- `main`: то, что работает на https://tracker.evskakunova-ai.ru. Меняется только через pull request из `develop`.
- `develop`: рабочая ветка, сюда сливаются доработки. Образ с тегом `develop` на сервер не попадает.
- `feature/<что-делаем>`: одна доработка = одна ветка от `develop`.

Workflow `.github/workflows/deploy.yml`:
1. **Тесты** (`npm test`).
2. **Сборка образа** и пуш в ghcr.io с тегами `sha-<коммит>` и `latest` (из main) или `develop`. В pull request образ только собирается, без пуша. Вход в реестр через встроенный `GITHUB_TOKEN`.
3. **Деплой** (только main): `appleboy/ssh-action` заходит на сервер. Ключу разрешена одна команда, `/opt/tracker-deploy/deploy.sh`. Скрипт скачивает образ нужного коммита, делает копию базы в `backups/predeploy/`, перезапускает контейнер и ждёт ответа `/healthz` до 90 секунд. Если новая версия не поднялась, он возвращает прежний образ.
4. **Проверка сайта**: `curl https://tracker.evskakunova-ai.ru/healthz`.

Файлы сервера лежат в папке `deploy/`: `deploy.sh` и `docker-compose.server.yml` (на сервере это `/opt/tracker/docker-compose.yml`). Обычный `docker-compose.yml` в корне нужен для сборки и запуска на своём компьютере.

Правки только в `*.md`, `images/` и `info/` деплой не запускают. Запустить вручную: вкладка Actions → CI/CD → Run workflow.

Секреты репозитория: `VPS_HOST`, `VPS_SSH_KEY` (закрытая часть ключа деплоя), `VPS_FINGERPRINT` (отпечаток ключа сервера, защита от подмены), `VPS_KNOWN_HOSTS` (от прошлой версии деплоя).

Откат вручную на сервере: `docker tag tracker-tracker:prev tracker-tracker:latest && cd /opt/tracker && docker compose up -d`.

### Развернуть с нуля на новом сервере

```bash
git clone https://github.com/eskakunova777-rgb/rastem-s-ii-tracker.git /opt/tracker
cd /opt/tracker
cp .env.example .env      # вписать свои логины и пароли
docker network create freelance-backend   # если сети ещё нет; нужен Traefik с certresolver letsencrypt
docker compose up -d --build
```

Затем положить `deploy.sh` в `/opt/tracker-deploy/`, сделать там `git clone` этого репозитория в `src/` и добавить ключ деплоя в `authorized_keys` с ограничением `restrict,command="/opt/tracker-deploy/deploy.sh"`.

### Восстановить данные

Копии базы: `/opt/tracker/backups/tracker-ГГГГ-ММ-ДД.db` (каждую ночь, 14 последних) и `backups/predeploy/` (перед каждым деплоем).

```bash
cd /opt/tracker
docker compose stop
docker run --rm -v tracker_tracker-data:/data -v "$PWD/backups:/b" alpine \
  sh -c 'mkdir -p /data/broken && cp /data/tracker.db* /data/broken/; cp /b/tracker-ГГГГ-ММ-ДД.db /data/tracker.db; rm -f /data/tracker.db-wal /data/tracker.db-shm; chown 1000:1000 /data/tracker.db'
docker compose up -d
```

### Откатить код

`git revert <коммит>` и `git push`: автодеплой выкатит прежнюю версию.

## API ассистента

Владелец выпускает ключ в «Настройках». Все запросы с заголовком `Authorization: Bearer <ключ>`.

| Запрос | Что делает |
|---|---|
| `GET /api/tasks?mine=1&status=new` | мои задачи |
| `GET /api/tasks/:id` | задача с историей |
| `PATCH /api/tasks/:id` | статус (Новая → В работе → На проверке), `overdue_reason`, `overdue_comment`, `comment` |
| `POST /api/tasks/:id/comments` | комментарий `{ "text": "..." }` |
| `POST /api/tasks/:id/result` | результат: JSON `{ "result_url": "https://..." }` или multipart с полем `file` (до 20 МБ) |
| `POST /api/proposals` | предложить задачу (не больше 5 непринятых) |

Причины просрочки: `waiting_owner`, `waiting_external`, `no_access`, `underestimated`, `priority_changed`, `other` (нужен комментарий).
