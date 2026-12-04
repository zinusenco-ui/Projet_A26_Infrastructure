#!/bin/bash

# Dossier du projet
PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
BACKUP_DIR="$PROJECT_DIR/backups"

# Nom de la sauvegarde avec date et heure
DATE=$(date +"%Y-%m-%d_%H-%M-%S")
BACKUP_FILE="$BACKUP_DIR/portail_$DATE.sql"
ENCRYPTED_FILE="$BACKUP_FILE.enc"

echo "Debut de la sauvegarde PostgreSQL..."

# Exporter la base de donnees
if ! docker compose -f "$PROJECT_DIR/docker-compose.yml" exec -T database \
    pg_dump -U portail_user -d portail > "$BACKUP_FILE"; then
    echo "ERREUR : la sauvegarde a echoue."
    rm -f "$BACKUP_FILE"
    exit 1
fi

# Verifier que le fichier n'est pas vide
if [ ! -s "$BACKUP_FILE" ]; then
    echo "ERREUR : le fichier de sauvegarde est vide."
    rm -f "$BACKUP_FILE"
    exit 1
fi


# Verifier la presence du fichier secret
PASSPHRASE_FILE="$PROJECT_DIR/backups/secrets/backup_passphrase.txt"

if [ ! -s "$PASSPHRASE_FILE" ]; then
    echo "ERREUR : fichier secret absent ou vide."
    rm -f "$BACKUP_FILE"
    exit 1
fi

# Chiffrer la sauvegarde sans saisie manuelle
echo "Chiffrement AES-256 en cours..."

# Secret lu sans \r ni \n (fonctionne sous Windows et Linux)
if tr -d '\r\n' < "$PASSPHRASE_FILE" | openssl enc -aes-256-cbc -salt -pbkdf2 -iter 600000 \
    -pass stdin \
    -in "$BACKUP_FILE" -out "$ENCRYPTED_FILE"; then

    echo "Chiffrement reussi."
    rm -f "$BACKUP_FILE"
else
    echo "ERREUR : le chiffrement a echoue."
    rm -f "$ENCRYPTED_FILE"
    rm -f "$BACKUP_FILE"
    exit 1
fi

# Verifier le fichier chiffre
if [ -s "$ENCRYPTED_FILE" ]; then
    echo "Sauvegarde chiffree : $ENCRYPTED_FILE"
else
    echo "ERREUR : fichier chiffre invalide."
    exit 1
fi

echo "Sauvegarde terminee avec succes."
