# Category weights (total = 100%)

> **How to read this file**: each category description below lists what the score **measures** in existing code — not a checklist of features the project should add. A category may legitimately score low or be marked N/A when its target feature is absent; that is descriptive, not a prompt to install/build anything. See `../SKILL.md` → "Bug rule — NEVER suggest new features".


## 🔐 Security — 13%
Hardcoded secrets, SQL injection, missing auth, weak passwords, exposed errors.

## 🧠 Logic — 13%
Null dereference, float for money, missing default branch, wrong async order, missing transaction.

## ⚡ Performance — 8%
N/A if no DB/list/frontend. N+1 queries, no pagination, blocking ops, memory leaks.

## 🛡️ Error Handling — 8%
Empty catch, no global handler, raw errors to client, missing try-catch.

## 🧪 Testing — 10%
N/A if no test framework. Missing unit/integration tests, no edge case coverage.

## 🚀 Staging — 8%
N/A if no CI/CD config. No staging env, shared secrets, no smoke tests.

## 📡 Monitoring — 8%
N/A if no monitoring SDK. No error tracking, no health check, no alerts.

## 🔁 Duplicate Code — 7%
Same logic in 2+ places, DB queries outside repository, magic numbers scattered.

## 🪦 Dead Code — 7%
Unused imports, commented-out blocks, debug statements, unreachable code.

## 🎨 Consistency — 7%
API format differs, naming violations, unstructured logs, missing versioning.

## ✨ Readability — 6%
File > 300 lines, function > 30 lines, nesting > 3, params > 3, component > 200 lines (RULE 6 hard limits); hardcoded URL/host/path/env-specific ID, magic numbers (RULE 6 → No hardcoded values).

## 🏗️ Architecture — 5%
Wrong layer placement, no DI, circular deps, missing abstraction.

> ℹ️ Score-only holistic dimension — there is no `architecture` findings category or standalone rule. It draws on RULE 1's layer rules (DB queries in a repository layer, external calls in a service layer) plus DI / coupling / abstraction, judged over the codebase as a whole rather than at a single file:line. Parity applies: only rate against an architecture the project actually adopts.

# N/A handling

N/A categories are excluded and remaining weights redistributed proportionally.

Example: if Testing (10%) and Staging (8%) are N/A → remaining 82% rescaled to 100%.

# Auto-detect N/A

| Category | N/A when |
|---|---|
| Performance | no DB/ORM AND no list endpoints AND no frontend |
| Testing | no test files AND no test framework in deps |
| Staging | no CI/CD config files |
| Monitoring | no monitoring SDK in deps |

# Grades

| Score | Grade | Emoji |
|---|---|---|
| ≥ 10 | S | ✨ |
| ≥ 9 | A | 🟢 |
| ≥ 8 | B | 🟢 |
| ≥ 7 | C | 🟡 |
| ≥ 6 | D | 🟠 |
| < 6 | F | 🔴 |
