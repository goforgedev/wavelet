# A loopback-only host for real static render, socket and remount checks.
defmodule Shell do
  use Phoenix.Component

  def render(_, _), do: "Invalid request"

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <link rel="icon" href="data:,"/>
        <title>Socket screws</title>
        <meta name="viewport" content="width=device-width,initial-scale=1"/>
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()}/>
        <script type="module" src="/client.js"></script>
      </head>
      <body>{@inner_content}</body>
    </html>
    """
  end
end

defmodule Parts do
  use Phoenix.LiveView

  @parts [
    {1, 6, 1, 12},
    {2, 6, 2, 12},
    {3, 6, 1, 20},
    {4, 8, 1, 12},
    {5, 8, 2, 20},
    {6, 8, 2, 12}
  ]
  @fields [
    {"d", "Thread", [{6, "M6"}, {8, "M8"}]},
    {"m", "Material", [{1, "Steel"}, {2, "Stainless"}]},
    {"l", "Length", [{12, "12 mm"}, {20, "20 mm"}]}
  ]

  defp filter(q, {_, d, m, l}) do
    :wavelet_program.call(q["d"], q["m"], q["l"], d, m, l)
  end

  defp query(params) do
    Map.new(@fields, fn {key, _, choices} ->
      {n, _} =
        Enum.find(choices, {0, ""}, fn {n, _} ->
          params[key] == Integer.to_string(n)
        end)

      {key, n}
    end)
  end

  defp url(q, id) do
    params = Map.put(q, "id", id) |> Enum.reject(fn {_, n} -> n == 0 end)
    if params == [], do: "/", else: "/?" <> URI.encode_query(Enum.sort(params))
  end

  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       parts: @parts,
       fields: @fields,
       ticket: nil,
       mount_id: System.unique_integer([:positive])
     )}
  end

  def handle_params(params, _uri, socket) do
    q = query(params)
    rows = Enum.filter(@parts, &filter(q, &1))
    ids = Enum.map(rows, &elem(&1, 0))
    id = Enum.find(ids, 0, &(Integer.to_string(&1) == params["id"]))
    {:noreply, assign(socket, q: q, ids: ids, id: id, ticket: nil)}
  end

  def handle_event("apply", params, socket) when is_map(params) do
    {:noreply, push_patch(socket, to: url(query(params), 0))}
  end

  # Reject unknown keys and never use a client-supplied quantity or price.
  def handle_event("stock", %{"id" => id, "epoch" => e, "serial" => s} = p, socket)
      when map_size(p) == 3 and e in 1..2_147_483_647 and s in 1..2_147_483_647 and
             is_integer(id) and id > 0 and id == socket.assigns.id do
    # Hold the first answer so that the test can deliver it out of order.
    answer = %{id: id, epoch: e, serial: s, units: Map.fetch!(stock(), id)}

    if s == 1 do
      {:reply, %{ok: true}, assign(socket, :ticket, answer)}
    else
      {:reply, %{ok: true}, push_event(socket, "availability", answer)}
    end
  end

  def handle_event("release", _, %{assigns: %{ticket: t}} = socket)
      when not is_nil(t) do
    {:noreply, socket |> push_event("availability", t) |> assign(:ticket, nil)}
  end

  def handle_event(_, _, socket), do: {:reply, %{ok: false}, socket}

  defp stock, do: %{1 => 7, 2 => 9, 3 => 15, 4 => 22, 5 => 30, 6 => 56}

  def render(assigns) do
    ~H"""
    <main id="catalog" phx-hook="Catalog" data-mount={@mount_id}
          data-selection={@id}>
      <h1>Socket screws</h1>
      <form id="filters" phx-submit="apply">
        <label :for={{k, title, choices} <- @fields}>
          {title}
          <select name={k} id={k}>
            <option value="0" selected={@q[k] == 0}>Any</option>
            <option :for={{n, label} <- choices} value={n}
                    selected={@q[k] == n}>
              {label} ({Enum.count(@parts, &filter(Map.put(@q,k,n), &1))})
            </option>
          </select>
        </label>
        <button>Apply</button>
        <.link patch="/" id="clear">Clear</.link>
      </form>
      <p id="local" phx-update="ignore" aria-live="polite"></p>
      <p id="matched" role="status">{length(@ids)} matches</p>
      <p :if={@ids == []}>No matching sizes. Clear a filter.</p>
      <ul>
        <li :for={{i, d, m, l} <- @parts} id={"row-#{i}"} hidden={i not in @ids}
            data-d={d} data-m={m} data-l={l}>
          <.link patch={url(@q,i)} aria-current={if @id == i, do: "true"}>
            M{d} × {l} mm • {if m == 1, do: "Steel", else: "Stainless"}
          </.link>
        </li>
      </ul>
      <button id="stock" type="button" disabled={@id == 0}>Check stock</button>
      <output id="stock-result" phx-update="ignore"></output>
      <button id="release" phx-click="release">Deliver delayed reply</button>
    </main>
    """
  end
end

defmodule Routes do
  use Phoenix.Router
  import Phoenix.LiveView.Router

  pipeline :browser do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(:protect_from_forgery)
    plug(:put_root_layout, html: {Shell, :root})
  end

  scope "/" do
    pipe_through(:browser)
    live("/", Parts)
  end
end

Application.put_env(:live_interop, Service,
  secret_key_base: Base.encode64(:crypto.strong_rand_bytes(64)),
  render_errors: [formats: [html: Shell], layout: false],
  live_view: [signing_salt: "catalog-example"],
  adapter: Bandit.PhoenixAdapter,
  pubsub_server: Bridge,
  url: [host: "127.0.0.1"],
  http: [ip: {127, 0, 0, 1}, port: 0],
  check_origin: ["//127.0.0.1"],
  server: true
)

defmodule Service do
  use Phoenix.Endpoint, otp_app: :live_interop
  @session [store: :cookie, key: "_example", signing_salt: "example13"]
  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session]])
  plug(Plug.Static, at: "/", from: Path.expand("public"))
  plug(Plug.Parsers, parsers: [:urlencoded, :multipart, :json], json_decoder: Jason)
  plug(Plug.Session, @session)
  plug(Routes)
end

{:ok, _} =
  Supervisor.start_link([{Phoenix.PubSub, name: Bridge}, Service],
    strategy: :one_for_one
  )

{:ok, {_, port}} = Service.server_info(:http)
File.write!("port", Integer.to_string(port))
Process.sleep(:infinity)
