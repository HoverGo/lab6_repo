#!/usr/bin/env bash
# Применение защитных мер против условий УБИ.098 и УБИ.030.
set -euo pipefail

LAB_USER="labdefault"

echo "[04] УБИ.030: отключение учебной учётки по умолчанию..."
if id "$LAB_USER" >/dev/null 2>&1; then
  passwd -l "$LAB_USER"
  usermod -s /usr/sbin/nologin "$LAB_USER" 2>/dev/null || usermod -s /bin/false "$LAB_USER"
fi
rm -f /opt/lab6/state/demo_default_credentials.txt

echo "[04] Базовая политика паролей (учебная)..."
# Минимальные безопасные параметры без ломки стенда
if [ -f /etc/login.defs ]; then
  sed -i 's/^PASS_MIN_LEN.*/PASS_MIN_LEN\t12/' /etc/login.defs || true
fi

echo "[04] SSH: запрет пустых паролей и root-login по паролю..."
SSHD_CFG=/etc/ssh/sshd_config
cp -a "$SSHD_CFG" "${SSHD_CFG}.lab6.bak"
# Идемпотентные правки
grep -q '^PermitRootLogin' "$SSHD_CFG" && sed -i 's/^PermitRootLogin.*/PermitRootLogin prohibit-password/' "$SSHD_CFG" \
  || echo 'PermitRootLogin prohibit-password' >>"$SSHD_CFG"
grep -q '^PermitEmptyPasswords' "$SSHD_CFG" && sed -i 's/^PermitEmptyPasswords.*/PermitEmptyPasswords no/' "$SSHD_CFG" \
  || echo 'PermitEmptyPasswords no' >>"$SSHD_CFG"
grep -q '^PasswordAuthentication' "$SSHD_CFG" && sed -i 's/^PasswordAuthentication.*/PasswordAuthentication yes/' "$SSHD_CFG" \
  || echo 'PasswordAuthentication yes' >>"$SSHD_CFG"
systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true

echo "[04] УБИ.098: закрытие лишнего порта 8080..."
rm -f /etc/nginx/sites-enabled/lab6-extra-port
nginx -t && systemctl reload nginx
ufw delete allow 8080/tcp >/dev/null 2>&1 || true
ufw status numbered | tee /opt/lab6/state/ufw_after.txt

ss -tuln | tee /opt/lab6/state/listening_after.txt
passwd -S "$LAB_USER" 2>/dev/null | tee /opt/lab6/state/passwd_status_after.txt || true

date -Is >/opt/lab6/state/hardening_applied.at
echo "[04] Hardening применён. Далее: ./05_verify_controls.sh"
