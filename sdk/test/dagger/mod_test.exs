defmodule Dagger.ModTest do
  use ExUnit.Case, async: true

  setup do
    output = Path.join(System.tmp_dir!(), "result-#{System.unique_integer([:positive])}.json")
    on_exit(fn -> File.rm(output) end)
    %{output: output}
  end

  test "call/4 writes the result of a function", %{output: output} do
    request =
      JSON.encode!(%{
        "receiverType" => "PrimitiveTypeArgs",
        "receiverValue" => "{}",
        "fnName" => "acceptString",
        "fnArgs" => JSON.encode!(%{"name" => "world"})
      })

    assert :ok = Dagger.Mod.call(nil, PrimitiveTypeArgs, request, output)
    assert File.read!(output) == ~s("Hello, world")
  end

  test "call/4 constructs an object without init from its struct's defaults", %{output: output} do
    request =
      JSON.encode!(%{
        "receiverType" => "ObjectField",
        "receiverValue" => nil,
        "fnName" => "",
        "fnArgs" => "{}"
      })

    assert :ok = Dagger.Mod.call(nil, ObjectField, request, output)
    assert JSON.decode!(File.read!(output)) == %{"name" => nil}
  end
end
