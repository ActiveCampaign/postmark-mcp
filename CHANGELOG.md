# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **Account mode (opt-in via `POSTMARK_ACCOUNT_TOKEN`).** When an account token is configured the server can reach account-level endpoints and route any server-scoped tool at a specific server, so a single connection covers every server in the account rather than one. Off by default: with only `POSTMARK_SERVER_TOKEN` set, the tool set, schemas, and behavior are unchanged.
  - 15 account tools: `listServers`, `createServer`, `editServer`, `deleteServer`; `listDomains`, `getDomain`, `createDomain`, `verifyDomainDkim`, `verifyDomainReturnPath`, `deleteDomain`; `listSenders`, `getSender`, `createSender`, `resendSenderConfirmation`, `deleteSender`.
  - Server-scoped tools gain an optional `server` argument (numeric ID or exact name) in account mode. `POSTMARK_DEFAULT_SERVER` (name or ID) selects the server used when the argument is omitted; `POSTMARK_SERVER_TOKEN` still takes precedence when both are set.
  - Server API tokens are resolved from the account and never appear in tool output or logs. Account tools authenticate with the account token via `X-Postmark-Account-Token`; server-scoped tools continue to use `X-Postmark-Server-Token`.

### Security

- **Brotli is no longer requested from the Postmark API ([CVE-2026-111497](https://www.cve.org/CVERecord?id=CVE-2026-111497)).** Node's `fetch` advertises `br` by default, and the API honours it. `postmarkRequest` now always sends `Accept-Encoding: gzip, deflate`, so the API answers with gzip and the runtime's Brotli decoder is not used. Someone who can tamper with the API's responses could still send `br`, and `fetch` decodes it before any application code sees it. Only a patched Node.js closes that.
- **Startup warning on unpatched Node.js.** The server logs a `[WARN]` to stderr when the running Node.js predates the Brotli decoder fix (official builds: 22.23.4+, 24.22.1+, 26.12.1+; never fixed on 20, 23 or 25, and prereleases count as unpatched), and names the Node binary in use (`process.execPath`). MCP clients often launch a different `node` from the one on your shell's PATH. It does not refuse to start.
- **Startup warning on Node linked against the system Brotli library.** A second `[WARN]` names `process.versions.brotli` when Node is linked against the system Brotli library (`node_shared_brotli`, e.g. Homebrew). There, Node's own fix doesn't apply, so the system library must be patched as well; the server can't check that library's patch level, since distros backport fixes without changing the version. See the [Node.js security release](https://nodejs.org/en/blog/vulnerability/october-2026-security-releases). Upgrading Node.js is the actual fix. The changes above stop this server from requesting Brotli, but they cannot make an unpatched runtime safe.

### Planned (deferred from v2.1.0)

- **`getWebhook` tool** — retrieve a single webhook's full configuration by ID (`GET /webhooks/{Id}`). Currently only `listWebhooks` is available; getting a single webhook requires filtering the list by ID.
- **`editWebhook` tool** — update an existing webhook's URL, auth, headers, or trigger settings in place (`PUT /webhooks/{Id}`). Without this, changing any property requires deleting and recreating the webhook, creating a delivery gap.
- **`createWebhook`: `postFirstOpenOnly` parameter** — when Open trigger is enabled, fire only on the first open per message rather than every open.
- **`createWebhook`: `bounceIncludeContent` / `spamIncludeContent` parameters** — include the full email body in Bounce and SpamComplaint webhook payloads.
- **CI** — add automated test gating on pull requests.
- **Async log writes** — improve log write performance under burst load when `LOG_FILE` is configured.

---

## [3.0.0] - 2026-10-23

This release raises the minimum Node.js version to 22 and restricts where the server token can be sent. It includes one breaking change for users on Node 20.

### ⚠ Breaking changes

- **Minimum supported Node.js is now 22 (`engines.node` `>=22.0.0`).** Node 20 is end-of-life and did not receive fixes in the [October 21, 2026 Node.js security releases](https://nodejs.org/en/blog/vulnerability/october-2026-security-releases). Run the latest patch of your release line (22.23.4, 24.22.1, or 26.12.1 or newer). Users on Node 20 will see `EBADENGINE` warnings on install, or hard failures with `engine-strict=true`.

### Security

- **Request URLs are now restricted to the Postmark API origin, and redirects are refused.** `postmarkRequest` refuses any URL outside `https://api.postmarkapp.com` and fails any request that gets a redirect response (`redirect: 'error'`), because `fetch` would otherwise carry `X-Postmark-Server-Token` across a cross-origin redirect. The server token is only sent to api.postmarkapp.com. If a Postmark endpoint ever responds with a redirect, that call now fails instead of following it.

---

## [2.1.1] - 2026-07-13

### Fixed

- **`npx @activecampaign/postmark-mcp` didn't actually work.** The README already documented this as the recommended, primary way to run the server, but the package was missing the `bin` entry and executable shebang needed for `npx`/global installs to resolve a command. `index.js` now starts with `#!/usr/bin/env node` and `package.json` declares `"bin": { "postmark-mcp": "index.js" }`.
- **README MIT license badge pointed at the wrong package.** It resolved `https://img.shields.io/npm/l/%40modelcontextprotocol%2Fsdk`, showing `@modelcontextprotocol/sdk`'s license instead of this package's. Now points at `@activecampaign/postmark-mcp`.

### Changed

- **`prepublishOnly` script (`npm test`).** Runs the unit test suite automatically before `npm publish`, so a broken build can't be published by accident. Maintainer-facing only; no effect on consumers.

---

## [2.1.0] - 2026-06-17

### Added

- **Structured JSON logging to stderr.** Every tool invocation emits a log line with `{ timestamp, tool, clientName, clientVersion, sanitizedArgs, status, durationMs }`. Optional `LOG_FILE` env var additionally appends logs to a file for persistence and support escalation.
- **Email address masking in logs.** PII-reduced by default — the mailbox is partially masked (first and last characters retained, middle replaced with length-proportional asterisks — e.g. `alice@example.com` → `a***e@example.com`), domain logged in full. This is pseudonymization, not full anonymization: the domain and first/last initials are preserved. Set `LOG_EMAIL_FULL=true` to disable masking. Implemented in `lib/log.js`, which also sanitizes body content and API keys from logged arguments.
- **MCP client identity capture.** The `initialize` handshake captures the connecting client's name and version from the MCP protocol and attaches them to every log entry and outbound request header (`X-Postmark-MCP-Client: <name>/<version>`).
- **`AGENT_LABEL` env var and `X-Agent-Label` request header.** Allows operators to tag their MCP server instance with a label that is sent on every Postmark API request, enabling traffic attribution in server logs or API usage reports.
- **MCP tool annotations.** All 24 tools are annotated with `readOnlyHint`, `destructiveHint`, and `idempotentHint` so MCP clients can display risk indicators and gate destructive actions appropriately.
- **Tool descriptions.** All 24 `server.tool()` registrations now include a concise description string, improving tool discovery and LLM decision-making.
- **`sendEmail` multi-recipient support.** The `to` field now accepts either a single address string or an array of up to 50 addresses. Added optional `cc`, `bcc`, and `replyTo` fields.
- **`sendEmailWithTemplate` improvements.** Added `cc`, `bcc`, and `replyTo` fields. Added a mutual-exclusivity guard: supplying both `templateId` and `templateAlias` now fails fast with a descriptive error rather than sending an ambiguous request.
- **Webhook URL allowlist (`WEBHOOK_URL_ALLOWLIST`).** Set this env var to a comma-separated list of HTTPS URL prefixes; `createWebhook` will reject any URL that does not match. When unset, any valid HTTPS URL is accepted.
- **Actionable startup error messages.** Missing or invalid configuration now produces messages that name the env var, explain the consequence, and link to the relevant Postmark documentation page.
- **`npx`-based client configuration snippet in README.** Covers Cursor, Claude Desktop, and Windsurf — no local clone required.
- **Automated test suite (52 tests across 3 tiers).**
  - *Tier 1 — Unit* (`npm test`): 34 tests for `maskEmail`, `sanitizeArgs`, and `writeLog` in `lib/log.js`.
  - *Tier 2 — Offline MCP validation* (`npm run test:offline`): 11 tests covering webhook HTTPS enforcement, allowlist behavior, and tool annotation correctness — no Postmark account required.
  - *Tier 3 — E2E env var wiring* (`npm run test:e2e`): 7 tests verifying `LOG_FILE`, `LOG_EMAIL_FULL`, and MCP client identity capture end-to-end.
- **`POSTMARK_SKIP_VERIFY` env var.** Bypasses the startup `/server` connectivity check; intended for test environments and offline use.

### Changed

- **`X-Postmark-Client` correlation-id header replaced.** The `v2.0.0` request header `X-Postmark-Client: <version> / <uuid>` (per-request correlation UUID) has been replaced by two purpose-specific headers: `X-Postmark-MCP-Client: <name>/<version>` (MCP client identity from the `initialize` handshake) and `X-Agent-Label: <value>` (operator-supplied instance tag via `AGENT_LABEL`). If you built tooling to parse the old `X-Postmark-Client` header format, update accordingly.
- **`createWebhook` now requires HTTPS.** The `url` input is validated to start with `https://`; HTTP webhook URLs are rejected at the Zod schema level before any API call is made.
- **`listTemplates` response includes a truncation notice** when exactly 100 templates are returned, since the Postmark API caps this endpoint at 100 results with no pagination.
- **`searchBounces` and `searchOutboundMessages` document the 10,000 pagination cap.** The `offset` field description now notes that `count + offset` cannot exceed 10,000, matching Postmark API behavior.
- **`deleteTemplate` documentation notes Layout template constraints.** Layout templates that are referenced by other templates cannot be deleted until dependents are unbound or reassigned.
- **Logging extracted to `lib/log.js`.** A `createLogger` factory is exported, making the logging utilities independently testable and reusable.
- **Dependencies pinned to exact versions** (`@modelcontextprotocol/sdk@1.29.0`, `dotenv@16.6.1`, `zod@3.25.76`) to reduce supply chain risk.
- **`package-lock.json` is now committed.** Removed from `.gitignore` so `npm ci` installs a reproducible, audited dependency tree.
- **`npm run smoke` and `npm run smoke:mutating` scripts.** `smoke:mutating` is a new script for the mutating harness. Both now include a `pre` hook that detects the missing local file and prints the exact `cp` command to run rather than letting Node throw a cryptic "module not found" error.

## [2.0.0] - 2026-06-12

This release expands the MCP tool surface from 4 tools to 24, organized into eight categories. It includes one breaking change for users on Node 16 or 18.

### ⚠ Breaking changes

- **Minimum Node.js version raised from 16 to 20.** The `@modelcontextprotocol/sdk` dependency requires Node ≥ 18; we set the floor at 20 to match a current LTS line. Users on Node 16 or 18 will see `EBADENGINE` warnings on install, or hard failures with `engine-strict=true`. The previous `>=16` declaration was already incompatible with the SDK at runtime — this release makes the floor honest.

### Added

- **20 new tools** across templates, messages, diagnostics, bounces, suppressions, webhooks, and server info. See the README "Tools" section for the complete reference.
- **`diagnoseDelivery`** — composite triage tool. Answers "did my email reach X, and if not, why?" by running message search, suppression check, and bounce history in parallel for a recipient, then synthesizing a plain-English recommendation. First tool in a new "Diagnostics" category.
- **`sendBatch`** and **`sendBatchWithTemplate`** — wraps Postmark's *synchronous* batch endpoints (`/email/batch`, `/email/batchWithTemplates`). Send up to 500 distinct messages or templated recipients in a single HTTP request, with immediate per-message success/failure reporting. Note: these are Postmark's batch endpoints; Postmark's separate *asynchronous* bulk email API at `/email/bulk` (submit-and-poll, no message count cap, 50 MB payload limit, subject to approval) is a parallel capability for large-volume jobs and is tracked as a v2.1 follow-up — not a replacement for batch.
- **Template CRUD + validation** — `getTemplate`, `createTemplate`, `editTemplate`, `deleteTemplate`, `validateTemplate`. End-to-end template authoring including layout binding (pass `layoutTemplate: "<alias>"` to bind, `null` to unbind).
- **Message search and details** — `searchOutboundMessages` (with `messageStream` filter), `getMessageDetails` (full event timeline).
- **Bounce tooling** — `searchBounces`, `getBounceDump`, `activateBounce`.
- **Suppression management** — `listSuppressions`, `createSuppressions`, `deleteSuppressions` (up to 50 addresses per call).
- **Webhook lifecycle** — `listWebhooks`, `createWebhook`, `deleteWebhook`. `createWebhook` requires at least one trigger enabled.
- **`getServerInfo`** — server name, color, tracking settings, configured webhook URLs.
- **`getDeliveryStats` `stat` parameter (optional).** With no argument, returns a friendly summary (preserves v1 behavior). With `stat: "<name>"`, returns a polished per-stat breakdown. Supported values: `summary`, `overview`, `sent`, `bounces`, `spam`, `tracked`, `opens`, `openPlatforms`, `openClients`, `openReadTimes`, `clicks`, `clickBrowsers`, `clickPlatforms`, `clickLocation`.
- **Validation guards** on `editTemplate`, `createWebhook`, `createTemplate`, `validateTemplate`, and `sendEmailWithTemplate` — misuse fails fast with a clear message instead of hitting the API.
- **Smoke-test example harnesses** — `smoke-test.example.mjs` (read-only, 25 checks) and `smoke-test-mutating.example.mjs` (full lifecycles + real sends + cleanup, 23 checks). Copy to the non-example name (gitignored) and edit verified-sender addresses to use. The mutating harness includes a startup guard that refuses to run with placeholder values.

### Changed

- **`getDeliveryStats` default summary output reformatted.** Now includes bounce rate, spam rate, and tracked-of-sent percentage in addition to the v1 sent/open/click rates. All v1 fields are still present, just rendered with thousands separators and aligned columns.
- **All tools now talk to the Postmark REST API through a single raw-`fetch` client (`postmarkRequest`).** Previously the server used the official `postmark` SDK (and `getDeliveryStats` mixed in its own raw `fetch`). Transport is now unified on one hardened helper over native `fetch` that handles auth headers, a request timeout, and consistent error mapping (surfacing Postmark's `Message` / `ErrorCode`).

### Fixed

- **`getServerInfo` displayed the wrong field for "First Open Only".** Was reading `EnableSmtpApiErrorHooks` (an unrelated boolean about SMTP API error hooks); now correctly reads `PostFirstOpenOnly`.
- **`engines.node` was lying.** Declared `>=16` but the MCP SDK requires `>=18`. The package would `npm install` on Node 16 and then fail at runtime. Floor is now `>=20` and accurate.

### Removed

- **`postmark` and `node-fetch` dependencies.** The server now talks to the Postmark API through its own minimal HTTP client (`postmarkRequest`) over native `fetch` (Node 20+), which also stamps `X-Postmark-Client` / version / correlation-id headers so MCP-driven traffic is identifiable. Both runtime HTTP dependencies are dropped.

## [1.0.0] - Initial release

Initial public release of the official Postmark MCP server.

### Added

- Four MCP tools: `sendEmail`, `sendEmailWithTemplate`, `listTemplates`, `getDeliveryStats`.
- Stdio JSON-RPC transport for AI assistant consumption (Claude, Cursor, etc.).
- Configuration via `POSTMARK_SERVER_TOKEN`, `DEFAULT_SENDER_EMAIL`, `DEFAULT_MESSAGE_STREAM` environment variables.
- Automatic open and click tracking on every send.
