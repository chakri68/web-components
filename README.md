# web-components

A tiny, GitHub-hostable registry of vanilla **Web Components** with a
shadcn-style CLI.

The core idea: components are **copied into your project**, not installed as
a dependency. Once a component's file lands in your repo it is _yours_ — it
never changes underneath you, never breaks on a transitive bump, and has no
`node_modules` footprint. There is no package manager and no semver. When you
want the newer version, you re-run the CLI and it overwrites the copy.
Wrote 16 lines to registry.
Every component is a dependency-free custom element using Shadow DOM and no
build step. Drop the `.js` file in, add a `<script type="module">`, use the
tag.

---

## Usage

### Install the CLI globally (recommended)

Run the bootstrap once. It installs a small `webc` command into
`~/.local/bin` and from then on you use that — no per-project copy to keep in
sync, and upgrading is one command.

```sh
curl -fsSL https://raw.githubusercontent.com/chakri68/web-components/main/get.sh | sh -s -- install
```

This prints where it landed and, if `~/.local/bin` isn't on your `PATH`, the
line to add. Then, from inside any project:

```sh
webc list                # see what's available
webc add modal           # add a component (deps pulled in first, automatically)
webc add toast modal     # add several at once
webc                     # interactive picker
```

Each component is written to `src/components/<name>/<name>.js` and is
self-registering, so you just point a module script at it:

```html
<script type="module" src="/src/components/modal/modal.js"></script>
```

### Keeping the CLI up to date

The `webc` command is itself a copy of `get.sh`. To replace your local copy
with the latest from GitHub:

```sh
webc self-update         # (alias: webc upgrade)
```

That re-fetches `get.sh` and overwrites the installed command in place. (This
upgrades the **CLI**; to refresh the **components** you've added into a
project, use `webc update` — see [the versioning model](#the-copy-in-versioning-model).)

### Alternatives

You don't have to install. Two other ways to run it:

```sh
# One-shot, no install — pipe straight into sh for a single command:
curl -fsSL https://raw.githubusercontent.com/chakri68/web-components/main/get.sh | sh -s -- add modal

# Vendored — commit get.sh into your repo and run the local copy:
./get.sh add modal
```

Everything below uses `webc`; substitute `./get.sh` if you vendored it, or the
`curl ... | sh -s --` prefix for one-shot runs.

---

## Choosing where files land — `COMPONENTS_DIR`

By default components go to `src/components`. Override per-invocation:

```sh
COMPONENTS_DIR=app/ui webc add modal
# -> app/ui/icon-button/icon-button.js
# -> app/ui/modal/modal.js
```

The repo path `components/foo/foo.js` is mapped to
`$COMPONENTS_DIR/foo/foo.js` (the `components/` prefix is stripped).

---

## The copy-in versioning model

Because a component is just a file in _your_ repo:

- It is **version-agnostic**. Nothing re-resolves it; it stays byte-for-byte
  what you fetched until you choose otherwise.
- To upgrade, run `webc update`. That re-fetches every component you've
  added and force-overwrites the local copies.
- You own the diff. `git` shows you exactly what changed on an update, and you
  can edit a component freely — just know that a future `update` will
  overwrite your edits (back them up or fork the component under a new name).

### `.components.lock`

`add` and `update` record what you've installed in `.components.lock`, one
entry per line:

```
icon-button|main
modal|main
```

The format is `name|ref`. `update` reads this file to know what to re-fetch.
Commit it so collaborators can reproduce your component set with a single
`webc update`.

### Pinning a version — `REF`

`REF` is the branch, tag, or commit SHA fetched from. It defaults to `main`.
Pin it for reproducible fetches:

```sh
REF=v1.0.0 webc add modal              # fetch from tag v1.0.0
REF=a1b2c3d webc add modal             # fetch from an exact commit
```

The `REF` in effect when you add a component is what gets written to
`.components.lock`. Running `webc update` (optionally with its own `REF=`)
re-fetches at that ref and updates the lock entry.

### Overwriting without prompts — `FORCE`

`add` prompts before clobbering an existing file. Skip the prompt with:

```sh
FORCE=1 webc add modal
```

(`update` always force-overwrites — that's the point of an upgrade.)

---

## Components

| Tag                | Summary                                                                                   | Depends on    |
| ------------------ | ----------------------------------------------------------------------------------------- | ------------- |
| `<ui-icon-button>` | Accessible icon button; emits a bubbling `press` event                                    | —             |
| `<ui-toast>`       | Toast host with `show(message, { duration, variant })`                                    | —             |
| `<ui-modal>`       | Accessible dialog (`role="dialog"`), `open()`/`close()`, Esc/backdrop close, `title` slot | `icon-button` |

`modal` depends on `icon-button` because its close button is a
`<ui-icon-button>`. Components compose **by custom-element tag**, never by JS
import path — so a copied file works no matter where in your tree it lands.

### Quick examples

```html
<ui-icon-button label="Close">✕</ui-icon-button>
<script type="module">
  document
    .querySelector("ui-icon-button")
    .addEventListener("press", () => console.log("pressed"));
</script>
```

```html
<ui-toast></ui-toast>
<script type="module">
  const toaster = document.querySelector("ui-toast");
  toaster.show("Saved!", { duration: 3000, variant: "success" });
</script>
```

```html
<ui-modal>
  <span slot="title">Delete file?</span>
  <p>This action cannot be undone.</p>
</ui-modal>
<script type="module">
  document.querySelector("ui-modal").open();
</script>
```

---

## Adding a new component to the registry

This is the **maintainer** flow — for publishing a component into this repo so
others can `add` it. (To pull a component _into your own project_, see
[Usage](#usage) above.)

1. Create `components/<name>/<name>.js`. Make it a self-registering custom
   element with a `customElements.get('<tag>')` guard, Shadow DOM, and no
   imports of other registry components — compose by tag instead.

2. Add an entry to the `components` array in `registry.json`:

   ```json
   {
     "name": "tooltip",
     "description": "Hover/focus tooltip",
     "files": ["components/tooltip/tooltip.js"],
     "deps": ["icon-button"]
   }
   ```

   - `name` — kebab-case id; also the destination subfolder name.
   - `description` — one line shown by `webc list`. Avoid the characters
     `| { } "` (the jq-free reader reserves them; the schema flags them).
   - `files` — repo-relative paths under `components/`. The `components/`
     prefix is stripped on copy, so `components/tooltip/tooltip.js` lands at
     `<COMPONENTS_DIR>/tooltip/tooltip.js`.
   - `deps` — names of other components to install first. Resolved deps-first,
     recursively, de-duplicated, with cycle protection. Omit or use `[]` for
     none.

   Editing in VS Code, the schema autocompletes these fields and warns on
   typos or bad shapes. You can also validate from the CLI with any JSON Schema
   tool, e.g.:

   ```sh
   npx ajv-cli validate -s .vscode/registry.schema.json -d registry.json
   ```

3. Commit and push. That's the whole release process — consumers pick it up on
   their next `list` / `add` / `update`.

---

## CLI reference

| Command              | What it does                                                                                                                                        |
| -------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `webc install`       | Install the CLI globally as `webc` in `INSTALL_DIR`.                                                                                                |
| `webc self-update`   | Re-fetch the CLI from GitHub and overwrite the installed copy (alias: `upgrade`).                                                                   |
| `webc list`          | Print component names and descriptions.                                                                                                             |
| `webc add <name>...` | Resolve dependencies, then copy each component into `COMPONENTS_DIR`. Prompts before overwriting (unless `FORCE=1`). Records to `.components.lock`. |
| `webc update`        | Re-fetch every component in `.components.lock`, force-overwriting.                                                                                  |
| `webc` / `webc pick` | Interactive numbered picker.                                                                                                                        |

(Before installing, the command is `get.sh` — run it as `curl ... | sh -s -- <command>` or `./get.sh <command>`.)

| Env var          | Default            | Purpose                                                 |
| ---------------- | ------------------ | ------------------------------------------------------- |
| `REF`            | `main`             | Branch / tag / SHA to fetch from.                       |
| `COMPONENTS_DIR` | `src/components`   | Destination directory.                                  |
| `INSTALL_DIR`    | `$HOME/.local/bin` | Where `install` puts the `webc` command.                |
| `FORCE`          | unset              | `1` overwrites existing files silently.                 |
| `GETSH_BASE`     | unset              | Fetch from a local dir (for testing) instead of GitHub. |

### Requirements

`get.sh` is pure POSIX `sh` (runs under `dash`) and needs only **`curl` or
`wget`** plus standard coreutils. No `jq`, no Node, no build step.
