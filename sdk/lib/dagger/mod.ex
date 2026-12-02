defmodule Dagger.Mod do
  @moduledoc false

  alias Dagger.Mod.Encoder
  alias Dagger.Mod.ErrorReport
  alias Dagger.Mod.Scope
  alias Dagger.Mod.Registry

  @doc """
  Serve the call the generated entrypoint sends on stdin, and write the JSON
  of its result to `output`.

  The module's `config/config.exs` applies first, as Mix would have loaded it:
  the call starts `elixir` on the compiled module, without Mix.
  """
  def call(module, output) when is_atom(module) do
    if File.regular?("config/config.exs") do
      config = Config.Reader.read!("config/config.exs", env: :prod, target: :host)
      Application.put_all_env(config, persistent: true)
    end

    {:ok, _} = Application.ensure_all_started(:dagger)

    case Dagger.connect() do
      {:ok, dag} ->
        {:ok, _} = Dagger.Global.start_link(dag)

        try do
          call(dag, module, IO.read(:stdio, :eof), output)
        after
          Dagger.Global.close()
        end

      {:error, reason} ->
        fail(:error, reason, nil)
    end
  end

  @doc """
  Serve `request`, the JSON of a call, with `dag`, and write the JSON of its
  result to `output`.
  """
  def call(dag, module, request, output) do
    # A module function fails in three ways - it returns `{:error, reason}`, it
    # raises, or it throws/exits - and all three have to reach the engine as
    # the function's error. Only `rescue`/`catch` can see a stacktrace, so the
    # whole dispatch is wrapped; the reporting itself happens outside the `try`
    # so that the exit below is not caught by it.
    result =
      try do
        with {:ok, request} <- JSON.decode(request),
             {:ok, json} <- invoke(dag, module, Scope.from_request(request)) do
          File.mkdir_p!(Path.dirname(output))
          File.write!(output, json)
        else
          {:error, reason} -> {:failed, :error, reason, nil}
        end
      rescue
        exception -> {:failed, :error, exception, __STACKTRACE__}
      catch
        kind, reason -> {:failed, kind, reason, __STACKTRACE__}
      end

    case result do
      {:failed, kind, reason, stacktrace} -> fail(kind, reason, stacktrace)
      otherwise -> otherwise
    end
  end

  # Constructor call. An object without `init` starts from its struct's
  # defaults, or with no state at all when it declares no fields.
  def invoke(dag, module, %Scope{fn_name: ""} = scope) do
    case Keyword.fetch(module.__object__(:functions), :init) do
      {:ok, fun_def} ->
        execute_function(module, :init, Scope.args!(scope, fun_def.args, dag), fun_def.return)

      :error ->
        state = if function_exported?(module, :__struct__, 0), do: struct(module), else: %{}
        {:ok, JSON.encode!(state)}
    end
  end

  # Invoke function.
  def invoke(dag, root_module, %Scope{} = scope) do
    registry = Registry.register(root_module)
    module = Registry.get_module_by_name!(registry, scope.parent_name)
    {:ok, parent} = Scope.into_module(scope, module, dag)
    fun_name = Scope.fn_name(scope)
    fun_def = module.__object__(:function, fun_name)

    args =
      scope
      |> Scope.args!(fun_def.args, dag)
      |> then(fn args ->
        if(fun_def.self, do: [parent | args], else: args)
      end)

    return_type = fun_def.return

    execute_function(module, fun_name, args, return_type)
  end

  defp execute_function(module, fun_name, args, return_type) do
    case apply(module, fun_name, args) do
      {:error, _} = error -> error
      {:ok, result} -> Encoder.validate_and_encode(result, return_type)
      result -> Encoder.validate_and_encode(result, return_type)
    end
  end

  # Hand the failure to the engine, then exit non-zero the way the Go, Python
  # and TypeScript SDKs do. A crash keeps its stacktrace on the function's
  # stderr: a trace is what makes the failure debuggable.
  defp fail(kind, reason, stacktrace) do
    if stacktrace, do: IO.puts(:stderr, Exception.format(kind, reason, stacktrace))
    ErrorReport.report(kind, reason, stacktrace)
    exit({:shutdown, 2})
  end
end
