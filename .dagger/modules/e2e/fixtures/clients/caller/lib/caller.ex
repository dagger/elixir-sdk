defmodule Caller do
  @moduledoc false

  use Dagger.Mod.Object, name: "Caller"

  defn greet() :: String.t() do
    dag() |> Dagger.Client.lister() |> Dagger.Lister.greet()
  end
end
