
#!/bin/bash

set -euo pipefail

# Dossier du projet
PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"

LOG_FILE="$PROJECT_DIR/backups/backup.log"
MAX_SIZE=1048576
DATE=$(date +"%Y-%m-%d_%H-%M-%S")

echo "Debut de la rotation des journaux..."

# Verifier que le journal existe
if [ ! -f "$LOG_FILE" ]; then
    echo "Aucun journal a faire tourner."
    exit 0
fi

# Verifier la taille du journal (1 Mo maximum)
FILE_SIZE=$(wc -c < "$LOG_FILE")

if [ "$FILE_SIZE" -lt "$MAX_SIZE" ]; then
    echo "Rotation inutile : journal inferieur a 1 Mo."
    exit 0
fi

# Archiver le journal actuel
mv "$LOG_FILE" "$PROJECT_DIR/backups/backup_${DATE}.log"

# Creer un nouveau journal vide
touch "$LOG_FILE"

echo "Rotation terminee avec succes."
