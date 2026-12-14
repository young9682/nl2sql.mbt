///|
test "column policy applies to resolved reads, expressions, aliases and nested queries" {
  let columns = ["amount"]
  let policy = Some(@sqlite.ReadPolicy::new(columns={ "orders": columns }))
  columns.push("note")
  let result = @sqlite.query(
    fixture,
    "WITH o AS (SELECT amount FROM orders) SELECT sum(amount) FROM o WHERE amount > ?",
    params=[Real(10.0)],
    policy~,
  )
  assert_eq(result.rows, [[Real(62.5)]])
  assert_eq(
    @sqlite.query(fixture, "SELECT count(*) FROM orders", policy~).rows,
    [[Integer(3L)]],
  )
  for
    sql in [
      "SELECT * FROM orders", "SELECT o.NoTe AS amount FROM orders o", "SELECT receipt FROM orders",
      "SELECT rowid FROM orders", "SELECT amount FROM orders WHERE note IS NULL",
      "SELECT amount FROM orders ORDER BY id", "SELECT amount FROM orders GROUP BY user_id",
      "SELECT amount FROM orders WHERE EXISTS (SELECT 1 FROM users)", "WITH o AS (SELECT note FROM orders) SELECT * FROM o",
      "SELECT count(*) FROM users", "SELECT name FROM sqlite_schema", "SELECT * FROM order_totals",
      "DELETE FROM orders",
    ] {
    let error = query_error(() => @sqlite.query(fixture, sql, policy~))
    assert_true(error is Some(@sqlite.QueryError::Rejected(_)), msg=sql)
  }
  // The next connection must have its own policy.
  assert_eq(@sqlite.query(fixture, "SELECT count(*) FROM users").rows, [
    [Integer(2L)],
  ])
}

///|
test "explicit join keys require grants on both sides" {
  let policy = Some(
    @sqlite.ReadPolicy::new(tables=["users"], columns={
      "orders": ["amount", "user_id"],
    }),
  )
  let result = @sqlite.query(
    fixture,
    "SELECT u.name, o.amount FROM users u JOIN orders o ON o.user_id = u.id WHERE o.amount = ?",
    params=[Real(20.0)],
    policy~,
  )
  assert_eq(result.rows, [[Text("Sam"), Real(20.0)]])
  for
    sql in [
      "SELECT o.amount FROM orders o JOIN users u ON u.id = o.id", "SELECT o.amount FROM orders o JOIN users u UsInG(id)",
      "SELECT amount, name FROM orders /* x */ NATURAL JOIN users",
    ] {
    assert_true(
      query_error(() => @sqlite.query(fixture, sql, policy~))
      is Some(@sqlite.QueryError::Rejected(_)),
      msg=sql,
    )
  }
  let quoted = @sqlite.query(
    fixture,
    "SELECT 'natural' AS \"using\" FROM orders /* USING */ LIMIT 1",
    policy~,
  )
  assert_eq(quoted.rows, [[Text("natural")]])
}

///|
test "policy filters the catalog and drops incomplete foreign keys" {
  let policy = Some(
    @sqlite.ReadPolicy::new(tables=["stock", "users"], columns={
      "products": ["sku"],
      "orders": ["amount", "user_id"],
    }),
  )
  let catalog = @sqlite.read_catalog(fixture, policy~)
  assert_eq(catalog.foreign_keys.map(f => f.source_table), ["orders"])
  guard catalog.schema.find_table("orders") is Some(table) else {
    fail("missing orders")
  }
  assert_eq(table.columns.map(c => c.name), ["user_id", "amount"])
  let empty = Some(@sqlite.ReadPolicy::new())
  assert_true(
    @sqlite.read_catalog(fixture, policy=empty).schema.tables.is_empty(),
  )
  assert_true(
    query_error(() => {
      @sqlite.query(fixture, "SELECT 1 FROM orders", policy=empty)
    })
    is Some(@sqlite.QueryError::Rejected(_)),
  )
  assert_eq(@sqlite.query(fixture, "SELECT 1", policy=empty).rows, [
    [Integer(1L)],
  ])
}

///|
test "invalid grants cannot become whole-table grants" {
  for names in [[], [""], ["note\u{0}other"]] {
    let rejected = try {
      ignore(@sqlite.ReadPolicy::new(columns={ "orders": names }))
      false
    } catch {
      @sqlite.QueryError::InvalidInput(_) => true
      e => raise e
    }
    assert_true(rejected)
  }
}
