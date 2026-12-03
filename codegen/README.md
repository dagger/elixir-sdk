# dagger_codegen

Generates the Elixir API bindings (`lib/dagger/gen/`) from a Dagger GraphQL
introspection schema. Written in Zig 0.16; no dependencies.

```sh
zig build -Doptimize=ReleaseSafe
zig-out/bin/dagger_codegen generate --outdir <dir> --introspection <introspection.json> [--names <names.json>]
zig-out/bin/dagger_codegen identifiers --introspection <introspection.json> --output <identifiers.json>
```

`identifiers` lists the schema's type, field, argument and input field names.
The SDK module asks the engine for the snake_case of each, at the target
release's rules, and passes them to `generate` as the names file:
`{"names": [...], "snake": [...]}`. A name the file lacks is styled by the
generator's own rules.

The generator lays the Elixir code out itself, following `mix format`'s style, so
its output needs no formatter pass.

## Performance

A run over the full Dagger schema (~420 KB, 103 modules) takes under a
millisecond, process start-up included. What keeps it there:

- `src/parser.zig` reads the schema instead of `std.json`: it slices strings
  with no escapes straight out of the input, finds quotes and skips unused
  values with SIMD, and never builds a generic JSON tree.
- A scan reads only what the index needs (each type's kind, name and enum
  values) and where each type's JSON is. Each type is then parsed, analyzed,
  rendered and written on its own, on up to `--jobs` threads (default 4; a thread
  costs about as much to start as a small type costs to generate).
- Per-thread bump allocators (`src/Bump.zig`), no teardown before exit, and a
  memory-mapped input.

`dagger_codegen bench --introspection <file> [--outdir <dir>]` times each phase
in-process.

## Built from source

`dagger generate` builds the generator from this directory: the SDK module depends
on this module and calls its `generate`. The build is cached on this source, so a
change to the generator takes effect at the next generation.

## Layout

| File | What it does |
| --- | --- |
| `src/introspection.zig` | The introspection schema, as parsed from JSON |
| `src/parser.zig` | Reads the introspection JSON, or just locates its types |
| `src/Bump.zig` | The bump allocator each run and thread allocates from |
| `src/naming.zig` | GraphQL names to Elixir names (ports of `Macro.underscore/1` and `Macro.camelize/1`) |
| `src/types.zig` | Normalized type references, typespecs, guards and encoders |
| `src/analyzer.zig` | Decides what each generated module contains |
| `src/render.zig` | Prints a module, choosing a one-line or broken layout by width |
| `src/codegen.zig` | Schema-level driver: which types get a module, where, and on which thread |
| `src/main.zig` | The `dagger_codegen` command |

## Tests

```sh
zig build test              # unit tests and snapshot tests
zig build update-snapshots  # rewrite test/snapshots after an intended output change
```

The same through Dagger: `dagger check codegen:test` (plus `codegen:image-test`,
which runs the generator image over the engine's schema) and `dagger call codegen
update-snapshots`.

Each snapshot case in `test/cases.zig` renders one fixture from
`test/fixtures/` and compares it byte-for-byte with `test/snapshots/`.
`zig build test --summary all` shows what ran.
