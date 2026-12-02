defmodule Dagger.Mod.EntrypointTest do
  use ExUnit.Case, async: true

  alias Dagger.Mod.Entrypoint

  describe "render_types/1" do
    test "primitive arguments and return types" do
      types = Entrypoint.render_types(PrimitiveTypeArgs)

      assert types =~ ~S|typeDef.withObject("PrimitiveTypeArgs")|
      assert types =~ ~S|function("AcceptString", typeDef.withKind(TypeDefKind.STRING_KIND))|
      assert types =~ ~S|.withArg("name", typeDef.withKind(TypeDefKind.STRING_KIND))|
      assert types =~ ~S|function("AcceptInteger", typeDef.withKind(TypeDefKind.INTEGER_KIND))|
      assert types =~ ~S|function("AcceptFloat", typeDef.withKind(TypeDefKind.FLOAT_KIND))|
      assert types =~ ~S|.withArg("name", typeDef.withKind(TypeDefKind.BOOLEAN_KIND))|
    end

    test "defaults are JSON values" do
      types = Entrypoint.render_types(PrimitiveTypeDefaultArgs)

      assert types =~ ~S|defaultValue: ("\"Foo\"" :: Dagger.JSON!)|
      assert types =~ ~S|defaultValue: ("42" :: Dagger.JSON!)|
      assert types =~ ~S|defaultValue: ("false" :: Dagger.JSON!)|
    end

    test "objects, lists, optionals, scalars, enums and void" do
      assert Entrypoint.render_types(ObjectArgAndReturn) =~
               ~S|.withArg("container", typeDef.withObject("Container"))|

      assert Entrypoint.render_types(ListArgs) =~
               ~S|.withArg("alist", typeDef.withListOf(typeDef.withKind(TypeDefKind.STRING_KIND)))|

      assert Entrypoint.render_types(OptionalArgs) =~
               ~S|.withArg("s", typeDef.withOptional(true).withKind(TypeDefKind.STRING_KIND))|

      assert Entrypoint.render_types(AcceptAndReturnScalar) =~
               ~S|function("Accept", typeDef.withScalar("Platform"))|

      assert Entrypoint.render_types(ReturnVoid) =~
               ~S|function("ReturnVoid", typeDef.withKind(TypeDefKind.VOID_KIND).withOptional(true))|
    end

    test "argument options" do
      assert Entrypoint.render_types(ArgOptions) =~
               ~S|.withArg("dir", typeDef.withOptional(true).withObject("Directory"), description: "The directory to run on.", defaultPath: "/sdk/elixir", ignore: ["deps", "_build"])|
    end

    test "deprecations" do
      types = Entrypoint.render_types(DeprecatedDirective)

      assert types =~
               ~S|typeDef.withObject("DeprecatedDirective", deprecated: "module deprecation reason")|

      assert types =~
               ~S|.withField("f1", typeDef.withKind(TypeDefKind.STRING_KIND), deprecated: "deprecated field")|

      assert types =~ ~S|.withField("f2", typeDef.withKind(TypeDefKind.STRING_KIND))|
      assert types =~ ~S|.withDeprecated(reason: "deprecation reason")|
      assert types =~ ~S|.withDeprecated(reason: "docstring deprecation reason")|

      assert types =~
               ~S|.withArg("foo", typeDef.withKind(TypeDefKind.STRING_KIND), deprecated: "deprecated argument")|
    end

    test "roles and cache policies" do
      assert Entrypoint.render_types(CheckOption) =~ ".withCheck"
      assert Entrypoint.render_types(GenerateOption) =~ ".withGenerator"
      assert Entrypoint.render_types(UpOption) =~ ".withUp"
      assert Entrypoint.render_types(AgentOption) =~ ".withAgent"

      cache = Entrypoint.render_types(CacheOption)
      assert cache =~ ".withCachePolicy(FunctionCachePolicy.DEFAULT)\n"
      assert cache =~ ".withCachePolicy(FunctionCachePolicy.NEVER)"
      assert cache =~ ".withCachePolicy(FunctionCachePolicy.PER_SESSION)"
      assert cache =~ ~S|.withCachePolicy(FunctionCachePolicy.DEFAULT, timeToLive: "42s")|
    end

    test "only the main object has a constructor, declared or not" do
      assert Entrypoint.render_types(ConstructorFunction) =~ """
                     .withConstructor(
                       function("", typeDef.withObject("ConstructorFunction"))
                         .withArg("name", typeDef.withKind(TypeDefKind.STRING_KIND))
                     ),
             """

      types = Entrypoint.render_types(Deps)
      assert types =~ ~S|typeDef.withObject("A")|
      assert types =~ ~S|typeDef.withObject("B")|
      assert types =~ ~S|typeDef.withObject("C")|
      assert [_, _] = String.split(types, ".withConstructor(")
      assert types =~ ~S|function("", typeDef.withObject("Deps"))|
    end

    test "module enums are declared, core enums only referenced" do
      types = Entrypoint.render_types(EnumOnField)

      assert types =~
               ~S|.withField("severity", typeDef.withOptional(true).withEnum("EnumWithOption"))|

      assert types =~ ~S|typeDef.withEnum("SimpleEnum", description: "A severity level.")|

      assert types =~
               ~S|.withEnumMember("unknown", value: "unknown", description: "Unknown severity")|

      core = Entrypoint.render_types(AcceptAndReturnEnum)
      assert core =~ ~S|function("Accept", typeDef.withEnum("NetworkProtocol"))|
      refute core =~ "typeDef.withEnum(\"NetworkProtocol\")\n"
    end

    test "a collection names its members" do
      types = Entrypoint.render_types(Collection)

      assert types =~ ".withCollection\n"
      assert types =~ ~S|.withCollectionKeys("keys")|
      assert types =~ ~S|.withCollectionGet("Lookup")|
      refute types =~ "withCollectionDelta"
      refute Entrypoint.render_types(Deps) =~ "withCollection"
    end

    test "a collection without the delta field it names is refused" do
      assert_raise ArgumentError, ~r/needs the field :changes/, fn ->
        Entrypoint.render_types(CollectionWithoutNamedDelta)
      end
    end

    test "a collection without its get function is refused" do
      assert_raise ArgumentError, ~r/needs the function :get/, fn ->
        Entrypoint.render_types(CollectionWithoutGet)
      end
    end

    test "descriptions" do
      types = Entrypoint.render_types(DocObjects)

      assert types =~
               ~S|typeDef.withObject("DocObjects", description: "The root object documentation.")|

      assert types =~
               ~S|typeDef.withObject("DocObjectsChild", description: "The child object documentation.")|
    end
  end

  test "render_main/2 runs the module at the client version" do
    main = Entrypoint.render_main(Deps.A, "v1.0.0-beta.31")

    assert main =~ ~S|let clientVersion: String! = "v1.0.0-beta.31"|
    assert main =~ ~S|"Dagger.Mod.call(Deps.A, \"/dagger/result.json\")"|
  end

  describe "objects/2 and write/4" do
    setup do
      output = Path.join(System.tmp_dir!(), "entrypoint-#{System.unique_integer([:positive])}")
      on_exit(fn -> File.rm_rf!(output) end)
      %{output: output}
    end

    test "objects/2 lists the objects the application declares", %{output: output} do
      path = Path.join(output, "objects.json")
      Entrypoint.objects(:dagger, path)

      objects = JSON.decode!(File.read!(path))
      assert "EmptyArgs" in objects
      assert "DocObjectsChild" in objects
      refute "SimpleEnum" in objects
    end

    test "write/4 writes the main object's types.dang and main.dang", %{output: output} do
      Entrypoint.write(:dagger, "EmptyArgs", output, "v1.0.0-beta.31")

      assert File.read!(Path.join(output, "types.dang")) == Entrypoint.render_types(EmptyArgs)
      assert File.read!(Path.join(output, "main.dang")) =~ "Dagger.Mod.call(EmptyArgs,"
    end

    test "write/4 refuses an object the application does not declare", %{output: output} do
      assert_raise RuntimeError, ~r/declares no object named "Nope"/, fn ->
        Entrypoint.write(:dagger, "Nope", output, "v1.0.0-beta.31")
      end
    end
  end
end
