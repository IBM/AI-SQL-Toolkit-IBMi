# AI SQL Toolkit for IBM i (aisqltkt) — QA Strategy & Test Framework

This document defines the Quality Assurance (QA) strategy, testing taxonomy, and automation guidelines for the `AI-SQL-Toolkit-IBMi` project.

---

## 1. Strategy Overview & Objectives

The toolkit provides SQL routines (User-Defined Functions and Procedures) executing inside Db2 for i that communicate with external AI/cloud services over HTTP or with the local PASE environment.

The primary goals of this QA strategy are:
1. **Deterministic Testing**: Verify SQL-to-HTTP integrations without relying on external cloud endpoints, rate limits, or API bills.
2. **End-to-End Wire Verification**: Assert both the SQL return values and the exact HTTP payloads emitted by Db2 for i.
3. **Upgrade & Migration Safety**: Ensure existing user configurations in `AISQLTKT.CONF` survive schema upgrades and idempotent reinstalls.
4. **Security & Isolation**: Enforce Row and Column Access Control (RCAC) and per-job parameter isolation across multi-user environments.
5. **Continuous Quality Gate**: Enable automated unit testing in CI and complete end-to-end testing on IBM i.

---

## 2. Testing Architecture & Flow

The test framework consists of three cooperating components:

```
┌──────────────────────────────┐
│  dbsdk Test Harness (JUnit)  │
│  (Runner & Assertions)       │
└──────────────┬───────────────┘
               │
               │ 1. JDBC (Mapepire) executes SQL routines
               ▼
┌──────────────────────────────┐       2. QSYS2.HTTP_*       ┌──────────────────────────────┐
│        Db2 for i             ├────────────────────────────►│      dbsdk Mock Server       │
│  (aisqltkt functions/procs)  │         HTTP calls          │  (Deterministic Emulation)   │
└──────────────────────────────┘                             └──────────────┬───────────────┘
               │                                                            │
               │ 3. Harness queries /mock/requests to verify payload wire   │
               └────────────────────────────────────────────────────────────┘
```

- **Mapepire JDBC Driver**: Establishes isolated sessions (IBM i jobs) for each test class.
- **dbsdk Mock Server**: A lightweight, standalone Java HTTP server emulating IBM Cloud IAM, watsonx.ai, OpenAI/Gemini, Ollama, Kafka REST Proxy, Slack Webhooks, and Twilio.
- **Prompt Directives**: In-band SQL directives (such as `[[mock:status=500]]` or `[[mock:reply=...]]`) allowing SQL test cases to drive negative HTTP paths without specialized headers.

---

## 3. Test Pyramid & Classification

| Level | Scope | Environment | Execution Trigger | Tags |
|---|---|---|---|---|
| **Tier 1: Unit & Component** | Java unit tests for Mock Server and Test Harness logic | Standard JVM / CI runner (Ubuntu) | Every PR & commit (`mvn test`) | N/A |
| **Tier 2: Static Checks** | SQL formatting, no tabs, line endings, newline checks | GitHub Actions | Every PR & commit | N/A |
| **Tier 3: Functional / E2E** | Live execution of SQL functions against Mock Server | IBM i (Db2 for i + Mapepire) | `make test` | `openai`, `ollama`, `kafka`, `slack`, `twilio`, `watsonx`, `conf`, `json`, `pase` |
| **Tier 4: Security & Isolation** | RCAC row separation, permission boundaries, credential masking | IBM i | `make test` | `conf` |
| **Tier 5: Upgrade & Migration** | Migration from legacy schema (`DBSDK_V1` -> `AISQLTKT`), install idempotency | IBM i | `make test` | `upgrade` |
| **Tier 6: Known Issues** | Regression tests for documented open bugs/deviations | IBM i | `make test_all` (or `--only known-issue`) | `known-issue` |

---

## 4. Test Tagging Taxonomy

All JUnit 5 test classes and methods are categorized using `@Tag`:

| Tag | Purpose |
|---|---|
| `openai` | Tests `openai_compatible_generate_v1`, `_generate_json_v1`, `_chat_generate_v1`, and associated config. |
| `ollama` | Tests `ollama_generate_v1` and Ollama config functions. |
| `watsonx` | Tests `wx_authenticate_v1`, `wx_generate_v1`, `wx_getmodels_v1`, parameter builder, and token lifecycle. |
| `kafka` | Tests `kafka_publish_v1` (Kafka REST Proxy v2 envelope, headers, topics, error handling). |
| `slack` | Tests `slack_sendmessage_v1` and Slack webhook configuration. |
| `twilio` | Tests `twilio_sendsms_v1` and Twilio SMS configuration / Basic auth. |
| `pase` | Tests `pase_call_v1` via XMLSERVICE. |
| `conf` | Tests user registration, `*ForMe` setters, `CONF_*` admin procedures, and RCAC isolation. |
| `json` | Tests `json_object_update_v1` merging, overwrites, and non-ASCII character handling. |
| `upgrade` | Tests schema upgrades, migration scripts, and install idempotency. |
| `known-issue` | Tests covering reported issues not yet resolved in SQL codebase (skipped by default in `make test`). |

---

## 5. Test Execution Guidelines

### Running in CI (Tier 1 & Tier 2)
The standard GitHub Actions workflow runs on Ubuntu and tests the Java components and SQL static rules:
```sh
cd mock && mvn test
cd ../test-harness && mvn test
```

### Running on IBM i / Full Suite (Tier 3 to 6)
From the repository root on IBM i:

```sh
# 1. Run all passing tests (skips open known issues)
make test

# 2. Run all tests including open known-issue tests
make test_all

# 3. Run specific test tags (e.g. only upgrade and conf)
java -jar test-harness/target/dbsdk-test-harness-1.0.0-jar-with-dependencies.jar --only upgrade,conf

# 4. Generate JUnit XML reports for CI ingestion
java -jar test-harness/target/dbsdk-test-harness-1.0.0-jar-with-dependencies.jar --report-dir target/surefire-reports
```

---

## 6. Authoring New Tests & Best Practices

1. **Job Isolation**: Extend `ToolkitTest`. Each test class gets its own JDBC connection / IBM i job so `*ForJob` global variables do not leak across test classes.
2. **Explicit Parameter Markers**: Always cast parameter markers in SQL calls (`ToolkitTest.STR`, `ToolkitTest.INT`) to ensure Db2 function resolution succeeds.
3. **Strict JSON Parsing**: Use `ToolkitTest.json(...)` or `s_strictMapper` to reject duplicate keys and malformed JSON.
4. **CONF Row Restoration**: If a test modifies persistent rows in `AISQLTKT.CONF`, back up the row in `@BeforeAll` and restore it in `@AfterAll` (see `ConfTest.java`).
5. **Wire Verification**: Always assert both the SQL function result and the payload recorded by the mock server (`lastRequest("service")`).
6. **Known Issues**: Tag tests for known bugs with `@Tag(HarnessConfig.TAG_KNOWN_ISSUE)` and reference the issue number in the `@DisplayName`.
