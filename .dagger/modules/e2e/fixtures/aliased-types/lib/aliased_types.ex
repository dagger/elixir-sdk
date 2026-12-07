defmodule AliasedTypes do
  @moduledoc false

  # Every type below is written through an alias, so each one only reaches the
  # engine if the SDK resolves the alias to the module it names.

  use Dagger.Mod.Object, name: "AliasedTypes"

  alias AliasedTypes.Child
  alias AliasedTypes.Level, as: Severity
  alias Dagger.Directory, as: Dir
  alias Dagger.Void

  object do
    field :level, Severity.t() | nil
  end

  defn child() :: Child.t() do
    %Child{}
  end

  defn with_level(self, level: Severity.t()) :: __MODULE__.t() do
    %{self | level: level}
  end

  defn entries(dir: {Dir.t(), default_path: "lib"}) :: String.t() do
    with {:ok, entries} <- Dagger.Directory.entries(dir) do
      Enum.join(entries, " ")
    end
  end

  defn nothing() :: Void.t() do
    :ok
  end
end
