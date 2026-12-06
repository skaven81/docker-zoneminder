Zoneminder in Docker
====================

A hacky but functional implementation of Zoneminder in Docker

Building
--------

    docker build -t skaven/zoneminder:<version> .

Test run
--------

    docker-compose up -d

To restart, mariadb gets hung up so you have to delete the volumes to restart:

    docker-compose down --volumes && docker-compose up -d

Production run
--------------

See https://github.com/skaven81/HomeServices

* MariaDB container needs to be visible to zoneminder as `mariadb` (in HomeServices it sits on a
  private `zm-backend` network shared only with zoneminder)
* Credentials come from the environment (HomeServices `.env`): `ZM_DB_USER` / `ZM_DB_PASS`.
  ZoneMinder has no DB root access; the MariaDB container creates the `zm` database and user
  on first init (`MARIADB_DATABASE` / `MARIADB_USER` / `MARIADB_PASSWORD`) and the entrypoint
  loads the schema if it's missing.
* Make sure MariaDB container mounts the database dir to an external volume
* Zoneminder container needs several mapped mounts to store data:
  * `/var/cache/zoneminder/{events,images,temp}` - captured data from cameras
  * `/var/cache/zoneminder/cache` - maybe ... data here gets regenerated on the fly, probably should keep it in the container
  * `/var/log/zoneminder` - zoneminder logs
  * `/var/log/apache2` - apache logs

Database update/recovery
------------------------

If the database gets wiped out, exec into the Zoneminder container and run `zmupdate.pl -f` to
regenerate the configuration.

ZoneMinder API
--------------

The REST API (`/api`, used by zmNinja and for scripted monitor tuning) is disabled: the Apache
rewrite rules are commented out in `apache-zoneminder.conf` and `ZM_OPT_USE_API=0`. See the
comment block in `apache-zoneminder.conf` for how to turn it back on.
