#!/usr/bin/env bash
# Демонстрация «уязвимого» учебного состояния (условия применимости УБИ).
# НЕ содержит сканирования сети, эксплойтов и подбора паролей.
# УБИ.030: роль postgres создаёт пакет PostgreSQL. Скрипт пользователя не создаёт,
# пароль не задаёт, listen_addresses и метод trust не включает.
set -euo pipefail

echo "[03] УБИ.030: состояние поставки PostgreSQL (роль пакета, без своей учётки)..."
if ! id postgres >/dev/null 2>&1; then
  echo "[03] ОШИБКА: пользователь postgres отсутствует. Сначала ./01_setup_base.sh" >&2
  exit 1
fi
shopt -s nullglob
hba_files=(/etc/postgresql/*/main/pg_hba.conf)
shopt -u nullglob
if [ "${#hba_files[@]}" -eq 0 ]; then
  echo "[03] ОШИБКА: pg_hba.conf не найден. Установите пакет postgresql (скрипт 01)." >&2
  exit 1
fi

systemctl enable --now postgresql
ready=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if sudo -u postgres pg_isready -q; then
    ready=1
    break
  fi
  sleep 1
done
if [ "$ready" -ne 1 ]; then
  echo "[03] ОШИБКА: PostgreSQL не принял локальные подключения." >&2
  exit 1
fi

# Фаза «до»: вернуть локальный метод поставки (peer) и снять пароль роли,
# если ранее уже применялся hardening. Сетевые строки host не трогаем.
for f in "${hba_files[@]}"; do
  cp -a "$f" "${f}.lab6.bak"
  sed -E -i '/^[[:space:]]*local[[:space:]]/ s/[[:space:]]+(peer|trust|md5|password|scram-sha-256)[[:space:]]*$/ peer/' "$f"
done
systemctl reload postgresql
sudo -u postgres env -u PGPASSWORD psql -v ON_ERROR_STOP=1 -w -c "ALTER ROLE postgres WITH LOGIN PASSWORD NULL;"

{
  echo "phase=before"
  echo "account_source=package postgresql (not created by this lab)"
  getent passwd postgres
  echo "--- local pg_hba ---"
  grep -E '^[[:space:]]*local[[:space:]]' "${hba_files[@]}"
  echo "--- role ---"
  sudo -u postgres env -u PGPASSWORD psql -v ON_ERROR_STOP=1 -w -At -c \
    "SELECT rolname || ' superuser=' || rolsuper::text || ' login=' || rolcanlogin::text || ' password_not_set=' || (rolpassword IS NULL)::text FROM pg_authid WHERE rolname = 'postgres';"
  echo "--- passwordless local session ---"
  sudo -u postgres env -u PGPASSWORD psql -v ON_ERROR_STOP=1 -w -c "SELECT current_user AS db_role, current_setting('listen_addresses') AS listen_addresses;"
} | tee /opt/lab6/state/postgres_auth_before.txt

rm -f /opt/lab6/state/demo_default_credentials.txt
rm -f /opt/lab6/state/user_before.txt /opt/lab6/state/passwd_status_before.txt

echo "[03] Учебный дополнительный HTTP-слушатель на 8080 (модель лишнего порта для УБИ.098)..."
# Простой слушатель через nginx server block - без открытия наружу после hardening
cat >/etc/nginx/sites-available/lab6-extra-port <<'NGX'
server {
    listen 8080 default_server;
    listen [::]:8080 default_server;
    root /opt/lab6/www;
    index index.html;
    location / { try_files $uri $uri/ =404; }
}
NGX
ln -sfn /etc/nginx/sites-available/lab6-extra-port /etc/nginx/sites-enabled/lab6-extra-port
nginx -t
systemctl reload nginx

# В фазе «до» временно разрешаем 8080, чтобы показать расширенную поверхность
ufw allow 8080/tcp || true

ss -tuln | tee /opt/lab6/state/listening_before.txt

date -Is >/opt/lab6/state/insecure_demo.at
echo "[03] Фаза «до» готова: локальный вход под ролью postgres без пароля зафиксирован."
echo "[03] Сеть для этой роли не открывалась. Снимите скриншоты, затем: ./04_apply_hardening.sh"
