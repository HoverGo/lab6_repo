#!/usr/bin/env bash
# Защитная самопроверка контролей на Astra Linux SE 1.8.3.
# Без сетевого сканирования и без подбора паролей.
set -euo pipefail

OUT=/opt/lab6/state/verify_$(date +%Y%m%d_%H%M%S).txt
PASS=0
FAIL=0

log() { echo "$*" | tee -a "$OUT"; }

check() {
  local name="$1"
  local cmd="$2"
  if eval "$cmd" >/dev/null 2>&1; then
    log "[PASS] $name"
    PASS=$((PASS + 1))
  else
    log "[FAIL] $name"
    FAIL=$((FAIL + 1))
  fi
}

log "=== Lab6 defensive verification $(date -Is) ==="

log ""
log "--- УБИ.098: поверхность портов ---"
ss -tuln | tee -a "$OUT"
# 8080 не должен слушаться после hardening
if ss -tuln | grep -q ':8080'; then
  log "[FAIL] Порт 8080 всё ещё слушает (ожидалось закрытие)"
  FAIL=$((FAIL + 1))
else
  log "[PASS] Порт 8080 не слушает"
  PASS=$((PASS + 1))
fi

check "UFW активен" "ufw status | grep -qi active"
check "Политика incoming deny" "ufw status verbose | grep -qi 'Default: deny (incoming)'"

log ""
log "--- УБИ.030: роль postgres из пакета ---"
if id postgres >/dev/null 2>&1; then
  log "[PASS] Пользователь postgres есть (его создаёт пакет, не стенд)"
  PASS=$((PASS + 1))
  log "$(getent passwd postgres)"
else
  log "[FAIL] Пользователь postgres отсутствует"
  FAIL=$((FAIL + 1))
fi

shopt -s nullglob
hba_files=(/etc/postgresql/*/main/pg_hba.conf)
shopt -u nullglob
if [ "${#hba_files[@]}" -eq 0 ]; then
  log "[FAIL] pg_hba.conf не найден"
  FAIL=$((FAIL + 1))
else
  log "--- local pg_hba ---"
  grep -E '^[[:space:]]*local[[:space:]]' "${hba_files[@]}" | tee -a "$OUT" || true
  if grep -E '^[[:space:]]*local[[:space:]]' "${hba_files[@]}" | grep -Eq '[[:space:]](peer|trust)[[:space:]]*$'; then
    log "[FAIL] Локальный метод всё ещё peer или trust"
    FAIL=$((FAIL + 1))
  elif grep -E '^[[:space:]]*local[[:space:]]' "${hba_files[@]}" | grep -Eq '[[:space:]]scram-sha-256[[:space:]]*$'; then
    log "[PASS] Локальный метод scram-sha-256"
    PASS=$((PASS + 1))
  else
    log "[FAIL] В local-строках нет scram-sha-256"
    FAIL=$((FAIL + 1))
  fi
fi

if sudo -u postgres env -u PGPASSWORD psql -w -c 'SELECT 1' >/dev/null 2>&1; then
  log "[FAIL] Вход под postgres без пароля всё ещё проходит"
  FAIL=$((FAIL + 1))
else
  log "[PASS] Вход под postgres без пароля закрыт"
  PASS=$((PASS + 1))
fi

if ss -tuln | grep -E '0\.0\.0\.0:5432|\[::\]:5432|\*:5432' >/dev/null 2>&1; then
  log "[FAIL] PostgreSQL слушает не только localhost"
  FAIL=$((FAIL + 1))
else
  log "[PASS] PostgreSQL не слушает все интерфейсы"
  PASS=$((PASS + 1))
fi

check "Файл старых LAB credentials отсутствует" "[ ! -f /opt/lab6/state/demo_default_credentials.txt ]"
check "Пароль роли не лежит в каталоге отчёта" "[ ! -f /opt/lab6/state/postgres_role_password.txt ]"
check "PermitEmptyPasswords no" "grep -Eq '^PermitEmptyPasswords[[:space:]]+no' /etc/ssh/sshd_config"

log ""
log "--- Журналы (наличие) ---"
check "auth.log или journal доступны" "[ -f /var/log/auth.log ] || journalctl -n 1 >/dev/null"
check "UFW log существует или journal ufw" "[ -f /var/log/ufw.log ] || journalctl -k 2>/dev/null | head -n 1 >/dev/null"

# Локальная безопасная генерация события для журнала (без внешнего сканирования):
# попытка соединения на закрытый порт с localhost - ожидается отказ.
log ""
log "--- Генерация учебного события блокировки (localhost → закрытый порт) ---"
python3 - <<'PY' >/dev/null 2>&1 || true
import socket
s = socket.socket()
s.settimeout(1)
try:
    s.connect(("127.0.0.1", 8080))
except Exception:
    pass
finally:
    s.close()
PY
log "[INFO] Локальная попытка к :8080 выполнена (ожидается отказ). Проверьте ufw/syslog при необходимости."

log ""
log "Итого: PASS=$PASS FAIL=$FAIL"
log "Отчёт: $OUT"

if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
