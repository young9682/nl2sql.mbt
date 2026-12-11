// sqlcheck — the read-only gate for nl2sql.
//
// Token-level statement-kind checking: every semicolon-separated statement
// must start with SELECT or WITH. Only the first token of each statement is
// inspected, so a full SQL parser buys nothing for this decision. The lexer
// below therefore lives in this package and the module depends on no registry
// SQL parser.
//
// That independence is deliberate. Until v0.1.1 this gate reused
// moonbit-community/sqlparser's lexer; that package pins its transitive
// prettyprinter to 0.4.11, which calls trait methods without `extend` and so
// does not compile on MoonBit 1.0.0-rc1 ("Type Document has no method
// pretty"). Pinning prettyprinter 0.4.12 in this module's manifest only helped
// a build that already had that version resolved, so on rc1 the screening
// entry point could fail to build at all. A self-contained lexer removes the
// failure mode instead of out-voting it.

///|
/// The verdict of validating a SQL script against the read-only contract.
pub(all) struct SqlCheck {
  /// `true` only when the script lexed and every statement starts with
  /// `SELECT` or `WITH`.
  ok : Bool
  /// Number of non-empty statements found.
  statements : Int32
  /// Empty when `ok`; otherwise why the script was rejected.
  reason : String
}

///|
/// A short human-readable description of a leading token that caused a
/// rejection.
fn token_desc(t : SqlToken) -> String {
  match t {
    Keyword(name) => name
    Identifier(name) => "identifier '\{name}'"
    Literal(text) => "literal '\{text}'"
    Number(text) => "number \{text}"
    Semicolon => "';'"
    Symbol(c) => "'\{c}'"
  }
}

///|
/// Validates that `sql` is a read-only script under the SQLite dialect:
/// every semicolon-separated statement must start with `SELECT` or `WITH`.
/// Anything else — writes, DDL, identifiers, garbage — is rejected with a
/// reason naming the offending statement and token.
///
/// String literals are single tokens, so semicolons inside strings never
/// split a statement.
pub fn check_read_only(sql : String) -> SqlCheck {
  let toks = tokenize(sql) catch {
    e =>
      return { ok: false, statements: 0, reason: "lex error: \{e.message()}", }
  }
  let n = toks.length()
  let mut count = 0
  let mut start = 0
  let mut idx = 0
  while idx <= n {
    if idx == n || toks[idx] is Semicolon {
      if idx > start {
        count = count + 1
        match toks[start] {
          Keyword("Select") | Keyword("With") => ()
          Keyword(name) =>
            return {
              ok: false,
              statements: count,
              reason: "statement \{count}: not a read-only query (starts with \{name})",
            }
          t =>
            return {
              ok: false,
              statements: count,
              reason: "statement \{count}: not a read-only query (starts with \{token_desc(t)})",
            }
        }
      }
      start = idx + 1
    }
    idx = idx + 1
  }
  if count == 0 {
    return { ok: false, statements: 0, reason: "no statements", }
  }
  { ok: true, statements: count, reason: "", }
}

///|
/// One lexical token: only as much detail as the read-only gate needs.
priv enum SqlToken {
  /// A SQL keyword, named in CamelCase (`Select`, `Delete`).
  Keyword(String)
  /// A bare word that is not a keyword; reported with its source spelling.
  Identifier(String)
  /// A quoted string or quoted identifier, already unescaped.
  Literal(String)
  /// A numeric literal, kept as written.
  Number(String)
  /// The statement separator.
  Semicolon
  /// Any other single character.
  Symbol(Char)
}

///|
/// Lexical failures that leave the script unverifiable.
priv suberror LexError {
  UnterminatedString(Int32)
  UnterminatedComment(Int32)
}

///|
fn LexError::message(self : LexError) -> String {
  match self {
    UnterminatedString(offset) =>
      "unterminated string literal at offset \{offset}"
    UnterminatedComment(offset) =>
      "unterminated block comment at offset \{offset}"
  }
}

///|
/// Letters, `_`, `$`, and any non-ASCII character start an identifier, so
/// quoted-free identifiers may use the same script as their tables.
fn is_identifier_start(c : Char) -> Bool {
  c.is_ascii_alphabetic() || c == '_' || c == '$' || c.to_int() > 0x7f
}

///|
fn is_identifier_continue(c : Char) -> Bool {
  is_identifier_start(c) || c.is_ascii_digit()
}

///|
/// Uppercases ASCII letters and leaves every other character alone, so the
/// keyword table can be matched case-insensitively.
fn ascii_upper(word : String) -> String {
  let out : Array[Char] = []
  for c in word.to_array() {
    out.push(c.to_ascii_uppercase())
  }
  String::from_array(out)
}

///|
/// `DELETE` → `Delete`, the spelling used in rejection reasons.
fn keyword_name(word : String) -> String {
  let out : Array[Char] = []
  for i, c in word.to_array() {
    if i == 0 {
      out.push(c.to_ascii_uppercase())
    } else {
      out.push(c.to_ascii_lowercase())
    }
  }
  String::from_array(out)
}

///|
/// The leading word of a statement decides the verdict, so the table has to
/// cover the statements a caller may start with. A word outside it is an
/// identifier, which the gate rejects as well.
fn is_sql_keyword(upper : String) -> Bool {
  match upper {
    "ADD"
    | "ALL"
    | "ALTER"
    | "ANALYZE"
    | "AND"
    | "ASC"
    | "AS"
    | "ATTACH"
    | "BEGIN"
    | "BETWEEN"
    | "BY"
    | "CASE"
    | "CAST"
    | "CHECK"
    | "COLLATE"
    | "COLUMN"
    | "COMMIT"
    | "CONSTRAINT"
    | "CREATE"
    | "CROSS"
    | "CURRENT_DATE"
    | "CURRENT_TIME"
    | "CURRENT_TIMESTAMP"
    | "DEFAULT"
    | "DELETE"
    | "DESC"
    | "DETACH"
    | "DISTINCT"
    | "DROP"
    | "ELSE"
    | "END"
    | "EXCEPT"
    | "EXISTS"
    | "EXPLAIN"
    | "FALSE"
    | "FILTER"
    | "FOREIGN"
    | "FROM"
    | "FULL"
    | "GLOB"
    | "GROUP"
    | "HAVING"
    | "IF"
    | "INDEX"
    | "IN"
    | "INNER"
    | "INSERT"
    | "INTERSECT"
    | "INTO"
    | "IS"
    | "JOIN"
    | "KEY"
    | "LEFT"
    | "LIKE"
    | "LIMIT"
    | "MATERIALIZED"
    | "NOT"
    | "NULL"
    | "OFFSET"
    | "ON"
    | "OR"
    | "ORDER"
    | "OUTER"
    | "OVER"
    | "PARTITION"
    | "PRAGMA"
    | "PRIMARY"
    | "RECURSIVE"
    | "REFERENCES"
    | "RELEASE"
    | "RENAME"
    | "REPLACE"
    | "RETURNING"
    | "RIGHT"
    | "ROLLBACK"
    | "SAVEPOINT"
    | "SELECT"
    | "SET"
    | "TABLE"
    | "THEN"
    | "TRIGGER"
    | "TRUE"
    | "TRUNCATE"
    | "UNION"
    | "UNIQUE"
    | "UPDATE"
    | "USING"
    | "VACUUM"
    | "VALUES"
    | "VIEW"
    | "WHEN"
    | "WHERE"
    | "WINDOW"
    | "WITH" => true
    _ => false
  }
}

///|
fn canonical_keyword(word : String) -> String? {
  if is_sql_keyword(ascii_upper(word)) {
    Some(keyword_name(word))
  } else {
    None
  }
}

///|
/// `true` when a numeric literal starts at `i`: a digit, or a `.` followed by a
/// digit so `.5` stays one token.
fn starts_number(chars : Array[Char], i : Int32) -> Bool {
  let c = chars[i]
  if c.is_ascii_digit() {
    true
  } else {
    c == '.' && i + 1 < chars.length() && chars[i + 1].is_ascii_digit()
  }
}

///|
/// Scope: this lexer decides statement kind only. It does not normalize or
/// case-fold identifiers, does not nest block comments, and ends a `--` comment
/// at `'\n'` exactly as SQLite does, so a bare `'\r'` does not end one. Anything
/// it cannot lex fails closed instead of guessing.
/// Splits `sql` into tokens, dropping whitespace and comments. A quoted run is
/// one token, so a semicolon inside a string never splits a statement, and a
/// doubled quote inside a string is an escaped quote rather than its end.
fn tokenize(sql : String) -> Array[SqlToken] raise LexError {
  let chars = sql.to_array()
  let n = chars.length()
  let tokens : Array[SqlToken] = []
  let mut i = 0
  while i < n {
    let c = chars[i]
    if c.is_whitespace() {
      i = i + 1
    } else if c == '-' && i + 1 < n && chars[i + 1] == '-' {
      // Line comment: everything up to the newline that ends it.
      while i < n && chars[i] != '\n' {
        i = i + 1
      }
    } else if c == '/' && i + 1 < n && chars[i + 1] == '*' {
      let start = i
      i = i + 2
      let mut closed = false
      while i + 1 < n {
        if chars[i] == '*' && chars[i + 1] == '/' {
          i = i + 2
          closed = true
          break
        }
        i = i + 1
      }
      if !closed {
        raise UnterminatedComment(start)
      }
    } else if c == ';' {
      tokens.push(Semicolon)
      i = i + 1
    } else if c == '\'' || c == '"' || c == '`' {
      let start = i
      let quote = c
      let text : Array[Char] = []
      i = i + 1
      let mut closed = false
      while i < n {
        let ch = chars[i]
        if ch == quote {
          if i + 1 < n && chars[i + 1] == quote {
            text.push(quote)
            i = i + 2
          } else {
            i = i + 1
            closed = true
            break
          }
        } else {
          text.push(ch)
          i = i + 1
        }
      }
      if !closed {
        raise UnterminatedString(start)
      }
      tokens.push(Literal(String::from_array(text)))
    } else if c == '[' {
      // SQLite also accepts `[name]` for identifiers.
      let start = i
      let text : Array[Char] = []
      i = i + 1
      let mut closed = false
      while i < n {
        if chars[i] == ']' {
          i = i + 1
          closed = true
          break
        }
        text.push(chars[i])
        i = i + 1
      }
      if !closed {
        raise UnterminatedString(start)
      }
      tokens.push(Identifier(String::from_array(text)))
    } else if is_identifier_start(c) {
      let text : Array[Char] = []
      while i < n && is_identifier_continue(chars[i]) {
        text.push(chars[i])
        i = i + 1
      }
      let word = String::from_array(text)
      match canonical_keyword(word) {
        Some(name) => tokens.push(Keyword(name))
        None => tokens.push(Identifier(word))
      }
    } else if starts_number(chars, i) {
      let text : Array[Char] = []
      if c == '.' {
        text.push(c)
        i = i + 1
      }
      while i < n && chars[i].is_ascii_digit() {
        text.push(chars[i])
        i = i + 1
      }
      if i < n && chars[i] == '.' {
        text.push('.')
        i = i + 1
        while i < n && chars[i].is_ascii_digit() {
          text.push(chars[i])
          i = i + 1
        }
      }
      if i < n && (chars[i] == 'e' || chars[i] == 'E') {
        // Only take the exponent when a digit follows, so `1e` stays `1` + `e`.
        let mut probe = i + 1
        if probe < n && (chars[probe] == '+' || chars[probe] == '-') {
          probe = probe + 1
        }
        if probe < n && chars[probe].is_ascii_digit() {
          text.push(chars[i])
          i = i + 1
          if i < n && (chars[i] == '+' || chars[i] == '-') {
            text.push(chars[i])
            i = i + 1
          }
          while i < n && chars[i].is_ascii_digit() {
            text.push(chars[i])
            i = i + 1
          }
        }
      }
      tokens.push(Number(String::from_array(text)))
    } else {
      tokens.push(Symbol(c))
      i = i + 1
    }
  }
  tokens
}
