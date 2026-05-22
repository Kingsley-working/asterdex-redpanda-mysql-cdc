# Asterdex Redpanda MySQL CDC POC

This project ingests Asterdex aggregate trades from a WebSocket into Redpanda, writes normalized rows into MySQL, and configures MySQL so a colleague can run binlog-based CDC into their own ClickHouse laptop.

Pipeline:

```text
Asterdex WebSocket -> Redpanda topic -> MySQL table -> colleague CDC client -> ClickHouse
```

## Important CDC Note

MySQL does not have PostgreSQL-style `PUBLICATION` objects. For MySQL CDC, the database-side setup is:

- Enable binary logging.
- Set `binlog_format=ROW`.
- Set `binlog_row_image=FULL`.
- Use a stable `server-id`.
- Create a replication user with `REPLICATION SLAVE` and `REPLICATION CLIENT`.
- Expose MySQL port `3306` to the colleague over a safe network path.

This project already does those items in `mysql/conf.d/cdc.cnf` and `mysql/init/02_cdc_user.sh`.

## Services

- Redpanda broker: `localhost:19092`
- Redpanda Console: `http://localhost:8080`
- MySQL: `localhost:3306`
- MySQL database: set by `MYSQL_DATABASE` in `.env`
- MySQL app user: set by `MYSQL_USER` / `MYSQL_PASSWORD` in `.env`
- MySQL CDC user: set by `MYSQL_CDC_USER` / `MYSQL_CDC_PASSWORD` in `.env`
- Redpanda topic: `asterdex.aggtrade.raw`
- MySQL table: `poc.agg_trades`

## Environment

Runtime credentials are loaded from `.env`. The file is intentionally gitignored.

To create your own local credentials:

```bash
cp .env.example .env
```

Then fill in the blank password values.

## Start

```bash
cd ~/Projects/asterdex-redpanda-mysql-cdc
docker compose up -d
```

Check containers:

```bash
docker compose ps
```

Open Redpanda Console:

```text
http://localhost:8080
```

## Verify Redpanda Messages

```bash
docker exec -it asterdex-redpanda rpk topic consume asterdex.aggtrade.raw --num 5 -X brokers=localhost:9092
```

## Verify MySQL Rows

```bash
docker exec -it asterdex-mysql sh -c 'mysql -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE" -e "SELECT id, symbol, price, quantity, trade_time_ms, inserted_at FROM agg_trades ORDER BY id DESC LIMIT 10;"'
```

Convert trade timestamps:

```bash
docker exec -it asterdex-mysql sh -c 'mysql -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE" -e "SELECT symbol, price, quantity, FROM_UNIXTIME(trade_time_ms / 1000) AS trade_time FROM agg_trades ORDER BY id DESC LIMIT 10;"'
```

## Verify MySQL CDC Settings

```bash
docker exec -it asterdex-mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "SHOW VARIABLES WHERE Variable_name IN ('"'"'log_bin'"'"','"'"'binlog_format'"'"','"'"'binlog_row_image'"'"','"'"'binlog_row_metadata'"'"','"'"'gtid_mode'"'"','"'"'server_id'"'"','"'"'bind_address'"'"');"'
```

Check current binlog position:

```bash
docker exec -it asterdex-mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "SHOW BINARY LOG STATUS;"'
```

Check CDC user grants:

```bash
docker exec -it asterdex-mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "SHOW GRANTS FOR '\''$MYSQL_CDC_USER'\''@'\''%'\'';"'
```

## Give Your Colleague CDC Access

Find your laptop IP on the same network:

```bash
hostname -I
```

Give your colleague these values:

```text
mysql_host=<your_laptop_lan_ip>
mysql_port=3306
mysql_database=<MYSQL_DATABASE from .env>
mysql_table=agg_trades
mysql_user=<MYSQL_CDC_USER from .env>
mysql_password=<MYSQL_CDC_PASSWORD from .env>
```

Their CDC tool should use a unique replica/client server id that is different from MySQL's `server-id=1001`. Example values: `5401`, `5402`, `5403`.

If you use a firewall, allow only your colleague's IP, not the whole internet. Example for UFW:

```bash
sudo ufw allow from <colleague_laptop_ip> to any port 3306 proto tcp
```

If your colleague is not on the same LAN, use VPN/Tailscale/SSH tunneling. Do not expose port `3306` directly to the public internet for this POC.

## Colleague ClickHouse CDC Options

Use a binlog-based CDC tool from MySQL into ClickHouse. Recommended current options are Debezium plus Kafka/Redpanda plus a ClickHouse sink, or the Altinity ClickHouse Sink Connector.

Typical Debezium MySQL source settings:

```properties
database.hostname=<your_laptop_lan_ip>
database.port=3306
database.user=<MYSQL_CDC_USER from .env>
database.password=<MYSQL_CDC_PASSWORD from .env>
database.include.list=<MYSQL_DATABASE from .env>
table.include.list=<MYSQL_DATABASE from .env>.agg_trades
topic.prefix=asterdex_mysql
database.server.id=5401
snapshot.mode=initial
include.schema.changes=false
```

If your colleague only wants to query your MySQL table from ClickHouse without CDC replication, they can use ClickHouse's `MySQL` database engine:

```sql
CREATE DATABASE mysql_poc
ENGINE = MySQL('<your_laptop_lan_ip>:3306', '<MYSQL_DATABASE>', '<MYSQL_CDC_USER>', '<MYSQL_CDC_PASSWORD>');

SELECT * FROM mysql_poc.agg_trades LIMIT 10;
```

That `MySQL` engine example is not CDC; it is remote querying. For true CDC replication, use a binlog-based connector.

## Stop

```bash
docker compose down
```

## Reset All Data

This deletes Redpanda and MySQL volumes, then reruns MySQL init scripts on the next start.

```bash
docker compose down -v
```

## Files

- `docker-compose.yml`: Redpanda, Console, MySQL, and Redpanda Connect services.
- `connect/ws-to-redpanda.yml`: Asterdex WebSocket ingestion into Redpanda.
- `connect/redpanda-to-mysql.yml`: Redpanda consumer that inserts into MySQL.
- `mysql/conf.d/cdc.cnf`: MySQL binlog/CDC configuration.
- `mysql/init/01_schema.sql`: `agg_trades` table.
- `mysql/init/02_cdc_user.sh`: CDC replication user using `.env` values.
