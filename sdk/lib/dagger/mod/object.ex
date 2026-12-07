defmodule Dagger.Mod.Object do
  @moduledoc """
  Declare a module as an object type.

  ## Declare an object

  Add `use Dagger.Mod.Object` to the Elixir module that want to be a
  Dagger module and give a name through `:name` configuration:

      defmodule Potato do
        use Dagger.Mod.Object, name: "Potato"

        # ...
      end

  The module also support documentation by using Elixir standard documentation,
  `@moduledoc`.

  ## Declare a function

  The module provides a `defn`, a macro for declare a function.
  Let's declare a new function named `echo` that accepts a `name` as a string
  and return a container that echo a name in the module `Potato` from the previous
  section:

      defmodule Potato do
        use Dagger.Mod.Object, name: "Potato"

        defn echo(name: String.t()) :: Dagger.Container.t() do
          dag()
          |> Dagger.Client.container()
          |> Dagger.Container.from("alpine")
          |> Dagger.Container.with_exec(["echo", name])
        end
      end

  From the example above, the `defn` allows you to annotate a type to function
  arguments and return type by using Elixir Typespec. The type will convert to
  a Dagger type when registering a module.

  The supported types are:

  1. `integer()` for an integer type.
  2. `float()` for a float type.
  3. `boolean()` for a boolean type.
  4. `String.t()` or `binary()` for a string type.
  5. `list(type)` or `[type]` for a list type.
  6. `type | nil` for optional type.
  7. Any type that generated under `Dagger` namespace (`Dagger.Container.t()`,
     `Dagger.Directory.t()`, etc.).
  8. Any module that declares `use Dagger.Mod.Object` or `use Dagger.Mod.Enum`.

  The function also support documentation by using Elixir standard documentation,
  `@doc`.

  A function may take the object itself as its first argument by naming it
  `self`:

      defn with_name(self, name: String.t()) :: __MODULE__.t() do
        %__MODULE__{self | name: name}
      end

  ## Configure a function

  `defn` accepts an optional flag and an optional keyword list of options
  after the return type, in that order:

      defn lint() :: Dagger.Void.t(), :check do
        # ...
      end

      defn build(source: Dagger.Directory.t()) :: Dagger.Void.t(),
             :check,
             cache: {:ttl, "30s"} do
        # ...
      end

      defn version() :: String.t(), cache: :never do
        # ...
      end

  The flag is a bare atom, never a list, because a function declares at most
  one: `:check`, `:generate`, `:up` and `:agent` each run the function a
  different way, so a function is one of them, never several at once.

  The supported flags are:

  | Flag        | Description                                                                                                                                                                     |
  | ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
  | `:check`    | Discover and run this function with `dagger check`. Returns `Dagger.Void.t()` and takes no required arguments.                                                                  |
  | `:generate` | Register this function as a generator, run by `dagger generate` and, unless `--no-generate`, by `dagger check`. Returns `Dagger.Changeset.t()` and takes no required arguments. |
  | `:up`       | Start the service this function returns with `dagger start`, alias `dagger up`. Returns `Dagger.Service.t()` and takes no required arguments.                                   |
  | `:agent`    | Register this function as agent middleware, composed by `dagger agent`. Returns `Dagger.LLM.t()` and requires a single `Dagger.LLM.t()` argument, the base.                     |

  The supported options are:

  | Option   | Value              | Description                                            |
  | -------- | ------------------ | ------------------------------------------------------ |
  | `cache:` | `:default`         | Cache the result with the engine default policy.       |
  | `cache:` | `:never`           | Never cache the result.                                |
  | `cache:` | `:per_session`     | Cache the result for the duration of a session.        |
  | `cache:` | `{:ttl, duration}` | Cache the result for `duration`, e.g. `{:ttl, "30s"}`. |

  A cache `duration` is a duration string such as `"30s"`, `"10m"` or `"1h30m"`.
  The engine rejects a value outside 1 second to 7 days.

  See `defn/4` for the full grammar.

  ## Declare a constructor

  A function named `init` becomes the object constructor. It is called when the
  object is first created, and its return value becomes the object:

      defmodule Potato do
        use Dagger.Mod.Object, name: "Potato"

        object do
          field(:name, String.t())
        end

        defn init(name: {String.t(), default: "potato"}) :: __MODULE__.t() do
          %__MODULE__{name: name}
        end
      end

  No flag can be used on `init`.

  ## Declare fields

  Use `object/1` and `field/3` to declare an object that carries state between
  function calls:

      object do
        field(:name, String.t())
        field(:size, integer() | nil)
      end

  A field typed as optional (`type | nil`) is not enforced when building the
  struct. `field/3` accepts `:doc` and `:deprecated`.

  ## Declare argument options

  An argument may carry options by wrapping its type in a tuple:

      defn entries(dir: {Dagger.Directory.t(), doc: "The directory.", default_path: "/"}) ::
             [String.t()] do
        # ...
      end

  The supported argument options are `:doc`, `:default`, `:default_path`,
  `:ignore` and `:deprecated`.

  ## Argument defaults

  An argument that the engine may leave out is also optional to an Elixir
  caller. An argument that declares a `:default` takes it as its Elixir
  default, and an argument typed as optional (`type | nil`) defaults to `nil`:

      defn echo(message: String.t() | nil, greeting: {String.t(), default: "Hello"}) ::
             String.t() do
        # compiles to `def echo(message \\\\ nil, greeting \\\\ "Hello")`
        "\#{greeting}, \#{message}"
      end

      echo()
      #=> "Hello, "

  Defaults follow Elixir's own rules, so an optional argument declared before a
  required one shifts the meaning of the shorter arities - `defn f(a: String.t()
  | nil, b: String.t())` compiles to `def f(a \\\\ nil, b)`, whose `f/1` takes
  `b`. Declare required arguments first to avoid it.

  ## Declare a collection

  A collection is an object of many items, selected by key. The engine gives it
  `keys`, `get`, `list` and `subset`. Mark the object with `:collection`:

      defmodule Items do
        use Dagger.Mod.Object, name: "Items", collection: true

        object do
          field(:keys, [String.t()])
          field(:delta, Dagger.CollectionDelta.t() | nil)
        end

        defn get(key: String.t()) :: Item.t() do
          %Item{name: key}
        end
      end

  Its members go by the engine's names: the field `keys`, a list of strings,
  numbers, booleans, scalars or enum members; the function `get`, which takes
  one required argument of the key type and returns an object; and, if
  declared, the field `delta`, which the engine fills with the keys a selection
  added and removed. Name other members with `collection: [keys: :names, get:
  :lookup, delta: :changes]`. Generation refuses a collection whose members
  break these rules.

  ## Deprecation

  A module, function, field, argument or enum member can be marked as
  deprecated. Modules and functions use the standard Elixir annotations:

      @moduledoc deprecated: "Use `NewPotato` instead."

      @doc deprecated: "Use `echo2/1` instead."
      defn echo(name: String.t()) :: String.t() do
        # ...
      end

  A field, an argument and an enum member each use their own `:deprecated`
  option:

      field(:name, String.t(), deprecated: "Use `:title` instead.")

      defn echo(name: {String.t(), deprecated: "Use `title` instead."}) :: String.t() do
        # ...
      end

      use Dagger.Mod.Enum,
        name: "Severity",
        values: [:high, low: [deprecated: "Use `high` instead."]]
  """

  @type function_name() :: atom()
  @type function_def() :: {function_name(), keyword()}

  alias Dagger.Mod.Object.Defn
  alias Dagger.Mod.Object.Meta
  alias Dagger.Mod.Object.Options

  @doc """
  Get module deprecation reason if deprecated from docs annotation metadata

  Return `{:deprecated, reason}` or `nil` if the module did not specify `@moduledoc deprecated: "reason"`
  """
  def get_module_deprecated(module), do: docs(module).deprecated

  @doc """
  Get function deprecation reason if deprecated from docs or attribute

  Return `{:deprecated, reason}` or `nil` if the function did not specify `@deprecated reason` attributes or `@doc deprecated: "reason" docstring`
  """
  def get_function_deprecated(module, func_name) do
    module |> docs() |> function_docs(func_name) |> elem(1)
  end

  @doc """
  Get module documentation.

  Returns module doc string or `nil` if the given module didn't have a documentation.
  """
  @spec get_module_doc(module()) :: String.t() | nil
  def get_module_doc(module), do: docs(module).doc

  @doc """
  Get function documentation.

  Return doc string or `nil` if that function didn't have a documentation.
  """
  @spec get_function_doc(module(), function_name()) :: String.t() | nil
  def get_function_doc(module, name) do
    module |> docs() |> function_docs(name) |> elem(0)
  end

  defp function_docs(docs, name), do: Map.get(docs.functions, name, {nil, nil})

  @doc false
  # Everything registration reads from the documentation of `module`, which
  # `Code.fetch_docs/1` reads from the module's .beam file each time it is
  # called: the module's doc and deprecation, and each function's, by name.
  def docs(module) do
    {:docs_v1, _, :elixir, _, module_doc, metadata, function_docs} = Code.fetch_docs(module)

    functions =
      for {{:function, name, _}, _, _, doc, metadata} <- Enum.reverse(function_docs),
          into: %{},
          # Reversed, so that the first entry of a name is the one kept.
          do: {name, {doc_text(doc), deprecated(metadata)}}

    %{doc: doc_text(module_doc), deprecated: deprecated(metadata), functions: functions}
  end

  defp doc_text(%{"en" => doc}), do: String.trim(doc)
  defp doc_text(_none_or_hidden), do: nil

  defp deprecated(%{deprecated: reason}), do: {:deprecated, reason}
  defp deprecated(_metadata), do: nil

  defmacro __before_compile__(env) do
    :ok = require_object_for_self!(env)

    quote do
      unquote(object_table(env))
    end
  end

  # A function that takes `self` is typed as taking `t()`, which only `object/1`
  # declares. Without it, Elixir rejects the spec with "type t/0 undefined",
  # which names neither `self` nor the fix. This runs at the end of the module
  # because `object/1` may come after the function.
  defp require_object_for_self!(env) do
    case Module.get_attribute(env.module, :dagger_self_defn) do
      [] ->
        :ok

      self_defns ->
        if Module.defines_type?(env.module, {:t, 0}) do
          :ok
        else
          {name, line} = List.last(self_defns)

          raise CompileError,
            file: env.file,
            line: line,
            description:
              "`defn #{name}` takes `self`, but #{inspect(env.module)} declares no object. " <>
                "Declare one with `object do ... end`, even an empty one, " <>
                "or remove `self` from `defn #{name}`"
        end
    end
  end

  # The declarations, read from the attributes they accumulate in while the
  # module compiles and written into the module as constants. Read back through
  # `__info__(:attributes)` instead, every lookup decoded all of them again, so
  # finding one function cost as much as the whole module has.
  defp object_table(env) do
    functions = declared(env.module, :function)
    fields = declared(env.module, :field)

    quote do
      def __object__(:functions), do: unquote(Macro.escape(functions))

      def __object__(:fields), do: unquote(Macro.escape(fields))

      def __object__(:name), do: unquote(Module.get_attribute(env.module, :dagger_object_name))

      def __object__(:collection),
        do: unquote(Module.get_attribute(env.module, :dagger_collection))

      # Get a function definition.
      def __object__(:function, name) do
        Keyword.fetch!(__object__(:functions), name)
      end
    end
  end

  defp declared(module, attribute) do
    module |> Module.get_attribute(attribute) |> Enum.reverse()
  end

  defmacro __using__(opts) do
    name = opts[:name]

    collection =
      case opts[:collection] do
        falsy when falsy in [nil, false] -> nil
        true -> [keys: :keys, get: :get, delta: :delta]
        roles -> Keyword.merge([keys: :keys, get: :get, delta: :delta], roles)
      end

    quote do
      use Dagger.Core.Base, kind: :object, name: unquote(name)

      import Dagger.Mod.Object, only: [defn: 2, defn: 3, defn: 4, field: 2, field: 3, object: 1]
      import Dagger.Global, only: [dag: 0]

      Module.register_attribute(__MODULE__, :function, accumulate: true, persist: true)
      Module.register_attribute(__MODULE__, :field, accumulate: true, persist: true)
      Module.register_attribute(__MODULE__, :dagger_self_defn, accumulate: true)

      @dagger_object_name unquote(name)
      @dagger_collection unquote(collection)
      @before_compile Dagger.Mod.Object
    end
  end

  @doc """
  Declare a function.

  See `defn/4` to configure the declared function.
  """
  defmacro defn(call, do: block) do
    build(call, nil, [], block)
  end

  @doc """
  Declare a function with a flag or with options.

  The second argument is either a flag, written as a bare atom, or a keyword
  list of options:

      defn lint() :: Dagger.Void.t(), :check do
        # ...
      end

      defn build(source: Dagger.Directory.t()) :: Dagger.Container.t(),
             cache: {:ttl, "30s"} do
        # ...
      end

  See `defn/4` for both at once, and for what each flag and option means.
  """
  defmacro defn(call, flag, do: block) when is_atom(flag) do
    build(call, flag, [], block)
  end

  defmacro defn(call, opts, do: block) do
    build(call, nil, opts, block)
  end

  @doc """
  Declare a function with a flag and options.

  The flag comes right after the return type, and the options after it:

      defn hello() :: Dagger.Void.t(), :check, cache: {:ttl, "30s"} do
        # ...
      end

  A function declares at most one flag, so the flag is a bare atom rather than
  a list: `:check`, `:generate`, `:up` and `:agent` each run the function a
  different way, and a function is one of them, never several at once.

  ## Flags

    * `:check` - discover and run this function with `dagger check`. The
      function fails the check when it raises or returns an error.

      A check must return `Dagger.Void.t()` and be callable with no arguments,
      because `dagger check` runs it on its own.

    * `:generate` - register this function as a generator, run by
      `dagger generate`. Generators also run as part of `dagger check` unless
      it is given `--no-generate`.

      A generator must return `Dagger.Changeset.t()` and, like a check, be
      callable with no arguments.

    * `:up` - start the service this function returns with `dagger start`,
      alias `dagger up`.

      An up function must return `Dagger.Service.t()` and be callable with no
      arguments.

    * `:agent` - register this function as agent middleware, discovered and
      composed by `dagger agent`.

      An agent must return `Dagger.LLM.t()` and require exactly one argument,
      the base `Dagger.LLM.t()` the compose fold supplies. Any other argument
      it declares has to be one the caller can leave out.

  An argument does not count against "no arguments" when the engine can supply
  it: one carrying a `:default` or a `:default_path`, or typed as optional
  (`type | nil`). The object itself, taken as `self`, never counts. The base an
  `:agent` requires is the one exception: it is a required argument, and the
  only one an agent may declare.

  ## Options

    * `:cache` - the caching behaviour of the function result. One of:

        * `:default` - the engine default policy.
        * `:never` - never cache the result.
        * `:per_session` - cache the result for the duration of a session.
        * `{:ttl, duration}` - cache the result for `duration`.

      A `duration` is a duration string such as `"30s"`, `"10m"` or `"1h30m"`.
      The shape is checked when the module compiles; the engine rejects a
      value outside 1 second to 7 days when the module is served.

  The flag and the options are validated when the module is compiled, so an
  unknown flag, an unknown option, a bad cache policy, a malformed duration, or
  a flag whose contract the signature breaks raises an `ArgumentError` pointing
  at the `defn` that declared it.

  No flag can be used on `init`, which declares the object constructor rather
  than a callable function.
  """
  defmacro defn(call, flag, opts, do: block) do
    build(call, flag, opts, block)
  end

  # Builds the AST for every `defn` arity. This runs at expansion time, so any
  # flag or option error is raised against the `defn` call site.
  defp build(call, flag, opts, block) do
    {name, args, return} = extract_call(call)
    has_self? = is_tuple(args)
    arg_defs = compile_args(args)
    return_def = compile_typespec!(return)
    fun_opts = Options.normalize!(flag, opts, name)
    :ok = Options.validate_signature!(fun_opts, name, arg_defs, return_def)
    {:"::", meta, _} = call

    quote do
      if unquote(has_self?) do
        @dagger_self_defn {unquote(name), unquote(meta[:line])}
      end

      @function {unquote(name),
                 %Dagger.Mod.Object.FunctionDef{
                   self: unquote(has_self?),
                   cache_policy: unquote(fun_opts[:cache]),
                   check: unquote(fun_opts[:check]),
                   generate: unquote(fun_opts[:generate]),
                   up: unquote(fun_opts[:up]),
                   agent: unquote(fun_opts[:agent]),
                   args: unquote(arg_defs),
                   return: unquote(return_def)
                 }}
      unquote(Defn.define(name, args, return, block))
    end
  end

  @doc """
  Declare an object struct.
  """
  defmacro object(do: block) do
    quote do
      Module.register_attribute(__MODULE__, :required_fields, accumulate: true)
      Module.register_attribute(__MODULE__, :optional_fields, accumulate: true)

      unquote(block)

      required_fields = @required_fields || []
      optional_fields = @optional_fields || []
      fields = @required_fields ++ @optional_fields

      # TODO: convert fields into typespec.
      @type t() :: %__MODULE__{}

      @derive JSON.Encoder
      @enforce_keys Keyword.keys(required_fields)
      defstruct fields |> Keyword.keys() |> Enum.sort()
    end
  end

  @doc """
  Declare a field.
  """
  defmacro field(name, type, opts \\ []) do
    type = compile_typespec!(type)
    optional? = match?({:optional, _}, type)
    doc = opts[:doc]
    deprecated = opts[:deprecated]

    field =
      Macro.escape(
        {name, %Dagger.Mod.Object.FieldDef{type: type, doc: doc, deprecated: deprecated}}
      )

    quote do
      @field unquote(field)
      if unquote(optional?) do
        Module.put_attribute(__MODULE__, :optional_fields, unquote(field))
      else
        Module.put_attribute(__MODULE__, :required_fields, unquote(field))
      end
    end
  end

  defguardp is_self(self) when is_atom(elem(self, 0)) and is_nil(elem(self, 2))
  defguardp is_args(args) when is_list(args)

  defp extract_call({:"::", _, [call_def, return]}) do
    {name, args} = extract_call_def(call_def)
    {name, args, return}
  end

  defp extract_call_def({name, _, []}) do
    {name, []}
  end

  defp extract_call_def({name, _, [self]}) when is_self(self) do
    {name, {self, []}}
  end

  defp extract_call_def({name, _, [args]}) when is_args(args) do
    {name, args}
  end

  defp extract_call_def({name, _, [self, args]}) when is_self(self) and is_args(args) do
    {name, {self, args}}
  end

  defp compile_args({_, args}) do
    compile_args(args)
  end

  defp compile_args(args) do
    for {name, spec} <- args do
      type = compile_typespec!(spec)
      meta = spec |> extract_options() |> Keyword.put(:type, type)
      {name, Meta.validate!(meta)}
    end
  end

  defp compile_typespec!({:integer, _, []}), do: :integer
  defp compile_typespec!({:float, _, []}), do: :float
  defp compile_typespec!({:boolean, _, []}), do: :boolean

  ## List

  defp compile_typespec!({:list, _, [type]}) do
    {:list, compile_typespec!(type)}
  end

  defp compile_typespec!([type]) do
    {:list, compile_typespec!(type)}
  end

  ## Optional

  defp compile_typespec!(
         {{{:., _,
            [
              {:__aliases__, _, [_type]},
              :t
            ]}, _, []} = type, [default: _default_value]}
       ) do
    {:optional, compile_typespec!(type)}
  end

  defp compile_typespec!({:|, _, [type, nil]}) do
    {:optional, compile_typespec!(type)}
  end

  ## Type with options

  defp compile_typespec!({type, _}) do
    compile_typespec!(type)
  end

  ## String

  defp compile_typespec!({:binary, _, []}), do: :string

  defp compile_typespec!(
         {{:., _,
           [
             {:__aliases__, _, [:String]},
             :t
           ]}, _, []}
       ) do
    :string
  end

  defp compile_typespec!({{:., _, [{:__aliases__, _, module}, :t]}, _, []}) do
    Module.concat(module)
  end

  defp compile_typespec!(unsupported_type) do
    raise ArgumentError, "type `#{Macro.to_string(unsupported_type)}` is not supported"
  end

  defp extract_options({_, options}), do: options
  defp extract_options(_), do: []
end
