///|
/// Result of screening a script without opening a database.
pub(all) struct SqlCheck {
  /// Each non-empty statement parsed as a query in the supported subset.
  ok : Bool
  /// Number of statements examined, including the first failure.
  statements : Int32
  /// Empty on success.
  reason : String
}

///|
fn token_desc(t : @sqlparser.Token) -> String {
  match t {
    Keyword(kw) => kw.to_string()
    Identifier(name) => "identifier '\{name}'"
    other => other.to_string()
  }
}

///|
fn screen_statement(tokens : Array[@sqlparser.Token]) -> String? {
  guard tokens[0] is Keyword(Select | With) else {
    return Some("not a read-only query (starts with \{token_desc(tokens[0])})")
  }
  // Bound recursive parsing. The parser also accepts an empty projection
  // before FROM, including inside subqueries. SQLite requires a projection.
  let mut depth = 0
  let parsed : Array[@sqlparser.Token] = []
  // sqlparser requires FROM even for SQLite constant expressions. Track
  // unfinished SELECT lists per scope and supply a parser-only source at
  // clause boundaries. Never execute or return this normalized token stream.
  let projection = Array::make(33, false)
  tokens.push(Eof)
  for i, token in tokens {
    if projection[depth] &&
      token
      is (Eof
      | RParen
      | Keyword(
        From
        | Union
        | Intersect
        | Except
        | Where
        | Group
        | Order
        | Having
        | Limit,
      )) {
      if i > 0 && tokens[i - 1] is Keyword(Select | Distinct) {
        return Some("missing SELECT projection")
      }
      if !(token is Keyword(From)) {
        parsed.push(Keyword(From))
        parsed.push(Identifier("_single_row"))
      }
      projection[depth] = false
    }
    // The SQLite lexer emits StringLiteral for double-quoted names.
    // In qualified references the parser needs Identifier on both sides
    // of the dot. Leave literal values in expressions untouched.
    if token is StringLiteral(name) &&
      ((i > 0 && tokens[i - 1] is Period) || tokens[i + 1] is Period) {
      parsed.push(Identifier(name))
    } else {
      parsed.push(token)
    }
    match token {
      Keyword(Select) => {
        if projection[depth] {
          return Some("unexpected SELECT")
        }
        projection[depth] = true
      }
      LParen => {
        depth += 1
        if depth > 32 {
          return Some("query nesting exceeds 32 levels")
        }
      }
      RParen => {
        depth -= 1
        if depth < 0 {
          return Some("unmatched closing parenthesis")
        }
      }
      _ => ()
    }
  }
  if depth != 0 {
    return Some("unclosed parenthesis")
  }
  // sqlparser 0.5.2 looks ahead after a table reference. Give it an
  // explicit end token even for input without a trailing semicolon.
  let statements = @sqlparser.parse(parsed[:], dialect=@sqlparser.SQLite::{ }) catch {
    _ => return Some("invalid or unsupported read-only query")
  }
  // WITH bodies and compound operands are queries in this AST. Reject
  // extra statements even if the parser accepted them without a separator.
  match statements {
    [Query(_)] => None
    _ => Some("expected one read-only query")
  }
}

///|
/// Screen SELECT scripts with the SQLite dialect of sqlparser. This is a
/// syntax check only. Use sqlite.query for database-enforced read access.
pub fn check_read_only(sql : String) -> SqlCheck {
  if sql.length() > 65536 || sql.contains("\u{0}") {
    return {
      ok: false,
      statements: 0,
      reason: "invalid SQL length or NUL character",
    }
  }
  let tokens = @sqlparser.tokenize(sql, dialect=@sqlparser.SQLite::{ }) catch {
    e => return { ok: false, statements: 0, reason: "lex error: \{e}", }
  }
  let mut count = 0
  let statement = []
  tokens.push(Eof)
  for token in tokens {
    if token is (Semicolon | Eof) {
      if statement.is_empty() {
        continue
      }
      count += 1
      if screen_statement(statement) is Some(reason) {
        return {
          ok: false,
          statements: count,
          reason: "statement \{count}: \{reason}",
        }
      }
      statement.clear()
    } else {
      if statement.length() >= 512 {
        return {
          ok: false,
          statements: count + 1,
          reason: "statement \{count + 1}: exceeds 512 tokens",
        }
      }
      statement.push(token)
    }
  }
  if count == 0 {
    return { ok: false, statements: 0, reason: "no statements", }
  }
  { ok: true, statements: count, reason: "", }
}
