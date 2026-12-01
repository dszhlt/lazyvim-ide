-- IDE, part 1: languages. What VS Code's language extensions do: errors as
-- you type, completion from the code's types, go to definition (gd),
-- references (gr), docs (K), rename (<leader>cr), quick fixes (<leader>ca),
-- format on save. These are LazyVim's extras for each language, plus HTML
-- and CSS, which have none. Mason installs the language servers, linters and
-- formatters by itself on the first start.
--
-- LazyVim wants its extras imported before your own plugins: import this
-- from lua/config/lazy.lua, not from lua/plugins/ (see the README).
return {
	{ import = "lazyvim.plugins.extras.lang.python" }, -- pyright, ruff
	{ import = "lazyvim.plugins.extras.lang.typescript" }, -- JavaScript and TypeScript: vtsls
	{ import = "lazyvim.plugins.extras.lang.json" },
	{ import = "lazyvim.plugins.extras.lang.markdown" }, -- <leader>cp previews it
	{ import = "lazyvim.plugins.extras.lang.yaml" },
	{ import = "lazyvim.plugins.extras.lang.toml" },
	{ import = "lazyvim.plugins.extras.lang.docker" },
	{ import = "lazyvim.plugins.extras.lang.go" },
	{ import = "lazyvim.plugins.extras.formatting.prettier" },
	{ import = "lazyvim.plugins.extras.linting.eslint" },

	-- HTML and CSS
	{
		"neovim/nvim-lspconfig",
		opts = { servers = { html = {}, cssls = {} } },
	},
	{
		"nvim-treesitter/nvim-treesitter",
		opts = { ensure_installed = { "css", "scss" } },
	},
}
