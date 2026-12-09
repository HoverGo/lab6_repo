#!/usr/bin/env bash
# Применение защитных мер против условий УБИ.098 и УБИ.030.
set -euo pipefail

echo "[04] УБИ.030: закрыть локальный вход postgres в состоянии поставки (peer, без пароля)..."
shopt -s nullglob
hba_files=(/etc/postgresql/*/main/pg_hba.conf)
shopt -u nullglob
if [ "${#hba_files[@]}" -eq 0 ]; then
  echo "[04] ОШИБКА: pg_hba.conf не найден." >&2
  exit 1
fi

# Пароль роли задаётся здесь и хранится только на ВМ. В отчёт и в git его не кладём.
ROLE_PASS=$(python3 -c 'import secrets; print(secrets.token_urlsafe(18))')
password_set=0
if sudo -u postgres env -u PGPASSWORD psql -w -c 'SELECT 1' >/dev/null 2>&1; then
  sudo -u postgres env -u PGPASSWORD psql -v ON_ERROR_STOP=1 -w -c "ALTER ROLE postgres WITH LOGIN PASSWORD '${ROLE_PASS}';"
  password_set=1
elif [ -f /root/lab6_postgres_role_password.txt ]; then
  OLD_PASS=$(tr -d '\n' </root/lab6_postgres_role_password.txt)
  sudo -u postgres env PGPASSWORD="$OLD_PASS" psql -v ON_ERROR_STOP=1 -w -c "ALTER ROLE postgres WITH LOGIN PASSWORD '${ROLE_PASS}';"
  unset OLD_PASS
  password_set=1
else
  echo "[04] Локальный вход без пароля уже закрыт, прежний пароль роли на ВМ не найден. Метод local всё равно переводится на scram-sha-256."
fi
if [ "$password_set" -eq 1 ]; then
  install -d -m 700 /root
  install -m 600 /dev/null /root/lab6_postgres_role_password.txt
  printf '%s\n' "$ROLE_PASS" >/root/lab6_postgres_role_password.txt
fi
unset ROLE_PASS

for f in "${hba_files[@]}"; do
  cp -a "$f" "${f}.lab6.bak"
  sed -E -i '/^[[:space:]]*local[[:space:]]/ s/[[:space:]]+(peer|trust|md5|password|scram-sha-256)[[:space:]]*$/ scram-sha-256/' "$f"
done
systemctl reload postgresql
rm -f /opt/lab6/state/demo_default_credentials.txt

{
  echo "phase=after"
  echo "--- local pg_hba ---"
  grep -E '^[[:space:]]*local[[:space:]]' "${hba_files[@]}"
  echo "--- passwordless local session (ожидается отказ) ---"
  if sudo -u postgres env -u PGPASSWORD psql -w -c 'SELECT 1'; then
    echo "UNEXPECTED: passwordless login still succeeded"
  else
    echo "passwordless_login=closed"
  fi
} | tee /opt/lab6/state/postgres_auth_after.txt

if sudo -u postgres env -u PGPASSWORD psql -w -c 'SELECT 1' >/dev/null 2>&1; then
  echo "[04] ОШИБКА: вход под postgres без пароля всё ещё проходит." >&2
  exit 1
fi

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

date -Is >/opt/lab6/state/hardening_applied.at
echo "[04] Hardening применён. Далее: ./05_verify_controls.sh"
