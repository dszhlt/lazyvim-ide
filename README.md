# LazyVim IDE

[LazyVim](https://www.lazyvim.org) set up as an IDE, the way VS Code and
Cursor work: language support, a debugger and tests, a Cursor-style AI agent
panel, a terminal at the bottom with a Run button, and the git tools to review
what the agent did.

**English** · [Русский](README.ru.md)

![An agent's edit shown inline: removed lines in red above the new ones](docs/screenshots/live-inline-diff.png)
<sub>Codex rewrites a paragraph in the right panel, and the same edit shows up inline on the left: removed lines in red above the new ones, with the change size next to the cursor.</sub>

This is mostly not a new plugin. It is a ready, tested set of
[lazy.nvim](https://github.com/folke/lazy.nvim) specs that wires existing
plugins and LazyVim's own extras together with keymaps that don't conflict,
plus a few small modules of its own:

- **[claudecode.nvim](https://github.com/coder/claudecode.nvim)**: Claude Code
  in a right split (40% wide). It connects to Neovim the same way the VS Code
  extension does: it knows the current file and selection. When Claude asks
  before an edit, the edit shows up inline in the file (removed lines red, new
  lines green) for you to accept or reject.
- **Live edits** (this repo's `lazyvim-agent.follow`): when an agent changes
  files without asking (Claude's auto mode, or any other agent), you watch it
  happen in the editor. The edited file opens on the left at the spot that
  changed, the changes stay marked inline, and you keep or undo each one, the
  way Cursor's Keep / Undo works.
- **[sidekick.nvim](https://github.com/folke/sidekick.nvim)**: any other agent
  CLI you have installed (Codex, OpenCode, Cursor Agent, Copilot CLI, Gemini,
  Aider, …) in the same kind of panel, with a prompt menu (explain, fix,
  review, write tests, fix diagnostics).
- **[diffview.nvim](https://github.com/sindrets/diffview.nvim)**: every
  uncommitted change in one tab, so you can review an agent's work before you
  commit it. Plus file and repo history, an inline blame toggle and treesitter
  highlighting for commit messages and rebase lists.
- **Terminal panel** (this repo's `lazyvim-agent.terminal`): `<A-t>` opens
  a terminal at the bottom, the way Cursor and VS Code do. It sits under the
  editor, so the agent panel keeps its full height, and it holds several
  terminals as tabs. `<F5>` or the ▶ button runs your whole project there
  (`npm run dev`, `cargo run`, its `main.py`…), like F5 in VS Code;
  `<C-F5>` or ▷ runs just the file you are editing.
- **IDE** (this repo's `lazyvim-agent.ide`): what LazyVim needs to work like
  VS Code, from its own extras, chosen and checked to work together: language
  support for Python, JavaScript, TypeScript, Go, HTML, CSS and more, a
  debugger, tests, an outline, sticky scroll, an HTTP client and a database
  panel.

It sits on top of what LazyVim already has for git: lazygit, gitsigns hunks
and the Snacks git pickers.

![The edited file opens by itself with the new block highlighted](docs/screenshots/live-follow.png)
<sub>Codex adds touch controls: the new block in index.html is highlighted in the editor. style.css changed while the cursor was in the editor, so it was not pulled in front of you; a notification says where to jump.</sub>

## Requirements

- Neovim **0.11.2** or newer (needed by sidekick.nvim)
- LazyVim (the specs use Snacks and LazyVim's which-key groups)
- [Claude Code](https://docs.anthropic.com/en/docs/claude-code) (`claude`) for
  the main panel; any other agent CLI is optional
- `git`; [lazygit](https://github.com/jesseduffield/lazygit) for `<leader>gg`

No API keys are needed. Each agent CLI uses its own login or subscription.

## Install

All of it, as an IDE: in `~/.config/nvim/lua/config/lazy.lua`, add two lines
between LazyVim and your plugins:

```lua
require("lazy").setup({
  spec = {
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },
    { "dszhlt/lazyvim-ide", name = "lazyvim-agent", import = "lazyvim-agent.ide" }, -- languages, debugger, tests, tools
    { import = "lazyvim-agent.plugins" }, -- agents, live edits, terminal, git
    { import = "plugins" },
  },
  -- … the rest stays as it is
})
```

They go there, not in `lua/plugins/`: the IDE part turns on LazyVim's extras,
and LazyVim wants its extras before your own plugins. `name = "lazyvim-agent"`
is the plugin's name from before the repo was renamed; its settings use it.

Restart Neovim. lazy.nvim installs the plugins on the first start, then Mason
installs the language servers, debuggers and formatters in the background (`:Mason`
shows how far it got).

Only the agents, the terminal and git, without the IDE part: create
`~/.config/nvim/lua/plugins/agent.lua` instead:

```lua
return {
  { "dszhlt/lazyvim-ide", name = "lazyvim-agent", import = "lazyvim-agent.plugins" },
}
```

To take only some parts, name the plugin once, then import the files you want:

```lua
-- in lua/plugins/agent.lua
{ "dszhlt/lazyvim-ide", name = "lazyvim-agent" },
{ import = "lazyvim-agent.plugins.ai" },       -- agents
{ import = "lazyvim-agent.plugins.git" },      -- git
{ import = "lazyvim-agent.plugins.terminal" }, -- terminal

-- in lua/config/lazy.lua, before { import = "plugins" }
{ "dszhlt/lazyvim-ide", name = "lazyvim-agent" },
{ import = "lazyvim-agent.ide.lang" },  -- languages
{ import = "lazyvim-agent.ide.debug" }, -- debugger
{ import = "lazyvim-agent.ide.test" },  -- tests
{ import = "lazyvim-agent.ide.tools" }, -- tools
```

(lazy.nvim imports one spec's files once per plugin name, so two specs that
both name the plugin and import would load only the first.)

> **Note:** don't enable LazyVim's `ai.sidekick` extra at the same time: its
> `<leader>aa`, `<leader>as`, `<leader>ad` and `<leader>af` keys clash with the
> agent keys here. LazyVim's `ai.claudecode` extra is fine: the keys here replace its keys.

## Usage

1. Open a project and press `<leader>ac` (or run `:ClaudeCode`). Claude opens
   on the right. In a new folder it first asks whether you trust it; it
   connects to Neovim after that. `<leader>ao` starts another agent instead.
2. Select code and press `<leader>as`. It goes to the agent you use (Claude or
   any other), and focus jumps there so you can type what to do with it.
   `<leader>aO` hides or shows the agent, `<leader>aq` closes it.
3. When Claude asks before an edit, the edit opens inline in the file:
   `<leader>aa` (or `:w`) accepts it, `<leader>ad` rejects it.
4. In auto mode, or with any other agent, edits land on disk right away. Each
   edited file opens on the left at the changed spot, with removed lines shown
   in red above the new, highlighted ones. Put the cursor on a change and press
   `<leader>ay` to keep it or `<leader>an` to undo it; `]x` / `[x` walk through
   all changes, across files.
5. Press `<leader>gv` to review everything that changed, then commit from
   lazygit with `<leader>gg`.

![Claude Code in auto mode with its edits highlighted in the editor](docs/screenshots/live-claude-auto.png)
<sub>Claude Code in auto mode: everything it has written in orbit.py since its first edit stays highlighted until you keep or undo it.</sub>

To pick up earlier work, press `<leader>ar` (or run `:AgentSessions`). It lists
the sessions Claude Code, Codex and OpenCode saved for the current folder, newest
first, with their names or first prompts. The one you pick opens where that agent
normally lives: Claude through claudecode (still connected to Neovim), Codex and
OpenCode in a sidekick panel. If that agent already runs a session here, you are
asked before it is closed.

`<C-h>` moves from the agent to your code, `<C-l>` moves back. To scroll or
copy in the agent window, leave terminal mode with `<C-\><C-n>`; `i` returns
to typing.

For a shell, press `<A-t>` (Alt+t). A terminal opens at the bottom, under the
editor only: the agent on the right and the file tree on the left keep their
full height, as in Cursor. The same key hides the panel
again, and the shells keep running. The panel's top bar lists its terminals by
the program running in them: click one to switch to it, middle-click it to
close it, and use `+`, `▲` and `✕` to add a terminal, maximize the panel or
hide it. A terminal closes when its shell exits (`exit` or `<C-d>`).

To run your project, press `<F5>` or click `▶` in the panel's top bar, as in
VS Code. It finds the project of the file you are editing by its files,
looking from the file's folder up to its git repo, and runs it in the
project's folder:

| The project has | `▶` runs |
| --- | --- |
| a `Makefile` or `justfile` with a `run` target | `make run`, `just run` |
| `package.json` | `npm run dev` (or `start`, `serve`); with bun, pnpm or yarn if the project uses them, and `npm install` first if `node_modules` is missing |
| `deno.json` | `deno task dev` (or `start`) |
| `Cargo.toml` | `cargo run` |
| `go.mod` | `go run .`, or `go run ./cmd/<name>` |
| `manage.py` | `python manage.py runserver` |
| `pyproject.toml` with `[project.scripts]` | `uv run <script>` |
| `gradlew`, `bin/rails`, `artisan` | `./gradlew run`, `bin/rails server`, `php artisan serve` |
| none of those, but a `main.py`, `app.py`, `index.js`, `index.html`… | that file |

Python runs with uv if the project uses it, or with the project's `.venv`.
The files you changed in the project are saved, and the command is typed into
the panel's `▶` tab, a shell kept for running things: the output shows up
there, and if the program asks for input, go to the panel (`<C-j>`) and type.
The cursor stays in your file. While the program runs, the button turns into
`■ Stop` (or press `<S-F5>`); `<F5>` again restarts it.

If it guesses wrong, right-click `▶` and type the command your project runs
with, for example `streamlit run app.py`. It is kept for that project's
folder; an empty command goes back to guessing. Where there is nothing to
guess from, `<F5>` asks you for it.

To run just the file you are in (`python3 lib/utils.py`, `node app.js`, …),
press `<C-F5>` or click `▷ utils.py` next to `▶`. In a folder with no
project, there is only `▶ Run hello.py`, and `<F5>` runs the file too.

![F5 in forecast.py runs the whole project, main.py, in the terminal panel under the editor](docs/screenshots/terminal-run.png)
<sub>`<F5>` in forecast.py runs the project (`▶ python main.py`), not just this file (that is `▷ forecast.py`). The output is in the panel's ▶ tab, under the editor only, while tab 1 keeps a node server running. The file tree keeps its full height, and the cursor stays in the file.</sub>

Python, JavaScript, TypeScript, Lua, shell scripts, Go, Rust, C, C++, Java,
Ruby, PHP and Perl run out of the box (HTML opens in the browser; any
executable script with a `#!` line runs as it is). Python uses the project's
`.venv` or `uv` when there is one. To add a language or change a command, see
[Customize](#customize).

## IDE

On its own, LazyVim highlights your code but doesn't understand it: no errors
as you type, no go to definition. The IDE part turns that on with
[LazyVim's extras](https://www.lazyvim.org/extras), the same ones
`:LazyExtras` lists, chosen and checked to work together and with the panels
here. Each part is one file, which you can also import alone (see
[Install](#install)).

### Languages

`lazyvim-agent.ide.lang`: Python (pyright and ruff), JavaScript and
TypeScript (vtsls, ESLint and Prettier), Go, HTML, CSS, JSON, YAML, TOML,
Markdown and Dockerfiles. Errors and warnings show up in the code as you type,
completion knows your code's types, and a file is formatted when you save it.
In those files:

| Key | Does |
| --- | --- |
| `gd` | go to the definition |
| `gr` | where it is used |
| `K` | docs for what is under the cursor |
| `<leader>cr` | rename it everywhere |
| `<leader>ca` | quick fixes and refactors |
| `<leader>cf` | format the file |
| `]d` / `[d` | next / previous problem |
| `<leader>xx` | the problems, in a list |
| `<leader>cp` | Markdown: preview in the browser |

### Debugger

`lazyvim-agent.ide.debug`: LazyVim's `dap.core`, like VS Code's Run and Debug.
Put a breakpoint on a line, start the program under the debugger, and it stops
there: panels on the left show the variables, the call stack and your watches,
and the values show up next to the code. The languages above bring their
debuggers: debugpy for Python, js-debug for JavaScript and TypeScript, delve
for Go.

| Key | Does |
| --- | --- |
| `<leader>db` | breakpoint on this line (again: remove it) |
| `<leader>dB` | breakpoint with a condition |
| `<leader>dc` | start debugging (it asks how: the file, with arguments…), then continue |
| `<leader>dO` / `<leader>di` / `<leader>do` | step over / into / out |
| `<leader>dC` | run to the cursor |
| `<leader>de` | the value of what is under the cursor (or selected) |
| `<leader>du` | show / hide the debugger panels |
| `<leader>dt` | stop |

### Tests

`lazyvim-agent.ide.test`: LazyVim's `test.core` (neotest), like VS Code's
Testing view. Run a test, a file or all of them from the editor: each test
gets a ✓ or ✗ next to it, a failed assertion shows up on its line, and the
failures go to the problems list. It knows pytest, Vitest, Jest and
`go test` (LazyVim's extras leave out Vitest and Jest; they are added here).

| Key | Does |
| --- | --- |
| `<leader>tr` | run the test under the cursor |
| `<leader>tt` | run the tests in this file |
| `<leader>tT` | run all the tests |
| `<leader>tl` | run the last one again |
| `<leader>tw` | watch: run them again on every save |
| `<leader>ts` | the tests panel |
| `<leader>to` | the output of the test under the cursor |
| `<leader>td` | debug the test under the cursor |

### Tools

`lazyvim-agent.ide.tools`: the rest of what VS Code has at hand.

| What | Key | LazyVim extra |
| --- | --- | --- |
| Sticky scroll: the class and function you are in stay at the top as you scroll | `<leader>ut` turns it off / on | `ui.treesitter-context` |
| Outline: the file's classes and functions in a side panel, to jump to them | `<leader>cs` | `editor.aerial` |
| Rename with a preview: the new name shows up everywhere as you type it | `<leader>cr` | `editor.inc-rename` |
| HTTP client, like Postman: write requests in a `.http` file and send them | `<leader>Rs` sends the one under the cursor, `<leader>Rb` opens a scratchpad | `util.rest` |
| Databases: connect, browse the tables, run queries (PostgreSQL, MySQL, SQLite…) | `<leader>D` | `lang.sql` |

Recent projects were already in LazyVim: `<leader>fp`.

## Keymaps

### Agents

Start one:

| Key | Action |
|---|---|
| `<leader>ac` | open or hide Claude Code |
| `<leader>ao` | pick another installed agent (Codex, OpenCode, …) or a running session |

These work on **the current agent, whichever it is**: the one whose window you
are in, else the one you used last.

| Key | Action |
|---|---|
| `<leader>af` | go to the agent's window |
| `<leader>aO` | show or hide the agent's window |
| `<leader>ah` | hide every agent window (the agents keep running) |
| `<leader>aq` | close the agent (stops it); asks which one when several run and you are not in one |
| `<leader>aQ` | close all agents |
| `<leader>ab` / `<leader>aF` | add the current file |
| `<leader>as` / `<leader>av` | send the selection (visual) / add the file under the cursor (in a file explorer) |
| `<leader>ap` | prompt menu: explain, fix, review, tests, diagnostics |
| `<leader>am` | change the model (Claude's picker; `/model` in Codex, `/models` in OpenCode) |
| `<leader>ar` | pick a saved session of any agent in this folder and resume it (see above) |
| `<leader>aC` | continue the latest session in this folder, whichever agent it belongs to |
| `<leader>aa` | accept: Claude's proposed edit when you are in it, else keep the agent change under the cursor |
| `<leader>ad` | reject: Claude's proposed edit when you are in it, else undo the agent change under the cursor |

### Live edits

| Key | Action |
|---|---|
| `]x` / `[x` | next / previous agent change (moves on to the next file) |
| `<leader>ay` | keep the change under the cursor |
| `<leader>an` | undo the change under the cursor (writes the file back) |
| `<leader>aY` / `<leader>aN` | keep / undo every change in this file |
| `<leader>aA` | keep all changes in all files |
| `<leader>al` | list all agent changes |
| `<leader>aw` | follow on/off: open each edited file, or only mark the changes |
| `<leader>aW` | watch the project by hand, for an agent running outside Neovim |

The same actions are available as `:AgentChanges list|next|prev|keep|undo|…`.

How it works: while an agent CLI runs in a Neovim terminal, the project folder
(git-tracked and untracked, non-ignored files) is watched. A change Neovim did
not write is compared with the file as it was before the agent first touched
it: the open buffer, or the git index version. A file that was neither open nor
in git counts as new, and undoing it offers to delete it. If you are typing in
the editor window, the edited file is not pulled in front of you; you get a
notification instead. While lazygit runs, or when a burst touches more than 30
files (a checkout, a formatter), changed buffers are only reloaded.

### Terminal

| Key | Action |
|---|---|
| `<A-t>` | open the terminal panel and go there; in the panel: hide it |
| `2<A-t>` | go to terminal 2 (from normal mode) |
| `` <C-S-`> `` | new terminal, in a new tab of the panel |
| `<leader>ft` / `<leader>fT` | the same as `<A-t>` / new terminal |
| `<F5>` | run the project, in the panel's `▶` tab (in a folder with no project: the file) |
| `<C-F5>` | run just the file you are editing |
| `<S-F5>` | stop the run |
| `<C-PageDown>` / `<C-PageUp>` | next / previous terminal (in the panel) |
| `<Esc><Esc>` | normal mode, to scroll or copy; `i` returns to typing |
| `<C-h>` / `<C-j>` / `<C-k>` / `<C-l>` | go to the window on that side |
| `q` | hide the panel (in normal mode) |

`<leader>ft` and `<leader>fT` replace LazyVim's keys for its own bottom
terminal; LazyVim's `<C-/>` still opens that one. `` <C-S-`> `` needs a
terminal emulator that sends it as a key of its own (Ghostty, kitty, Alacritty
and foot do); `<leader>fT` works everywhere.

### Git

| Key | Action |
|---|---|
| `<leader>gv` | Diffview: review all uncommitted changes (toggle, `q` closes) |
| `<leader>gF` | Diffview: history of this file, or of the selected lines |
| `<leader>gV` | Diffview: history of the repo |
| `<leader>gt` | toggle inline blame |

LazyVim already provides `<leader>gg` lazygit, `<leader>gs` status,
`<leader>gd` diff, `<leader>gl` log, `]h` / `[h` hunks and
`<leader>ghs` / `<leader>ghr` / `<leader>ghp` to stage, reset or preview a hunk.

## Customize

Add a spec for the plugin you want to change. Your values always win over the
defaults here:

```lua
-- in any file in lua/plugins/
return {
  -- Claude on the left, 35% wide
  {
    "coder/claudecode.nvim",
    opts = { terminal = { split_side = "left", split_width_percentage = 0.35 } },
  },

  -- other agents in a floating window
  { "folke/sidekick.nvim", opts = { cli = { win = { layout = "float" } } } },

  -- live edits: mark changes, but don't open the edited files
  { "lazyvim-agent", opts = { follow = false } },

  -- terminal panel: 40% of the screen high, across the whole width,
  -- and ▶ runs JavaScript with bun and knows Kotlin scripts
  {
    "lazyvim-agent",
    opts = {
      terminal = {
        height = 0.4,
        full_width = true,
        run = { javascript = "bun {file}", kotlin = "kotlinc -script {file}" },
        project = { ["package.json"] = "bun run dev" },
      },
    },
  },
}
```

Live edit options and their defaults are at the top of
[`lua/lazyvim-agent/follow.lua`](lua/lazyvim-agent/follow.lua): `watch`,
`follow`, the `agents` list of terminal commands, `pause_for`, `max_batch`,
`max_file_size` and `max_dirs`. The colors are the `LazyVimAgentAdd`,
`LazyVimAgentDelete` and `LazyVimAgentHint` highlight groups; by default they
follow your colorscheme's diff colors.

The terminal panel's options are at the top of
[`lua/lazyvim-agent/terminal.lua`](lua/lazyvim-agent/terminal.lua): `height`
(a fraction of the screen or a number of lines), `full_width`, `run`, the
commands that run a file by filetype (`{file}`, `{dir}`, `{name}` and `{root}`
are filled in; `false` turns a filetype off), and `project`, the commands that
run a project by a file in its folder (a command or a `function(root)`;
`false` turns the built-in one off). Its top bar
uses the `LazyVimAgentTermTab`, `LazyVimAgentTermTabActive`,
`LazyVimAgentTermFill`, `LazyVimAgentTermButton` and `LazyVimAgentTermRun`
highlight groups, which
follow your colorscheme's tab line colors.

The upstream READMEs list every option:
[claudecode.nvim](https://github.com/coder/claudecode.nvim#advanced-configuration),
[sidekick.nvim](https://github.com/folke/sidekick.nvim#%EF%B8%8F-configuration),
[diffview.nvim](https://github.com/sindrets/diffview.nvim#configuration).

## Credits

Almost all of the real work is done by
[coder/claudecode.nvim](https://github.com/coder/claudecode.nvim),
[folke/sidekick.nvim](https://github.com/folke/sidekick.nvim),
[sindrets/diffview.nvim](https://github.com/sindrets/diffview.nvim),
[LazyVim](https://github.com/LazyVim/LazyVim) with its extras and its git
setup. This repo picks and configures them to work together as an IDE and adds
the live-edit view and the terminal panel.

## License

[MIT](LICENSE)
