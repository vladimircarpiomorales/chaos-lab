#!/usr/bin/env bash
# Solución e2e de red-fail2ban-ciego (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_SRV" bash -s <<'SOL'
cat > /etc/fail2ban/jail.local <<'EOF'
[DEFAULT]
banaction = nftables-multiport

[sshd]
enabled  = true
backend  = polling
port     = ssh
logpath  = /var/log/auth.log
maxretry = 3
findtime = 10m
bantime  = 10m
ignoreip = 127.0.0.1/8
EOF
fail2ban-client stop >/dev/null 2>&1 || true
fail2ban-client start
SOL
