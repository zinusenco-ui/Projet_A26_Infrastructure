#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
require_command ldapadd
require_command ldappasswd
ldif="${CONFIG_DIR}/structure_dit.ldif"

echo "This adds the organizational units, POSIX groups and sample user entries."
echo "It will fail if entries already exist; do not rerun without checking the directory."
read -r -p "Continue? [y/N] " answer
if [[ ! "${answer}" =~ ^[Yy]$ ]]; then
    echo "Cancelled."
    exit 1
fi

ldapadd -x -H ldaps://ldap.edutech.local -D "cn=admin,dc=edutech,dc=local" -W -f "${ldif}"

for user_dn in \
    "uid=j.dupont,ou=Technique,ou=Utilisateurs,dc=edutech,dc=local" \
    "uid=m.curie,ou=Enseignants,ou=Utilisateurs,dc=edutech,dc=local" \
    "uid=l.skywalker,ou=Etudiants,ou=Utilisateurs,dc=edutech,dc=local"
do
    echo "Set an initial password for ${user_dn}"
    ldappasswd -x -H ldaps://ldap.edutech.local \
        -D "cn=admin,dc=edutech,dc=local" -W -S "${user_dn}"
done

echo "LDAP directory entries and user passwords configured."
