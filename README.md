# groww-mcp-hardened — Phase 1 READ-ONLY fork

Private hardened fork of [developerJai/groww-mcp](https://github.com/developerjai/groww-mcp)
pinned at commit `2b905c29b5898a2acc894b74c1b87392336c4d34` (MIT, © Jai Rajput;
see LICENSE). Built after a static safety audit; see `CHANGES.md` for the
finding-by-finding map.

## Guarantee: this build cannot place orders

Order placement/modification/cancellation code was **deleted**, not disabled:

- The 6 write tools (place/modify/cancel order, create/modify/cancel smart
  order) do not exist in the tool registry.
- The client has no order-mutating methods or endpoints. The only non-GET
  requests are token generation and `calculate_margin`, a pure margin
  calculation that creates no order and changes no account state.
- Option chain, Greeks, and profile tools were also removed (F&O/privacy).
- `GROWW_MCP_MODE` accepts only `READONLY`; `PAPER`/`LIVE`/typos fail startup.
- Every tool is annotated `readOnlyHint: true`.

Verify it yourself:

```bash
grep -RInE 'place_order|modify_order|cancel_order|create_smart_order|order/create|order-advance/(create|modify|cancel)' lib bin
# (no output expected)
```

Phase 2 (guarded propose/approve write path) is **not** included.

## Tools (16, all read-only)

`authenticate`, `get_holdings`, `get_positions`, `get_margins`,
`calculate_margin` (calculation only), `get_orders`, `get_order_detail`,
`get_order_trades`, `get_smart_orders` (list only), `get_quote`, `get_ltp`,
`get_ohlc`, `get_historical_data`, `search_instruments`,
`get_instrument_detail`, `download_instruments`.

Scope is CASH equity only. Live-data tools may require Groww's Live Data
subscription. Account identifiers (UCC, account/client/DP/BO ids, PAN,
email, phone, etc.) are redacted before results reach the AI client;
upstream error bodies are never reflected verbatim.

## Auth options, safest first

1. **Groww's official hosted MCP** (`https://mcp.groww.in/mcp`) for
   conversational use — no third-party code holds your credentials.
2. **API key + secret** in this fork: requires daily approval on Groww's
   website. Preferred if you run this fork.
3. **TOTP key + secret**: automated, but the secret is long-lived and can
   mint tokens until revoked. Server `.env` only (chmod 600) or OS keychain.
4. **Direct access token**: manual, expires daily 6 AM IST. Lowest precedence,
   so it can never shadow a refreshable method.

Never put secrets in `.mcp.json`, `claude_desktop_config.json`, GitHub, or
chat. The MCP client config contains only the launch command.

## Run (source only; never `gem install groww-mcp`)

That public gem is the unhardened upstream. This fork is not published.

```bash
# On the static-IP server (or local machine for read-only queries):
git clone <your-private-fork> groww-mcp-hardened
cd groww-mcp-hardened
cp .env.example .env && chmod 600 .env   # fill credentials on the server only
bundle install                            # mcp + rotp gems
./bin/groww-mcp-hardened                  # stdio MCP server
```

MCP client config example (no secrets):

```json
{
  "mcpServers": {
    "groww-readonly": {
      "type": "stdio",
      "command": "/path/to/groww-mcp-hardened/bin/groww-mcp-hardened"
    }
  }
}
```

Run it over stdio/SSH only. Never expose it on a network port. Read-only
queries do not place orders, but keep credentials on the static-IP server
as planned; Groww API access rules still apply to your account.

## Safety details

- Private instruments cache: `~/.cache/groww-mcp-hardened` (0700, file 0600,
  atomic write, HTTP status + CSV sanity checks, Groww-host-only redirects).
  Override with `GROWW_MCP_CACHE_DIR`.
- URL path segments escaped; client-side rate limiting (4 req/sec) with
  bounded 429 backoff; auth/download timeouts.
- `.env` loader never overwrites real environment variables, strips quotes,
  and looks in `$GROWW_MCP_ENV_FILE`, `./.env`, then
  `~/.config/groww-mcp-hardened/.env`.
- Search limit bounded 1..100; LTP/OHLC max 50 symbols.

## Tests

```bash
ruby -Itest -Ilib -e 'Dir["test/test_*.rb"].each { |f| require File.expand_path(f) }'
```

Tests stub the `mcp`/`rotp` gems and all HTTP; they never call Groww.

## License / attribution

MIT. Upstream © 2026 Jai Rajput (developerJai/groww-mcp). Hardened fork
changes are documented in `CHANGES.md`.
