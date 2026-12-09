#!/usr/bin/env bash
# Сбор артефактов отчётности со стенда.
set -euo pipefail

STAMP=$(date +%Y%m%d_%H%M%S)
DEST=/opt/lab6/artifacts
mkdir -p "$DEST/bundle_$STAMP"

collect() {
  local src="$1"
  local name="$2"
  if [ -e "$src" ]; then
    cp -a "$src" "$DEST/bundle_$STAMP/$name"
  else
    echo "(missing) $src" >"$DEST/bundle_$STAMP/${name}.MISSING.txt"
  fi
}

{
  echo "Lab6 report bundle $STAMP"
  echo "expected_os=Astra Linux Special Edition РУСБ.10015-01, оч. обн. 1.8 (1.8.3, Усиленный), серт. ФСТЭК №2557"
  echo "hostname: $(hostname)"
  echo "date: $(date -Is)"
  echo "kernel: $(uname -a)"
  echo "os-release:"
  cat /etc/os-release 2>/dev/null || true
} >"$DEST/bundle_$STAMP/meta.txt"
collect /opt/lab6/state/os_release.txt os_release_lab6.txt

ss -tuln >"$DEST/bundle_$STAMP/ss_tuln.txt" || true
ufw status verbose >"$DEST/bundle_$STAMP/ufw_status.txt" 2>&1 || true
systemctl is-active ssh sshd nginx postgresql ufw rsyslog 2>/dev/null >"$DEST/bundle_$STAMP/services.txt" || true
mkdir -p "$DEST/bundle_$STAMP/pg_hba"
cp -a /etc/postgresql/*/main/pg_hba.conf "$DEST/bundle_$STAMP/pg_hba/" 2>/dev/null || true
# Пароль роли лежит только в /root и в архив отчёта не входит.

collect /opt/lab6/state state_dir
collect /etc/ssh/sshd_config sshd_config
collect /etc/nginx/sites-enabled nginx_sites_enabled
collect /var/log/auth.log auth.log
collect /var/log/ufw.log ufw.log

# Последние записи журналов (без персональных данных)
journalctl -u ssh -u sshd --since "24 hours ago" -n 200 --no-pager \
  >"$DEST/bundle_$STAMP/journal_ssh.txt" 2>/dev/null || true

tar -C "$DEST" -czf "$DEST/report_${STAMP}.tar.gz" "bundle_$STAMP"
echo "[06] Архив: $DEST/report_${STAMP}.tar.gz"
echo "[06] Скопируйте архив и скриншоты в каталог lab6_ubi/artifacts на хосте."
