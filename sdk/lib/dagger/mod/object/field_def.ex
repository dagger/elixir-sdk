defmodule Dagger.Mod.Object.FieldDef do
  @moduledoc false

  # A field definition for declaring a field in the object.

  @enforce_keys [:type, :doc]
  defstruct @enforce_keys ++ [:deprecated]
end
