#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
for command_name in findmnt mountpoint quotacheck quotaon setquota repquota getent; do
    require_command "${command_name}"
done

if ! mountpoint -q /srv; then
    echo "/srv is not a mount point. Configure the intended filesystem in /etc/fstab first." >&2
    exit 1
fi
mount_options="$(findmnt -n -o OPTIONS --target /srv)"
if [[ ",${mount_options}," != *",usrquota,"* || ",${mount_options}," != *",grpquota,"* ]]; then
    echo "The /srv mount must have usrquota and grpquota enabled. Update /etc/fstab and remount it first." >&2
    exit 1
fi

install_packages quota quotatool
if [[ ! -e /srv/aquota.user || ! -e /srv/aquota.group ]]; then
    quotacheck -cugm /srv
else
    quotacheck -ugm /srv
fi
quotaon -v /srv

if ! getent passwd l.skywalker >/dev/null; then
    echo "LDAP user l.skywalker is not available through NSS/SSSD. Configure SSSD before applying the example quota." >&2
    exit 1
fi
if ! getent group grp_etudiants >/dev/null; then
    echo "LDAP group grp_etudiants is not available through NSS/SSSD. Configure SSSD before applying the example quota." >&2
    exit 1
fi

setquota -u l.skywalker 5242880 6291456 0 0 /srv
setquota -g grp_etudiants 52428800 62914560 0 0 /srv
repquota -as
