# nl2sql

[![ci](https://github.com/young9682/nl2sql.mbt/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/young9682/nl2sql.mbt/actions/workflows/ci.yml?query=branch%3Amain)

`nl2sql` is a MoonBit library and Native CLI for asking natural-language questions about local SQLite data. It validates a structured query plan against the database catalog, compiles it to parameterized SQL, and returns the executed SQL, bindings, and typed rows as evidence.

项目以 Native SQLite 库和 CLI 为主要验收路径。也可查看下游项目接入、真实模型对照评测和 Node.js 上的 WASM 演示。

## v0.2.0 SQL 筛查与访问策略

[GitHub Release](https://github.com/young9682/nl2sql.mbt/releases/tag/v0.2.0) · [Mooncakes 0.2.0](https://mooncakes.io/docs/young9682/nl2sql@0.2.0) · [验收补充说明](验收补充说明.md) · [rc3 快速复现](#安装指定工具链) · [独立安装](#从-mooncakes-独立安装并查询) · [Native 权限 API](#native-read-policies)

**12 月 27 日，[`main` 快照 `2932009`](https://github.com/young9682/nl2sql.mbt/tree/293200943038cdd9304f305c816b3f6a30d73252) 在 [Ubuntu 26.04.1 CI](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310) 上通过全部 27 步。** 编译器为 [`moonc v1.0.0-rc3+59b6157b9`](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:5:1)，四个目标均通过 [`--deny-warn` 检查](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:12:1)。独立项目从 [Mooncakes 安装 `0.2.0`](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:20:1)。无需 API Key 即可运行以下三个示例。[安装工具链](#安装指定工具链) · [测试结果](#验收证据)

```bash
# 在仓库根目录执行
moon update
moon build
moon run cmd/main
moon run --quiet --target native cmd/nl2sql -- --demo
moon run --quiet --target native cmd/nl2sql -- --demo large-order-id
```

筛查示例放行 `WITH … SELECT`、拒绝 `WITH … DELETE`。两个 CLI 示例分别返回林 50、Sam 20 和十进制字符串 `9007199254740993`。

### 12 月新增贡献

11 月已有结构化查询计划、参数绑定和只读执行。12 月增加了语法树检查和表列授权。以消费汇总为例，应用可以允许按金额求和，同时禁止查询订单备注或用备注筛选订单。

| 能力 | 11 月基线 | 12 月改动与验证 |
| --- | --- | --- |
| SQL 筛查 | 只检查语句起始关键字，无法区分 `WITH` 后的读写操作 | [解析查询语法树](https://github.com/young9682/nl2sql.mbt/commit/2abd02296bc59fecfd65d66a844c8589699d1000)，允许 `WITH … SELECT`，拒绝 `WITH … DELETE` 和缺少投影列的查询。[筛查日志](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:10:1) |
| Native 读取权限 | SQLite 只读连接阻止写入，调用方无法按列授权 | [新增 `ReadPolicy`](https://github.com/young9682/nl2sql.mbt/commit/01bfc324817afb61a8aa167000371b586a969766)，按表和列限制读取。[独立项目](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:20:1) 验证读取备注、按备注筛选和统计未授权表均被拒绝。 |
| 规划器与 CLI | 规划器使用完整的数据库结构 | [生成、重试和执行使用同一策略](https://github.com/young9682/nl2sql.mbt/commit/d97506d485fc0be49d04aeae2d31c5173e30297a)。[CLI 对照](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:17:1) 验证消费汇总成功，查询未授权的订单号返回 `query_rejected`。 |
| 实际接入 | 已有库存查询示例 | [新增跨地区补货场景](https://github.com/young9682/nl2sql.mbt/commit/b20524ea31d769ff505fc356cea0f634309b933c)。[库存测试](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:18:1) 核对补货结果、四条越权查询和数据库内容。 |

[完整差异 `8b12723…2932009`](https://github.com/young9682/nl2sql.mbt/compare/8b127239a38cd6ed28cb81f211185992d3f58fad...293200943038cdd9304f305c816b3f6a30d73252) 从 11 月最后一次合并算至 12 月 27 日，共 42 笔非合并提交。另有 [rc1 构建修复](https://github.com/young9682/nl2sql.mbt/pull/22) 和 [发布包安装验证](https://github.com/young9682/nl2sql.mbt/pull/31)。代码统计范围及复核命令见[验收补充说明](验收补充说明.md)。

### SQL 筛查为何采用 AST

[12 月 11 日的实验分支](https://github.com/young9682/nl2sql.mbt/commit/633b728f7e8544da4d8a3750c7fd72d5722310eb) 用自研词法器移除了 SQL 解析依赖，以降低 rc1 构建受依赖版本影响的风险。它按分号分隔语句，再检查首个关键字。这样能识别直接以 `DELETE` 开头的写操作，却无法仅凭 `WITH` 区分后续的查询与删除，也无法识别 `SELECT FROM users` 缺少投影列。

[`v0.2.0` 采用的实现](https://github.com/young9682/nl2sql.mbt/commit/2abd02296bc59fecfd65d66a844c8589699d1000) 使用 `sqlparser@0.5.2` 构建抽象语法树（AST），要求每条非空语句都解析为一个查询。代价是需要在 [moon.mod](moon.mod) 中显式约束 `prettyprinter@0.4.12` 以兼容 rc1，并接受[语法覆盖范围](#known-limitations-m1)的限制。例如，合法的递归 CTE 也可能被拒绝。CI 在指定编译器上构建完整模块并运行筛查示例，验证结果见[验收补充说明](验收补充说明.md)。

语法筛查允许多条各自合法的只读查询。真正访问数据库时，[Native 执行器](#native-sqlite-api)只接受单条查询，通过 SQLite 只读连接及授权回调限制访问。表列权限由调用方传入的 [`ReadPolicy`](#native-read-policies) 决定。

### 验收证据

**合并后 Ubuntu CI**　[PR #37](https://github.com/young9682/nl2sql.mbt/pull/37) 合入 `main` 后，[第 80 次 CI 运行](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310) 使用 rc3 验证了以下项目。四目标严格检查适用于发布后的 `main`。复现时请[检出本次快照](验收补充说明.md#无密钥快速复现)。

| 检查项 | `2932009` 的结果 |
| --- | --- |
| [完整构建](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:9:1) 与 [SQL 筛查](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:10:1) | `moon build` 完成 103 个任务。放行 `WITH … SELECT`，拒绝 `WITH … DELETE` 和 `SELECT FROM users`。 |
| [四目标严格检查](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:12:1) | `moon check --target native,wasm,wasm-gc,js --deny-warn` 通过，编译器警告从 10 条降至 0 条。 |
| [Native](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:13:1)、[CLI](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:17:1) 与 [库存](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:18:1) | Native 79/79，库存 5/5。订单号 `9007199254740993` 精确返回，限制列访问后查询被拒绝。 |
| [开发题集](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:14:1) 与 [博物馆题集](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:15:1) | 结构化计划和直接 SQL 各通过 8/8 和 20/20，均无误拒答。[固定回复回放说明](#ci-fixture-replays) |
| [源码接入](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:19:1) 与 [Mooncakes 安装](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:20:1) | 两个独立项目均通过参数化查询，拒绝三条越权查询，数据库 SHA-256 不变。 |
| [Wasm](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:21:1)、[WasmGC 和 JS](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:23:1)、[Node.js 演示](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:24:1) | 三个编译目标各 29/29，Node.js 演示 3/3。 |

**Windows x64 复测**　同版 rc3 在合并前的 [`796b484`](https://github.com/young9682/nl2sql.mbt/tree/796b4849c9fcac27b0eb238180cb3182115951f9) 上得到相同的测试计数。原始 `v0.2.0` 标签的 Native 78/78、库存 4/4、Wasm 29/29。两份源码的两套固定回复回放均通过。[本地日志摘录](docs/acceptance/moonbit-rc3/windows.log) · [复现命令](验收补充说明.md#无密钥快速复现)

**历史 rc1 记录**　两次 Ubuntu 26.04 CI 均使用 MoonBit `1.0.0-rc1+3c0520448`，通过完整构建、`moon run cmd/main` 和无密钥 Native CLI 演示。最后一列为独立项目实际从 Mooncakes 安装的版本。

| 验证阶段 | Ubuntu CI | Native | 独立库存项目 | Wasm 核心 | Node.js | Mooncakes 安装版本 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| 发布时 · [`v0.2.0` 源码 `0a3b741`](https://github.com/young9682/nl2sql.mbt/tree/0a3b74192cfb7f3943b8689fcaa4e9d72eb53d08) | [26 步通过](https://github.com/young9682/nl2sql.mbt/actions/runs/49320589235/job/151762440921) | 78/78 | 4/4 | 29/29 | 3/3 | [`0.1.1`](https://github.com/young9682/nl2sql.mbt/actions/runs/49320589235/job/151762440921#step:20:1) |
| 发布后 · [`main` 快照 `2837bf1`](https://github.com/young9682/nl2sql.mbt/tree/2837bf1aebfe56b167d15f5ef884a77576c7395f) | [26 步通过](https://github.com/young9682/nl2sql.mbt/actions/runs/50594560398/job/156115588623) | 79/79 | 5/5 | 29/29 | 3/3 | [`0.2.0`](https://github.com/young9682/nl2sql.mbt/actions/runs/50594560398/job/156115588623#step:20:1) |

[PR #33](https://github.com/young9682/nl2sql.mbt/pull/33) 为[大整数订单号 CLI](https://github.com/young9682/nl2sql.mbt/actions/runs/50594560398/job/156115588623#step:17:1) 和[库存完整结果与截断](https://github.com/young9682/nl2sql.mbt/actions/runs/50594560398/job/156115588623#step:18:1) 各增加一项测试。该 PR 没有改动查询实现或样例数据库。[复现发布后的回归测试](验收补充说明.md#发布后的两项回归检查) · [逐条运行两个示例](#补货清单和大整数订单号)

- **独立安装**　[从 Mooncakes 安装 `0.2.0` 并复现参数化查询](#从-mooncakes-独立安装并查询)。
- **第三方用户目录审计**　Windows x64 上可直接运行 [fork `545875f` 的校验脚本](https://github.com/young9682/sqlc_gen_moonbit/blob/545875fece49cadd8d918df7fb0ce562065e3603/examples/sqlite_native/verify-nl2sql.ps1)。脚本使用 rc3 和 Mooncakes `0.2.0`，无需修改检出的文件。仅返回 ID 和姓名，直接读取邮箱、按邮箱筛选均被拒绝。[复现命令](#user-directory-audit-in-sqlc_gen_moonbit) · [查询、结果与校验和](docs/acceptance/moonbit-rc3/sqlc-audit.json)

### 安装指定工具链

使用 MoonBit `1.0.0-rc3+59b6157b9` 和 SQLite 3.37 或更高版本。以下命令适用于干净的 Ubuntu 环境，安装脚本使用[国内下载站](https://www.moonbitlang.cn/download/)。已有对应版本可跳过安装。也可将脚本地址换成 [CI 使用的国际站](https://cli.moonbitlang.com/install/unix.sh)。

```bash
sudo apt-get update
sudo apt-get install -y git curl unzip build-essential libsqlite3-dev libssl-dev python3
curl -fsSL --retry 3 https://cli.moonbitlang.cn/install/unix.sh | bash -s -- '1.0.0-rc3+59b6157b9'
export PATH="$HOME/.moon/bin:$PATH"
moon version --all
```

确认输出包含 `moonc v1.0.0-rc3+59b6157b9`。Windows x64 可从国内站下载 [rc3 工具链](https://cli.moonbitlang.cn/binaries/1.0.0-rc3%2B59b6157b9/moonbit-windows-x86_64.zip) 和 [对应 core](https://cli.moonbitlang.cn/cores/core-1.0.0-rc3%2B59b6157b9.zip)，并准备 [MSVC 和 Windows SDK](#native-cli-demo)。

### 从 v0.2.0 标签复现

安装上面的 rc3 后，以下 Bash 命令检出发布标签，预期 Native 78/78、独立库存项目 4/4。演示使用固定模型回复和真实 SQLite 查询，无需 API Key。

```bash
git clone --branch v0.2.0 --depth 1 https://github.com/young9682/nl2sql.mbt.git nl2sql-v0.2.0
cd nl2sql-v0.2.0
unset NL2SQL_ENDPOINT NL2SQL_MODEL NL2SQL_API_KEY OPENAI_API_KEY
moon update
moon build
moon run cmd/main
moon test --target native
moon test --target wasm
moon run --quiet --target native cmd/nl2sql -- --policy examples/spend-policy.json --demo
python3 examples/inventory-report/verify.py
moon run --quiet --target native cmd/eval -- --fixture
moon run --quiet --target native cmd/eval -- --fixture --holdout
```

- **SQL 筛查**　`WITH … SELECT` 通过，`WITH … DELETE` 和缺少投影列的 `SELECT FROM users` 被拒绝。筛查使用语法树，支持范围见 [SQL screening](#known-limitations-m1)。
- **消费汇总**　[示例策略](examples/spend-policy.json)只开放 `users.id`、`users.name`、`orders.user_id` 和 `orders.amount`。输出为林 50、Sam 20，`context` 只包含这四列及连接它们的外键。
- **独立库存项目**　[合成仓库数据](examples/inventory-report/warehouse.sql)在两个地区复用 SKU。补货阈值为 5 时只返回 Notebook 0 和 Eraser 5。验证脚本先确认四条对照查询可执行，再检查策略能拒绝读取成本、按成本筛选、读取全部产品列和统计供应商数量，并比对两个数据库的原始字节。

### 补货清单和大整数订单号

以下示例在仓库根目录运行，无需模型或 API Key。使用 `v0.2.0` 标签也能复现实例输出。新增的自动断言位于发布后的[库存测试](examples/inventory-report/report_wbtest.mbt)和 [CLI 测试](cmd/nl2sql/main_wbtest.mbt)。

**补货清单**　使用 `orders.db` 内的库存表，补货阈值为 20。下面两次运行只改变最大返回行数。

```bash
(
  cd examples/inventory-report
  moon run --quiet --target native . -- ../../sqlite/fixtures/orders.db 20 10
  moon run --quiet --target native . -- ../../sqlite/fixtures/orders.db 20 1
)
```

| 最大行数 | 按顺序返回的地区、商品和数量 | `status` | `inventory.truncated` |
| ---: | --- | --- | --- |
| 10 | east / Tea / 5，west / Coffee / 16 | `complete` | `false` |
| 1 | east / Tea / 5 | `partial` | `true` |

**大整数订单号**　先在未配置表列限制的情况下按金额查询。SQL 中的 `?` 绑定 `[["Real", 42.5]]`，结果为 `ok`，唯一的单元格为 `["Integer", "9007199254740993"]`。订单号超过 JavaScript 的安全整数范围，JSON 用十进制字符串保留全部数字。

```bash
moon run --quiet --target native cmd/nl2sql -- --demo large-order-id
```

再单独运行同一用例并启用消费汇总策略。策略未开放 `orders.id`，预期为 `query_rejected`，不返回 `result`，退出码为 `1`。

```bash
moon run --quiet --target native cmd/nl2sql -- --policy examples/spend-policy.json --demo large-order-id
```

结构化计划和直接 SQL 的固定回复回放各通过开发题集 8/8、博物馆题集 20/20。真实模型结果见 [M3 报告](eval/live-model-report.md)。安装 Node.js 24.2 或更高版本后可继续复现 [WasmGC 和 JS 演示](#wasm-demo)。

### 从 Mooncakes 独立安装并查询

以下命令从 [`2932009`](https://github.com/young9682/nl2sql.mbt/tree/293200943038cdd9304f305c816b3f6a30d73252) 复制调用代码和样例数据库，在源码目录外创建独立项目。`examples/rc1-consumer` 沿用原目录名，运行时使用上面安装的 rc3。库由 `moon add` 安装，`moon tree` 必须显示精确版本，且该依赖行不能出现本地工作区标记。[Ubuntu 安装日志](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:20:1)

```bash
(
  set -eo pipefail
  scratch="$(mktemp -d)"
  git clone https://github.com/young9682/nl2sql.mbt.git "$scratch/source"
  cd "$scratch/source"
  git checkout --detach 293200943038cdd9304f305c816b3f6a30d73252
  moon update
  consumer="$scratch/registry-consumer"
  moon new "$consumer" --user young9682 --name registry-consumer
  cp examples/rc1-consumer/{moon.pkg,main.mbt} "$consumer/cmd/main/"
  cp sqlite/fixtures/orders.db "$consumer/"
  cd "$consumer"
  unset NL2SQL_ENDPOINT NL2SQL_MODEL NL2SQL_API_KEY OPENAI_API_KEY
  moon add young9682/nl2sql@0.2.0
  moon tree | tee tree.txt
  grep -Eq 'young9682/nl2sql -> young9682/nl2sql@0\.2\.0$' tree.txt
  before="$(sha256sum orders.db)"
  moon run --quiet --target native cmd/main
  test "$before" = "$(sha256sum orders.db)"
  echo 'SQLite SHA-256 unchanged'
)
```

筛查放行普通和带 `WITH` 的 `SELECT`，拒绝两种 `DELETE`。绑定实数 `42.5` 后，未限制列的查询返回整数订单号 `9007199254740993`、实数 `42.5` 和 `NULL` 备注。启用 `ReadPolicy` 后仅可见 `orders.id` 与 `orders.amount`。读取备注、按备注筛选、统计用户数这三条 SQL 均先在无策略时返回数据，再在启用策略时触发 `QueryError::Rejected`。

<a id="v011-修复与验收复现"></a>

### rc1 兼容修复记录

`v0.1.0` 因 `sqlparser@0.5.2` 引入的 `prettyprinter@0.4.11` 在 rc1 构建失败。`v0.1.1` 将其约束到 `0.4.12`，恢复完整构建与筛查入口。[修复 PR](https://github.com/young9682/nl2sql.mbt/pull/22) · [修复前日志](docs/acceptance/moonbit-rc1/before.log) · [修复后日志](docs/acceptance/moonbit-rc1/after.log) · [v0.1.1 原版复现步骤](https://github.com/young9682/nl2sql.mbt/blob/v0.2.0/README.md#v011-修复与验收复现)

## Native CLI demo

Use the MoonBit compiler `v1.0.0-rc3+59b6157b9` used by CI. On Ubuntu, install a C compiler, `libsqlite3-dev`, and `libssl-dev`. On Windows, install the MSVC C++ build tools and Windows SDK. Catalog inspection requires SQLite 3.37 or later.

From a fresh checkout, run the commands below from the repository root. After the dependencies resolve, the demo replays a fixed model reply and executes a real read-only query on the bundled SQLite database without an endpoint or API key.

```bash
moon version --all
moon update
unset NL2SQL_ENDPOINT NL2SQL_MODEL NL2SQL_API_KEY OPENAI_API_KEY
moon run --quiet --target native cmd/nl2sql -- --demo
```

In PowerShell, replace the `unset` line with the following command.

```powershell
Remove-Item Env:NL2SQL_ENDPOINT, Env:NL2SQL_MODEL, Env:NL2SQL_API_KEY, Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
```

The JSON includes the executed `sql`, bound `params`, typed `result` rows, and the schema and foreign keys in `context`. Use the arguments below after the `--` separator to check the main result states. CI checks the [default totals](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:16:1), then verifies the [policy-limited result and denial exit code](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:17:1).

| Arguments | Status | Expected result |
| --- | --- | --- |
| `--demo` | `ok` | Total spend for `林` is 50 and for `Sam` is 20. |
| `--demo large-order-id` | `ok` | The order for 42.5 has ID `9007199254740993`, encoded as an integer with a decimal string payload. |
| `--demo empty-dataset-result` | `empty` | No order amount exceeds 1000. |
| `--max-rows 1 --demo spend-by-user` | `truncated` | One row for `林`, with `result.truncated` set to `true`. |
| `--demo unanswerable-profit` | `no_answer` | The replayed reply explains that the database lacks costs. |

Argument and execution errors return an error status and a nonzero exit code. Use `--demo CASE_ID` with any ID in the fixed question set. [Fixture questions and expected rows](eval/questions.json)

### Live queries

Set `NL2SQL_ENDPOINT` to the full Chat Completions URL, `NL2SQL_MODEL` to the model identifier, and `NL2SQL_API_KEY` if the endpoint requires a bearer token. Pass an existing SQLite file and a question.

```bash
moon run --quiet --target native cmd/nl2sql -- --db sqlite/fixtures/orders.db "What did each user spend?"
```

The live CLI checks whether the schema contains the data needed by the question. A refusal returns `no_answer` before planning or executing a data query.

## Native SQLite API

Import `young9682/nl2sql/sqlite` in a Native package. Each `query` call opens its own read-only connection to an existing local SQLite file. The API binds values by SQLite parameter index and returns columns and typed cells in result order.

```moonbit
let result = @sqlite.query(
  "sqlite/fixtures/orders.db",
  "SELECT id, amount FROM orders WHERE user_id = ? ORDER BY id",
  params=[Integer(1L)],
  max_rows=10,
)
```

The default limits are 100 returned rows and five seconds of query work. The SQLite adapter accepts a single read query, applies an authorizer, and blocks attached databases, extension loading, and virtual tables. SQL text is limited to 64 KiB, and SQLite's value/row size limit is 1 MiB. The time limit interrupts SQLite work and is checked between rows. `truncated` is true when an additional row exists beyond the limit.

Use `@sqlite.read_catalog(path)` to inspect the main database's regular tables, columns, and declared foreign keys. The catalog is read in one SQLite statement and preserves composite key order. Catalog inspection requires SQLite 3.37 or later. Linux builds use SQLite development headers and libraries (`libsqlite3-dev` on Ubuntu). Windows uses MSVC and the SDK's `winsqlite3`.

Run `moon test --target native` from the repository root to exercise the fixture. The fixture definition is available in [orders.sql](sqlite/fixtures/orders.sql).

### Native read policies

Pass a policy to each call that needs restrictions. The host application chooses the policy. A caller with direct file access or control over the CLI arguments can omit it. This API assumes a trusted schema and provides table and column permissions only. It does not implement user authentication, row filtering or inference protection.

```moonbit
let policy = Some(@sqlite.ReadPolicy::new(
  tables=["users"],
  columns={ "orders": ["user_id", "amount"] },
))
let catalog = @sqlite.read_catalog("sqlite/fixtures/orders.db", policy~)
let totals = @sqlite.query(
  "sqlite/fixtures/orders.db",
  "SELECT SUM(amount) FROM orders WHERE user_id = ?",
  params=[Integer(1L)],
  policy~,
)
```

The CLI accepts `--policy FILE` before either `--demo` or `--db`. The equivalent JSON for the example above is `{"users":"*","orders":["user_id","amount"]}`. Use exact declared names. A whole-table grant includes future columns. A non-empty list grants only the named columns. An empty object denies all table reads. Omitting the policy preserves the original read-only behavior.

`@planner.ask(..., policy~)` filters the catalog before assessment, generation, retries and filter review. It omits foreign keys if any endpoint is hidden. The final query and category lookups use the same policy. When calling `execute_reply` separately, pass the policy again. The user's question and model-generated text are not redacted.

The [SQLite authorizer](https://www.sqlite.org/c3ref/set_authorizer.html) checks resolved reads during preparation. A grant also permits table counts. Use explicit `JOIN ... ON` with authorized keys on both sides. Restricted queries reject `NATURAL` and `USING` because SQLite can omit implicit join keys from its callbacks. A rejected read raises `QueryError::Rejected`. The Wasm demo does not implement these Native grants.

## Independent MoonBit integration

The inventory report is a separate MoonBit module that imports `young9682/nl2sql/sqlite` to find low-stock products. With the Native CLI prerequisites and Python 3 installed, run the same verification as CI from the repository root. [Native CLI prerequisites](#native-cli-demo)

```bash
moon update
python3 examples/inventory-report/verify.py
```

On Windows, use `python` if that is your Python 3 command. The verifier builds the inventory module in a temporary workspace against the current checkout, clears model settings and checks the complete and partial CLI reports at a threshold of 20. The module tests also cover write rejection and scoped reads. A second warehouse database exercises four denied queries against successful controls. The verifier compares both database files byte for byte before and after the checks. [Module and workspace setup](examples/inventory-report/README.md)

<a id="sql-screening-and-sqlite-from-a-fresh-rc1-consumer"></a>

### SQL screening and SQLite from a fresh rc3 consumer

To test the library from source, run these commands from a full clone containing [`2932009`](https://github.com/young9682/nl2sql.mbt/tree/293200943038cdd9304f305c816b3f6a30d73252). The workspace pairs the [consumer](examples/rc1-consumer/main.mbt) with the library from that snapshot. To test the published package separately, follow the [Mooncakes instructions](#从-mooncakes-独立安装并查询).

```bash
(
  set -eo pipefail
  snapshot=293200943038cdd9304f305c816b3f6a30d73252
  scratch="$(mktemp -d)"
  mkdir "$scratch/nl2sql" "$scratch/consumer"
  git archive "$snapshot" | tar -xf - -C "$scratch/nl2sql"
  cp "$scratch/nl2sql"/examples/rc1-consumer/{moon.mod,moon.pkg,main.mbt} "$scratch/consumer/"
  cp "$scratch/nl2sql/sqlite/fixtures/orders.db" "$scratch/consumer/"
  printf 'members = ["nl2sql", "consumer"]\n' > "$scratch/moon.work"
  cd "$scratch/consumer"
  unset NL2SQL_ENDPOINT NL2SQL_MODEL NL2SQL_API_KEY OPENAI_API_KEY
  moon update
  moon tree
  before="$(sha256sum orders.db)"
  moon build --target native .
  moon run --quiet --target native .
  test "$before" = "$(sha256sum orders.db)"
  echo 'SQLite SHA-256 unchanged'
)
```

Here `moon tree` identifies the sibling checkout as a workspace member. The unrestricted query binds `Real(42.5)` and returns the three typed values below. The scoped query exposes only the first two columns. Each denied statement must succeed on the same fixture without the policy.

```text
Accepted SELECT and rejected DELETE, both with and without WITH
{"columns":["id","amount","note"],"rows":[[["Integer","9007199254740993"],["Real",42.5],["Null"]]],"truncated":false}
ReadPolicy allowed orders.id and orders.amount
Control passed, policy rejected: SELECT note FROM orders
Control passed, policy rejected: SELECT amount FROM orders WHERE note IS NOT NULL
Control passed, policy rejected: SELECT count(*) FROM users
SQLite SHA-256 unchanged
```

### User-directory audit in sqlc_gen_moonbit

The [public fork](https://github.com/young9682/sqlc_gen_moonbit/commit/545875fece49cadd8d918df7fb0ce562065e3603) extends [mizchi's Native SQLite example](https://github.com/mizchi/sqlc_gen_moonbit/tree/8fa8213b1b4eb33325e5c5045d330daf11eade2d/examples/sqlite_native). Its generated API creates Alice and Bob, updates Alice and deletes Bob. The [audit](https://github.com/young9682/sqlc_gen_moonbit/blob/545875fece49cadd8d918df7fb0ce562065e3603/examples/sqlite_native/app/audit.mbt) uses `young9682/nl2sql@0.2.0` from Mooncakes and a fixed planner reply. Only `users.id` and `users.name` are visible. Binding integer `1` to `id >= ?` returns just ID 1 and Alice Smith. Both projecting `email` and filtering on `email IS NOT NULL` succeed without the policy and are rejected with it.

On Windows x64, open PowerShell 7.4 or later in an MSVC developer environment with Git, the Windows SDK and [MoonBit `1.0.0-rc3+59b6157b9`](#安装指定工具链). When prompted, enter the SQLite SDK directory containing `include/sqlite3.h`, `lib/sqlite3.lib` and `bin/sqlite3.dll`. For an active Conda environment with SQLite, the script below uses its `Library` directory by default.

```powershell
$sdk = if ($env:CONDA_PREFIX -and (Test-Path "$env:CONDA_PREFIX\Library\lib\sqlite3.lib")) {
  Join-Path $env:CONDA_PREFIX 'Library'
} else {
  Read-Host 'SQLite SDK directory'
}
$audit = Join-Path ([IO.Path]::GetTempPath()) ('sqlc-audit-' + [guid]::NewGuid())
git clone --branch codex/nl2sql-account-audit https://github.com/young9682/sqlc_gen_moonbit.git $audit
git -C $audit checkout --detach 545875fece49cadd8d918df7fb0ce562065e3603
$verify = Join-Path $audit 'examples/sqlite_native/verify-nl2sql.ps1'
& $verify -SqliteSdk $sdk
git -C $audit status --porcelain
```

The [verifier](https://github.com/young9682/sqlc_gen_moonbit/blob/545875fece49cadd8d918df7fb0ce562065e3603/examples/sqlite_native/verify-nl2sql.ps1) checks the exact rc3 compiler version and the registry dependency. It verifies the `mizchi/sqlite@0.2.1` archive and adapts its legacy package metadata in a temporary workspace. No API key or checkout edits are needed. Expect `PASS`, paths to two JSON files and no output from `git status`.

The [recorded run](docs/acceptance/moonbit-rc3/sqlc-audit.json) combines the fork's [query result](https://github.com/young9682/sqlc_gen_moonbit/blob/545875fece49cadd8d918df7fb0ce562065e3603/examples/sqlite_native/audit-result.json) and [verification metadata](https://github.com/young9682/sqlc_gen_moonbit/blob/545875fece49cadd8d918df7fb0ce562065e3603/examples/sqlite_native/audit-verification.json). Compare the database SHA-256 before and after each audit. Creation timestamps can change the hash between runs.

## Compare structured planning with direct SQL

`@planner.ask` takes a database path, a question, and a model callback. The library sends the question, schema, and foreign keys to the model. It validates the returned plan before opening a data query and returns the executed SQL, bindings, rows, and catalog as evidence.

The Native live CLI and structured evaluator request one replacement when the first plan fails compilation. The replacement gets the validation error, table columns and declared joins. Library callers can enable this with `retry_invalid=true` on `@planner.ask`.

The reply decoder treats `"limit": null` as an omitted limit and accepts a quoted JSON number for a `Real` filter if the parsed value is finite.

### Independent museum holdout

The structured planner now returns the expected typed rows for **12/12 answerable questions** on the fixed museum benchmark, up from 11/12. Direct SQL scored **6/12**. Both used the same local Qwen2.5-Coder-1.5B-Instruct Q4_K_M. After developing the change on a separate booking database, we froze it at `4aa98a0` and ran both paths twice. The reports were byte-identical, including after the category descriptor follow-up at `02ff67b`. This benchmark has been evaluated over multiple rounds. [Museum questions](eval/holdout/questions.json) · [Raw results](eval/results/qwen2.5-coder-1.5b-museum-range.json)

| Museum metric | Structured plan, before → after | Direct SQL, before → after |
| --- | ---: | ---: |
| Correct results on answerable questions | 11/12 → 12/12 | 6/12 → 6/12 |
| Correct abstentions on unanswerable questions | 8/8 → 8/8 | 8/8 → 8/8 |
| False abstentions on answerable questions | 0/12 → 0/12 | 0/12 → 0/12 |
| Invalid output across all questions | 0/20 → 0/20 | 0/20 → 0/20 |

The only changed case asked for Harbor Museum loan requests from June 1, 2024 onward. The new plan binds both `requested_on >= ?` and `borrower = ?` and returns one date, **2024-07-25**. [Date range report and reproduction](eval/live-model-report.md#named-parties-and-date-boundaries) · [Previous named borrower results](eval/live-model-report.md#named-borrowers-and-title-only-results)

On the eight booking development questions, structured accuracy rose from 1/8 to 6/8 with the date comparison, to 7/8 after reviewing a contradicted refusal, and to 8/8 after grounding the customer in the party-only question. The separate rental set reached 8/8 with the structured planner after resolving plural categories against stored values. Direct SQL scored 4/8. [Booking results](eval/results/qwen2.5-coder-1.5b-bookings-party.json) · [Party-only comparison](eval/live-model-report.md#receiving-parties-without-a-date-condition) · [Plural category comparison](eval/live-model-report.md#plural-category-values) · [Category descriptors](eval/live-model-report.md#category-column-names-in-values)

### Development set

The original development-set comparison used the same schema-only answerability check for both paths. It supplied the question and table and column names to Qwen2.5-Coder 1.5B. For supported questions, each path used its existing prompt and the full catalog. The before and after runs used the same eight questions, SQLite snapshot, model, and JSON grammar.

| Metric | Structured plan before | Structured plan after | Direct SQL before | Direct SQL after |
| --- | ---: | ---: | ---: | ---: |
| Correct results on answerable questions | 3/6 | 3/6 | 4/6 | 4/6 |
| Invalid output across all questions | 4/8 | 2/8 | 2/8 | 1/8 |
| Correct abstention on unanswerable questions | 0/2 | 2/2 | 0/2 | 2/2 |

Both paths declined the questions about net profit and delivery dates. The six answerable questions kept their previous outcomes, including the valid empty result. Two runs produced identical reports. We used this question set to develop the check. [M3 answerability follow-up](eval/live-model-report.md#follow-up-with-a-shared-schema-answerability-check) · [Raw model replies](eval/results/qwen2.5-coder-1.5b-answerability.json)

### CI fixture replays

GitHub Actions runs the 8-question development set and the 20-question museum holdout as separate Native steps. Each step replays the checked-in structured plans and direct SQL replies against that set's bundled SQLite database. Both steps run without a model server or API key. The evaluator checks typed rows for answerable questions and requires explicit abstentions for unanswerable questions. Any mismatch fails the corresponding step. [CI workflow](.github/workflows/ci.yml)

From the repository root, use the same [rc3 toolchain and credential-free setup](#native-cli-demo) to replay both sets. Each command prints a JSON report and exits with code 0 when both paths match every expectation.

```bash
moon run --quiet --target native cmd/eval -- --fixture
moon run --quiet --target native cmd/eval -- --fixture --holdout
```

Both replays passed on [Ubuntu](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310) and [Windows x64](docs/acceptance/moonbit-rc3/windows.log) with rc3. The counts below apply separately to structured plans and direct SQL. [Development log](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:14:1) · [Museum holdout log](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:15:1)

| Fixture set | Cases passed | Expected typed rows | Correct abstentions | False abstentions |
| --- | ---: | ---: | ---: | ---: |
| Development | 8/8 | 6/6 | 2/2 | 0/6 |
| Museum holdout | 20/20 | 12/12 | 8/8 | 0/12 |

### Reproduce the comparison

The live evaluation generates fresh replies for both paths with a local model. On Windows, use the Native prerequisites, the pinned Qwen2.5-Coder-1.5B-Instruct Q4_K_M weights, and the `llama.cpp b12503` Vulkan build. Put `llama-server.exe` on your path and run the following in PowerShell from the directory containing the GGUF. Use `llama-server --list-devices` to select the device for your system. [Native prerequisites](#native-cli-demo) · [Pinned downloads and checksums](eval/live-model-report.md#reproduce)

```powershell
Invoke-WebRequest 'https://raw.githubusercontent.com/ggml-org/llama.cpp/b12503/grammars/json.gbnf' -OutFile json-b12503.gbnf
$weights = (Resolve-Path .\qwen2.5-coder-1.5b-instruct-q4_k_m.gguf).Path
$device = 'Vulkan1'
llama-server --model $weights --alias qwen2.5-coder-1.5b-instruct-q4_k_m `
  --host 127.0.0.1 --port 18084 --device $device --gpu-layers all `
  --ctx-size 4096 --parallel 1 --predict 512 --temp 0 --seed 42 `
  --no-cache-prompt --no-context-shift --no-webui --grammar-file .\json-b12503.gbnf
```

In a second PowerShell session at the repository root, run both model paths on the selected question set. For the party and date comparison, use `--live --range-dev` for the eight booking questions and `--live --holdout` for the twenty museum questions. Each command below writes a separate JSON report.

```powershell
Invoke-RestMethod 'http://127.0.0.1:18084/health'
$env:NL2SQL_ENDPOINT = 'http://127.0.0.1:18084/v1/chat/completions'
$env:NL2SQL_MODEL = 'qwen2.5-coder-1.5b-instruct-q4_k_m'
Remove-Item Env:NL2SQL_API_KEY -ErrorAction SilentlyContinue
moon update
moon run --quiet --target native cmd/eval -- --live > nl2sql-answerability.json
if ($LASTEXITCODE -ne 0) { throw 'Live evaluation failed. Inspect nl2sql-answerability.json.' }
moon run --quiet --target native cmd/eval -- --live --join-dev > nl2sql-join-dev.json
if ($LASTEXITCODE -ne 0) { throw 'JOIN development evaluation failed. Inspect nl2sql-join-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --route-dev > nl2sql-route-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Radio development evaluation failed. Inspect nl2sql-route-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --filter-dev > nl2sql-filter-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Tool development evaluation failed. Inspect nl2sql-filter-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --binding-dev > nl2sql-binding-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Calendar development evaluation failed. Inspect nl2sql-binding-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --category-dev > nl2sql-category-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Parcel development evaluation failed. Inspect nl2sql-category-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --borrower-dev > nl2sql-borrower-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Score checkout evaluation failed. Inspect nl2sql-borrower-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --range-dev > nl2sql-range-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Booking date evaluation failed. Inspect nl2sql-range-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --refusal-dev > nl2sql-refusal-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Screening evaluation failed. Inspect nl2sql-refusal-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --party-dev > nl2sql-party-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Rental party evaluation failed. Inspect nl2sql-party-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --plural-dev > nl2sql-plural-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Inspection category evaluation failed. Inspect nl2sql-plural-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --descriptor-dev > nl2sql-descriptor-dev.json
if ($LASTEXITCODE -ne 0) { throw 'Return category evaluation failed. Inspect nl2sql-descriptor-dev.json.' }
moon run --quiet --target native cmd/eval -- --live --holdout > nl2sql-museum-holdout.json
if ($LASTEXITCODE -ne 0) { throw 'Holdout evaluation failed. Inspect nl2sql-museum-holdout.json.' }
```

The evaluator compares typed rows against the expected results for the selected set. The report records per-question outcomes, executed queries and parameters, result accuracy, invalid output, correct abstention, and false abstention. Live mode also records the original answerability and generation replies. [Development questions](eval/questions.json) · [Full M3 report](eval/live-model-report.md)

## WASM demo

From a clean checkout with MoonBit `v1.0.0-rc3+59b6157b9` and Node.js 24.2 or later, install the locked SQLite WASM dependency and build the MoonBit planner. Run these commands from the repository root. For PowerShell, use the environment cleanup command in the [Native CLI demo](#native-cli-demo) in place of `unset`.

```bash
moon version --all
node --version
moon update
npm ci --prefix examples/wasm-demo --ignore-scripts
unset NL2SQL_ENDPOINT NL2SQL_MODEL NL2SQL_API_KEY OPENAI_API_KEY
moon build --target wasm-gc --release examples/wasm-demo
node examples/wasm-demo/demo.mjs
node examples/wasm-demo/demo.mjs large-order-id
node examples/wasm-demo/demo.mjs --max-rows 1 spend-by-user
```

The demo uses the fixed model replies from `eval/questions.json` and runs each compiled query against a read-only SQLite snapshot of `sqlite/fixtures/orders.db`. After dependency installation, the demo reads local files and needs no network connection, endpoint, or API key. The default question returns `林` at 50 and `Sam` at 20, plus the executed SQL, parameters, typed rows, and catalog. The large ID is returned as the decimal string `9007199254740993`. A row limit of one produces a `truncated` report.

The Node.js host runs SQLite via [`@sqlite.org/sqlite-wasm`](https://github.com/sqlite/sqlite-wasm) and passes catalog and plan JSON across the [MoonBit WasmGC string interface](https://docs.moonbitlang.com/en/stable/language/ffi.html). SQLite checks the statement tail and authorizes reads, and the adapter uses SQLite's progress handler and elapsed time to interrupt long queries. This deployment covers the bundled local snapshot on Node.js.

To compare MoonBit's JavaScript target with WasmGC, build the same planner package for JavaScript, then run the demo and tests. Both planner builds use the same SQLite WASM host adapter.

```bash
moon build --target js --release examples/wasm-demo
node examples/wasm-demo/demo.mjs --target js
node --test examples/wasm-demo/demo.test.mjs
```

The tests launch the WasmGC demo with model settings unset, compare both builds on all eight fixture questions, and check the SQLite adapter for typed bindings and results, rejection of extra statements and writes, timeout, truncation, and an unchanged snapshot.

[Ubuntu CI](https://github.com/young9682/nl2sql.mbt/actions/runs/52090754283/job/161068736310#step:24:1) built both targets and ran the demos on Node.js 24.24.0. All eight fixture outputs matched across WasmGC and JS, and all three Node.js tests passed.

## Schema and SQL screening demo

From a clean checkout with the [Native prerequisites](#native-cli-demo), build the complete module and run the schema and SQL screening demo.

```bash
moon version --all
moon update
moon build
moon run cmd/main
```

The demo prints the sample schema, accepts the `SELECT` and `WITH … SELECT` examples, and rejects `DELETE`, `WITH … DELETE`, `DROP TABLE`, and empty input. CI checks both commands on the pinned compiler and uploads their logs. Run the portable core tests with `moon test --target wasm`.

On MoonBit rc1, `v0.1.0` failed to compile `prettyprinter@0.4.11`, which was pulled in by `sqlparser@0.5.2`. The updated module resolves `prettyprinter@0.4.12` and keeps the same SQL lexer and public screening API. The logs use fresh Windows x64 checkouts with an isolated toolchain and shared package cache. Local paths in the logs are abbreviated. [Before the fix](docs/acceptance/moonbit-rc1/before.log) · [After the fix](docs/acceptance/moonbit-rc1/after.log)

To install the release tested on rc3 with read policies, run this command from a MoonBit project.

```bash
moon add young9682/nl2sql@0.2.0
```

```moonbit
let schema = @nl2sql.sample_schema()
println(schema.digest())          // paste into your LLM prompt
println(schema.create_table_sql()) // CREATE TABLE ... statements

let check = @sqlcheck.check_read_only("DELETE FROM users")
// check.ok == false
// check.reason == "statement 1: not a read-only query (starts with Delete)"
```

## Known limitations (M1)

- `sqlcheck.check_read_only` accepts a script only when every non-empty statement parses as a single query AST. The [sqlparser 0.5.2](https://mooncakes.io/docs/moonbit-community/sqlparser@0.5.2) grammar covers a subset of SQLite. It can reject valid constructs such as recursive CTEs or block comments. It cannot check the actual schema, function behavior or permission grants. Use the Native executor for database-backed validation.
- Screening limits input to 65,536 UTF-16 code units, 512 tokens per statement and 32 levels of parentheses. The parser receives an explicit end marker for trailing table references and a synthetic source for projections without `FROM`. These tokens stay inside the syntax check. SQLite receives the original SQL.

## Design principles

1. Enforce read-only execution at the SQLite boundary for both the library and CLI.
2. Attach enough evidence to check each successful answer against its query results.
3. Keep the schema model and query planning logic in MoonBit and isolate SQLite FFI in the execution adapter.

## Hackathon roadmap

M4 defines the Native acceptance scope and M5 covers the Node.js WASM extension. The checks below are project criteria mapped to the event's completion requirements and quarterly scoring rubric. [Completion requirements](https://moonbitlang.github.io/Hackathon2026/#directions) · [Quarterly scoring rubric](https://moonbitlang.github.io/Hackathon2026/#quarterly-scoring)

### M0 · Schema model (complete)

- **Deliverables** include `Schema`, `Table`, `Column`, and APIs for schema digests, SQLite DDL, and JSON.
- **Acceptance** requires tests for the sample schema's digest, DDL, and JSON, exact table lookup, and escaping of special characters in JSON.

### M1 · SQL screening (complete)

- **Deliverables** include `sqlcheck.check_read_only` and a CLI demonstration using the SQLite dialect of `moonbit-community/sqlparser`.
- **Acceptance** requires tests for `SELECT`, CTE queries, and statement splitting, including semicolons inside strings. Reject empty input, malformed projections, DDL and writes, including writes after CTEs. Report the failing statement index for parser rejections. [Supported subset](#known-limitations-m1)

### M2 · Native SQLite library (implemented)

- **Deliverables** include a callable MoonBit query API, a native SQLite adapter, and a bundled `.db` fixture. The API takes one SQL statement and bound parameters and returns ordered columns, typed rows, and truncation status or a structured error. The adapter uses SQLite's C API to access statement tails, the authorizer, and the progress handler. These controls are outside the published `mizchi/sqlite` API. [Candidate native binding](https://mooncakes.io/docs/mizchi/sqlite)
- **Acceptance** requires a real SQLite file opened read-only and a single prepared query checked by SQLite before execution. Integration tests cover a parameterized `SELECT`, a CTE query, and typed results including `NULL` and 64-bit integers. They also verify rejection of writes (including writes preceded by `WITH`), extra statements, `ATTACH`, and extension loading. Verify that the fixture's data is unchanged after rejection and that timeouts and result truncation are reported explicitly.

### M3 · Structured query planning and evaluation (complete)

- **Deliverables** include a schema description derived from the queried database, including foreign-key relationships, and a typed query plan for table and column selection, joins, filters, grouping, and aggregation. The model returns a structured plan or an explicit no-answer response. MoonBit validates the plan against the actual schema and compiles accepted plans deterministically into parameterized SQLite SQL for the M2 API. The OpenAI-compatible Chat Completions adapter uses `moonbitlang/async/http`. Tests can supply deterministic model responses. [MoonBit HTTP client](https://mooncakes.io/docs/moonbitlang/async/http)
- **Acceptance for planning** requires a parameterized filter and a join with aggregation to return the expected rows. Verify that the same accepted plan and schema produce identical SQL and bindings. Malformed plans, unknown tables or columns, and invalid joins must fail with a structured reason before any data query runs. An explicit no-answer response must also skip data query execution.
- **Evaluation deliverables** include a fixed question set with expected rows or an expected no-answer outcome, a runnable comparison script, and a live-model report with per-question outcomes and aggregate results.
- **Acceptance for evaluation** requires comparing structured planning with direct model-generated SQL on the same questions, database snapshot, schema context, model version, and generation settings. Both paths can abstain and use the same M2 execution policy and limits for queries. Report result accuracy on answerable questions, invalid query or plan rate across the set, and correct abstention on unanswerable questions. Include counts and denominators, rejected cases, and the commands to reproduce the comparison.

### M4 · Evidence-backed answers and native CLI (verified)

- **Deliverables** include a native CLI that accepts a database path and question, a README walkthrough from build to question to evidence, and an integration in a separate MoonBit project that imports the public library API for one of its own workflows. Each successful CLI answer includes the executed SQL, bound parameters, returned rows, and the schema used for planning. Distinguish empty results, truncated output, rejected queries, and execution failures.
- **Acceptance for the CLI** requires a reviewer to reproduce the full workflow with the sample database and deterministic model responses without an API key. Native CI must build the CLI and run the library and CLI integration tests. The repository must include the live-model walkthrough, the M3 comparison report, and an explanation of the execution policy, platform choices, and third-party dependencies, with the work traceable through commits, issues, and PRs.
- **Acceptance for the downstream integration** requires a clean checkout of the separate MoonBit project to build against a documented `nl2sql` version or revision and call the public API directly. Its tests or runnable example must show a successful read with typed results, rejection of a disallowed statement, and explicit handling of a query timeout or result truncation. CI runs the isolated workspace check against the checked-out revision. [Integration and reproduction commands](#independent-moonbit-integration)

### M5 · WASM deployment (Node.js demo)

- **Deliverables** include a documented target and a SQLite adapter for that target. Evaluate a MoonBit WASM build with host-provided SQLite separately from a MoonBit JS build that loads SQLite WASM.
- **Acceptance** requires a reproducible build and demo on the selected runtime, with the same single-query, read-only, typed-results, timeout, and truncation checks used for the native library.
- **Selected runtime** is Node.js with a MoonBit WasmGC planner and host-provided SQLite WASM. The MoonBit JavaScript build runs against the same SQLite adapter for comparison. The [WASM demo](#wasm-demo) documents both builds and the checks.

## Development

```bash
moon update        # refresh registry index (fresh checkouts)
moon fmt           # format
moon check --target native,wasm,wasm-gc,js --deny-warn  # same four targets as Ubuntu CI
moon test          # run the native SQLite integration and core tests
moon test --target wasm  # run the portable core tests
moon info && moon fmt    # refresh .mbti interfaces
```

## License

Apache-2.0
