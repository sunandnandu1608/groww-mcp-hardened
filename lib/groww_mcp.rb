# frozen_string_literal: true

require_relative "groww_mcp/version"
require_relative "groww_mcp/mode"
require_relative "groww_mcp/env_loader"
require_relative "groww_mcp/redaction"
require_relative "groww_mcp/rate_limiter"
require_relative "groww_mcp/auth"
require_relative "groww_mcp/client"
require_relative "groww_mcp/base_tool"
require_relative "groww_mcp/tools/auth_tools"
require_relative "groww_mcp/tools/portfolio_tools"
require_relative "groww_mcp/tools/order_tools"
require_relative "groww_mcp/tools/smart_order_tools"
require_relative "groww_mcp/tools/market_tools"
require_relative "groww_mcp/tools/instrument_tools"

module GrowwMcp
  # Phase 1 READ-ONLY tool registry (16 tools). Write tools, option
  # chain/Greeks, and profile were deleted from this fork.
  ALL_TOOLS = [
    Tools::Authenticate,
    Tools::GetHoldings,
    Tools::GetPositions,
    Tools::GetMargins,
    Tools::CalculateMargin,
    Tools::GetOrders,
    Tools::GetOrderDetail,
    Tools::GetOrderTrades,
    Tools::GetSmartOrders,
    Tools::GetQuote,
    Tools::GetLTP,
    Tools::GetOHLC,
    Tools::GetHistoricalData,
    Tools::SearchInstruments,
    Tools::GetInstrumentDetail,
    Tools::DownloadInstruments,
  ].freeze

  TOOL_NAMES = %w[
    authenticate get_holdings get_positions get_margins calculate_margin
    get_orders get_order_detail get_order_trades get_smart_orders
    get_quote get_ltp get_ohlc get_historical_data
    search_instruments get_instrument_detail download_instruments
  ].freeze
end
