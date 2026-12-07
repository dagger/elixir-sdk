defmodule CodecLeaf do
  @moduledoc false
  use Dagger.Mod.Object, name: "CodecLeaf"

  object do
    field(:name, String.t())
    field(:level, SimpleEnum.t() | nil)
  end
end

defmodule CodecNode do
  @moduledoc false
  use Dagger.Mod.Object, name: "CodecNode"

  object do
    field(:count, integer())
    field(:ratio, float())
    field(:enabled, boolean())
    field(:tags, [String.t()])
    field(:kind, EnumAliasValue.t())
    field(:leaf, CodecLeaf.t() | nil)
    field(:leaves, [CodecLeaf.t()])
  end
end
