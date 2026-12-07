defmodule Dagger.Mod.Object.Meta do
  @moduledoc false

  def from_options(options) when is_list(options) do
  end

  def validate!(meta) do
    meta =
      Keyword.validate!(meta, [
        :type,
        doc: nil,
        default: nil,
        default_path: nil,
        deprecated: nil,
        ignore: nil
      ])

    :ok = Enum.each(meta, &validate/1)

    meta
  end

  defp validate({:type, type}) when is_atom(type) or is_tuple(type), do: :ok
  defp validate({:doc, doc}) when is_binary(doc) or is_nil(doc), do: :ok

  defp validate({:default, default}) do
    if default?(default) do
      :ok
    else
      raise ArgumentError,
            "default value `#{Macro.to_string(default)}` is not supported, " <>
              "expected a string, number, boolean, nil, enum member or a list of them"
    end
  end

  defp validate({:default_path, path}) when is_binary(path) or is_nil(path), do: :ok
  defp validate({:deprecated, reason}) when is_binary(reason) or is_nil(reason), do: :ok
  defp validate({:ignore, patterns}) when is_list(patterns) or is_nil(patterns), do: :ok

  # A default is sent to the engine as JSON, so it has to be a literal: a
  # string, a number (a negative one parses as a call to unary `-`), a boolean,
  # nil, an enum member written as `Enum.member` or a list of those.
  defp default?(default)
       when is_binary(default) or is_number(default) or is_boolean(default) or is_nil(default),
       do: true

  defp default?({:-, _, [number]}) when is_number(number), do: true
  defp default?(list) when is_list(list), do: Enum.all?(list, &default?/1)

  defp default?({{:., _, [{:__aliases__, _, aliases}, member]}, _, []})
       when is_list(aliases) and is_atom(member),
       do: true

  defp default?({:__aliases__, _, [member]}) when is_atom(member), do: true
  defp default?(_default), do: false
end
