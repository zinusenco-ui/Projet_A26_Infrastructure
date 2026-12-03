#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
require_command getent

for group in grp_technique grp_enseignants grp_etudiants; do
    if ! getent group "${group}" >/dev/null; then
        echo "LDAP group ${group} is not available through NSS/SSSD. Configure SSSD first." >&2
        exit 1
    fi
done

if ! mountpoint -q /srv; then
    echo "/srv is not a mount point. Configure the intended filesystem in /etc/fstab before enabling quotas." >&2
    exit 1
fi
mount_options="$(findmnt -n -o OPTIONS --target /srv)"
if [[ ",${mount_options}," != *",usrquota,"* || ",${mount_options}," != *",grpquota,"* ]]; then
    echo "The /srv mount must have usrquota and grpquota enabled. Update /etc/fstab and remount it first." >&2
    exit 1
fi

install_packages samba samba-common-bin quota quotatool
require_command testparm
testparm -s "${CONFIG_DIR}/smb.conf"

install -d -m 2770 /srv/partages/Technique /srv/partages/Enseignants /srv/partages/Etudiants
install -d -m 1777 /srv/partages/Commun
chown root:grp_technique /srv/partages/Technique
chown root:grp_enseignants /srv/partages/Enseignants
chown root:grp_etudiants /srv/partages/Etudiants
chown root:users /srv/partages/Commun

install -d -m 0755 /var/spool/samba
chmod 1777 /var/spool/samba
install_config "${CONFIG_DIR}/smb.conf" /etc/samba/smb.conf 0644
systemctl enable smbd
systemctl restart smbd
echo "Samba shares configured. Add each LDAP account to Samba separately with: smbpasswd -a USER"
