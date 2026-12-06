#!/bin/bash
# Required environment: ZM_DB_ROOT_PASSWORD, ZM_DB_USER, ZM_DB_PASS (set via compose/.env)
DB_HOST=mariadb
for v in ZM_DB_ROOT_PASSWORD ZM_DB_USER ZM_DB_PASS; do
    if [ -z "${!v}" ]; then echo "ERROR: $v is not set"; exit 1; fi
done

# Passwords are passed to the mysql client via MYSQL_PWD, never on the command line.
rootsql() { MYSQL_PWD="$ZM_DB_ROOT_PASSWORD" mysql -u root -h "$DB_HOST" -P 3306 "$@"; }

while true; do
    echo "Waiting for MySQL to start..."
    if rootsql -e "SELECT 1;" >/dev/null 2>&1; then
        echo "Database connection successful."
        break
    fi
    echo "Failed to connect to the database."
    sleep 1
done

# Write DB credentials for ZoneMinder (not baked into the image)
CREDS=/etc/zm/conf.d/99-db-credentials.conf
umask 027
{
    echo "ZM_DB_USER=$ZM_DB_USER"
    echo "ZM_DB_PASS=$ZM_DB_PASS"
} > "$CREDS"
chown root:www-data "$CREDS"
chmod 640 "$CREDS"

# Create/refresh the ZoneMinder DB user (IDENTIFIED BY is not allowed inside GRANT on newer MariaDB)
esc() { printf '%s' "$1" | sed "s/\\\\/\\\\\\\\/g; s/'/\\\\'/g"; }
U=$(esc "$ZM_DB_USER"); P=$(esc "$ZM_DB_PASS")
rootsql <<SQL
CREATE DATABASE IF NOT EXISTS zm;
CREATE USER IF NOT EXISTS '$U'@'%' IDENTIFIED BY '$P';
ALTER USER '$U'@'%' IDENTIFIED BY '$P';
GRANT LOCK TABLES,ALTER,DROP,SELECT,INSERT,UPDATE,DELETE,CREATE,INDEX,ALTER ROUTINE,CREATE ROUTINE,TRIGGER,EXECUTE,REFERENCES ON zm.* TO '$U'@'%';
FLUSH PRIVILEGES;
SQL

echo "Updating database schema..."
/usr/bin/zmupdate.pl --nointeractive
/usr/bin/zmupdate.pl --nointeractive -f

echo "Starting Apache"
apachectl start

echo "Starting ZoneMinder"
/usr/bin/zmpkg.pl start

shutdown ( ) {
    echo "Caught termination signal, shutting down"
    /usr/bin/zmpkg.pl stop
    killall -QUIT xtail
}

trap shutdown TERM INT
while true; do
    echo "Watching logs"
    timeout -s QUIT -k1 60m xtail /var/log/zoneminder/* /var/log/apache2/zoneminder*
done
