#!/bin/bash

# Restauration d'une sauvegarde PostgreSQL chiffree (portail_*.sql.enc)
#
# Usage :
#   ./backups/scripts/restore-database.sh                  -> liste les sauvegardes
#   ./backups/scripts/restore-database.sh <fichier.sql.enc> [--yes] [--no-safety-backup]
#
# Etapes :
#   1. Dechiffrement dans un fichier temporaire (supprime a la fin)
#   2. Sauvegarde de securite de l'etat actuel (via le conteneur backup)
#   3. Remplacement du schema public, dans UNE transaction :
#      en cas d'erreur, la base reste dans son etat d'origine.

set -euo pipefail

# Empecher Git Bash (Windows) de convertir les chemins passes a docker
export MSYS_NO_PATHCONV=1

PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
BACKUP_DIR="$PROJECT_DIR/backups"
PASSPHRASE_FILE="$BACKUP_DIR/secrets/backup_passphrase.txt"
COMPOSE=(docker compose -f "$PROJECT_DIR/docker-compose.yml")

DB_NAME="portail"
DB_USER="portail_user"

ASSUME_YES=0
SAFETY_BACKUP=1
ENCRYPTED_FILE=""

for ARG in "$@"; do
    case "$ARG" in
        --yes|-y) ASSUME_YES=1 ;;
        --no-safety-backup) SAFETY_BACKUP=0 ;;
        -*) echo "Option inconnue : $ARG" >&2; exit 1 ;;
        *) ENCRYPTED_FILE="$ARG" ;;
    esac
done

# Sans argument : lister les sauvegardes disponibles
if [ -z "$ENCRYPTED_FILE" ]; then
    echo "Sauvegardes disponibles (plus recente en premier) :"
    ls -1t "$BACKUP_DIR"/portail_*.sql.enc 2>/dev/null || echo "  (aucune)"
    echo
    echo "Usage : $0 <fichier.sql.enc> [--yes] [--no-safety-backup]"
    exit 0
fi

if [ ! -s "$ENCRYPTED_FILE" ]; then
    echo "ERREUR : fichier introuvable ou vide : $ENCRYPTED_FILE" >&2
    exit 1
fi

if [ ! -s "$PASSPHRASE_FILE" ]; then
    echo "ERREUR : fichier secret absent ou vide : $PASSPHRASE_FILE" >&2
    exit 1
fi

# Verifier que la base est demarree
if ! "${COMPOSE[@]}" exec -T database pg_isready -U "$DB_USER" -d "$DB_NAME" >/dev/null 2>&1; then
    echo "ERREUR : le conteneur database n'est pas pret (docker compose up -d database)." >&2
    exit 1
fi

TMP_SQL="$(mktemp "$BACKUP_DIR/.restore_XXXXXX.sql")"
trap 'rm -f "$TMP_SQL"' EXIT

# 1. Dechiffrement
# Le secret est lu sans \r ni \n (fichier edite sous Windows ou non).
# Les sauvegardes creees quand le fichier secret avait des fins de ligne
# Windows ont ete chiffrees avec un \r final : on retente avec celui-ci.
decrypt() {
    openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -pass stdin \
        -in "$ENCRYPTED_FILE" -out "$TMP_SQL" 2>/dev/null
}

echo "Dechiffrement de $(basename "$ENCRYPTED_FILE")..."
if tr -d '\r\n' < "$PASSPHRASE_FILE" | decrypt; then
    :
elif { tr -d '\r\n' < "$PASSPHRASE_FILE"; printf '\r'; } | decrypt; then
    echo "Note : sauvegarde chiffree avec un secret au format Windows (\\r final)."
else
    echo "ERREUR : dechiffrement impossible (mauvais secret ou fichier corrompu)." >&2
    exit 1
fi

if ! grep -q "PostgreSQL database dump complete" "$TMP_SQL"; then
    echo "ERREUR : le fichier dechiffre n'est pas un dump PostgreSQL complet." >&2
    exit 1
fi

echo "Dump valide : $(grep -c '^CREATE TABLE' "$TMP_SQL") table(s)."

# Confirmation
if [ "$ASSUME_YES" -ne 1 ]; then
    echo
    echo "ATTENTION : toutes les donnees actuelles de la base '$DB_NAME' seront remplacees."
    read -r -p "Tapez 'oui' pour continuer : " ANSWER
    if [ "$ANSWER" != "oui" ]; then
        echo "Restauration annulee."
        exit 0
    fi
fi

# 2. Sauvegarde de securite de l'etat actuel
if [ "$SAFETY_BACKUP" -eq 1 ]; then
    echo "Sauvegarde de securite de l'etat actuel..."
    if ! "${COMPOSE[@]}" exec -T backup /usr/local/bin/backup-cron.sh; then
        echo "ERREUR : sauvegarde de securite impossible (conteneur backup arrete ?)." >&2
        echo "Relancez avec --no-safety-backup pour ignorer cette etape." >&2
        exit 1
    fi
fi

# 3. Restauration en une seule transaction
echo "Restauration en cours..."
{
    echo "DROP SCHEMA IF EXISTS public CASCADE;"
    echo "CREATE SCHEMA public AUTHORIZATION pg_database_owner;"
    echo "GRANT USAGE ON SCHEMA public TO PUBLIC;"
    cat "$TMP_SQL"
} | "${COMPOSE[@]}" exec -T database \
    psql -q -v ON_ERROR_STOP=1 --single-transaction -U "$DB_USER" -d "$DB_NAME" >/dev/null

# Verification
COUNT="$("${COMPOSE[@]}" exec -T database \
    psql -tA -U "$DB_USER" -d "$DB_NAME" -c "SELECT count(*) FROM courses;")"

echo "Restauration terminee : $COUNT cours dans la table courses."
