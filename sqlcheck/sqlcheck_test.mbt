// Blackbox tests for the public API of `young9682/nl2sql/sqlcheck`.

///|
test "plain SELECT passes" {
  let check = @sqlcheck.check_read_only("SELECT id, email FROM users")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
  assert_eq(check.reason, "")
}

///|
test "CTE SELECT passes" {
  let check = @sqlcheck.check_read_only(
    "WITH big AS (SELECT * FROM orders WHERE amount > 100) SELECT * FROM big",
  )
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "multiple queries pass" {
  let check = @sqlcheck.check_read_only(
    "SELECT 1; SELECT 2; SELECT count(*) FROM users",
  )
  assert_true(check.ok)
  assert_eq(check.statements, 3)
}

///|
test "subqueries inside a query pass" {
  let check = @sqlcheck.check_read_only(
    "SELECT * FROM users WHERE id IN (SELECT user_id FROM orders)",
  )
  assert_true(check.ok)
}

///|
test "semicolon inside a string literal does not split" {
  let check = @sqlcheck.check_read_only("SELECT 'a;b' FROM users")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "trailing semicolon is fine" {
  let check = @sqlcheck.check_read_only("SELECT 1;")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "DELETE is rejected at statement 1" {
  let check = @sqlcheck.check_read_only("DELETE FROM users")
  assert_true(!check.ok)
  assert_eq(check.statements, 1)
  assert_true(check.reason.contains("statement 1"))
}

///|
test "INSERT is rejected" {
  let check = @sqlcheck.check_read_only(
    "INSERT INTO users (email) VALUES ('a@b.c')",
  )
  assert_true(!check.ok)
}

///|
test "UPDATE is rejected" {
  let check = @sqlcheck.check_read_only("UPDATE users SET email = 'x'")
  assert_true(!check.ok)
}

///|
test "DROP TABLE is rejected" {
  let check = @sqlcheck.check_read_only("DROP TABLE orders")
  assert_true(!check.ok)
}

///|
test "CREATE TABLE is rejected" {
  let check = @sqlcheck.check_read_only("CREATE TABLE t (id INTEGER)")
  assert_true(!check.ok)
}

///|
test "a write statement among queries is rejected with its position" {
  let check = @sqlcheck.check_read_only("SELECT 1; DELETE FROM users")
  assert_true(!check.ok)
  assert_eq(check.statements, 2)
  assert_true(check.reason.contains("statement 2"))
}

///|
test "leading garbage identifier is rejected" {
  let check = @sqlcheck.check_read_only("SELEC * FRMO users")
  assert_true(!check.ok)
  assert_true(check.reason.contains("identifier"))
}

///|
test "empty scripts are rejected" {
  let empty = @sqlcheck.check_read_only("")
  assert_true(!empty.ok)
  assert_true(empty.reason != "")
}

///|
test "WITH must end in a query and contain only queries" {
  for
    sql in [
      "WITH ids AS (SELECT id FROM users) DELETE FROM users", "WITH a AS (SELECT 1), b AS (SELECT * FROM a) UPDATE t SET x = 1",
      "WITH a AS (SELECT 1) INSERT INTO t SELECT * FROM a", "WITH a AS (DELETE FROM users RETURNING id) SELECT * FROM a",
      "WITH a AS (SELECT 1)",
    ] {
    let check = @sqlcheck.check_read_only("SELECT 1; " + sql)
    assert_false(check.ok, msg=sql)
    assert_eq(check.statements, 2)
    assert_true(check.reason.contains("statement 2"))
  }
}

///|
test "screen full queries including aliases, comments, parameters and trailing FROM" {
  for
    sql in [
      "SELECT \"users\".\"name\", SUM(\"orders\".\"amount\") FROM \"users\" JOIN \"orders\" ON \"users\".\"id\" = +\"orders\".\"user_id\" GROUP BY \"users\".\"name\" ORDER BY 2 DESC",
      "WITH a AS (SELECT id FROM users), b AS (SELECT id FROM a) SELECT * FROM b",
      "SELECT id, amount, note FROM orders WHERE amount = ? ORDER BY id", "SELECT o.id FROM orders o JOIN users u ON o.user_id = u.id",
      "SELECT 'a'';DELETE' FROM \"orders\"; -- ; DELETE\n ", "SELECT 1 UNION SELECT 2",
    ] {
    let check = @sqlcheck.check_read_only(sql)
    assert_true(check.ok, msg=sql + ": " + check.reason)
    assert_eq(check.statements, 1)
  }
}

///|
test "malformed or over-complex queries fail closed" {
  for
    sql in [
      "SELECT",
      "SELECT FROM users",
      "SELECT * FROM",
      "SELECT 1 WHERE",
      "SELECT 1 SELECT 2",
      "SELECT 1 UPDATE users SET name = 'x'",
      "SELECT (SELECT FROM users)",
      "SELECT 1)",
      "SELECT 'a",
      "SELECT 1\u{0}",
      "SELECT " + "(".repeat(33) + "1" + ")".repeat(33),
      "SELECT " + "1,".repeat(260) + "2",
    ] {
    assert_false(@sqlcheck.check_read_only(sql).ok, msg=sql)
  }
}
