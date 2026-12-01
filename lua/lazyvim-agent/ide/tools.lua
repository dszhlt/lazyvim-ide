-- IDE, part 4: the rest of what VS Code has at hand. LazyVim's extras for:
--   sticky scroll: the function you are in stays at the top (<leader>ut)
--   outline: the file's functions and classes in a side panel (<leader>cs)
--   rename with a live preview of the new name everywhere (<leader>cr)
--   an HTTP client, like Postman, in .http files (<leader>Rs sends)
--   databases: connect, browse tables, run queries (<leader>D)
-- Recent projects are already in LazyVim: <leader>fp.
return {
	{ import = "lazyvim.plugins.extras.ui.treesitter-context" },
	{ import = "lazyvim.plugins.extras.editor.aerial" },
	{ import = "lazyvim.plugins.extras.editor.inc-rename" },
	{ import = "lazyvim.plugins.extras.util.rest" },
	{ import = "lazyvim.plugins.extras.lang.sql" },
}
