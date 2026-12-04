///|
fn main {
  let sql = "SELECT id, amount, note FROM orders WHERE amount = ? ORDER BY id"
  let accepted = @sqlcheck.check_read_only(sql)
  let rejected = @sqlcheck.check_read_only("DELETE FROM orders")
  guard accepted.ok && accepted.statements == 1 && !rejected.ok else {
    abort("unexpected SQL screening verdicts")
  }
  println("Accepted SELECT and rejected DELETE")
  let result = @sqlite.query("orders.db", sql, params=[Real(42.5)]) catch {
    err => abort("SQLite query failed: \{@debug.to_string(err)}")
  }
  guard result.columns == ["id", "amount", "note"] &&
    result.rows == [[Integer(9007199254740993L), Real(42.5), Null]] &&
    !result.truncated else {
    abort("unexpected SQLite result")
  }
  println(@json.ToJson::to_json(result).stringify())
}
