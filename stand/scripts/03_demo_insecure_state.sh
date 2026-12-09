#!/usr/bin/env bash
# Демонстрация «уязвимого» учебного состояния (условия применимости УБИ).
# НЕ содержит сканирования сети, эксплойтов и подбора паролей.
# LAB-ONLY: учётные данные ниже - учебные, не использовать вне стенда.
set -euo pipefail

LAB_USER="labdefault"
# Учебный пароль только для фазы «до hardening». Не является реальным секретом организации.
LAB_PASS='LabDefault2026!'

echo "[03] Создание учебной учётки по умолчанию (модель УБИ.030)..."
if id "$LAB_USER" >/dev/null 2>&1; then
  echo "[03] Пользователь $LAB_USER уже существует - обновляем пароль фазы «до»."
else
  useradd -m -s /bin/bash "$LAB_USER"
fi
echo "${LAB_USER}:${LAB_PASS}" | chpasswd
passwd -u "$LAB_USER" >/dev/null 2>&1 || true

# Фиксируем факт для отчёта (пароль в отдельный LAB-ONLY файл с ограниченными правами)
umask 077
cat >/opt/lab6/state/demo_default_credentials.txt <<EOF
LAB-ONLY credentials for phase BEFORE hardening
user=${LAB_USER}
password=${LAB_PASS}
purpose=demonstrate UBI.030 applicability on isolated VM
do_not_use_outside_lab=true
EOF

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
getent passwd "$LAB_USER" | tee /opt/lab6/state/user_before.txt
passwd -S "$LAB_USER" | tee /opt/lab6/state/passwd_status_before.txt

date -Is >/opt/lab6/state/insecure_demo.at
echo "[03] Фаза «до» готова. Снимите скриншоты, затем: ./04_apply_hardening.sh"
