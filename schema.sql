-- Download counters for the SimWatch Worker. No personal data is stored.
CREATE TABLE IF NOT EXISTS counts (
  key TEXT PRIMARY KEY,
  n INTEGER NOT NULL DEFAULT 0
);
