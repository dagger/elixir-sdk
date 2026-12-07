defmodule Dagger.Mod.Helper do
  @moduledoc false

  @doc """
  Convert the `name` into string camel case.
  """
  def camelize(name) do
    name |> to_string() |> Macro.camelize()
  end

  @doc """
  The kind of a compiled type: `:object`, `:enum` or `:scalar` for a module
  that declares one through `Dagger.Core.Base`, `nil` for anything else (a
  primitive, a list, an optional, a module that isn't a Dagger type, or a
  core interface or input, which a module can't declare or decode).

  The module is loaded first, so the answer doesn't depend on whether
  something else happened to load it already.
  """
  @spec kind(term()) :: :object | :enum | :scalar | nil
  def kind(type) when is_atom(type) do
    with true <- Code.ensure_loaded?(type) and function_exported?(type, :__kind__, 0),
         kind when kind in [:object, :enum, :scalar] <- type.__kind__() do
      kind
    else
      _ -> nil
    end
  end

  def kind(_type), do: nil

  @doc """
  Whether `type` is an object declared with `use Dagger.Mod.Object`, as
  opposed to an object of the core API.
  """
  def mod_object?(type) do
    kind(type) == :object and function_exported?(type, :__object__, 1)
  end

  @doc """
  Map `fun` over `list`, where `fun` returns `{:ok, value}` or an error. Returns
  `{:ok, values}` in order, or the first error, without calling `fun` again.
  """
  def map_ok(list, fun) when is_list(list) do
    list
    |> Enum.reduce_while({:ok, []}, fn item, {:ok, acc} ->
      case fun.(item) do
        {:ok, value} -> {:cont, {:ok, [value | acc]}}
        error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, values} -> {:ok, Enum.reverse(values)}
      error -> error
    end
  end
end
