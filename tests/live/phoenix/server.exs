# A loopback-only host for real static render, socket and remount checks.
defmodule CatalogBuild do
  @revision File.read!("version")
  @expected File.read!("expected")
  def expected, do: @expected
  def revision, do: @revision
end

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
        <meta name="preview-sha256" content={CatalogBuild.expected()}/>
        <meta name="viewport" content="width=device-width,initial-scale=1"/>
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()}/>
        <script type="module" src={"/#{CatalogBuild.revision()}/client.js"}></script>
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
    :fit.call(q["d"], q["m"], q["l"], d, m, l)
  end

  defp candidate(q, axis, n, {_, d, m, l}) do
    :alternative.call(axis, n, q["d"], q["m"], q["l"], d, m, l)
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

  defp url(q, id, limit) do
    q = Map.put(q, "limit", limit)
    params = Map.put(q, "id", id) |> Enum.reject(fn {_, n} -> n == 0 end)
    if params == [], do: "/", else: "/?" <> URI.encode_query(Enum.sort(params))
  end

  defp counts(q) do
    for {{_, _, choices}, axis} <- Enum.with_index(@fields),
        {n, _} <- choices,
        into: %{} do
      {{axis, n}, Enum.count(@parts, &candidate(q, axis, n, &1))}
    end
  end

  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       parts: @parts,
       fields: Enum.with_index(@fields),
       ticket: nil,
       mount_id: System.unique_integer([:positive])
     )}
  end

  def handle_params(params, _uri, socket) do
    q = query(params)
    rows = Enum.filter(@parts, &filter(q, &1))
    limit = if params["limit"] == "2", do: 2, else: 0
    parts = if limit > 0, do: Enum.take(rows, limit), else: @parts
    ids = Enum.map(rows, &elem(&1, 0))
    visible = Enum.map(parts, &elem(&1, 0))

    id =
      Enum.find(Enum.filter(ids, &(&1 in visible)), 0, &(Integer.to_string(&1) == params["id"]))

    {:noreply,
     assign(socket,
       q: q,
       parts: parts,
       limit: limit,
       size: length(@parts),
       ids: ids,
       id: id,
       counts: counts(q),
       ticket: nil
     )}
  end

  def handle_event("apply", params, socket) when is_map(params) do
    {:noreply, push_patch(socket, to: url(query(params), 0, socket.assigns.limit))}
  end

  # Reject unknown keys and never use a client-supplied quantity or price.
  @revision CatalogBuild.revision()
  # Proposed filters never change the applied query or the stock ticket.
  def handle_event(
        "preview",
        %{
          "revision" => @revision,
          "epoch" => e,
          "serial" => s,
          "filters" => %{"d" => d, "m" => m, "l" => l} = proposed
        } = payload,
        socket
      )
      when map_size(payload) == 4 and map_size(proposed) == 3 and
             e in 1..2_147_483_647 and s in 1..2_147_483_647 do
    q = query(proposed)

    if Enum.map([q["d"], q["m"], q["l"]], &Integer.to_string/1) == [d, m, l] do
      options = for {{axis, n}, count} <- counts(q), into: %{}, do: {"#{axis}.#{n}", count}

      reply = %{
        ok: true,
        epoch: e,
        serial: s,
        revision: @revision,
        total: Enum.count(@parts, &filter(q, &1)),
        options: options
      }

      {:reply, reply, socket}
    else
      {:reply, %{ok: false}, socket}
    end
  end

  def handle_event(
        "stock",
        %{"id" => id, "epoch" => e, "serial" => s, "revision" => @revision} = p,
        socket
      )
      when map_size(p) == 4 and e in 1..2_147_483_647 and s in 1..2_147_483_647 and
             is_integer(id) and id > 0 and id == socket.assigns.id do
    # Hold the first answer so that the test can deliver it out of order.
    {available, reserved} = Map.fetch!(stock(), id)
    answer = %{id: id, epoch: e, serial: s, units: :inventory.call(available, reserved)}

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

  @reserved String.to_integer(System.fetch_env!("EXAMPLE_RESERVED"))
  defp stock,
    do: %{
      1 => {10, @reserved},
      2 => {9, 0},
      3 => {20, 5},
      4 => {24, 2},
      5 => {35, 5},
      6 => {56, 0}
    }

  def render(assigns) do
    ~H"""
    <main id="catalog" phx-hook="Catalog" data-mount={@mount_id}
          data-size={@size} data-selection={@id} data-revision={CatalogBuild.revision()}>
      <h1>Socket screws</h1>
      <form id="filters" phx-submit="apply">
        <label :for={{{k, title, choices}, axis} <- @fields}>
          {title}
          <select name={k} id={k} data-applied={@q[k]}>
            <option value="0" selected={@q[k] == 0}>Any</option>
            <option :for={{n, label} <- choices} value={n}
                    data-label={label} data-count={@counts[{axis, n}]} selected={@q[k] == n}>
              {label} ({@counts[{axis, n}]})
            </option>
          </select>
        </label>
        <button>Apply</button>
        <.link patch="/" id="clear">Clear</.link>
      </form>
      <p id="local" phx-update="ignore" aria-live="polite"></p>
      <a id="reload" hidden>Reload the updated catalog</a>
      <p id="matched" role="status">{length(@ids)} matches</p>
      <p :if={@ids == []}>No matching sizes. Clear a filter.</p>
      <.link :if={@limit > 0} patch={url(@q,0,0)} id="show-all">
        Showing {length(@parts)} of {length(@ids)}. Load all rows
      </.link>
      <ul>
        <li :for={{i, d, m, l} <- @parts} id={"row-#{i}"} hidden={i not in @ids}
            data-d={d} data-m={m} data-l={l}>
          <.link patch={url(@q,i,@limit)} aria-current={if @id == i, do: "true"}>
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
  secret_key_base: System.fetch_env!("EXAMPLE_SIGNING_KEY"),
  render_errors: [formats: [html: Shell], layout: false],
  live_view: [signing_salt: "catalog-example"],
  adapter: Bandit.PhoenixAdapter,
  pubsub_server: Bridge,
  url: [host: "127.0.0.1"],
  http: [ip: {127, 0, 0, 1}, port: String.to_integer(System.fetch_env!("EXAMPLE_PORT"))],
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
IO.puts("LIVE_READY #{port}")
Process.sleep(:infinity)
