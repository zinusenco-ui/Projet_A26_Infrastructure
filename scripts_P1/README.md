# Scripts du pilier 1

Les scripts Bash s'executent sur Debian 12 ou Ubuntu Server avec les droits root. Ils doivent etre copies avec le dossier `configurations/` (le chemin relatif est utilise pour retrouver les fichiers). La passerelle peut utiliser Netplan ou ifupdown; le script de reseau selectionne la configuration correspondante.

## Preparation

Avant le premier lancement, adaptez les interfaces `eth0` a `eth3` a la topologie reelle dans les configurations Netplan et ifupdown. Dans `configurations/sshd-hardening.conf`, remplacez `admin_user` par un compte existant qui dispose deja d'une cle SSH autorisee. Dans `configurations/isc-dhcp-server`, indiquez l'interface LAN du serveur DHCP, puis remplacez les deux adresses MAC d'exemple dans `configurations/dhcpd.conf`.

## Ordre et machines

1. `00-prepare-admin-key.sh` — poste administrateur Linux; genere ou reutilise la cle Ed25519 puis la copie vers le bastion.
2. `01-configure-router-network.sh` — passerelle / pare-feu, depuis une console locale ou hors bande.
3. `02-configure-firewall.sh` — passerelle / pare-feu; remplace le ruleset nftables actif.
4. `03-configure-ssh-bastion.sh` — bastion SSH; change le port en 2222 et desactive l'authentification par mot de passe.
5. `04-configure-fail2ban.sh` — bastion SSH.
6. `05-configure-bind9.sh` — serveur DNS `192.168.20.2`.
7. `06-configure-dhcp.sh` — serveur DHCP du LAN; installe et remplace sa configuration DHCP.

Les etapes 1 a 4 sont des actions distinctes sur des roles de machines differents; n'executez chaque script que sur l'hote correspondant. Les scripts sauvegardent tout fichier de configuration cible deja present avec un suffixe `.bak.<horodatage>`. Examinez les regles et les valeurs d'exemple avant de les appliquer a un environnement en production.
