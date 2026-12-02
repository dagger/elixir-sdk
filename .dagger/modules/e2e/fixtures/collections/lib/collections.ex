defmodule Collections.Item do
  @moduledoc false

  use Dagger.Mod.Object, name: "CollectionsItem"

  object do
    field(:name, String.t())
  end
end

defmodule Collections.Items do
  @moduledoc false

  use Dagger.Mod.Object, name: "CollectionsItems", collection: true

  object do
    field(:keys, [String.t()])
  end

  defn get(key: String.t()) :: Collections.Item.t() do
    %Collections.Item{name: key}
  end
end

defmodule Collections do
  @moduledoc false

  use Dagger.Mod.Object, name: "Collections"

  defn items() :: Collections.Items.t() do
    %Collections.Items{keys: ["a", "b"]}
  end
end
