-- IDE, part 3: tests, like VS Code's Testing view. LazyVim's test.core
-- extra (neotest): run the test under the cursor (<leader>tr), the file
-- (<leader>tt) or all of them (<leader>tT), see ✓ and ✗ next to each test
-- and its output, debug a test (<leader>td). The languages of part 1 bring
-- pytest and go test; Vitest and Jest, which LazyVim's extras leave to you,
-- are added here.
return {
	{ import = "lazyvim.plugins.extras.test.core" },
	{
		"nvim-neotest/neotest",
		optional = true,
		dependencies = { "marilari88/neotest-vitest", "nvim-neotest/neotest-jest" },
		-- by name, so the adapters of the language extras stay
		opts = { adapters = { ["neotest-vitest"] = {}, ["neotest-jest"] = {} } },
	},
}
