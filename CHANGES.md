# CHANGES — Phase 1 read-only hardened fork

Fork of developerJai/groww-mcp @ `2b905c29b5898a2acc894b74c1b87392336c4d34`
(audited commit; verified still upstream `main` head on 2026-12-30).
Plan: `HARDENED-FORK-PLAN.md` Phase 0+1 only. Phase 2 not built.
No credentials used, no Groww connection made, nothing pushed to GitHub.

## Done

| Plan/audit item | How | Where |
|---|---|---|
| Rename gem/binary; no RubyGems confusion | `groww-mcp-hardened` gemspec + binary; gem-publish workflow and FUNDING deleted; README says never `gem install groww-mcp`, source-only | `groww-mcp-hardened.gemspec`, `bin/groww-mcp-hardened` |
| Keep MIT + attribution, pin commit | LICENSE untouched; upstream + commit in README/gemspec/version.rb | `LICENSE`, `lib/groww_mcp/version.rb` |
| Read-only by construction | 6 write tools deleted from registry; client order/smart-order mutating methods + endpoints deleted; no PUT/DELETE/PATCH code; only POSTs are token generation and calculate_margin (pure calculation, documented) | `lib/groww_mcp.rb`, `lib/groww_mcp/client.rb`, `tools/order_tools.rb`, `tools/smart_order_tools.rb` |
| Drop option chain/Greeks/profile | Tools + client methods deleted (`option_chain_tools.rb`, `user_tools.rb` removed; GetOrderTrades moved to order_tools) | — |
| CASH-only scope | Segment forced to CASH in tools; instrument search filters FNO rows; calculate_margin forces product CNC, validates qty/type/price, max 20 orders | `tools/*.rb`, `client.rb` |
| readOnlyHint annotations | Every tool calls `read_only_annotations!` (defensive snake/camelCase across mcp gem versions) | `base_tool.rb`, all tools |
| Mode guard fail-closed | Only READONLY/unset accepted; PAPER/LIVE/typo exits 78 with clear message | `lib/groww_mcp/mode.rb`, `bin/groww-mcp-hardened` |
| Private instrument cache | `~/.cache/groww-mcp-hardened` or `$GROWW_MCP_CACHE_DIR`, dir 0700/file 0600, atomic tmp+rename, status check, CSV header sanity, timeouts, https Groww-host-only redirects | `client.rb` |
| URL-escape path segments | `ERB::Util.url_encode` on order ids | `client.rb` |
| Redact error bodies | Status + generic message only, in client and auth | `redaction.rb`, `client.rb`, `auth.rb` |
| Identifier redaction | Recursive key redaction: ucc/account/client/dp_id/bo_id/demat/pan/aadhaar/email/phone/mobile/customer/user_id. ISIN/symbol/qty/prices/balances kept | `redaction.rb`, `base_tool.rb` |
| Rate limiting + 429 backoff | Min-interval limiter (0.25s default), bounded 429 retry honoring Retry-After (cap 30s), bounded network retry (reads only) | `rate_limiter.rb`, `client.rb` |
| Auth fixes | `require "time"`, HTTP timeouts, precedence API-key > TOTP > manual (stale manual token cannot shadow), missing expiry => 1h fallback refresh, token never returned/logged | `auth.rb` |
| .env loader | No overwrite of real env, quote/export handling, `$GROWW_MCP_ENV_FILE` → `./.env` → `~/.config/groww-mcp-hardened/.env` | `env_loader.rb`, `bin/` |
| Bounded inputs | Search limit 1..100, LTP/OHLC 1..50 symbols, page_size ≤100 | `client.rb`, tools |
| Secrets hygiene | `.gitignore`: `.mcp.json`, `claude_desktop_config.json`, `.env*` (except example), `*.db`, logs/cache; `.env.example` placeholders + warnings | `.gitignore`, `.env.example` |
| Supply chain | Gemspec deps tightened to `~> x.y.0`; `.ruby-version` 3.3.0; CI: syntax + tests + no-write-endpoints grep + gitleaks; gem-push workflow removed | `gemspec`, `.github/workflows/ci.yml` |
| Tests | Minitest with stubbed mcp/rotp + fake HTTP/downloader/clock/sleeper; no network. Covers registry exact set, annotations, no mutating client methods, mode guard, URL escaping, error/identifier redaction, 429 backoff, 401 refresh, symbol/search bounds, cache perms/atomicity/status/sanity, margin CNC forcing, auth precedence/expiry, env loader, rate limiter | `test/` |

## Deferred / honest gaps

- **CI actions pinned by major tag**, not full SHA (SHAs not verified here).
  Pin before relying on CI for release decisions.
- **Endpoint correctness vs live Groww API unverified** (no credentials, by
  design). First real run should be read-only queries only, checking shapes.
- **No OS-keychain secret storage**; server `.env` 0600 is the Phase 1 answer.
- **No egress/static-IP check** (Phase 3 item; read-only phase). Keep
  credentials on the static-IP server per plan.
- **No `bundle audit` in CI yet** (`Gemfile.lock` is now committed).
- Upstream `CONTRIBUTING.md`/`CHANGELOG.md`/issue templates left as-is except
  where they conflict; README/CHANGES are authoritative for the fork.

## Post-import verification & fixes (Ruby 3.2.3, Bundler 4.1.0, `mcp` 0.21.0)

- Generated and committed `Gemfile.lock` (`mcp` 0.21.0, `rotp` 6.3.1).
- Fixed `lib/groww_mcp/client.rb`: moved 429 retry into a `rescue RateLimitRetry`
  clause (fixing `Invalid retry (SyntaxError)` at compile time).
- Fixed `lib/groww_mcp/tools/portfolio_tools.rb`: changed `CalculateMargin`
  `price.exclusiveMinimum` to JSON Schema draft-04 (`minimum: 0, exclusiveMinimum: true`),
  required by `mcp` 0.21.0's `json_schemer` validation.
- Fixed `test/test_client.rb`: updated `test_url_escaping_of_order_id` expectation
  to `..%2F..%2Fetc%2Fpasswd%3Fx%3D1` to match `ERB::Util.url_encode` (RFC 3986
  leaves `.` unreserved).
- Verified syntax + `InstructionSequence` compilation, 21 tests / 134 assertions
  passing, no-write grep guard passing, `GROWW_MCP_MODE=LIVE` exiting 78, and
  stdio `initialize` + `tools/list` against real `mcp` 0.21.0 returning all 16
  tools with `readOnlyHint: true` and `destructiveHint: false`.
