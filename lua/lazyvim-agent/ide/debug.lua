-- IDE, part 2: the debugger, like VS Code's Run and Debug: breakpoints
-- (<leader>db), stepping through the code, and panels with the variables,
-- the call stack and watches (<leader>du). LazyVim's dap.core extra; the
-- languages of part 1 add their debuggers to it: debugpy for Python,
-- js-debug for JavaScript and TypeScript, delve for Go.
return {
	{ import = "lazyvim.plugins.extras.dap.core" },
}
