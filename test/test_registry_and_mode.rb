# frozen_string_literal: true

require_relative "test_helper"

class TestRegistryAndMode < Minitest::Test
  EXPECTED = %w[
    Authenticate GetHoldings GetPositions GetMargins CalculateMargin
    GetOrders GetOrderDetail GetOrderTrades GetSmartOrders
    GetQuote GetLTP GetOHLC GetHistoricalData
    SearchInstruments GetInstrumentDetail DownloadInstruments
  ].freeze

  def test_registry_is_exactly_read_only_set
    names = GrowwMcp::ALL_TOOLS.map { |t| t.name.split("::").last }
    assert_equal EXPECTED.sort, names.sort
    assert_equal 16, GrowwMcp::ALL_TOOLS.length
  end

  def test_no_write_tools_registered
    names = GrowwMcp::ALL_TOOLS.map { |t| t.name }
    %w[PlaceOrder ModifyOrder CancelOrder CreateSmartOrder ModifySmartOrder
       CancelSmartOrder GetOptionChain GetGreeks GetProfile].each do |bad|
      refute names.any? { |n| n.end_with?(bad) }, "#{bad} must not be registered"
    end
  end

  def test_every_tool_annotated_read_only
    GrowwMcp::ALL_TOOLS.each do |tool|
      ann = tool.annotations
      assert ann, "#{tool} missing annotations"
      assert_equal true, ann[:read_only_hint], "#{tool} not read_only_hint"
      assert_equal false, ann[:destructive_hint]
    end
  end

  def test_client_has_no_order_mutating_methods
    client = fake_client
    %i[place_order modify_order cancel_order create_smart_order
       modify_smart_order cancel_smart_order profile option_chain greeks
       post put delete patch].each do |m|
      refute client.respond_to?(m), "Client must not respond to #{m}"
    end
  end

  def test_mode_guard_accepts_readonly_and_unset
    assert_equal "READONLY", GrowwMcp.ensure_readonly_mode!({})
    assert_equal "READONLY", GrowwMcp.ensure_readonly_mode!({ "GROWW_MCP_MODE" => "readonly" })
  end

  def test_mode_guard_rejects_paper_live_and_typos
    %w[PAPER LIVE read-only WRITE].each do |mode|
      assert_raises(GrowwMcp::ModeError) do
        GrowwMcp.ensure_readonly_mode!({ "GROWW_MCP_MODE" => mode })
      end
    end
  end
end
