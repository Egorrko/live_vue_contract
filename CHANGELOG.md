# Changelog

## Unreleased

- **`LiveVueContract.Types`: a value against an exported TypeScript type.** Props and events are
  checked by themselves; what reaches the page another way (the answer of a library's own event, a
  `push_event`) had a type nobody compared with it. `config :live_vue_contract, types: [globs]`
  writes the schemas of the types those `.ts` files export to `contract.types.json`, and
  `Types.check!/4` checks a value the way props are. The contract itself does not change, so no
  `~H` module is recompiled.
- **No diff report with a LiveVue that remembers what it sent** (`LiveVue.SentProps`, the `next`
  branch of `Egorrko/live_vue`). It no longer diffs against the old value of the assign, so
  `items={visible(@items)}` is right there and the report of 0.5.5 would be false.

## 0.5.6 — 2026-12-18

- **`LiveVueContract.put_validate(:warn | true | false)`: the validation mode per process.**
  `validate: :warn` was read only from the app config, so a test that needed it changed the whole
  VM and had to run with `async: false`. The mode now comes from the process's own
  `put_validate/1`, then from its `$callers` (a LiveView started by `Phoenix.LiveViewTest.live/2`,
  a `Task`), then from the config. Props and events read it in one place.

## 0.5.5 — 2026-12-01

- **Props diff against the wrong value is reported.** On an update LiveVue sends a changed prop as
  a JSON patch against the old value LiveView keeps in `__changed__`. For an attribute that reads
  one assign (`chats={Enum.map(@chats, &item/1)}`, `id={@chat && @chat.id}`) that is the
  assign's previous value, not the prop's. If it holds a struct without `LiveVue.Encoder`, the
  LiveView crashes on that update; otherwise the patch is built against another document and the
  client's props silently drift. Test configs usually turn the diff off, so neither showed up in
  tests. The render-time check now remembers what each component got last render and reports
  both cases with the prop's path, whatever `enable_props_diff` is; `v-diff={false}` turns it
  off for a tag.

## 0.5.4 — 2026-11-27

- **`use LiveVueContract, shared_props: true` works.** `LiveVue.SharedPropsView` injects the
  shared props into every tag, and every component that did not declare them failed to compile
  ("prop \"flash\" is not declared"). A shared prop now counts as passed and need not be declared,
  at compile time and at render time (`strict: true` included).
- **Branded types.** `string & { __brand: "UserId" }` became an object with every method of
  `String` as a required key, so no string passed. A branded primitive is now the primitive.
- **LiveStream props are checked.** They were skipped; now every item `stream_insert` adds is
  checked against the item type of the prop's array, once, with its DOM id in the message.
- **One event, two declarations on one page.** Two rendered components declaring `save` with
  different types made every `save` an error. Now the declaration the params match applies, its
  reply type included. `LiveVueContract.Events.variant/1` is replaced by `variants/1`.
- The generator fails when two `vue_root`s hold the same relative path (`a/Panel.vue` and
  `b/Panel.vue` are both `Panel`); one of them used to overwrite the other silently. It skips
  `node_modules` under a root, and a `.vue` file outside the tsconfig's `include` is reported in
  one line instead of a stack trace.

## 0.5.3 — 2026-11-27 (not published on Hex; in 0.5.4)

- **Render-time check of big props is cheap.** `vue/1` validated every prop on every render: 51 ms
  a render for 250 KB of props in `bench/render.exs`, and a LiveView that updates one tile at a time
  queued its events behind seconds of checks. Now:
  - an update validates only the props in `__changed__` (0.02 ms when a small prop changed); the
    first render and renders without change tracking (`<.vue {@rest}>`, comprehensions) validate
    all of them, and a required prop absent on an update is still an error;
  - the validator builds no messages and paths for union alternatives it drops; it inspected each
    losing value (`T | null` with a big `T`) and that cost more than the check itself. A full
    check of 250 KB takes 10 ms, close to LiveVue's own encoding of the same props (12 ms);
  - a union stops at the first alternative that matches cleanly;
  - an error message shows at most 60 characters of the value without inspecting it whole;
  - the component a `v-component` name resolves to is remembered in the LiveView process: matching
    against every contract key took 0.1 ms a render with 200 components.
- The contract is read again when its size changes, not only its mtime: a rewrite within the same
  second is no longer missed.

## 0.5.2 — 2026-11-24

- **Contract without fallthrough attributes.** With `vueCompilerOptions.fallthroughAttributes` on
  in the host's tsconfig, vue-component-meta listed every attribute of a component's root element as
  its prop — all of HTML, or a library component's whole API — and the contract grew to hundreds of
  MB (320 MB in one app), parsed by every BEAM on the first render. The generator now reads the
  tsconfig with that option forced off; vue-tsc keeps it.

## 0.5.1 — 2026-11-23

- `mix live_vue_contract.coverage` counts every component: the report loads the app's modules
  before looking for templates, so it no longer sees only those a test helper happened to load.

## 0.5.0 — 2026-11-23

- **Coverage of partitioned runs.** Under `mix test --partitions N` each partition adds what it
  saw to `_build/live_vue_contract_coverage/<partition>.etf` instead of printing a partial report;
  `mix live_vue_contract.coverage` merges the files into one report and deletes them.
  `Coverage.start(export: name)` does the same for other ways of splitting a run.

## 0.4.0 — 2026-11-23

- **Events.** `useLiveEvents<{ name: { payload; reply } }>(useLiveVue())` from the new
  `live_vue_contract` npm package (in the Hex package, `"file:./deps/live_vue_contract"`) types
  `pushEvent` on the client, so replies need no `as`. The generator writes the declarations to
  `"$events"` of the contract, crediting each to every component that imports it at runtime.
  `use LiveVueContract` wraps `handle_event/3` of LiveViews and LiveComponents when validation is on
  at compile time and checks the params, the reply (after a JSON round trip) and a missing reply.
- **Coverage.** `LiveVueContract.Coverage.start()` in `test_helper.exs` prints which `<.vue>`
  components no test rendered and which declared events no test pushed.
- A discriminated union (`{ ok: true } | { ok: false; error: string }`) is reported against the
  alternative its literal key picks, not the first one with as many errors.
- Error messages for props read "props of <.vue v-component=…> does not match defineProps in
  <key>.vue" and name the resolved contract key.
- The Mix compiler also hashes scripts under `:vue_root` that import "live_vue_contract", so a new
  `useLiveEvents` regenerates the contract.
- A union of partials (`Partial<A> | Partial<B>`) picks the alternative that declares the value's
  keys: ties on errors are broken by fewer unknown keys, so `strict` no longer fails a valid value.
- A property typed `unknown`, `any` or `T | undefined` is not required: JSON drops `undefined`.
- `validate: :warn` no longer breaks compilation (`BadBooleanError` in the `handle_event` wrapper).
- `useLiveEvents` accepts LiveVue's `LiveHook` even when phoenix_live_view's types do not resolve
  and `LiveHook` collapses to an index signature.

## 0.3.1 — 2026-11-01

- `.heex` files are checked by `use LiveVueContract` itself: templates from `embed_templates` and a
  LiveView's colocated template, in any module with `use LiveVueContract`. No config needed.
- `LiveVueContract.HEExEngine` is removed: set in `config :phoenix, :template_engines`, it also
  applied to dependencies, and a dependency with `.heex` files (`oban_web`) failed to compile on a
  clean build, before live_vue_contract itself was compiled. Delete that config line.

## 0.3.0 — 2026-11-01

- The generator builds schemas from the TypeScript types itself (vue-component-meta only lists the
  props): `Record<K, V>`, index signatures, `Partial`, `Pick`, intersections, tuples, enums and
  template literal types are checked instead of becoming `any`.
- Named types go to `"$defs"` in the contract and are referenced with `{"$ref": name}`: a type
  shared by many components is written once, and recursive types are checked at every depth.
- A template whose source has more `<.vue>` tags than the compile-time walk found is a
  `CompileError`: a Phoenix LiveView release that changes compiled HEEx can no longer turn the
  check off silently.
- `LiveVueContract.HEExEngine` checks `<.vue>` in `.heex` files
  (`config :phoenix, :template_engines, heex: LiveVueContract.HEExEngine`).
- Compile errors point at the line of the tag in `.heex` files too.
- The generator script is part of the stamp hash: upgrading the library regenerates the contract.
- `phoenix_live_view ~> 1.1` is a direct dependency. Published on Hex.
- Tests: real templates compiled through `~H` and the `.heex` engine; the generator and the Mix
  compiler against a fixture Vue project with a checked-in expected contract. CI covers the oldest,
  locked and newest versions, and runs weekly.

## 0.2.0 — 2026-10-17

- The source hash moved from `"$sources"` in the contract to a stamp in the Mix manifest directory
  (`_build/<env>`); `LiveVueContract.Schema.sources/0` is gone. Old contracts still load.
- The contract is rewritten only when its schemas change: an edit that leaves props as they were no
  longer recompiles every `~H` module (they list the contract as an external resource).
- Sources are the `.vue` files plus the project files the generator actually read prop types from;
  `:watch` now defaults to `[]` and only adds extra globs. Editing code no prop type touches does not
  run node.
- Without `node` and without a stamp, an existing contract is used without a freshness check.

## 0.1.0 — 2026-09-19

First release.

- `use LiveVueContract`: replaces `use LiveVue` and `use LiveVue.Components`; `~H` checks every
  literal `<.vue>` / `<.ComponentName>` against `defineProps` at compile time; `vue/1` validates
  encoded props against the nested schema at render time in dev and test.
- `:live_vue_contract` Mix compiler: generates `assets/vue/contract.json` with `vue-component-meta`,
  regenerates by source hash, compiles without `node` when the committed file is fresh.
- `validate: :warn` for rolling out on projects with existing drift; `strict: true` for extra keys.
- Names resolve like LiveVue's `findComponent` (path suffix, `index` ignored, ambiguity is an error).
- Types declared only in TypeScript's lib (DOM, `Promise`, …) are not expanded; generic instantiations are.
- Atoms are compared as the strings they become on the wire; LiveStream props are skipped.

Verified on two Phoenix + Ash + LiveVue applications (19 and 16 root components): all planted
breakages red, one real drift found in each, no false positives left in their suites.
