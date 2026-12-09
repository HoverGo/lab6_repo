#!/usr/bin/env bash
# Учебный стенд лаб.6: базовая установка на Astra Linux SE 1.8.3 («Усиленный»).
# Только настройка. Без сканирования, эксплуатации и подбора учётных данных.
# Целевая ОС: Astra Linux Special Edition РУСБ.10015-01, оч. обн. 1.8
# (дистрибутив 1.8.3, уровень «Усиленный»), серт. ФСТЭК №2557.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

mkdir -p /opt/lab6/state
echo "[01] Проверка гостевой ОС (ожидается Astra Linux SE)..."
if [ -f /etc/os-release ]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  echo "[01] NAME=${NAME:-?} VERSION=${VERSION:-?} ID=${ID:-?}"
  {
    echo "expected=Astra Linux Special Edition РУСБ.10015-01, оч. обн. 1.8 (1.8.3, Усиленный), серт. ФСТЭК №2557"
    cat /etc/os-release
  } > /opt/lab6/state/os_release.txt
  case "${ID:-}|${NAME:-}|${PRETTY_NAME:-}" in
    *astra*|*Astra*|*ASTRA*)
      echo "[01] Обнаружена Astra Linux - продолжаем."
      ;;
    *)
      echo "[01] ПРЕДУПРЕЖДЕНИЕ: ОС не распознана как Astra Linux. Стенд рассчитан на Astra SE 1.8.3."
      echo "[01] Продолжение возможно (Debian-совместимый apt), но для отчёта нужна Astra SE."
      ;;
  esac
else
  echo "[01] ПРЕДУПРЕЖДЕНИЕ: /etc/os-release не найден."
fi

echo "[01] Обновление индексов пакетов Astra..."
apt-get update -y

echo "[01] Установка компонентов стенда из репозитория Astra..."
# Пакеты типичны для Debian-ветки Astra SE 1.8.x; при отсутствии ufw установите
# штатный хост-фильтр дистрибутива и скорректируйте скрипты 02/04/05.
apt-get install -y \
  openssh-server \
  nginx \
  postgresql \
  ufw \
  rsyslog \
  auditd \
  net-tools \
  iproute2 \
  curl \
  ca-certificates \
  python3

echo "[01] Включение служб..."
systemctl enable --now ssh || systemctl enable --now sshd
systemctl enable --now nginx
# PostgreSQL из репозитория сам создаёт ОС-пользователя и роль postgres.
# Пароль роли не задаём и pg_hba.conf не меняем: локальный метод peer - состояние поставки.
systemctl enable --now postgresql
systemctl enable --now rsyslog || true
systemctl enable --now auditd || true

mkdir -p /opt/lab6/{state,www}
cat >/opt/lab6/www/index.html <<'HTML'
<!DOCTYPE html>
<html lang="ru">
<head><meta charset="utf-8"><title>LAB6 Дошкольный контур (Astra SE)</title></head>
<body>
  <h1>Учебный стенд ИСПДн «Дошкольный контур»</h1>
  <p>ОС: Astra Linux Special Edition РУСБ.10015-01, 1.8.3 «Усиленный», серт. ФСТЭК №2557.</p>
  <p>Изолированная ВМ. Реальные ПДн отсутствуют. LAB-ONLY.</p>
</body>
</html>
HTML

if [ -d /var/www/html ]; then
  cp /opt/lab6/www/index.html /var/www/html/index.html
fi

date -Is >/opt/lab6/state/setup_base.at
echo "[01] База установлена на Astra SE. Далее: ./02_enable_logging.sh"
