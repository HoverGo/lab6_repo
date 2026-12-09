#!/usr/bin/env bash
# Включение журналирования на учебном стенде.
set -euo pipefail

echo "[02] Настройка UFW logging..."
ufw --force reset >/dev/null 2>&1 || true
ufw default deny incoming
ufw default allow outgoing
# На этапе логирования разрешаем SSH/HTTP, чтобы стенд оставался управляемым.
ufw allow OpenSSH || ufw allow 22/tcp
ufw allow 80/tcp
ufw logging medium
ufw --force enable

echo "[02] Правила auditd (опционально)..."
if command -v auditctl >/dev/null 2>&1; then
  auditctl -w /etc/passwd -p wa -k lab6_identity || true
  auditctl -w /etc/ssh/sshd_config -p wa -k lab6_sshd || true
fi

# Маркер для отчёта
date -Is >/opt/lab6/state/logging_enabled.at
echo "[02] Журналирование включено. Далее: ./03_demo_insecure_state.sh"
