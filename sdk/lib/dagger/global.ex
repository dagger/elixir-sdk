defmodule Dagger.Global do
  @moduledoc false

  use GenServer

  @doc """
  Starting the process and connecting it to the Dagger, or holding a client
  already connected.
  """
  def start_link(dag_or_opts \\ []) do
    GenServer.start_link(__MODULE__, dag_or_opts, name: __MODULE__)
  end

  @doc """
  Get the Dagger client.
  """
  def dag() do
    GenServer.call(__MODULE__, :dag)
  end

  @doc """
  Close the Dagger client.
  """
  def close() do
    GenServer.stop(__MODULE__, :normal)
  end

  @impl GenServer
  def init(%Dagger.Client{} = dag), do: {:ok, dag}

  def init([]) do
    with {:error, reason} <- Dagger.connect(), do: {:stop, reason}
  end

  @impl GenServer
  def handle_call(:dag, _from, dag), do: {:reply, dag, dag}

  @impl GenServer
  def terminate(_reason, dag) do
    Dagger.close(dag)
  end
end
