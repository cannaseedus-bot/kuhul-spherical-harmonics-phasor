## 14.1 CI/CL runner

The runner replays every row of `examples.jsonl` against `seed.jsonl` +
the grammar files. Exit 0 iff all rows pass. On mismatch, write a
proposal to `proposals.jsonl`; never auto-promote a `<model>` output to
`expect_output` (use `expect_assert: pass` + schema check).
Run twice for rows with `expect_deterministic: true`; outputs must match.

Exposed as a REST route: `POST /runner/replay` → `runner://replay`.
Proposals queue: `LIST /runner/proposals` → `runner://proposals`.

## 14.2 Route methods

`@route` declares a REST method (`GET`, `POST`, `PUT`, `DELETE`, `LIST`)
and a path. `LIST` is `GET` on a collection returning `Term[]`.
`@domain` may declare `methods: [...]` to restrict what its tools expose.

| Method   | Semantics                   | Idempotent | Returns        |
|----------|-----------------------------|------------|----------------|
| `LIST`   | enumerate collection        | yes        | `Term[]`/array |
| `GET`    | read/query, no mutation     | yes        | typed value    |
| `POST`   | compute or create           | **no**     | result         |
| `PUT`    | write/replace               | yes        | `MutateResult` |
| `DELETE` | retract                     | **no** on repeat (`count:0`) | `MutateResult` |

`DELETE` returning `count:0` on a second call is what makes the
`@assert` precondition testable — the second call aborts the category,
it does not silently succeed. See §8.

Full route table: `contracts/routes.jsonl`

---

## 21. Phase geometry and control flow as operator pairs

- Phases (`Pop`, `Wo`, `Yax`, `Sek`, `Ch'en`, `Xul`) are **stage labels** on
  the existing evaluation, not a separate runtime or a new control flow.
- Simple verbs are phase-anchored:
  - `Pop`: read, pattern match, condition check
  - `Wo`: bind context, branch select, delegate
  - `Yax`: crystallize, isolate, simplify
  - `Sek`: compose, collapse, alternate branch
  - `Ch'en`: verify consistency, verify collapse, redirect
  - `Xul`: fill template, write result, fallback write
- Control flow is **not** a special construct. `IF`, `THEN`, `ELSE`,
  `FALLBACK` are declared as phase-straddling operator pairs over the
  existing `@if`/`@then`/`@else`/`@else` nodes:
  - `IF`: `Pop -> Wo` (detect condition, emit gate)
  - `THEN`: `Wo -> Yax` (detect gate, emit branch)
  - `ELSE`: `Wo -> Sek` (detect failed gate, emit alternate branch)
  - `FALLBACK`: `Ch'en -> Xul` (detect verify failure, emit fallback write)
- `CAUSE` / `CONTRAST` (`Pop -> Sek`) are long-jump pairs used by collapse paths.
- **Rule:** a verb is valid in a fold iff its phase equals the fold's phase.
  Control-flow verbs are the exception: they straddle two phases and are
  declared in `@operator_pair`.
- **`<for-each>` is not a node.** Iteration is `@for` over `@select`, with the
  loop body carrying the phase-local verbs (e.g. `@is_a` traversal).
- **`Score(k)` is a diagnostic tool** (`graph.score` via `@invoke`), never an
  implicit axis. If used for routing, it enters through `@if` on the score.
- `dominant_frame_lock` and `structural_closure_or_declared_subversion` are
  **tool-returned gates** (`phase.gate`), consumed by `@assert` or `@if`, never
  grammar primitives.

### Mapping: document concept → contract equivalent

| Document concept | JsonML contract equivalent | Status |
|---|---|---|
| Six phases (`Pop`..`Xul`) | `@phase` stage labels + `@domain` declaration | metadata, not control flow |
| Simple verbs (`@context`, `@delegate`, etc.) | `@invoke` / `@select` / `@srai` / `@filter` | phase-anchored |
| `IF/THEN/ELSE/FALLBACK` | `@if` / `@then` / `@else` + `@operator_pair` declaration | phase-straddling |
| `<for-each>` | `@for` over `@select` | existing node |
| `dominant_frame_lock` gate | `@assert {@invoke {tool:"phase.gate", ...}}` | tool verdict |
| `Score(k)` | `@invoke graph.score` → `@if` branch | invoked scoring |
| `Track` object | `@category` with `@topic` scoping | existing node |

### Source contract

`contracts/phase-control.contracts.jsonl`
