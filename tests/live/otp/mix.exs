defmodule StockCheck.MixProject do
  use Mix.Project

  def project do
    [app: :stock_check, version: "1.0.0", deps: []]
  end

  def application do
    [mod: {StockCheck, []}, extra_applications: [:logger]]
  end
end
