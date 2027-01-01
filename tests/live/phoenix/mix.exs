defmodule LiveInterop.MixProject do
  use Mix.Project

  def project do
    [
      app: :live_interop,
      version: "0.1.0",
      elixir: "~> 1.16",
      deps: [
        {:phoenix_live_view, "1.2.18"},
        {:phoenix, "~> 1.8.0"},
        {:bandit, "~> 1.8"},
        {:jason, "~> 1.4"}
      ]
    ]
  end
end
