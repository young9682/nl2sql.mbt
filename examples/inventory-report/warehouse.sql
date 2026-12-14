-- Synthetic warehouse snapshot. Two regions reuse a SKU. Purchasing
-- information shares the database but is outside the replenishment report.
CREATE TABLE suppliers (
  id INTEGER PRIMARY KEY,
  contact TEXT NOT NULL
);
CREATE TABLE products (
  region TEXT NOT NULL,
  sku TEXT NOT NULL,
  title TEXT NOT NULL,
  supplier_id INTEGER NOT NULL REFERENCES suppliers(id),
  unit_cost_cents INTEGER NOT NULL,
  PRIMARY KEY (region, sku)
) WITHOUT ROWID;
CREATE TABLE stock (
  region TEXT NOT NULL,
  sku TEXT NOT NULL,
  available INTEGER NOT NULL,
  FOREIGN KEY (region, sku) REFERENCES products(region, sku)
);
INSERT INTO suppliers VALUES (1, 'buyer@example.invalid');
INSERT INTO products VALUES
  ('north', 'A', 'Notebook', 1, 135),
  ('south', 'A', 'Pencil',   1,  25),
  ('north', 'B', 'Eraser',   1,  40);
INSERT INTO stock VALUES ('north', 'A', 0), ('south', 'A', 6), ('north', 'B', 5);
