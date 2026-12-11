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
test "line comments do not split statements" {
  let check = @sqlcheck.check_read_only(
    "SELECT 1 -- ; DELETE FROM users\n; SELECT 2",
  )
  assert_true(check.ok)
  assert_eq(check.statements, 2)
}

///|
test "block comments are skipped" {
  let check = @sqlcheck.check_read_only("/* DROP TABLE users; */ SELECT 1")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "doubled quote inside a string is an escaped quote" {
  let check = @sqlcheck.check_read_only("SELECT 'it''s; fine' FROM users")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "double-quoted identifiers do not split statements" {
  let check = @sqlcheck.check_read_only("SELECT \"a;b\" FROM users")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "bracket-quoted identifiers are single tokens" {
  let check = @sqlcheck.check_read_only("SELECT [user name] FROM [users]")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "keywords are recognised regardless of case" {
  let select = @sqlcheck.check_read_only("select 1")
  assert_true(select.ok)
  let delete = @sqlcheck.check_read_only("delete from users")
  assert_true(!delete.ok)
  assert_true(delete.reason.contains("starts with Delete"))
}

///|
test "values is a keyword, not an identifier" {
  let check = @sqlcheck.check_read_only("VALUES (1)")
  assert_true(!check.ok)
  assert_true(check.reason.contains("starts with Values"))
}

///|
test "an unterminated string is a lex error" {
  let check = @sqlcheck.check_read_only("SELECT 'unterminated")
  assert_true(!check.ok)
  assert_eq(check.statements, 0)
  assert_true(check.reason.contains("unterminated string literal"))
}

///|
test "an unterminated block comment is a lex error" {
  let check = @sqlcheck.check_read_only("SELECT 1 /* unterminated")
  assert_true(!check.ok)
  assert_true(check.reason.contains("unterminated block comment"))
}

///|
test "numbers stay single tokens" {
  let check = @sqlcheck.check_read_only("SELECT 1e5, .5, 2.0 FROM t")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "only separators is not a statement" {
  let check = @sqlcheck.check_read_only(";;;")
  assert_true(!check.ok)
  assert_eq(check.statements, 0)
  assert_eq(check.reason, "no statements")
}

///|
test "non-ASCII identifiers are identifiers" {
  let check = @sqlcheck.check_read_only("用户 SELECT 1")
  assert_true(!check.ok)
  assert_true(check.reason.contains("identifier"))
}

///|
test "semicolons inside block comments and brackets stay inside one statement" {
  let block = @sqlcheck.check_read_only("SELECT 1 /* x; */")
  assert_true(block.ok)
  assert_eq(block.statements, 1)
  let bracket = @sqlcheck.check_read_only("SELECT [a;b] FROM t")
  assert_true(bracket.ok)
  assert_eq(bracket.statements, 1)
}

///|
test "operators and parameters are not mistaken for statement kinds" {
  let concat = @sqlcheck.check_read_only("SELECT a || b FROM t")
  assert_true(concat.ok)
  let param = @sqlcheck.check_read_only("SELECT * FROM t WHERE id = $id")
  assert_true(param.ok)
}

///|
test "a CRLF after the semicolon does not reject the script" {
  let one = @sqlcheck.check_read_only("SELECT 1;\r\n")
  assert_true(one.ok)
  assert_eq(one.statements, 1)
  let two = @sqlcheck.check_read_only("SELECT 1;\r\nSELECT 2\r\n")
  assert_true(two.ok)
  assert_eq(two.statements, 2)
}

///|
test "quotes inside a line comment are inert" {
  let check = @sqlcheck.check_read_only("SELECT 1 -- it's fine\n")
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}

///|
test "a line comment ends at a newline, as in SQLite" {
  // A bare CR does not end the comment, so the whole script stays commented out.
  let check = @sqlcheck.check_read_only("-- c\rSELECT 1")
  assert_true(!check.ok)
  assert_eq(check.reason, "no statements")
}

///|
test "rejection reasons keep the source spelling of an identifier" {
  let check = @sqlcheck.check_read_only("SELEC * FRMO users")
  assert_true(check.reason.contains("identifier 'SELEC'"))
}

///|
test "a WITH-prefixed write passes the gate and is left to the SQLite layer" {
  // Statement kind is decided by the first token only, which is also what the
  // previous sqlparser-based gate did. `sqlite/query_test.mbt` pins that the
  // authorizer rejects this shape at execution time.
  let check = @sqlcheck.check_read_only(
    "WITH x AS (SELECT 1) DELETE FROM users",
  )
  assert_true(check.ok)
  assert_eq(check.statements, 1)
}
