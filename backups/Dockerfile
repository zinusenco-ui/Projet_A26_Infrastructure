
FROM postgres:16-alpine

# Installer OpenSSL et les fuseaux horaires
RUN apk add --no-cache openssl tzdata

# Fuseau horaire de Montreal
ENV TZ=America/Montreal

# Copier le script et la planification
COPY backup-cron.sh /usr/local/bin/backup-cron.sh
COPY crontab /etc/crontabs/root

# Autoriser l'exécution du script
RUN chmod +x /usr/local/bin/backup-cron.sh

# Lancer le Cron intégré à BusyBox
CMD ["crond", "-f", "-l", "2"]
