#!/bin/sh
set -eu
# psql quotes the password as a literal; no shell/SQL interpolation of secrets.
psql --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" --set=ON_ERROR_STOP=1 <<'SQL'
\getenv app_password APP_DB_PASSWORD
CREATE ROLE fixly_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION PASSWORD :'app_password';
ALTER DATABASE fixly_docker OWNER TO fixly_app;
GRANT ALL ON SCHEMA public TO fixly_app;
-- Catalog SECURITY DEFINER functions declare these two transaction-local settings.
GRANT SET ON PARAMETER "fixly.catalog_actor", "fixly.catalog_reason" TO fixly_app;
SQL
