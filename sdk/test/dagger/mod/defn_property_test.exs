defmodule Dagger.Mod.DefnPropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  # Each generated type: the source written in `defn`, the type registration
  # should compile it to, and a generator of a literal default for it.
  defp leaf_type do
    one_of([
      constant({"integer()", :integer, integer()}),
      constant({"float()", :float, float()}),
      constant({"boolean()", :boolean, boolean()}),
      constant({"String.t()", :string, string(:alphanumeric)}),
      constant({"binary()", :string, string(:alphanumeric)}),
      constant({"Dagger.Container.t()", Dagger.Container, nil}),
      constant({"Container.t()", Dagger.Container, nil})
    ])
  end

  defp list_default(nil), do: nil
  defp list_default(gen), do: list_of(gen, max_length: 3)

  defp arg_type do
    tree(leaf_type(), fn inner ->
      one_of([
        map(inner, fn {src, type, gen} -> {"list(#{src})", {:list, type}, list_default(gen)} end),
        map(inner, fn {src, type, gen} -> {"[#{src}]", {:list, type}, list_default(gen)} end)
      ])
    end)
    |> bind(fn {src, type, default} = t ->
      one_of([
        constant(Tuple.insert_at(t, 3, false)),
        constant({"#{src} | nil", {:optional, type}, default, true})
      ])
    end)
  end

  defp arg do
    gen all(
          {src, type, default_gen, optional?} <- arg_type(),
          doc <- one_of([constant(nil), string(:alphanumeric)]),
          default <-
            if(default_gen, do: one_of([constant(:none), default_gen]), else: constant(:none))
        ) do
      %{src: src, type: type, optional?: optional?, doc: doc, default: default}
    end
  end

  defp signature do
    gen all(
          names <- uniq_list_of(arg_name(), max_length: 6),
          args <- list_of(arg(), length: length(names)),
          self? <- boolean()
        ) do
      %{self?: self?, args: Enum.zip(names, args)}
    end
  end

  defp arg_name do
    gen all(
          first <- member_of(Enum.to_list(?a..?z)),
          # Up to 252 characters: the Erlang compiler renames a variable to
          # `_name@1`, and the result must still fit the 255-character atom
          # limit, so a plain `def` takes no longer name either.
          len <- one_of([integer(0..8), integer(240..251), integer(0..251)]),
          rest <- string(Enum.concat([?a..?z, ?0..?9, [?_]]), length: len),
          name = String.to_atom(<<first>> <> rest),
          valid_name?(name)
        ) do
      name
    end
  end

  defp valid_name?(name) do
    s = Atom.to_string(name)

    s =~ ~r/^[a-z][a-z0-9_]*$/ and
      name not in [:do, :end, :fn, :when, :and, :or, :not, :in, :self]
  end

  defp render_arg({name, arg}) do
    opts =
      [
        arg.doc && "doc: #{inspect(arg.doc)}",
        arg.default != :none &&
          "default: #{inspect(arg.default, charlists: :as_lists, limit: :infinity, printable_limit: :infinity)}"
      ]
      |> Enum.filter(& &1)

    spec = if opts == [], do: arg.src, else: "{#{arg.src}, #{Enum.join(opts, ", ")}}"
    "#{name}: #{spec}"
  end

  defp compile(sig, return \\ "String.t()") do
    mod = Module.concat(__MODULE__, "M#{System.unique_integer([:positive])}")
    params = Enum.map_join(sig.args, ", ", &render_arg/1)

    params =
      cond do
        sig.self? and sig.args != [] -> "self, [#{params}]"
        sig.self? -> "self"
        true -> "#{params}"
      end

    src = """
    defmodule #{inspect(mod)} do
      use Dagger.Mod.Object, name: "M"
      alias Dagger.Container, warn: false

      # `mix test` compiles without debug info, which carries the typespecs.
      @compile :debug_info

      object do
      end

      defn fun(#{params}) :: #{return} do
        binding()
      end
    end
    """

    {mod, binary, src} = compile_string(mod, src)
    {mod, binary, src}
  end

  defp compile_string(mod, src) do
    modules = Code.with_diagnostics(fn -> Code.compile_string(src) end) |> elem(0)
    assert {^mod, binary} = List.keyfind(modules, mod, 0), src
    {mod, binary, src}
  end

  # A plain module that declares by hand the `@spec` `defn` should generate
  # for `sig`: `t()` for `self`, then `name :: type` for each argument, and no
  # trace of a default.
  defp compile_reference(sig, return) do
    mod = Module.concat(__MODULE__, "R#{System.unique_integer([:positive])}")
    self_spec = if sig.self?, do: ["t()"], else: []
    arg_specs = for {name, arg} <- sig.args, do: "#{name} :: #{arg.src}"
    specs = Enum.join(self_spec ++ arg_specs, ", ")
    params = Enum.map_join(self_spec ++ arg_specs, ", ", fn _ -> "_" end)

    src = """
    defmodule #{inspect(mod)} do
      alias Dagger.Container, warn: false

      @compile :debug_info

      defstruct []
      @type t() :: %__MODULE__{}

      @spec fun(#{specs}) :: #{return}
      def fun(#{params}), do: nil
    end
    """

    compile_string(mod, src)
  end

  defp fetch_specs(binary) do
    {:ok, specs} = Code.Typespec.fetch_specs(binary)

    for {{name, arity}, clauses} <- specs do
      {{name, arity},
       Enum.map(clauses, &(Code.Typespec.spec_to_quoted(name, &1) |> Macro.to_string()))}
    end
  end

  defp defaulted?(arg), do: arg.default != :none or arg.optional?

  property "defn registers what it declares and defines a callable function" do
    check all(sig <- signature(), max_runs: 200) do
      {mod, _binary, src} = compile(sig)
      fun_def = mod.__object__(:function, :fun)

      assert fun_def.self == sig.self?, src
      assert Keyword.keys(fun_def.args) == Keyword.keys(sig.args), src

      for {name, arg} <- sig.args do
        meta = fun_def.args[name]
        assert meta[:type] == arg.type, src
        assert meta[:doc] == arg.doc, src

        if arg.default != :none do
          assert meta[:default] == arg.default, src
        end
      end

      self_args = if sig.self?, do: [:me], else: []
      total = length(self_args) + length(sig.args)
      required = Enum.reject(sig.args, fn {_, arg} -> defaulted?(arg) end)
      min = length(self_args) + length(required)

      for arity <- min..total//1 do
        assert function_exported?(mod, :fun, arity), "fun/#{arity} missing\n#{src}"
      end

      # Every argument given.
      values = for {name, _} <- sig.args, do: {name, {:given, name}}
      result = apply(mod, :fun, self_args ++ Keyword.values(values))

      for {name, value} <- values, do: assert(result[name] == value, src)

      # Only the required ones: every other one takes its default.
      given = for {name, _} <- required, do: {:given, name}
      result = apply(mod, :fun, self_args ++ given)

      for {name, arg} <- sig.args do
        expected =
          cond do
            not defaulted?(arg) -> {:given, name}
            arg.default != :none -> arg.default
            true -> nil
          end

        assert result[name] == expected, src
      end
    end
  end

  property "defn declares a typespec for the full arity only" do
    check all(
            sig <- signature(),
            {return, _, _, _} <- arg_type(),
            max_runs: 100
          ) do
      {_mod, binary, src} = compile(sig, return)
      {_ref, ref_binary, ref_src} = compile_reference(sig, return)

      arity = length(sig.args) + if(sig.self?, do: 1, else: 0)
      specs = fetch_specs(binary)

      assert [{{:fun, ^arity}, [_]}] = specs, src
      assert specs == fetch_specs(ref_binary), src <> "\n" <> ref_src
    end
  end
end
