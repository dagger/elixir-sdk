defmodule Dagger.Mod.CodecPropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Dagger.Mod.{Decoder, Encoder}

  # Nothing here reaches the engine: an object of the module decodes from its
  # fields, and one that arrives as an id is only a query, loaded lazily.
  @dag %Dagger.Client{query_builder: Dagger.Core.QueryBuilder.query()}

  # A type the encoder and decoder both take, and a generator of its values.
  defp leaf_type do
    member_of([
      :integer,
      :float,
      :boolean,
      :string,
      SimpleEnum,
      EnumAliasValue,
      CodecLeaf,
      CodecNode
    ])
  end

  defp type do
    tree(leaf_type(), fn inner ->
      one_of([
        map(inner, &{:list, &1}),
        map(inner, &{:optional, &1})
      ])
    end)
  end

  defp value(:integer), do: one_of([integer(), integer(-(2 ** 70)..(2 ** 70))])
  defp value(:float), do: float()
  defp value(:boolean), do: boolean()
  defp value(:string), do: string(:utf8)
  defp value({:list, type}), do: list_of(value(type), max_length: 4)
  defp value({:optional, type}), do: one_of([constant(nil), value(type)])

  defp value(enum) when enum in [SimpleEnum, EnumAliasValue, Dagger.NetworkProtocol],
    do: member_of(Dagger.Mod.Enum.keys(enum))

  defp value(CodecLeaf) do
    gen all(name <- value(:string), level <- value({:optional, SimpleEnum})) do
      %CodecLeaf{name: name, level: level}
    end
  end

  defp value(CodecNode) do
    gen all(
          count <- value(:integer),
          ratio <- value(:float),
          enabled <- value(:boolean),
          tags <- value({:list, :string}),
          kind <- value(EnumAliasValue),
          leaf <- value({:optional, CodecLeaf}),
          leaves <- value({:list, CodecLeaf})
        ) do
      %CodecNode{
        count: count,
        ratio: ratio,
        enabled: enabled,
        tags: tags,
        kind: kind,
        leaf: leaf,
        leaves: leaves
      }
    end
  end

  defp typed_value do
    gen all(type <- type(), value <- value(type)) do
      {type, value}
    end
  end

  property "a value decodes back from what it encodes to" do
    check all({type, value} <- typed_value(), max_runs: 1000) do
      assert {:ok, json} = Encoder.validate_and_encode(value, type)
      assert {:ok, ^value} = Decoder.decode(json, type, @dag), inspect({type, json})
    end
  end

  # Any JSON document, of any shape.
  defp json_term do
    leaf = one_of([constant(nil), boolean(), integer(), float(), string(:utf8)])

    tree(leaf, fn inner ->
      one_of([
        list_of(inner, max_length: 3),
        map_of(string(:alphanumeric, max_length: 8), inner, max_length: 3)
      ])
    end)
  end

  # Any term the encoder might be handed by a function.
  defp any_term do
    one_of([
      json_term(),
      typed_value() |> map(&elem(&1, 1)),
      atom(:alphanumeric),
      loose_object()
    ])
  end

  # An object whose fields hold anything, of the declared type or not.
  defp loose_object do
    gen all(
          module <- member_of([CodecLeaf, CodecNode]),
          fields <- fixed_list(Enum.map(module.__object__(:fields), &loose_field/1))
        ) do
      struct(module, fields)
    end
  end

  defp loose_field({name, field_def}) do
    term = one_of([json_term(), atom(:alphanumeric), value(field_def.type)])
    map(term, &{name, &1})
  end

  property "the decoder answers ok or error for any document" do
    check all(type <- type(), term <- json_term(), max_runs: 1000) do
      assert {tag, _} = Decoder.decode(JSON.encode!(term), type, @dag)
      assert tag in [:ok, :error]
    end
  end

  property "what the encoder accepts decodes back unchanged" do
    check all(type <- type(), term <- any_term(), max_runs: 1000) do
      case Encoder.validate_and_encode(term, type) do
        {:ok, json} -> assert {:ok, ^term} = Decoder.decode(json, type, @dag), json
        {:error, _} -> :ok
      end
    end
  end

  property "the encoder answers ok or error for any value" do
    check all(type <- type(), term <- any_term(), max_runs: 1000) do
      assert {tag, _} = Encoder.validate_and_encode(term, type)
      assert tag in [:ok, :error]
    end
  end
end
