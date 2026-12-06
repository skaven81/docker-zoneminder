#!/bin/bash
# Required environment: ZM_DB_USER, ZM_DB_PASS (set via compose/.env).
# This container deliberately has NO database root access. The zm database and its
# user are created by the MariaDB container on first init (MARIADB_DATABASE/USER/
# PASSWORD); to change the zm password, ALTER USER inside the MariaDB container.
DB_HOST=mariadb
for v in ZM_DB_USER ZM_DB_PASS; do
    if [ -z "${!v}" ]; then echo "ERROR: $v is not set"; exit 1; fi
done

# Passwords are passed to the mysql client via MYSQL_PWD, never on the command line.
zmsql() { MYSQL_PWD="$ZM_DB_PASS" mysql -u "$ZM_DB_USER" -h "$DB_HOST" -P 3306 "$@"; }

while true; do
    echo "Waiting for MySQL to start..."
    if zmsql -e "SELECT 1;" >/dev/null 2>&1; then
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

# Fresh (empty) database: load the initial schema. zm_create.sql's CREATE DATABASE
# needs global privileges, so strip it; the zm database already exists.
if ! zmsql -N -e "SELECT 1 FROM zm.Config LIMIT 1" >/dev/null 2>&1; then
    echo "No ZoneMinder schema found; loading zm_create.sql"
    sed '/^CREATE DATABASE/d' /usr/share/zoneminder/db/zm_create.sql | zmsql zm
fi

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
