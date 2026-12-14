///|
async test "authorization limits assessment, prompts, retries, and result metadata" {
  let policy = Some(@sqlite.ReadPolicy::new(columns={ "orders": ["amount"] }))
  let mut calls = 0
  let answer = @planner.ask(
    fixture,
    "Total order amount?",
    (_, input) => {
      calls += 1
      assert_false(input.contains("receipt"))
      assert_false(input.contains("users"))
      if calls == 1 {
        return (
          #|{"plan":{"from_table":"orders","select":[["Sum",{"table":"orders","column":"cost"}]],"joins":[],"filters":[],"group_by":[],"order_by":[]}}
        )
      }
      (
        #|{"plan":{"from_table":"orders","select":[["Sum",{"table":"orders","column":"amount"}]],"joins":[],"filters":[],"group_by":[],"order_by":[]}}
      )
    },
    policy~,
    assess=Some((catalog, _) => {
      assert_true(catalog.schema.find_table("users") is None)
      assert_true(catalog.foreign_keys.is_empty())
      "{\"supported\":true}"
    }),
    retry_invalid=true,
  )
  guard answer is Queried(evidence) else { fail("expected totals") }
  assert_eq(calls, 2)
  assert_eq(evidence.result.rows, [[Real(70.0)]])
  assert_eq(evidence.catalog.schema.tables.map(t => t.name), ["orders"])
  assert_eq(evidence.catalog.schema.tables[0].columns.map(c => c.name), [
    "amount",
  ])
}

///|
test "standalone plan execution restricts even a caller-supplied full catalog" {
  let catalog = @sqlite.read_catalog(fixture)
  let policy = Some(@sqlite.ReadPolicy::new(columns={ "orders": ["amount"] }))
  let payload =
    #|{"plan":{"from_table":"orders","select":[["Column",{"table":"orders","column":"note"}]],"joins":[],"filters":[],"group_by":[],"order_by":[]}}
  let answer = @planner.execute_reply(
    "sqlite/fixtures/missing.db",
    catalog,
    payload,
    policy~,
  ) catch {
    @plan.PlanError::UnknownColumn(_) => NoAnswer("hidden")
    err => raise err
  }
  assert_true(answer is NoAnswer("hidden"))
}
