#!/usr/bin/env bash
# Instaluje codzienną kopię zapasową (systemd timer, 02:15) dla serwera własnego RENGER.
# Godzinę można zmienić: systemctl edit renger-backup.timer
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; DEST="${RENGER_DIR:-/opt/renger-server}"
install -m 755 "$HERE/kopia_zapasowa.sh" /usr/local/sbin/renger-kopia-zapasowa
install -d -m 700 /etc/renger
[ -f /etc/renger/haslo_kopii ] || { openssl rand -base64 32 > /etc/renger/haslo_kopii; chmod 600 /etc/renger/haslo_kopii;
  echo "UWAGA: hasło szyfrowania konfiguracji w kopiach: /etc/renger/haslo_kopii – zapisz je w sejfie haseł (bez niego nie odszyfrujesz .env z kopii)."; }
cat > /etc/systemd/system/renger-backup.service <<UNIT
[Unit]
Description=RENGER – kopia zapasowa bazy i plików
After=docker.service
[Service]
Type=oneshot
Environment=RENGER_DIR=$DEST RENGER_BACKUP_DIR=/var/backups/renger RENGER_BACKUP_KEEP=14 RENGER_BACKUP_PASSPHRASE_FILE=/etc/renger/haslo_kopii
ExecStart=/usr/local/sbin/renger-kopia-zapasowa
UNIT
cat > /etc/systemd/system/renger-backup.timer <<UNIT
[Unit]
Description=RENGER – codzienna kopia zapasowa
[Timer]
OnCalendar=*-*-* 02:15:00
Persistent=true
RandomizedDelaySec=300
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload && systemctl enable --now renger-backup.timer
systemctl list-timers renger-backup.timer --no-pager
echo "Kopie: /var/backups/renger (14 ostatnich). Skopiuj je także POZA serwer (NAS / taśma / drugi budynek)."
