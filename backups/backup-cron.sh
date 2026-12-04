#!/bin/sh

set -eu

# Date de la sauvegarde
DATE=$(date +"%Y-%m-%d_%H-%M-%S")

BACKUP_FILE="/backups/portail_${DATE}.sql"
ENCRYPTED_FILE="${BACKUP_FILE}.enc"
PASSPHRASE_FILE="/run/secrets/backup_passphrase"

# Duree de conservation des sauvegardes (jours)
RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"

echo "Debut de la sauvegarde automatique..."

# Vérifier la présence du secret
if [ ! -s "$PASSPHRASE_FILE" ]; then
    echo "ERREUR : fichier secret absent ou vide."
    exit 1
fi

# Supprimer le fichier temporaire en cas d'erreur
trap 'rm -f "$BACKUP_FILE"' EXIT

# Exporter PostgreSQL
pg_dump -U "$PGUSER" -d "$PGDATABASE" > "$BACKUP_FILE"

# Vérifier la sauvegarde
if [ ! -s "$BACKUP_FILE" ]; then
    echo "ERREUR : sauvegarde vide."
    exit 1
fi

# Chiffrer la sauvegarde
# Le secret est lu sans \r ni \n : meme mot de passe que le fichier
# ait ete edite sous Windows (CRLF) ou sous Linux (LF).
tr -d '\r\n' < "$PASSPHRASE_FILE" | openssl enc -aes-256-cbc -salt -pbkdf2 -iter 600000 \
    -pass stdin \
    -in "$BACKUP_FILE" \
    -out "$ENCRYPTED_FILE"

# Vérifier le fichier chiffré
if [ ! -s "$ENCRYPTED_FILE" ]; then
    echo "ERREUR : chiffrement invalide."
    rm -f "$ENCRYPTED_FILE"
    exit 1
fi

# Supprimer le fichier SQL non chiffré
rm -f "$BACKUP_FILE"
trap - EXIT

echo "Sauvegarde chiffree avec succes : $ENCRYPTED_FILE"

# Supprimer les sauvegardes de plus de RETENTION_DAYS jours
# (seulement apres une sauvegarde reussie)
find /backups -maxdepth 1 -type f -name 'portail_*.sql.enc' -mtime +"$RETENTION_DAYS" | while read -r OLD; do
    rm -f "$OLD"
    echo "Ancienne sauvegarde supprimee : $OLD"
done
