#!/usr/bin/env bash
# Защитная самопроверка контролей на Astra Linux SE 1.8.3.
# Без сетевого сканирования и без подбора паролей.
set -euo pipefail

OUT=/opt/lab6/state/verify_$(date +%Y%m%d_%H%M%S).txt
LAB_USER="labdefault"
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
log "--- УБИ.030: учётка по умолчанию ---"
if id "$LAB_USER" >/dev/null 2>&1; then
  STATUS=$(passwd -S "$LAB_USER" 2>/dev/null || true)
  log "passwd -S: $STATUS"
  # L = locked
  if echo "$STATUS" | awk '{print $2}' | grep -q 'L'; then
    log "[PASS] Учётка $LAB_USER заблокирована"
    PASS=$((PASS + 1))
  else
    log "[FAIL] Учётка $LAB_USER не заблокирована"
    FAIL=$((FAIL + 1))
  fi
  SHELL_NOW=$(getent passwd "$LAB_USER" | cut -d: -f7)
  if [ "$SHELL_NOW" = "/usr/sbin/nologin" ] || [ "$SHELL_NOW" = "/bin/false" ]; then
    log "[PASS] Shell $LAB_USER = $SHELL_NOW"
    PASS=$((PASS + 1))
  else
    log "[FAIL] Shell $LAB_USER всё ещё интерактивный: $SHELL_NOW"
    FAIL=$((FAIL + 1))
  fi
else
  log "[PASS] Учётка $LAB_USER отсутствует"
  PASS=$((PASS + 1))
fi

check "Файл LAB credentials удалён" "[ ! -f /opt/lab6/state/demo_default_credentials.txt ]"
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
