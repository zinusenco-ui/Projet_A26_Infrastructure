#!/bin/bash

set -euo pipefail

# Configuration
VOLUME_NAME="projet_a26_infrastructure_database-data"
DATE=$(date +"%Y-%m-%d_%H-%M-%S")

BACKUP_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BACKUP_FILE="$BACKUP_DIR/volume_${DATE}.tar"
ENCRYPTED_FILE="${BACKUP_FILE}.enc"

PASSPHRASE_FILE="$BACKUP_DIR/secrets/backup_passphrase.txt"

echo "Debut de la sauvegarde du volume Docker..."

# Verifier la presence du secret
if [ ! -s "$PASSPHRASE_FILE" ]; then
    echo "ERREUR : fichier secret absent ou vide."
    exit 1
fi

# Verifier que le volume existe
if ! docker volume inspect "$VOLUME_NAME" >/dev/null 2>&1; then
    echo "ERREUR : volume Docker introuvable."
    exit 1
fi

# Verifier que PostgreSQL est arrete
if [ "$(docker inspect -f '{{.State.Running}}' projet-database)" = "true" ]; then
    echo "ERREUR : arretez PostgreSQL avant de sauvegarder son volume."
    exit 1
fi

# Sauvegarder le contenu du volume
# Sous Git Bash (Windows), docker attend un chemin du type C:/...
if command -v cygpath >/dev/null 2>&1; then
    BACKUP_DIR_DOCKER="$(cygpath -m "$BACKUP_DIR")"
else
    BACKUP_DIR_DOCKER="$BACKUP_DIR"
fi

MSYS_NO_PATHCONV=1 docker run --rm \
    -v "$VOLUME_NAME:/source:ro" \
    -v "$BACKUP_DIR_DOCKER:/backup" \
    alpine:3.21 \
    tar -cf "/backup/$(basename "$BACKUP_FILE")" -C /source .

# Chiffrer l'archive
tr -d '\r\n' < "$PASSPHRASE_FILE" | openssl enc -aes-256-cbc -salt -pbkdf2 -iter 600000 \
    -pass stdin \
    -in "$BACKUP_FILE" \
    -out "$ENCRYPTED_FILE"

# Verifier le fichier chiffre
if [ ! -s "$ENCRYPTED_FILE" ]; then
    echo "ERREUR : chiffrement invalide."
    rm -f "$ENCRYPTED_FILE"
    exit 1
fi

# Supprimer l'archive non chiffree
rm -f "$BACKUP_FILE"

echo "Sauvegarde chiffree avec succes : $ENCRYPTED_FILE"
