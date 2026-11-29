
#!/bin/sh

set -eu

LOG_FILE="/backups/backup.log"
BACKUP_DIR="/backups"
MAX_SIZE=1048576
DATE=$(date +"%Y-%m-%d_%H-%M-%S")

echo "Verification de la taille du journal..."

if [ ! -f "$LOG_FILE" ]; then
    touch "$LOG_FILE"
    exit 0
fi

FILE_SIZE=$(wc -c < "$LOG_FILE")

if [ "$FILE_SIZE" -lt "$MAX_SIZE" ]; then
    echo "Rotation inutile : journal inferieur a 1 Mo."
    exit 0
fi

# Archiver le journal actuel
mv "$LOG_FILE" "$BACKUP_DIR/backup_${DATE}.log"
touch "$LOG_FILE"

echo "Journal archive : backup_${DATE}.log"

# Conserver uniquement les 5 archives les plus recentes
ARCHIVES=$(ls -1t "$BACKUP_DIR"/backup_*.log 2>/dev/null || true)
COUNT=0

for FILE in $ARCHIVES; do
    COUNT=$((COUNT + 1))

    if [ "$COUNT" -gt 5 ]; then
        rm -f "$FILE"
        echo "Ancienne archive supprimee : $FILE"
    fi
done

echo "Rotation terminee avec succes."
