# Elixir SDK runtime (earlier modules)

Modules this SDK created before the generated Dang entrypoint name this directory as their
runtime (`[runtime] source = "github.com/dagger/elixir-sdk/runtime"`). `dagger generate`
moves such a module to its generated entrypoint; this runtime keeps it loading until then.
Remove this directory in a release after modules have had one to move: a module that still
names it then fails to load.

It builds a module from its committed `dagger_sdk/` and runs it, as it always has: `mix do
deps.get --only prod + compile` on a cache volume for the module, then `elixir` on the
compiled applications, without Mix, calling `Dagger.Mod.invoke/1` of the module's vendored
SDK. It generates nothing: a module without `dagger_sdk/mix.exs` is refused with a message
to run `dagger generate`.

`codegen` is an intentional no-op: the runtime contract includes it, but generation belongs
to the SDK module's `generateScope`.

`toElixirApplicationName` / `toElixirModuleName` in `main.dang` derive the module's Elixir
name from its Dagger name, as the templates of earlier releases did when the module was
created.
