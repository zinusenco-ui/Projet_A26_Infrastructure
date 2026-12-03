# Pilier 2 : Gestion Centralisée des Identités et Stockage Réseau

Ce document présente les commandes et fichiers de configuration pour déployer un annuaire **OpenLDAP** sécurisé (LDAPS/StartTLS) avec intégration client via **SSSD/PAM**, un serveur de fichiers **Samba** adossé à LDAP avec quotas disques, ainsi qu'un serveur d'impression **CUPS** intégré.

## Plan d'adressage IP de référence (Rappel Pilier 1)

* **Domaine** : `edutech.local` (`dc=edutech,dc=local`)
* **Sous-réseau LAN Interne** : `192.168.20.0/24`
* **Sous-réseau Gestion (Admin)** : `192.168.99.0/24`
* **Serveur DNS / DHCP** : `192.168.20.2` (`ns1.edutech.local`)
* **Serveur Annuaire (OpenLDAP)** : `192.168.20.3` (`ldap.edutech.local`)
* **Serveur Fichiers & Impression (Samba + CUPS)** : `192.168.20.10` (`files.edutech.local`)
* **Poste Client Linux (Ubuntu/Debian)** : `192.168.20.100` (via DHCP)

*(Note : Pensez à ajouter les enregistrements `ldap` -> `192.168.20.3` et `files` -> `192.168.20.10` dans votre zone DNS `db.edutech.local` du Pilier 1).*

---

## 1. Annuaire d'Entreprise OpenLDAP & Intégration SSSD/PAM

### 1.1 Installation d'OpenLDAP (Sur `192.168.20.3`)

```bash
# Mettre à jour les paquets et installer le démon slapd et les outils LDAP
sudo apt update
sudo DEBIAN_FRONTEND=noninteractive apt install -y slapd ldap-utils

# Reconfigurer slapd pour définir le domaine edutech.local et le mot de passe admin
# (Choisir : Aucun / edutech.local / EduTech / Mot de passe admin / MDB / Purger=Non)
sudo dpkg-reconfigure slapd
```

### 1.2 Sécurisation des liaisons (Certificats TLS auto-signés)

Pour que SSSD accepte d'authentifier les utilisateurs, le chiffrement TLS (LDAPS ou StartTLS) est obligatoire.

```bash
# Créer un répertoire pour les certificats LDAP
sudo mkdir -p /etc/ldap/ssl

# Générer la clé privée et le certificat auto-signé valide 10 ans
sudo openssl req -new -x509 -nodes -out /etc/ldap/ssl/ldap.crt \
  -keyout /etc/ldap/ssl/ldap.key -days 3650 \
  -subj "/C=CA/ST=Quebec/L=Montreal/O=EduTech/CN=ldap.edutech.local"

# Attribuer les droits stricts à l'utilisateur openldap
sudo chown -R openldap:openldap /etc/ldap/ssl
sudo chmod 600 /etc/ldap/ssl/ldap.key
```

Créez le fichier `tls.ldif` pour activer TLS dans la configuration dynamique (`cn=config`) :

```ldif
dn: cn=config
changetype: modify
replace: olcTLSCertificateFile
olcTLSCertificateFile: /etc/ldap/ssl/ldap.crt
-
replace: olcTLSCertificateKeyFile
olcTLSCertificateKeyFile: /etc/ldap/ssl/ldap.key
```

Appliquez la configuration TLS et activez l'écoute `ldaps:///` :

```bash
# Injecter la configuration TLS
sudo ldapmodify -Y EXTERNAL -H ldapi:/// -f tls.ldif

# Activer l'écoute sur le port 636 (LDAPS) en plus de 389 (LDAP)
sudo sed -i 's|SLAPD_SERVICES="ldap:/// ldapi:///"|SLAPD_SERVICES="ldap:/// ldaps:/// ldapi:///"|' /etc/default/slapd

# Redémarrer le service OpenLDAP
sudo systemctl restart slapd
```

### 1.3 Création de la structure hiérarchique (DIT), Groupes et Utilisateurs

Créez un fichier `structure_dit.ldif` pour segmenter le personnel technique, les enseignants et les étudiants :

```ldif
# ==========================================================
# 1. UNITÉS D'ORGANISATION (OU)
# ==========================================================
dn: ou=Utilisateurs,dc=edutech,dc=local
objectClass: organizationalUnit
ou: Utilisateurs

dn: ou=Technique,ou=Utilisateurs,dc=edutech,dc=local
objectClass: organizationalUnit
ou: Technique

dn: ou=Enseignants,ou=Utilisateurs,dc=edutech,dc=local
objectClass: organizationalUnit
ou: Enseignants

dn: ou=Etudiants,ou=Utilisateurs,dc=edutech,dc=local
objectClass: organizationalUnit
ou: Etudiants

dn: ou=Groupes,dc=edutech,dc=local
objectClass: organizationalUnit
ou: Groupes

# ==========================================================
# 2. GROUPES POSIX (Pour le contrôle d'accès Samba & Linux)
# ==========================================================
dn: cn=grp_technique,ou=Groupes,dc=edutech,dc=local
objectClass: posixGroup
cn: grp_technique
gidNumber: 5001

dn: cn=grp_enseignants,ou=Groupes,dc=edutech,dc=local
objectClass: posixGroup
cn: grp_enseignants
gidNumber: 5002

dn: cn=grp_etudiants,ou=Groupes,dc=edutech,dc=local
objectClass: posixGroup
cn: grp_etudiants
gidNumber: 5003

# ==========================================================
# 3. COMPTES UTILISATEURS EXEMPLES
# ==========================================================
# Utilisateur Technique (UID 10001)
dn: uid=j.dupont,ou=Technique,ou=Utilisateurs,dc=edutech,dc=local
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
cn: Jean Dupont
sn: Dupont
uid: j.dupont
uidNumber: 10001
gidNumber: 5001
homeDirectory: /home/j.dupont
loginShell: /bin/bash
mail: j.dupont@edutech.local

# Utilisateur Enseignant (UID 10002)
dn: uid=m.curie,ou=Enseignants,ou=Utilisateurs,dc=edutech,dc=local
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
cn: Marie Curie
sn: Curie
uid: m.curie
uidNumber: 10002
gidNumber: 5002
homeDirectory: /home/m.curie
loginShell: /bin/bash
mail: m.curie@edutech.local

# Utilisateur Étudiant (UID 10003)
dn: uid=l.skywalker,ou=Etudiants,ou=Utilisateurs,dc=edutech,dc=local
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
cn: Luc Skywalker
sn: Skywalker
uid: l.skywalker
uidNumber: 10003
gidNumber: 5003
homeDirectory: /home/l.skywalker
loginShell: /bin/bash
mail: l.skywalker@edutech.local
```

Importez la structure et définissez les mots de passe des utilisateurs :

```bash
# Importer le fichier LDIF (saisir le mot de passe admin LDAP)
ldapadd -x -D "cn=admin,dc=edutech,dc=local" -W -f structure_dit.ldif

# Définir un mot de passe pour chaque utilisateur créé
ldappasswd -x -D "cn=admin,dc=edutech,dc=local" -W -S "uid=j.dupont,ou=Technique,ou=Utilisateurs,dc=edutech,dc=local"
ldappasswd -x -D "cn=admin,dc=edutech,dc=local" -W -S "uid=m.curie,ou=Enseignants,ou=Utilisateurs,dc=edutech,dc=local"
ldappasswd -x -D "cn=admin,dc=edutech,dc=local" -W -S "uid=l.skywalker,ou=Etudiants,ou=Utilisateurs,dc=edutech,dc=local"
```

### 1.4 Intégration des Postes et Serveurs via SSSD et PAM (Sur les Clients & Serveur Samba)

Exécutez ces étapes sur chaque machine Linux devant authentifier des utilisateurs LDAP (notamment le serveur de fichiers `192.168.20.10` et les postes clients).

```bash
# Installer SSSD et les modules PAM/NSS associés
sudo apt update && sudo apt install -y sssd sssd-ldap libpam-sss libnss-sss ldap-utils

# Copier le certificat public du serveur LDAP sur le client
sudo mkdir -p /etc/ssl/certs/
sudo scp admin_user@192.168.20.3:/etc/ldap/ssl/ldap.crt /etc/ssl/certs/edutech-ldap.crt
```

Créez le fichier de configuration `/etc/sssd/sssd.conf` :

```ini
[sssd]
config_file_version = 2
services = nss, pam
domains = edutech.local

[domain/edutech.local]
id_provider = ldap
auth_provider = ldap
chpass_provider = ldap

# Adresse du serveur OpenLDAP sécurisé
ldap_uri = ldaps://ldap.edutech.local:636
ldap_search_base = dc=edutech,dc=local

# Certificat TLS pour valider l'identité du serveur LDAP
ldap_tls_reqcert = demand
ldap_tls_cacert = /etc/ssl/certs/edutech-ldap.crt

# Mappage des attributs POSIX
ldap_user_search_base = ou=Utilisateurs,dc=edutech,dc=local
ldap_group_search_base = ou=Groupes,dc=edutech,dc=local
ldap_id_use_start_tls = False

# Mise en cache des identifiants (permet la connexion hors ligne)
cache_credentials = True
enumerate = True
```

Appliquez les permissions obligatoires sur `sssd.conf` et activez la création automatique des répertoires personnels (`pam_mkhomedir`) :

```bash
# SSSD refuse de démarrer si les droits ne sont pas exactement 600 root:root
sudo chown root:root /etc/sssd/sssd.conf
sudo chmod 600 /etc/sssd/sssd.conf

# Activer la création automatique du dossier /home/<utilisateur> à la première connexion
sudo pam-auth-update --enable mkhomedir

# Redémarrer SSSD et tester la résolution d'un utilisateur LDAP
sudo systemctl restart sssd
id m.curie
getent group grp_enseignants
```

---

## 2. Partage de Fichiers Samba & Quotas Disques (Sur `192.168.20.10`)

### 2.1 Installation de Samba et des outils de Quotas

```bash
sudo apt update && sudo apt install -y samba samba-common-bin quota quotatool
```

### 2.2 Activation des Quotas Disques (Sur la partition `/srv` ou `/`)

Éditez `/etc/fstab` pour ajouter les options `usrquota,grpquota` sur la partition hébergeant les partages (exemple sur `/srv` ou `/`) :

```text
# Exemple de ligne dans /etc/fstab (adaptez l'UUID et le point de montage)
UUID=xxxx-xxxx-xxxx  /srv  ext4  defaults,usrquota,grpquota  0  2
```

Remontez la partition et initialisez la base des quotas :

```bash
# Remonter la partition pour prendre en compte les options de quota
sudo mount -o remount /srv

# Générer les fichiers de comptabilité des quotas (aquota.user et aquota.group)
sudo quotacheck -cugm /srv

# Activer les quotas immédiatement
sudo quotaon -v /srv

# Appliquer un quota par défaut de 5 Go (souple) / 6 Go (strict) à un utilisateur ou groupe
# (1 Go = 1048576 blocs de 1 Ko)
sudo setquota -u l.skywalker 5242880 6291456 0 0 /srv
sudo setquota -g grp_etudiants 52428800 62914560 0 0 /srv

# Vérifier l'état des quotas
sudo repquota -as
```

### 2.3 Création de l'arborescence et permissions POSIX restrictives

Les groupes LDAP (`grp_technique`, `grp_enseignants`, `grp_etudiants`) sont directement reconnus par le système grâce à SSSD configuré à l'étape 1.4.

```bash
# Créer les dossiers de partage sous /srv/partages
sudo mkdir -p /srv/partages/{Commun,Technique,Enseignants,Etudiants}

# Attribuer la propriété aux groupes LDAP correspondants
sudo chown root:grp_technique /srv/partages/Technique
sudo chown root:grp_enseignants /srv/partages/Enseignants
sudo chown root:grp_etudiants /srv/partages/Etudiants
sudo chown root:users /srv/partages/Commun

# Appliquer des droits POSIX restrictifs avec le bit SGID (2770)
# Le bit '2' (SGID) force les nouveaux fichiers à hériter du groupe du dossier parent
sudo chmod 2770 /srv/partages/Technique
sudo chmod 2770 /srv/partages/Enseignants
sudo chmod 2770 /srv/partages/Etudiants
sudo chmod 1777 /srv/partages/Commun
```

### 2.4 Configuration de Samba (`/etc/samba/smb.conf`)

Remplacez `/etc/samba/smb.conf` par la configuration sécurisée suivante (incluant le masquage des dossiers non autorisés via `access based share enum = yes`) :

```ini
[global]
    workgroup = EDUTECH
    server string = Serveur de Fichiers EduTech
    security = user
    map to guest = Bad User

    # Durcissement du protocole SMB (désactiver SMBv1 obsolète)
    server min protocol = SMB2
    smb encrypt = desired

    # Masquer les partages aux utilisateurs n'ayant pas les droits d'accès
    access based share enum = yes

    # Intégration de l'impression CUPS
    load printers = yes
    printing = cups
    printcap name = cups

# ==========================================================
# PARTAGES RÉSEAU
# ==========================================================

[Commun]
    comment = Espace d'echange commun
    path = /srv/partages/Commun
    browseable = yes
    read only = no
    create mask = 0664
    directory mask = 0775

[Technique]
    comment = Espace reserve au personnel technique
    path = /srv/partages/Technique
    browseable = yes
    read only = no
    # Restreindre l'accès uniquement au groupe LDAP grp_technique
    valid users = @grp_technique
    force group = grp_technique
    create mask = 0660
    directory mask = 2770
    # Masquer les fichiers/dossiers internes sans permission de lecture
    hide unreadable = yes

[Enseignants]
    comment = Espace pedagogique Enseignants
    path = /srv/partages/Enseignants
    browseable = yes
    read only = no
    valid users = @grp_enseignants, @grp_technique
    force group = grp_enseignants
    create mask = 0660
    directory mask = 2770
    hide unreadable = yes

[Etudiants]
    comment = Espace de depot Etudiants
    path = /srv/partages/Etudiants
    browseable = yes
    read only = no
    valid users = @grp_etudiants, @grp_enseignants, @grp_technique
    create mask = 0660
    directory mask = 2770
    hide unreadable = yes

# Partage spécial requis pour les imprimantes CUPS
[printers]
    comment = Toutes les imprimantes EduTech
    path = /var/spool/samba
    browseable = no
    guest ok = no
    writable = no
    printable = yes
```

#### Création des mots de passe Samba et démarrage

*(Note : Sans schéma SambaLDAP complet, chaque utilisateur LDAP doit être activé dans la base locale `tdbsam` de Samba avec `smbpasswd -a`).*

```bash
# Ajouter les utilisateurs LDAP dans la base Samba (saisir leur mot de passe)
sudo smbpasswd -a j.dupont
sudo smbpasswd -a m.curie
sudo smbpasswd -a l.skywalker

# Vérifier la syntaxe de smb.conf et redémarrer Samba
sudo testparm -s
sudo systemctl restart smbd nmbd
```

---

## 3. Serveur d'Impression CUPS & Intégration Samba (Sur `192.168.20.10`)

### 3.1 Installation de CUPS

```bash
sudo apt update && sudo apt install -y cups cups-client printer-driver-all
```

### 3.2 Configuration sécurisée de CUPS (`/etc/cups/cupsd.conf`)

Sauvegardez le fichier original puis remplacez `/etc/cups/cupsd.conf` pour autoriser l'écoute réseau (port 631) et restreindre l'accès par sous-réseau :

```apache
# Niveau de journalisation
LogLevel warn

# Écouter sur l'interface réseau LAN (192.168.20.10) et en local sur le port 631 (IPP)
Listen 192.168.20.10:631
Listen /run/cups/cups.sock

# Activer le partage des imprimantes sur le réseau local
Browsing On
BrowseLocalProtocols dnssd

# Authentification par défaut
DefaultAuthType Basic
WebInterface Yes

# Restreindre l'accès au serveur d'impression aux sous-réseaux internes uniquement
<Location />
  Order allow,deny
  Allow localhost
  Allow 192.168.20.0/24
  Allow 192.168.99.0/24
</Location>

# Restreindre l'interface d'administration Web uniquement au réseau de Gestion (MGMT)
<Location /admin>
  Order allow,deny
  Allow localhost
  Allow 192.168.99.0/24
</Location>

# Restreindre la modification des fichiers de configuration au réseau de Gestion
<Location /admin/conf>
  AuthType Default
  Require user @SYSTEM
  Order allow,deny
  Allow localhost
  Allow 192.168.99.0/24
</Location>
```

### 3.3 Ajout d'une imprimante réseau et redémarrage

```bash
# Ajouter l'utilisateur administrateur au groupe lpadmin pour gérer CUPS
sudo usermod -aG lpadmin admin_user

# Redémarrer CUPS pour appliquer la configuration
sudo systemctl restart cups

# Exemple : Ajouter une imprimante réseau IPP en ligne de commande et la partager
sudo lpadmin -p Imprimante_Salle_Profs \
  -E \
  -v ipp://192.168.20.50/ipp/print \
  -m everywhere \
  -L "Salle des Enseignants" \
  -D "Imprimante Laser Couleur" \
  -o printer-is-shared=true

# Vérifier le statut de l'imprimante
lpstat -p -d

# Recharger Samba pour qu'il publie automatiquement la nouvelle imprimante CUPS
sudo smbcontrol all reload-config
```

### 3.4 Règles de pare-feu à ajouter sur la Passerelle (Rappel Pilier 1)

N'oubliez pas d'autoriser les nouveaux flux dans le fichier `/etc/nftables.conf` de votre passerelle si les clients traversent le pare-feu :

```nftables
# Autoriser LDAPS (636), Samba (445) et CUPS/IPP (631) depuis le LAN vers les serveurs internes
iifname $IF_LAN ip daddr { 192.168.20.3, 192.168.20.10 } tcp dport { 445, 631, 636 } accept
```