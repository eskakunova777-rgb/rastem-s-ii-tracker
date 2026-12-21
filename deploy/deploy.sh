#!/bin/bash
# Автодеплой трекера «Растем с ИИ» из готового образа (лежит на сервере как /opt/tracker-deploy/deploy.sh).
# Запускается GitHub Actions по SSH-ключу, которому разрешён только этот скрипт.
# Actions передаёт строку вида "deploy sha-<коммит>", скрипт берёт из неё только тег образа.
# Шаги: скачать образ из ghcr.io -> копия базы -> перезапуск -> проверка здоровья -> откат, если не поднялся.
# База (том tracker-data), .env и папка backups не трогаются.
set -uo pipefail

APP=/opt/tracker
D=/opt/tracker-deploy
LOG=$D/deploy.log
IMAGE=ghcr.io/eskakunova777-rgb/rastem-s-ii-tracker
LOCAL=tracker-tracker

log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }

exec 9>"$D/.lock"
flock -n 9 || { log "другой деплой уже идёт, выхожу"; exit 1; }

TAG=$(printf '%s' "${SSH_ORIGINAL_COMMAND:-}" | grep -oE 'sha-[0-9a-f]{40}' | head -1)
[ -n "$TAG" ] || { log "тег образа не передан, выхожу"; exit 1; }
log "деплой $TAG: начало"

# 1. Скачать готовый образ (собран в GitHub Actions)
if ! docker pull -q "$IMAGE:$TAG" >>"$LOG" 2>&1; then
  log "не удалось скачать $IMAGE:$TAG, трекер не тронут"; exit 1
fi

# 2. Копия базы перед обновлением
STAMP=$(date +%F-%H%M%S)
mkdir -p "$APP/backups/predeploy"
chown --reference="$APP/backups" "$APP/backups/predeploy"   # контейнер пишет от своего пользователя
if docker exec tracker node -e '
const {DatabaseSync,backup}=require("node:sqlite");
const s=new DatabaseSync("/data/tracker.db");
backup(s,"/backups/predeploy/tracker-"+process.argv[1]+".db").then(()=>s.close());
' "$STAMP" 2>/dev/null; then
  log "копия базы: predeploy/tracker-$STAMP.db"
else
  log "ВНИМАНИЕ: копию базы сделать не удалось, деплой остановлен"; exit 1
fi

# 3. Текущий образ запоминаем для отката, новый ставим на его место
docker tag "$LOCAL:latest" "$LOCAL:prev"
docker tag "$IMAGE:$TAG" "$LOCAL:latest"

PREV_TAG=$(cat "$D/current_tag" 2>/dev/null || echo "неизвестно")

# Ждёт, пока контейнер станет здоровым (до 90 секунд).
# Сдаётся сразу, если контейнер падает и перезапускается или помечен unhealthy.
# Причину неудачи кладёт в переменную WHY.
wait_healthy() {
  local st restarts running
  WHY=""
  for i in $(seq 1 45); do
    sleep 2
    st=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' tracker 2>/dev/null || echo none)
    restarts=$(docker inspect -f '{{.RestartCount}}' tracker 2>/dev/null || echo 0)
    running=$(docker inspect -f '{{.State.Running}}' tracker 2>/dev/null || echo false)
    [ "$st" = "healthy" ] && return 0
    if [ "$st" = "unhealthy" ]; then WHY="проверка здоровья: unhealthy"; return 1; fi
    if [ "$restarts" -ge 1 ]; then WHY="контейнер падает при запуске (перезапусков: $restarts)"; return 1; fi
    if [ "$running" != "true" ] && [ "$i" -ge 3 ]; then WHY="контейнер остановился"; return 1; fi
  done
  WHY="за 90 секунд не стал здоровым (статус: $st)"
  return 1
}

rollback() {
  log "ОТКАТ на прежний образ ($PREV_TAG): $1"
  docker logs --tail 5 tracker 2>&1 | sed 's/^/    лог нового образа: /' >>"$LOG"
  docker tag "$LOCAL:prev" "$LOCAL:latest"
  (cd "$APP" && docker compose up -d >>"$LOG" 2>&1)
  if wait_healthy; then
    log "откат удался: работает прежняя версия $(docker exec tracker wget -qO- http://127.0.0.1:3000/healthz 2>/dev/null)"
  else
    log "ВНИМАНИЕ: откат не поднялся ($WHY). Нужна ручная проверка: /root/backups и образ tracker-tracker:before-ghcr-2026-12-21"
  fi
  exit 1
}

# 4. Перезапуск контейнера на новом образе
cd "$APP"
docker compose up -d >>"$LOG" 2>&1 || rollback "контейнер не запустился"

# 5. Ждём, пока трекер ответит, что здоров
wait_healthy || rollback "$WHY"

echo "$TAG" > "$D/current_tag"
VER=$(docker exec tracker wget -qO- http://127.0.0.1:3000/healthz 2>/dev/null)
log "деплой $TAG: готово, ответ трекера $VER"
