defmodule Dagger.Mod.Scope do
  @moduledoc false

  defstruct [
    # A parent need to convert into module.
    :parent_name,
    # Data of the parent.
    :parent_json,
    # A function to invoke.
    :fn_name,
    # The arguments of the function.
    :input_args
  ]

  @doc """
  Build the scope from the request the generated entrypoint sends. The
  receiver's state and the arguments arrive as JSON text, the arguments as one
  object whose values are kept as JSON text each.
  """
  def from_request(%{} = request) do
    %__MODULE__{
      parent_name: request["receiverType"],
      parent_json: request["receiverValue"],
      fn_name: request["fnName"],
      input_args: input_args(request["fnArgs"])
    }
  end

  defp input_args(text) when text in [nil, ""], do: []

  defp input_args(text) do
    for {name, value} <- JSON.decode!(text) || %{} do
      %{"name" => name, "value" => JSON.encode!(value)}
    end
  end

  def fn_name(%__MODULE__{} = scope) do
    scope.fn_name |> Macro.underscore() |> String.to_existing_atom()
  end

  def args!(%__MODULE__{} = scope, arg_defs, dag) do
    scope.input_args
    |> fetch_args!()
    |> decode_args!(arg_defs, dag)
  end

  def into_module(%__MODULE__{} = scope, module, dag) do
    Dagger.Mod.Decoder.decode(scope.parent_json, {:optional, module}, dag)
  end

  defp fetch_args!(input_args) do
    Enum.into(input_args, %{}, fn %{"name" => name, "value" => value} ->
      {Macro.underscore(name), value}
    end)
  end

  # Get the value from a given `input_args` and make it positional by `args_def`.
  def decode_args!(input_args, arg_defs, dag) do
    for {name, arg_def} <- arg_defs do
      {:ok, value} =
        input_args
        |> Map.get(to_string(name))
        |> Dagger.Mod.Decoder.decode(arg_def[:type], dag)

      value
    end
  end
end
