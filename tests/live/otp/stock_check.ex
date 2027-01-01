defprotocol StockCheck.Available do
  def units(item)
end

defimpl StockCheck.Available, for: Tuple do
  def units({n, r}) when is_integer(n) and is_integer(r), do: :stock.call(n, r)
end

defimpl StockCheck.Available, for: Map do
  def units(%{stock: n, held: r}), do: StockCheck.Available.units({n, r})
end

defmodule StockCheck do
  use Application
  alias StockCheck.Available

  @impl true
  def start(_, _) do
    Supervisor.start_link(children(), strategy: :one_for_one, name: StockCheck.Root)
  end

  defp children do
    for i <- 1..3 do
      %{id: i, start: {:stock_service, :start_link, []}}
    end
  end

  defp pids(sup) do
    Map.new(Supervisor.which_children(sup), fn {id, pid, _, _} -> {id, pid} end)
  end

  defp transforms do
    original = [%{stock: 10, held: 3}, {2, 4}, {7, 2}]
    normalized = Enum.map(original, &Available.units/1)
    [7, 0, 5] = normalized
    [%{stock: 10, held: 3}, {2, 4}, {7, 2}] = original
    # A strict map of this input would try to dispatch the unsupported atom.
    [7, 5] =
      (original ++ [:invalid])
      |> Stream.map(&Available.units/1)
      |> Stream.reject(&(&1 == 0))
      |> Enum.take(2)

    nil = Available.impl_for(:invalid)
  end

  defp selective do
    old = make_ref()
    current = make_ref()
    send(self(), {old, 90, 2})
    send(self(), {current, :wrong, 2})
    send(self(), {current, 10, 3})
    7 = :stock_service.choose(current)
    88 = :stock_service.choose(old)

    receive do
      {^current, :wrong, 2} -> :ok
    after
      0 -> raise "guard consumed malformed message"
    end
  end

  defp strategy(name, restarted) do
    {:ok, sup} = Supervisor.start_link(children(), strategy: name)
    before = pids(sup)
    refs = Map.new(before, fn {id, pid} -> {id, Process.monitor(pid)} end)
    victim = before[2]
    old = Process.flag(:trap_exit, true)
    Process.link(victim)
    Process.exit(victim, :kill)

    receive do
      {:EXIT, ^victim, :killed} -> :ok
    after
      3000 -> raise "missing link signal"
    end

    Process.flag(:trap_exit, old)

    for id <- restarted do
      ref = refs[id]
      pid = before[id]
      expected = if id == 2, do: :killed, else: :shutdown

      receive do
        {:DOWN, ^ref, :process, ^pid, ^expected} -> :ok
      after
        3000 -> raise "missing monitor signal"
      end
    end

    now = pids(sup)

    for id <- 1..3 do
      changed = now[id] != before[id]
      ^changed = id in restarted
      {1, 7} = GenServer.call(now[id], {:stock, 10, 3})
      Process.demonitor(refs[id], [:flush])
    end

    Supervisor.stop(sup)
  end

  defp install(pid, path, bytes) do
    :ok = :sys.suspend(pid)

    try do
      {:module, :stock} = :code.load_binary(:stock, path, bytes)
      :ok = :sys.change_code(pid, :stock_service, :previous, :migrate)
    after
      :ok = :sys.resume(pid)
    end

    true = :code.soft_purge(:stock)
  end

  defp upgrade(path) do
    pid = pids(StockCheck.Root)[1]
    {1, 7} = GenServer.call(pid, {:stock, 10, 3})

    for request <- [
          {:stock, "10", 3},
          {:stock, 10, -1},
          {:stock, 1},
          {:stock, 9_223_372_036_854_775_808, 2}
        ] do
      :rejected = GenServer.call(pid, request)
    end

    {1, 1} = GenServer.call(pid, :state)
    {:stock, old, old_path} = :code.get_object_code(:stock)
    updated = File.read!(path)
    true = old != updated
    install(pid, String.to_charlist(path), updated)
    {2, 1} = GenServer.call(pid, :state)

    case GenServer.call(pid, {:stock, 10, 3}) do
      {2, 6} -> :ok
      reply -> raise "revised policy mismatch #{inspect(reply)}"
    end

    6 = Available.units({10, 3})
    0 = Available.units({1, 0})
    install(pid, old_path, old)
    {3, 2} = GenServer.call(pid, :state)
    {3, 7} = GenServer.call(pid, {:stock, 10, 3})
    ^pid = pids(StockCheck.Root)[1]
  end

  def run(path) do
    {:ok, _} = Application.ensure_all_started(:stock_check)
    transforms()
    selective()
    strategy(:one_for_one, [2])
    strategy(:rest_for_one, [2, 3])
    strategy(:one_for_all, [1, 2, 3])
    upgrade(path)
    IO.puts("Release consumers, mailbox, strategies, hot replacement and rollback passed")
  end
end
