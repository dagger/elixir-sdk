defmodule Dagger.Mod.RegistryTest do
  use ExUnit.Case, async: true

  alias Dagger.Mod.Registry

  test "register all returned modules" do
    assert Registry.register(Deps) |> Registry.all_modules() == [Deps, Deps.A, Deps.B, Deps.C]
  end

  test "get module by name" do
    registry = Registry.register(Deps)
    assert Registry.get_module_by_name!(registry, "A") == Deps.A
    assert_raise RuntimeError, fn -> Registry.get_module_by_name!(registry, "NotExist") end
  end

  test "register an enum that appears only as a field type" do
    assert Registry.register(EnumOnField) |> Registry.all_modules() ==
             [EnumOnField, EnumOnFieldChild, EnumWithOption, SimpleEnum]
  end

  test "register an object returned in a list or as optional" do
    assert Registry.register(WrappedReturns) |> Registry.all_modules() ==
             [WrappedReturns, WrappedReturns.ListLeaf, WrappedReturns.OptionalLeaf]
  end

  test "register objects that return each other or themselves once" do
    assert bounded(fn -> Registry.register(Cycle) |> Registry.all_modules() end) ==
             [Cycle, Cycle.B, Cycle.C]
  end

  # Registering a cycle used to recurse until the machine ran out of memory.
  # Run it in a process with a capped heap and a deadline, so a regression
  # fails this test instead.
  defp bounded(fun) do
    {pid, ref} =
      :erlang.spawn_opt(fn -> exit({:result, fun.()}) end, [
        :monitor,
        max_heap_size: %{size: 2_000_000, kill: true, error_logger: false}
      ])

    receive do
      {:DOWN, ^ref, :process, ^pid, {:result, result}} -> result
      {:DOWN, ^ref, :process, ^pid, reason} -> flunk("registration failed: #{inspect(reason)}")
    after
      5_000 ->
        Process.exit(pid, :kill)
        flunk("registration did not finish")
    end
  end

  test "no register itself recursively" do
    registry = Registry.register(ConstructorFunction)
    assert registry |> Registry.all_modules() == [ConstructorFunction]
  end
end
