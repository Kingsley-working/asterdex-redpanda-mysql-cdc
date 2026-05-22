CREATE TABLE IF NOT EXISTS agg_trades (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  source VARCHAR(32) NOT NULL,
  stream_name VARCHAR(128) NOT NULL,
  event_type VARCHAR(64) NOT NULL,
  symbol VARCHAR(32) NOT NULL,
  aggregate_trade_id BIGINT UNSIGNED NULL,
  price DECIMAL(30, 12) NULL,
  quantity DECIMAL(30, 12) NULL,
  first_trade_id BIGINT UNSIGNED NULL,
  last_trade_id BIGINT UNSIGNED NULL,
  event_time_ms BIGINT UNSIGNED NULL,
  trade_time_ms BIGINT UNSIGNED NULL,
  buyer_maker BOOLEAN NULL,
  raw_json LONGTEXT NOT NULL,
  inserted_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_agg_trade (source, symbol, aggregate_trade_id)
);
