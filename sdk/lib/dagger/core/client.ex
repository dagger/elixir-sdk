defmodule Dagger.Core.Client do
  @moduledoc """
  GraphQL client for Dagger.
  """

  alias Dagger.Core.EngineConn
  alias Dagger.Core.ExecError
  alias Dagger.Core.GraphQL.Response
  alias Dagger.Core.GraphQLClient
  alias Dagger.Core.QueryBuilder, as: QB

  @type t :: %__MODULE__{
          url: String.t(),
          conn: EngineConn.t(),
          connect_opts: keyword(),
          served: pid() | nil
        }

  defstruct [:url, :conn, :connect_opts, :served]

  @doc false
  def connect(opts \\ []) do
    with {:ok, opts} <- NimbleOptions.validate(opts, connect_schema()),
         {:ok, conn} <- EngineConn.get(opts),
         {:ok, served} <- Agent.start(fn -> MapSet.new() end) do
      host = EngineConn.host(conn)

      {:ok,
       %__MODULE__{
         url: "http://#{host}/query",
         conn: conn,
         connect_opts: opts,
         served: served
       }}
    end
  end

  @doc false
  def connect_schema() do
    [
      workdir: [
        type: :string,
        doc: "Sets the engine workdir."
      ],
      load_workspace_modules: [
        type: :boolean,
        doc: "Opt into loading workspace modules for this connection.",
        default: false
      ],
      log_output: [
        type: {:or, [:atom, :pid]},
        doc: "The log device to write the progress.",
        default: :stderr
      ],
      connect_timeout: [
        type: :timeout,
        doc: "Sets timeout when connect to the engine.",
        default: :timer.seconds(10)
      ],
      query_timeout: [
        type: :timeout,
        doc: "Sets timeout when executing a query.",
        default: :infinity
      ]
    ]
  end

  @doc false
  def close(%__MODULE__{conn: conn, served: served}) do
    if served, do: Agent.stop(served)

    with :quit <- EngineConn.disconnect(conn) do
      :ok
    end
  end

  @doc """
  Send the raw GraphQL query to the Dagger.

  Returns a raw response from the Dagger.
  """
  def query(%__MODULE__{connect_opts: connect_opts} = client, query)
      when is_binary(query) do
    GraphQLClient.request(client.url, EngineConn.token(client.conn), query, %{},
      timeout: connect_opts[:query_timeout] || :timer.minutes(5)
    )
  end

  @doc """
  Send the `query_builder` to the Dagger and get the result from leaf node of
  the query.
  """
  def execute(client, query_builder) do
    with :ok <- serve_clients(client, [query_builder]),
         {:ok, data} <- run(client, QB.build(query_builder)) do
      {:ok, select(data, QB.path(query_builder))}
    end
  end

  @doc """
  Like `execute/2`, but sends every one of `query_builders` in a single request.

  Returns their results in the order of `query_builders`, or the first error
  any of them ran into.
  """
  def execute_all(client, [_ | _] = query_builders) do
    {q, paths} = QB.build_all(query_builders)

    with :ok <- serve_clients(client, query_builders),
         {:ok, data} <- run(client, q) do
      {:ok, Enum.map(paths, &select(data, &1))}
    end
  end

  # A client's bindings call its module's API, which the session serves only
  # once asked to: on the first query that starts from the client's
  # constructor, once per connection.
  defp serve_clients(client, query_builders) do
    roots =
      for qb <- query_builders, root = QB.root(qb), is_binary(root), do: String.downcase(root)

    Enum.reduce_while(Dagger.Clients.all(), :ok, fn {key, address, pin}, :ok ->
      case key in roots and serve(client, address, pin) do
        {:error, _} = error -> {:halt, error}
        _ -> {:cont, :ok}
      end
    end)
  end

  defp serve(%__MODULE__{served: served} = client, address, pin) do
    if served && Agent.get(served, &MapSet.member?(&1, {address, pin})) do
      :ok
    else
      query = QB.select(QB.query(), "serveModule", address: address, refPin: pin)

      case run(client, QB.build(query)) do
        {:ok, _} ->
          if served, do: Agent.update(served, &MapSet.put(&1, {address, pin}))
          :ok

        {:error, error} ->
          {:error, "the client module #{address} does not load: #{describe(error)}"}
      end
    end
  end

  defp describe(error) when is_exception(error), do: Exception.message(error)
  defp describe(error), do: inspect(error)

  defp run(client, q) do
    case query(client, q) do
      {:ok, %Response{errors: [error | _]}} ->
        error =
          case error.extensions["_type"] do
            "EXEC_ERROR" ->
              error.extensions
              |> ExecError.from_map()
              |> ExecError.with_original_error(error)

            _ ->
              error
          end

        {:error, error}

      {:ok, %Response{data: data}} ->
        {:ok, data}

      otherwise ->
        otherwise
    end
  end

  defp select(data, []), do: data

  defp select(data, [selector | selectors]) do
    select(Map.get(data, selector), selectors)
  end
end
