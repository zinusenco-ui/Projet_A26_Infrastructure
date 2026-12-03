# Scripts du pilier 2

Les scripts sont concus pour Debian 12 / Ubuntu Server. Ils utilisent les fichiers de `pilier2-configurations/` dans le dossier parent. Lancez chaque script sur le serveur correspondant, pas sur tous les hotes.

## Preparation

- DNS doit resoudre `ldap.edutech.local` vers `192.168.20.3` et `files.edutech.local` vers `192.168.20.10`.
- Configurez la passerelle du pilier 1 pour permettre les flux requis entre clients, serveur LDAP (LDAPS 636) et serveur de fichiers (SMB 445, CUPS 631).
- Les certificats LDAP generes ici sont auto-signes. Le certificat public doit etre copie vers les clients; la cle privee reste sur le serveur LDAP.
- Configurez la partition de donnees `/srv` dans `/etc/fstab` avec `usrquota,grpquota` avant les scripts Samba/quotas. Utilisez `pilier2-configurations/fstab-quota.example` comme exemple seulement, sans copier son UUID fictif.

## Ordre d'execution

1. `01-configure-openldap.sh` — serveur LDAP `192.168.20.3`; configure slapd interactivement puis TLS.
2. `02-create-ldap-directory.sh` — serveur LDAP; ajoute les OU, groupes et comptes exemples, puis demande un mot de passe pour chaque compte. Ne pas relancer si les entrees existent deja.
3. `03-configure-sssd-client.sh` — chaque client Linux et serveur de fichiers; demande un compte SSH autorise a lire le certificat public LDAP.
4. `05-configure-quotas.sh` — serveur de fichiers; active les quotas et applique les quotas d'exemple a `l.skywalker` et `grp_etudiants`.
5. `04-configure-samba-shares.sh` — serveur de fichiers `192.168.20.10`; requiert groupes LDAP visibles via NSS et options de quota deja activees sur `/srv`.
6. `07-register-samba-users.sh` — serveur de fichiers; cree interactivement les mots de passe Samba des comptes exemples, distincts des mots de passe LDAP.
7. `06-configure-cups.sh` — serveur de fichiers/impression; demande le compte administrateur CUPS et offre de configurer une imprimante IPP.

Les scripts sauvegardent les fichiers de configuration remplaces avec un suffixe `.bak.<horodatage>`, quand applicable. Les scripts LDAP et Samba ajoutent des entrees/identifiants: inspectez les etapes avant de les executer en production.
