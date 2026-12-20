///|
fn main {
  let sql = "SELECT id, amount, note FROM orders WHERE amount = ? ORDER BY id"
  let accepted = @sqlcheck.check_read_only(sql)
  let rejected = @sqlcheck.check_read_only("DELETE FROM orders")
  let cte = "WITH ids AS (SELECT id FROM orders) "
  guard accepted.ok &&
    accepted.statements == 1 &&
    !rejected.ok &&
    @sqlcheck.check_read_only(cte + "SELECT id FROM ids").ok &&
    !@sqlcheck.check_read_only(cte + "DELETE FROM orders").ok else {
    abort("unexpected SQL screening verdicts")
  }
  println("Accepted SELECT and rejected DELETE, both with and without WITH")
  let result = @sqlite.query("orders.db", sql, params=[Real(42.5)]) catch {
    err => abort("SQLite query failed: \{@debug.to_string(err)}")
  }
  guard result.columns == ["id", "amount", "note"] &&
    result.rows == [[Integer(9007199254740993L), Real(42.5), Null]] &&
    !result.truncated else {
    abort("unexpected SQLite result")
  }
  println(@json.ToJson::to_json(result).stringify())
  verify_policy() catch {
    err => abort("Read policy check failed: \{@debug.to_string(err)}")
  }
}

///|
fn verify_policy() -> Unit raise {
  let policy = Some(
    @sqlite.ReadPolicy::new(columns={ "orders": ["id", "amount"] }),
  )
  let catalog = @sqlite.read_catalog("orders.db", policy~)
  guard catalog.schema.tables is [table] &&
    table.name == "orders" &&
    table.columns.map(c => c.name) == ["id", "amount"] &&
    catalog.foreign_keys.is_empty() else {
    abort("unexpected restricted catalog")
  }
  let allowed = @sqlite.query(
    "orders.db",
    "SELECT id, amount FROM orders WHERE amount = ?",
    params=[Real(42.5)],
    policy~,
  )
  guard allowed.rows == [[Integer(9007199254740993L), Real(42.5)]] &&
    !allowed.truncated else {
    abort("unexpected restricted result")
  }
  println("ReadPolicy allowed orders.id and orders.amount")
  for
    sql in [
      "SELECT note FROM orders", "SELECT amount FROM orders WHERE note IS NOT NULL",
      "SELECT count(*) FROM users",
    ] {
    // The identical read must succeed before a denial counts as evidence.
    guard !@sqlite.query("orders.db", sql).rows.is_empty() else {
      abort("empty control query")
    }
    let denied = try {
      ignore(@sqlite.query("orders.db", sql, policy~))
      false
    } catch {
      @sqlite.QueryError::Rejected(_) => true
      err => raise err
    }
    guard denied else { abort("expected read rejection") }
    println("Control passed, policy rejected: " + sql)
  }
}
