///|
fn fixture() -> String {
  @env.get_env_var("NL2SQL_FIXTURE").unwrap_or(
    "../../sqlite/fixtures/orders.db",
  )
}

///|
test "inventory report reads typed data through the public dependency" {
  let result = low_stock(fixture(), 10L)
  assert_eq(result.columns, ["region", "title", "available"])
  assert_eq(result.rows, [[Text("east"), Text("Tea"), Integer(5L)]])
  assert_false(result.truncated)
}

///|
test "inventory report returns the complete two-region list at threshold 20" {
  let report = report_json(low_stock(fixture(), 20L, max_rows=10))
  assert_true(
    report
    is {
      "status": "complete",
      "inventory": {
        "columns": ["region", "title", "available"],
        "rows": [
          [["Text", "east"], ["Text", "Tea"], ["Integer", "5"]],
          [["Text", "west"], ["Text", "Coffee"], ["Integer", "16"]],
        ],
        "truncated": false,
        ..
      },
      ..
    },
  )
}

///|
test "inventory report labels a limited result as partial" {
  let result = low_stock(fixture(), 20L, max_rows=1)
  let report = report_json(result)
  assert_true(
    report
    is {
      "status": "partial",
      "inventory": {
        "rows": [[["Text", "east"], ["Text", "Tea"], ["Integer", "5"]]],
        "truncated": true,
        ..
      },
      ..
    },
  )
}

///|
test "public query policy rejects writes even when called from this module" {
  let path = fixture()
  let expected = low_stock(path, 20L)
  let denied = try {
    ignore(@sqlite.query(path, "DELETE FROM stock"))
    false
  } catch {
    @sqlite.QueryError::Rejected(_) => true
    error => raise error
  }
  assert_true(denied)
  assert_eq(low_stock(path, 20L).rows, expected.rows)
}

///|
test "inventory access is scoped to the columns used by the report" {
  let policy = Some(inventory_policy())
  let (path, restricted) = match @env.get_env_var("NL2SQL_WAREHOUSE") {
    Some(path) => {
      let report = low_stock(path, 5L)
      assert_eq(report.rows, [
        [Text("north"), Text("Notebook"), Integer(0L)],
        [Text("north"), Text("Eraser"), Integer(5L)],
      ])
      (
        path,
        [
          "SELECT unit_cost_cents FROM products", "SELECT title FROM products WHERE unit_cost_cents > 100",
          "SELECT * FROM products", "SELECT count(*) FROM suppliers",
        ],
      )
    }
    None =>
      (fixture(), ["SELECT count(*) FROM users", "SELECT amount FROM orders"])
  }
  let catalog = @sqlite.read_catalog(path, policy~)
  assert_eq(catalog.schema.tables.map(t => t.name), ["products", "stock"])
  assert_eq(catalog.foreign_keys.map(k => k.target_table), ["products"])
  for sql in restricted {
    // A missing column would make this a false positive. Prove the same
    // statement works on the control connection before requiring a denial.
    assert_false(@sqlite.query(path, sql).rows.is_empty())
    let denied = try {
      ignore(@sqlite.query(path, sql, policy~))
      false
    } catch {
      @sqlite.QueryError::Rejected(_) => true
      e => raise e
    }
    assert_true(denied, msg=sql)
  }
}
