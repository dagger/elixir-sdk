defmodule Dagger.Mod.Registry do
  @moduledoc false

  alias Dagger.Mod.Helper

  defstruct modules: %{}, enums: []

  def register(root_module) do
    walk([root_module], MapSet.new(), %__MODULE__{})
  end

  def put_module(%__MODULE__{} = registry, module) when is_atom(module) do
    case Helper.kind(module) do
      :enum ->
        %__MODULE__{registry | enums: [module | registry.enums]}

      :object ->
        %__MODULE__{registry | modules: Map.put(registry.modules, module.__name__(), module)}

      _ ->
        registry
    end
  end

  def all_modules(%__MODULE__{} = registry) do
    (Map.values(registry.modules) ++ registry.enums) |> Enum.sort()
  end

  def get_module_by_name!(%__MODULE__{} = registry, name) when is_binary(name) do
    case registry.modules[name] do
      nil -> raise "Cannot find `#{name}` in the registry."
      module -> module
    end
  end

  # Registers every type reachable from the root, each once: the visited set
  # is shared by the whole walk, so objects that return each other, directly
  # or through others, are not walked again.
  defp walk([], _seen, registry), do: registry

  defp walk([module | rest], seen, registry) do
    if MapSet.member?(seen, module) do
      walk(rest, seen, registry)
    else
      walk(references(module) ++ rest, MapSet.put(seen, module), put_module(registry, module))
    end
  end

  # The types a module object refers to that the registry holds: the enums
  # among its field and argument types, and the module objects its functions
  # return. An enum that only appears as a field type is never a function
  # argument, so the fields count too, or the engine rejects the field with
  # "missing mod type".
  defp references(module) do
    if Helper.mod_object?(module) do
      functions = Keyword.values(module.__object__(:functions))

      field_types =
        Enum.map(module.__object__(:fields), fn {_name, field_def} -> field_def.type end)

      arg_types = for fun_def <- functions, {_name, arg_def} <- fun_def.args, do: arg_def[:type]

      enums =
        (field_types ++ arg_types)
        |> Enum.map(&unwrap/1)
        |> Enum.filter(&(Helper.kind(&1) == :enum))

      # A function may return a list of objects, or an optional one: the
      # object is what gets registered.
      returns =
        functions
        |> Enum.map(&unwrap(&1.return))
        |> Enum.filter(&Helper.mod_object?/1)

      enums ++ returns
    else
      []
    end
  end

  defp unwrap({:list, type}), do: unwrap(type)
  defp unwrap({:optional, type}), do: unwrap(type)
  defp unwrap(type), do: type
end
