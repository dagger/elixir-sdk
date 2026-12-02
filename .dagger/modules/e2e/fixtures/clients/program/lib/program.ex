defmodule Program do
  @moduledoc false

  def greet do
    Dagger.with_connection(fn dag -> dag |> Dagger.Client.lister() |> Dagger.Lister.greet() end)
  end
end
