-- A terminal panel at the bottom, the way Cursor and VS Code have one
-- (lua/lazyvim-agent/terminal.lua).
--
-- <A-t> opens it under the editor and puts you in it, so the agent on the
-- right keeps its full height; pressed in the panel, it hides it. The panel
-- holds several terminals as tabs. <F5> (or ▶ in its top bar) runs your
-- project there (npm run dev, cargo run, main.py...), <C-F5> (or ▷) just the
-- file you are editing, <S-F5> stops it.
--
-- <leader>ft and <leader>fT open this panel instead of LazyVim's own
-- terminal; LazyVim's <C-/> still opens that one.
-- This spec has no URL: it adds to the spec you import this repo with.
return {
	{
		"lazyvim-agent",
		-- when this file is imported alone: opts = { terminal = { ... } } go here
		main = "lazyvim-agent.terminal",
		-- stylua: ignore
		keys = {
			{ "<A-t>", function() require("lazyvim-agent.terminal").toggle() end, mode = { "n", "t" }, desc = "Terminal: show / hide panel" },
			{ "<C-S-`>", function() require("lazyvim-agent.terminal").new() end, mode = { "n", "t" }, desc = "Terminal: new" },
			{ "<leader>ft", function() require("lazyvim-agent.terminal").toggle() end, desc = "Terminal panel" },
			{ "<leader>fT", function() require("lazyvim-agent.terminal").new() end, desc = "New terminal" },
			{ "<F5>", function() require("lazyvim-agent.terminal").run_project() end, mode = { "n", "i" }, desc = "Run the project (terminal panel)" },
			{ "<C-F5>", function() require("lazyvim-agent.terminal").run_file() end, mode = { "n", "i" }, desc = "Run this file (terminal panel)" },
			{ "<S-F5>", function() require("lazyvim-agent.terminal").stop_run() end, mode = { "n", "i" }, desc = "Stop the run" },
			-- many terminals send Ctrl+F5 as F29, Shift+F5 as F17
			{ "<F29>", function() require("lazyvim-agent.terminal").run_file() end, mode = { "n", "i" }, desc = "which_key_ignore" },
			{ "<F17>", function() require("lazyvim-agent.terminal").stop_run() end, mode = { "n", "i" }, desc = "which_key_ignore" },
		},
	},
}
