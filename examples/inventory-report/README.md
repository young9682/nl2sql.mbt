# Inventory report

This MoonBit module joins a product catalog to stock records and reports quantities at or below a reorder threshold. It imports the public `young9682/nl2sql/sqlite` package and binds the threshold as a SQLite integer.

## Verify in a clean workspace

Run the project verification from the `nl2sql` repository root with Python 3 and the Native CLI prerequisites. [Prerequisites](../../README.md#native-cli-demo)

```bash
moon update
python3 examples/inventory-report/verify.py
```

The verifier copies the module and a SQLite snapshot into a temporary workspace. The workspace resolves the declared `nl2sql@0.2.0` dependency from the checked-out library source. The read policy requires `nl2sql` version `0.2.0` or later.

The verifier creates a second SQLite database from [warehouse.sql](warehouse.sql). This synthetic purchasing dataset reuses one SKU across two regions and adds supplier contacts and unit costs. A threshold of 5 must return Notebook (0) and Eraser (5), excluding Pencil (6). The access policy test first confirms that four control queries return rows without a policy. With the report policy, all four must fail with `Rejected` (cost projection, cost filter, wildcard and supplier count). The verifier also checks both database files for byte changes. The same command runs in CI.

## Run from this directory

Install the [Native SQLite prerequisites](../../README.md#native-sqlite-api), then run these commands from this directory.

```bash
moon test --target native .
moon run --quiet --target native . -- ../../sqlite/fixtures/orders.db 20 10
moon run --quiet --target native . -- ../../sqlite/fixtures/orders.db 20 1
```

The first run returns a `complete` report with 5 units of Tea in `east` and 16 units of Coffee in `west`. The second returns only Tea and sets the status to `partial` with `truncated` set to `true`. The verifier checks both commands against the same database. Tests check the SQLite storage classes and verify that the public API rejects a write without changing the reported rows.

The local `moon.work` resolves `nl2sql@0.2.0` from the surrounding checkout.

For sibling checkouts, place `nl2sql` and `inventory-report` under one directory and create a `moon.work` in their parent with `members = ["nl2sql", "inventory-report"]`. Copy `moon.mod`, `moon.pkg`, and the `.mbt` files into `inventory-report`. Run the program with an explicit database path. Set `NL2SQL_FIXTURE` to that path when running its tests from the sibling layout.
