# elixir-sdk

A Dagger module for managing Dagger modules that use the Elixir SDK, plus the Elixir client
library itself.

SDK-specific module authoring (scaffolding new modules, language build config, codegen)
lives in modules like this one. Under the CLI 1.0 SDK-module contract the engine drives the
SDK per *scope*: it owns the scope records and the generation graph, and calls this module's
`generateScope` once for each scope — the same call whether the module is being created or
regenerated. Shared, language-agnostic operations — editing a
module's dependencies or its required engine version — are owned by the core CLI
(`dagger module deps`, `dagger module engine`) and are not part of this module's surface.

## What's in here

| Path | What it is |
| --- | --- |
| `elixir-sdk.dang`, `mod.dang`, `template.dang` | The SDK contract module — `findClientRoot` and `generateScope` |
| `build.dang` | How a module builds; generation copies it into each module's entrypoint |
| `runtime/` | The runtime of modules created before the generated entrypoint. See [its README](./runtime/README.md) |
| `sdk/` | The Elixir client library (`dagger` on Hex) |
| `codegen/` | The code generator, written in Zig, and the module that builds and tests it. See [its README](./codegen/README.md) |
| `templates/` | Starter templates for `dagger module init elixir` |
| `.dagger/modules/dev/` | Lint and test tooling for `sdk/` |

## Install

From your workspace root:

```sh
dagger sdk install github.com/dagger/elixir-sdk
```

After install, the module is available in `dagger call` as `elixir-sdk`.

Calls that return a `Changeset` will print the diff and prompt you to confirm before writing
anything to your workspace.

## Engine requirement

Generation targets Dagger `v1.0.0-beta.31`: a module's bindings use that release's API, its
entrypoint's `dang.toml` declares it, and its process asks the engine for it through
`DAGGER_CLIENT_VERSION`. The `targetVersion` setting picks another release from
`v1.0.0-beta.26` to `v1.0.0-beta.31`, per workspace or per scope in `dagger.toml`:

```toml
[sdks.elixir.scopes.".dagger/modules/my-module".settings]
targetVersion = "v1.0.0-beta.27"
```

Generation refuses a release outside that range. Nothing checks the running engine: on one
older than the target, a module fails to load on its `dang.toml`'s Dagger version. The floor,
`v1.0.0-beta.26`, comes from the
engine's release history, not from a test run: it is the first release that reads an
entrypoint's Dagger version from its `dang.toml` (dagger/dagger `5c4a91d121`), builds its
`prebuild` file (`f2cdcfef25`), and names a module's API by its version's rules
(`7262e71411`). No engine older than the target has run this SDK's checks. An engine from
`v1.0.0-beta.29` reads a failed function's error from the file the module process writes;
an older one, from the last marker line of its stderr.

## Create a new module

```sh
dagger module init elixir my-module
dagger generate
```

`dagger module init` registers the scope and then calls `generateScope`, which seeds the
template, vendors the SDK, writes the module's Dang entrypoint and its `dagger-module.toml`
in one step — so the module runs straight away. The explicit `dagger generate` above is only
needed after a change to the module's functions.

Pick a starter with `--template`:

```sh
dagger module init elixir my-module --template empty
```

`default` (the default) gives you a working module with two example functions; `empty` gives
you a bare object module. A template's files are added only where the module directory has
none. The engine names the module's main object, so `my-module` gets `MyModule` in
`lib/my_module.ex`, and `http-server` gets `HTTPServer`.

## Generate SDK files

For a single module:

```sh
dagger call elixir-sdk mod --path my-module generate
```

For every Elixir SDK module visible from your current directory:

```sh
dagger generate
```

Generation vendors the Elixir SDK, together with the API bindings generated for the target
Dagger release, into `<module>/dagger_sdk/`, next to the `mix.exs` that depends on it. It
writes the module's Dang entrypoint into `dagger_sdk/entrypoint/` and names it in
`dagger-module.toml`. **Commit `dagger_sdk/`**: the module builds from the committed sources,
and a call runs no code generation. `mod ... generate` does not know the scope's clients, so it
refuses a module that has some: run `dagger generate`.

## Generated entrypoint

Generation writes the module's Dang entrypoint into `dagger_sdk/entrypoint/`:

| File | What it is |
| --- | --- |
| `types.dang` | The module's objects, functions and enums, as the Elixir module declares them |
| `main.dang` | The entrypoint: it builds the module and runs `elixir` on it for each call, with the call on stdin |
| `build.dang` | How the module builds: dependencies first, from `mix.exs`, `mix.lock`, `config/` and `dagger_sdk/`, then the module's own code |
| `dang.toml` | The Dang settings; generation sets the Dagger version and keeps the others |

`dagger-module.toml` gets the module's name and `[entrypoint]` with `kind = "dang"` and
`source = "./dagger_sdk/entrypoint"`, and nothing else. Run `dagger generate` after a change
to the module's functions, objects or enums: a call runs the entrypoint as it was generated.

The engine reads the entrypoint from the module's files, which `.gitignore` filters. Unless the
module's `.gitignore` already ends with them, generation appends `!/dagger_sdk/` and
`!/dagger_sdk/**` to it, after the user's rules, which it leaves as they are. A rule in a
directory above the module still applies: remove it yourself.

Generation names the bindings' functions, arguments and files with the engine's snake_case at
the target release. On the core API of `v1.0.0-beta.31` these are the names the generator gave
them before; the e2e check `engineNamesCheck` compares the two. A client module's bindings are
named by the same rules.

### dang.toml

Generation writes `dagger_sdk/entrypoint/dang.toml` through sdk-helpers: `dang = "2.1"`, and the
target release on the `Dagger` import. It keeps every other setting of the file it replaces;
comments and formatting are lost. It fails when the `Dagger` import has an `endpoint`, which
Dang does not allow with a version.

### Function roles

A flag after `defn`'s return type registers the function for a CLI command. The module fails to
compile when a function breaks its row. An argument with a `:default`, a `:default_path` or an
optional type is not required.

| Flag | Command | Return type | Required arguments |
| --- | --- | --- | --- |
| `:check` | `dagger check` | `Dagger.Void.t()` | none |
| `:generate` | `dagger generate` | `Dagger.Changeset.t()` | none |
| `:up` | `dagger start`, alias `dagger up` | `Dagger.Service.t()` | none |
| `:agent` | `dagger agent` | `Dagger.LLM.t()` | one `Dagger.LLM.t()`, the base |

The engine has every role from the floor on.

### Migrate from the runtime

A module created by an earlier release of this SDK names `github.com/dagger/elixir-sdk/runtime`
as its runtime. `dagger generate` moves it to the generated entrypoint: its `engineVersion`
and `[runtime]` give way to the entrypoint and its `dang.toml`, and a legacy `dagger.json`
becomes a `dagger-module.toml`. Until then the runtime still runs it, from its committed
`dagger_sdk/`; a module without `dagger_sdk/` fails to load and asks for `dagger generate`.

Generation refuses a module, and changes nothing, when its manifest declares:

- a `source` other than the module directory: move the module's files into the directory
  that holds `dagger-module.toml`, and remove `source`;
- `include` or `exclude`: the entrypoint builds the module's whole directory;
- a dependency that no client of its scope provides: run `dagger module client add` for it,
  as `dagger module migrate` does for every dependency, then run `dagger generate`; see
  [Clients](#clients);
- a runtime or an entrypoint that is not this SDK's, or any other key.

A check, declared with `:check`, returns `Dagger.Void.t()`: the engine refuses any other
return type from a module that declares a release after `v1.0.0-0`.

## Clients

`dagger module client add <module>` records a client in the module's scope, and generation
adds the client module's types and its constructor to the module's bindings:

```elixir
dag() |> Dagger.Client.lister() |> Dagger.Lister.lint(source)
```

A session serves a client's module on the first query that starts from its constructor, once
per connection: a module of the workspace by its path from the workspace root, a Git module at
the commit the engine pinned it to. Generation refuses a Git client without a pin; `dagger
module client add` pins it. A Git client that the workspace resolves to one of its own modules,
as in a workspace opened from Git, is served by its path.

A scope without a module is a Mix project that calls Dagger. Generation writes its
`dagger_sdk/` with its clients' bindings; add the SDK to the project's dependencies:

```elixir
defp deps do
  [{:dagger, path: "./dagger_sdk"}]
end
```

`Dagger.connect/1` connects to the session of `dagger run`, or starts one with the CLI of the
target release. A project without clients and without `dagger_sdk/` is left as it is.
`findClientRoot` answers with the directory of the nearest `mix.exs`, the project's and not
the vendored SDK's.

## Collections

An object declared with `use Dagger.Mod.Object, name: "Items", collection: true` is a
collection: the engine gives it `keys`, `get`, `list` and `subset`. See `Dagger.Mod.Object`
for its members and the rules generation enforces.

## Skip generation

To exclude a directory tree from bulk generation, drop an empty
`.dagger-elixir-sdk-skip-generate` file at or above the module root:

```sh
touch some/fixture/.dagger-elixir-sdk-skip-generate
```

## Develop this repository

```sh
dagger call -m .dagger/modules/dev lint
dagger call -m .dagger/modules/dev sdk-test
dagger call -m .dagger/modules/dev codegen-test
```

After an intended change to the generated code, rewrite the code generator's snapshots and
review the changeset:

```sh
dagger call -m .dagger/modules/dev update-codegen-tests
```

Check the SDK against the shared contract suite:

```sh
dagger -m github.com/dagger/sdk-sdk -W . check
```

> **Note:** `sdk-sdk` has not been updated for the CLI 1.0 SDK-module interface. It still
> checks the superseded `initModule` + `@generate` contract against a pinned v1.0.0-beta.10
> CLI, and one of its assertions — that an SDK never writes `dagger-module.toml` — is the
> opposite of what `generateScope` is now required to do. The suite does not pass against
> this SDK until it is ported upstream.

`sdk/`'s test suite is hermetic by default; tests that need a live engine are tagged
`:integration` and run with `mix test --include integration`.

See [`elixir-sdk.dang`](./elixir-sdk.dang) for the full type surface.
