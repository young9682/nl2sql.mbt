///|
/// Immutable snapshot of the caller's allowed tables and columns.
/// Only whole-table grants have an empty column list internally.
struct ReadPolicy {
  grants : Map[String, Array[String]]
}

///|
/// Names must match the database's declared spelling. An empty policy
/// permits constant expressions but no table reads. A table grant includes
/// future columns. Use columns for a fixed set of names.
pub fn ReadPolicy::new(
  tables~ : Array[String] = [],
  columns~ : Map[String, Array[String]] = {},
) -> ReadPolicy raise QueryError {
  let grants = Map([])
  for table in tables {
    check_name(table)
    grants[table] = []
  }
  for table, names in columns {
    check_name(table)
    if names.is_empty() || grants.contains(table) {
      raise InvalidInput(
        "expected one non-empty column list per restricted table",
      )
    }
    for name in names {
      check_name(name)
    }
    grants[table] = names.copy()
  }
  { grants, }
}

///|
fn check_name(name : String) -> Unit raise QueryError {
  if name.is_empty() || name.contains("\u{0}") {
    raise InvalidInput("invalid access policy name")
  }
}

///|
/// Limit the catalog before rendering prompts. Never retain a partial
/// foreign key, including one with an unresolved destination.
pub fn ReadPolicy::restrict(
  self : ReadPolicy,
  catalog : @lib.Catalog,
) -> @lib.Catalog {
  let tables = []
  for table in catalog.schema.tables {
    if self.grants.get(table.name) is Some(allowed) {
      let columns = table.columns.filter(c => {
        allowed.is_empty() || allowed.contains(c.name)
      })
      if !columns.is_empty() {
        tables.push(@lib.Table::new(table.name, columns))
      }
    }
  }
  let schema = @lib.Schema::new(tables)
  let foreign_keys = catalog.foreign_keys.filter(key => {
    schema.find_table(key.source_table) is Some(src) &&
    schema.find_table(key.target_table) is Some(dst) &&
    key.source_columns.all(name => src.columns.any(c => c.name == name)) &&
    key.target_columns.all(target => {
      target is Some(name) && dst.columns.any(c => c.name == name)
    })
  })
  { schema, foreign_keys, }
}

///|
/// SQLite does not always report implicit join keys to its authorizer.
/// Require explicit ON expressions. Ignore strings, quoted identifiers and
/// comments. Consecutive doubled quotes close and reopen the quoted part.
fn has_implicit_join(sql : String) -> Bool {
  for s = sql[:] {
    match s {
      [] => break false
      [.. "--", .. rest] =>
        match rest.split_once("\n") {
          Some((_, tail)) => continue tail
          None => break false
        }
      [.. "/*", .. rest] =>
        match rest.split_once("*/") {
          Some((_, tail)) => continue tail
          None => break false
        }
      ['\'' | '"' | '`' | '[', .. rest] as quoted => {
        let close = if quoted.has_prefix("[") { "]"[:] } else { quoted[:1] }
        match rest.split_once(close) {
          Some((_, tail)) => continue tail
          None => break false
        }
      }
      [ch, ..] if ch.is_ascii_alphabetic() => {
        let end = s.find_by(c => !c.is_ascii_alphabetic()).unwrap_or(s.length())
        let word = s[:end].to_lower()
        if word == "using" || word == "natural" {
          break true
        }
        continue s[end:]
      }
      [_, .. rest] => continue rest
    }
  }
}

///|
fn ReadPolicy::install(
  self : ReadPolicy,
  handle : Int64,
) -> Unit raise QueryError {
  for table, columns in self.grants {
    let name = @utf8.encode(table + "\u{0}")
    let entries = if columns.is_empty() { [""] } else { columns }
    for column in entries {
      let status = allow_read(handle, name, @utf8.encode(column + "\u{0}"))
      if status != 0 {
        raise execution_error(handle, status)
      }
    }
  }
}
