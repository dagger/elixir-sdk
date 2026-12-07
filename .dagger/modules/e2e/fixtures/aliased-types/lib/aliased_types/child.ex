defmodule AliasedTypes.Child do
  @moduledoc false

  use Dagger.Mod.Object, name: "AliasedTypesChild"

  object do
  end

  defn message() :: String.t() do
    "Hello from Child"
  end
end
