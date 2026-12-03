defmodule Dagger.Mod.ErrorReport do
  @moduledoc false

  # Reports the error a function call failed with to the engine, the way the
  # Ruby and PHP SDKs do. An engine that names a file for the function's error,
  # in DAGGER_FUNCTION_ERROR_PATH, reads the error there and fails the call
  # with it, values and all. Otherwise, as with an older engine or a file that
  # cannot be written, the error goes to stderr as one marker line, which the
  # generated entrypoint reads.

  alias Dagger.Core.ExecError
  alias Dagger.Core.GraphQL.Response

  # OpenTelemetry exception attribute names, reused for consistency with the
  # other SDKs.
  @exception_type "exception.type"
  @exception_message "exception.message"
  @exception_stacktrace "exception.stacktrace"

  @marker "::dagger-function-error::"

  @doc """
  Report a failure to the engine.

  `kind` and `reason` are the pair `try/1` hands a `rescue` or `catch` clause;
  a function that merely returned `{:error, reason}` is reported as `:error`
  with no stacktrace.
  """
  def report(kind, reason, stacktrace, path \\ System.get_env("DAGGER_FUNCTION_ERROR_PATH")) do
    {message, values} = describe(kind, reason, stacktrace)
    values = Map.new(values, fn {name, value} -> {name, JSON.decode!(encode_value(value))} end)

    if write_file(path, JSON.encode!(%{"message" => message, "values" => values})) != :ok do
      IO.puts(:stderr, @marker <> JSON.encode!(message))
    end
  end

  defp write_file(path, _report) when path in [nil, ""], do: :none
  defp write_file(path, report), do: File.write(path, report)

  @doc """
  Describe a failure as an error message and the values to attach to it.

  An API error keeps its own message and carries its `extensions` through, so
  that the details of - say - a `Dagger.Core.ExecError` raised in a nested call
  survive crossing the module boundary.
  """
  def describe(kind, reason, stacktrace \\ nil)

  def describe(:error, %ExecError{original_error: %Response.Error{} = original} = error, stack) do
    {safe_message(error), error |> exception_values(stack) |> merge_extensions(original)}
  end

  def describe(:error, %Response.Error{} = error, stack) do
    {safe_message(error), error |> exception_values(stack) |> merge_extensions(error)}
  end

  def describe(:error, %{__exception__: true} = exception, stack) do
    values = exception_values(exception, stack)
    {"#{values[@exception_type]}: #{values[@exception_message]}", values}
  end

  def describe(:error, reason, stack) when is_binary(reason) or is_atom(reason) do
    {to_string(reason), put_stacktrace(%{}, stack)}
  end

  def describe(:error, reason, stack) do
    {inspect(reason), put_stacktrace(%{}, stack)}
  end

  def describe(kind, reason, stack) do
    values =
      put_stacktrace(
        %{@exception_type => to_string(kind), @exception_message => inspect(reason)},
        stack
      )

    {Exception.format_banner(kind, reason), values}
  end

  @doc """
  Encode a value as `Dagger.JSON`, falling back to its `inspect/1` form when it
  has no JSON representation - a value the error handler cannot encode must not
  turn the error being reported into a crash.
  """
  def encode_value(value) do
    JSON.encode!(value)
  rescue
    _ in [Protocol.UndefinedError, ErlangError] -> JSON.encode!(inspect(value))
  end

  defp exception_values(exception, stacktrace) do
    %{
      @exception_type => inspect(exception.__struct__),
      @exception_message => safe_message(exception)
    }
    |> put_stacktrace(stacktrace)
  end

  defp put_stacktrace(values, stacktrace) when stacktrace in [nil, []], do: values

  defp put_stacktrace(values, stacktrace) do
    Map.put(values, @exception_stacktrace, Exception.format_stacktrace(stacktrace))
  end

  defp merge_extensions(values, %Response.Error{extensions: extensions})
       when is_map(extensions) do
    Map.merge(values, extensions)
  end

  defp merge_extensions(values, _error), do: values

  # The last thing a failing call should do is fail again while describing why.
  defp safe_message(exception) do
    Exception.message(exception)
  rescue
    _ -> inspect(exception)
  end
end
