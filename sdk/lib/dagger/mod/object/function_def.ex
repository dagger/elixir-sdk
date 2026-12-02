defmodule Dagger.Mod.Object.FunctionDef do
  @moduledoc false

  # A function declaration from `Dagger.Mod.Object.defn/2`, `defn/3` or `defn/4`.

  @enforce_keys [:self, :args, :return]
  defstruct @enforce_keys ++
              [:cache_policy, check: false, generate: false, up: false, agent: false]
end
