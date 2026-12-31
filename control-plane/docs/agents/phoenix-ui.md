# Phoenix UI, LiveView, and Asset Guidelines

Read this when creating or editing LiveViews, HEEx templates, components, CSS/JS assets, or LiveView tests in `control-plane/`.

## Phoenix v1.8 Layouts & Components

- Wrap LiveView templates in `<Layouts.app flash={@flash} ...>` (`DripsWeb.Layouts` is already aliased in `DripsWeb`).
- Call `<.flash_group>` only inside `layouts.ex`.
- Use `<.icon name="hero-..." class="w-5 h-5" />` from `core_components.ex` for Heroicons, never `Heroicons` modules directly.
- Use `<.input>` from `core_components.ex` for form inputs; overriding `class` replaces all default classes.

## CSS & JavaScript

- Tailwind CSS v4 uses `assets/css/app.css` with `@import "tailwindcss" source(none);` and `@source` directives (no `tailwind.config.js`). Preserve these directives and avoid `@apply`.
- `daisyui` is installed in `mix.exs` alongside Tailwind; use existing project components/tokens consistently.
- Only `app.js` and `app.css` bundles are supported — import vendor assets into `app.js`/`app.css` and never write inline `<script>` tags in templates (use colocated hooks instead).

## HEEx & Forms

- Use `~H` or `.html.heex` (never `~E`), `Phoenix.Component.form/1` + `to_form/2` (never `Phoenix.HTML.form_for`), and `<%!-- comment --%>` for template comments.
- Add unique DOM IDs to forms, buttons, and key interactive elements for LiveView testing.
- Use `{...}` in tag attributes and value bodies; use `<%= ... %>` for block constructs (`if`, `cond`, `case`, `for`). Never use `else if` or `<% Enum.each %>`.
- Use list syntax `[...]` for dynamic `class` attributes with parenthesized `if(...)` expressions.
- Annotate literal `{`/`}` code blocks with `phx-no-curly-interpolation`.

## LiveView

- Use `<.link navigate={...}>` / `<.link patch={...}>` and `push_navigate/2` / `push_patch/2` (never deprecated `live_redirect`/`live_patch`).
- Name LiveViews with a `Live` suffix (`DripsWeb.SomethingLive`). Avoid `LiveComponent` unless there is a strong reason.
- Use LiveView streams (`stream/3`, `stream_insert/3`, `stream_delete/3`) for collections, with `phx-update="stream"` + DOM `id` on the parent and `:for={{id, item} <- @streams.name}` on children. Never use `phx-update="append"`/`"prepend"`.
  - Streams are not enumerable: to filter/reset, refetch and call `stream(socket, :name, items, reset: true)`.
  - Track counts in a separate assign; for empty states use `<div class="hidden only:block">...</div>` as the sole sibling to the stream `:for`.
  - Re-stream an item (`stream_insert/3`) whenever another assign changes its rendered markup.
- JS hooks: always pair `phx-hook` with a unique DOM `id`, and add `phx-update="ignore"` when JS manages the element's DOM.
  - Inline hooks: `<script :type={Phoenix.LiveView.ColocatedHook} name=".MyHook">` (name must start with `.`).
  - External hooks: place in `assets/js/` and register in `LiveSocket`.
  - Always rebind or return `socket` when calling `push_event/3`.

## LiveView Tests

- Use `Phoenix.LiveViewTest` (`element/2`, `has_element?/2`, `render_submit/2`, `render_change/2`) targeting explicit DOM IDs rather than matching raw HTML strings.
- Use `LazyHTML.from_fragment/1` and `LazyHTML.filter/2` when debugging complex selector mismatches.
