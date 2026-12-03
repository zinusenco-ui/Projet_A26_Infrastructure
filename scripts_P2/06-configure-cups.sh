#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

require_root
install_packages cups cups-client printer-driver-all
require_command cupsd
require_command lpadmin

if ! cupsd -t -c "${CONFIG_DIR}/cupsd.conf"; then
    echo "CUPS rejected the supplied configuration. The active configuration was not changed." >&2
    exit 1
fi
install_config "${CONFIG_DIR}/cupsd.conf" /etc/cups/cupsd.conf 0644

read -r -p "Existing local administrator account for CUPS: " admin_user
if [[ -z "${admin_user}" ]] || ! getent passwd "${admin_user}" >/dev/null; then
    echo "Enter an existing local account." >&2
    exit 1
fi
usermod -aG lpadmin "${admin_user}"

systemctl enable cups
systemctl restart cups

read -r -p "Configure a network printer now? [y/N] " add_printer
if [[ "${add_printer}" =~ ^[Yy]$ ]]; then
    read -r -p "Printer queue name (no spaces): " queue_name
    read -r -p "Printer IPP URI (for example ipp://192.168.20.50/ipp/print): " printer_uri
    read -r -p "Printer location: " printer_location
    read -r -p "Printer description: " printer_description
    if [[ ! "${queue_name}" =~ ^[A-Za-z0-9_.-]+$ || "${printer_uri}" != ipp://* ]]; then
        echo "Use a simple queue name and an ipp:// URI." >&2
        exit 1
    fi
    lpadmin -p "${queue_name}" -E -v "${printer_uri}" -m everywhere \
        -L "${printer_location}" -D "${printer_description}" \
        -o printer-is-shared=true
fi

lpstat -p -d
