-- IAC-8: RDS crea solo la base "orders". Crea el resto de lo que hace init-db.sql en local.
-- Idempotente: se puede correr más de una vez sin error.
-- retail_user es el usuario maestro y dueño de las bases, así que no hacen falta GRANT.

SELECT 'CREATE DATABASE catalogdb'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'catalogdb')\gexec

SELECT 'CREATE DATABASE cartdb'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'cartdb')\gexec

\c cartdb
CREATE TABLE IF NOT EXISTS cart_items (
    customer_id VARCHAR(255) NOT NULL,
    item_id     VARCHAR(255) NOT NULL,
    quantity    INTEGER      NOT NULL,
    unit_price  INTEGER      NOT NULL,
    PRIMARY KEY (customer_id, item_id)
);
