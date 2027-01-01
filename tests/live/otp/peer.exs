# The peer controller survives a distribution disconnect on its private
# stdio link. Calls on the service itself use distributed Erlang only.
defmodule Reconnect do
  defp await(event) do
    receive do
      ^event -> :ok
    after
      5000 -> raise "missing #{inspect(event)}"
    end
  end

  def run do
    args = [
      ~c"+S",
      ~c"2",
      ~c"-start_epmd",
      ~c"false",
      ~c"-kernel",
      ~c"inet_dist_use_interface",
      ~c"{127,0,0,1}",
      ~c"-pa",
      :filename.dirname(:code.which(:stock))
    ]

    {:ok, controller, remote} =
      :peer.start_link(%{
        name: ~c"stock_peer",
        host: ~c"127.0.0.1",
        longnames: true,
        connection: :standard_io,
        args: args,
        wait_boot: 10000
      })

    try do
      :ok = :net_kernel.monitor_nodes(true)
      true = Node.connect(remote)
      await({:nodeup, remote})
      {:ok, owner} = :erpc.call(remote, :gen_server, :start, [:stock_service, [], []], 5000)
      ^remote = node(owner)
      {1, 7} = GenServer.call(owner, {:stock, 10, 3})
      old = Process.monitor(owner)
      true = Node.disconnect(remote)
      await({:nodedown, remote})
      await({:DOWN, old, :process, owner, :noconnection})
      false = remote in Node.list()
      true = Node.connect(remote)
      await({:nodeup, remote})
      fresh = Process.monitor(owner)
      {1, 1} = GenServer.call(owner, :state)
      {1, 2} = GenServer.call(owner, {:stock, 4, 2})
      :ok = GenServer.stop(owner)
      await({:DOWN, fresh, :process, owner, :normal})

      receive do
        {:DOWN, ^old, _, _, _} -> raise "reused monitor"
      after
        0 -> :ok
      end

      IO.puts("Loopback BEAM disconnect, monitor retirement and reconnect passed")
    after
      :peer.stop(controller)
    end
  end
end

Reconnect.run()
