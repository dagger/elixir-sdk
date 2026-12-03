defmodule Dagger.Mod.ID do
  @moduledoc false

  # A function's return value fetches its objects' ids in bulk with `load/1`,
  # where `Dagger.ID.id!/1` would cost a round-trip for each.

  alias Dagger.Core.Client
  alias Dagger.Core.QueryBuilder, as: QB

  @doc """
  Fetch the ids of `resources`, a round-trip for each client they come from.

  Returns a map from each resource to its id, or the first error a request ran
  into.
  """
  def load(resources) do
    resources
    |> Enum.uniq()
    |> Enum.group_by(& &1.client)
    |> Enum.reduce_while({:ok, %{}}, fn {client, resources}, {:ok, ids} ->
      selections = Enum.map(resources, &QB.select(&1.query_builder, "id"))

      case Client.execute_all(client, selections) do
        {:ok, loaded} -> {:cont, {:ok, Map.merge(ids, Map.new(Enum.zip(resources, loaded)))}}
        error -> {:halt, error}
      end
    end)
  end
end
