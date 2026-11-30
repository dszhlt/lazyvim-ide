-- A terminal panel at the bottom, the way Cursor and VS Code have one.
--
-- <A-t> opens it under the editor and puts you in it; pressed in
-- the panel, it hides it. The agent on the right and the file explorer on the
-- left keep their full height, as in Cursor. The panel holds several
-- terminals as tabs in its top bar, named after the program running in them:
-- click a tab to switch to it, middle-click it to close it. The buttons on the
-- right add a terminal, maximize the panel and hide it. A terminal goes away
-- when its shell exits.
--
-- ▶ Run in the top bar (or <F5>) runs the file you are editing, like the Run
-- button of VS Code: `python3 main.py`, `node app.js`... is typed into the
-- panel's ▶ tab, a shell kept for that, so the output shows up there and you
-- can type into the program. While it runs, the button is ■ Stop.
local M = {}

local api = vim.api
local uv = vim.uv or vim.loop

---@class lazyvim_agent.terminal.Opts
M.opts = {
	-- panel height: a fraction of the screen, or a number of lines. Once you
	-- resize the panel, it opens at your size again.
	height = 0.3,
	-- false: under the editor only, so side panels (agents, file explorer)
	-- keep their full height, as in Cursor. true: across the whole width.
	full_width = false,
	-- how ▶ Run runs a file, by filetype, on top of the built-in ones: a
	-- command with {file}, {dir}, {name} (file name without extension) and
	-- {root}, or a function(file) returning one; false: not runnable.
	-- run = { python = "python3 -u {file}", javascript = "bun {file}" }
	run = {},
}

---@class lazyvim_agent.terminal.Term
---@field buf integer
---@field job integer
---@field pid? integer
---@field name? string program in the foreground
---@field cwd string folder the shell started in
---@field runner? boolean the ▶ tab, where files are run
---@field busy? boolean a program runs in it (the ▶ tab only)

local terms = {} ---@type lazyvim_agent.terminal.Term[]
local cur ---@type integer? buffer of the terminal shown last
local height ---@type integer? the panel height you left it at
local closing = false -- this module is closing a panel window
local timer ---@type uv.uv_timer_t? renames the tabs while the panel is open
local run_button ---@type fun(): string?, string?, integer? the ▶ Run / ■ Stop button

local group = api.nvim_create_augroup("lazyvim_agent_terminal", { clear = true })
local click = "LazyVimAgentTerminalClick" -- winbar click handler (a global function)
local NEW, MAX, HIDE, RUN, STOP = 1001, 1002, 1003, 1004, 1005 -- winbar button ids; tabs use their index

-- ── helpers ───────────────────────────────────────────────────────────────

local function index(buf)
	for i, t in ipairs(terms) do
		if t.buf == buf then
			return i
		end
	end
end

--- The panel window in the current tab page.
---@return integer?
local function panel()
	for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
		if vim.w[w].lazyvim_agent_terminal and index(api.nvim_win_get_buf(w)) then
			return w
		end
	end
end

-- windows beside the editor: agents and other terminals, file trees, outlines
local side_ft = {
	["neo-tree"] = true,
	NvimTree = true,
	snacks_layout_box = true,
	snacks_picker_list = true,
	aerial = true,
	Outline = true,
}

local function is_side(win)
	local b = api.nvim_win_get_buf(win)
	return vim.bo[b].buftype == "terminal" or side_ft[vim.bo[b].filetype] or vim.wo[win].winfixwidth
end

--- The window you edit in: the current one, else the previous one, else the largest.
local function editor_win()
	local function ok(w)
		return w ~= 0
			and api.nvim_win_is_valid(w)
			and api.nvim_win_get_config(w).relative == ""
			and not vim.w[w].lazyvim_agent_terminal
			and not is_side(w)
	end
	for _, w in ipairs({ api.nvim_get_current_win(), vim.fn.win_getid(vim.fn.winnr("#")) }) do
		if ok(w) then
			return w
		end
	end
	local best, size
	for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
		if ok(w) then
			local s = api.nvim_win_get_width(w) * api.nvim_win_get_height(w)
			if not best or s > size then
				best, size = w, s
			end
		end
	end
	return best
end

--- The window to open the panel below so that it spans the editor area but
--- not the side panels; -1 opens it across the whole width.
local function anchor()
	local ed = not M.opts.full_width and editor_win()
	if not ed then
		return -1
	end
	-- the layout frames from the root down to the editor window
	local function chain(node)
		if node[1] == "leaf" then
			return node[2] == ed and { node } or nil
		end
		for _, child in ipairs(node[2]) do
			local c = chain(child)
			if c then
				table.insert(c, 1, node)
				return c
			end
		end
	end
	local nodes = chain(vim.fn.winlayout()) or {}
	-- climb to the widest frame that has nothing but side panels beside it
	local target = #nodes
	for i = #nodes - 1, 1, -1 do
		local parent, only_side = nodes[i], nodes[i][1] == "row"
		for _, sib in ipairs(only_side and parent[2] or {}) do
			if sib ~= nodes[i + 1] and not (sib[1] == "leaf" and is_side(sib[2])) then
				only_side = false
			end
		end
		if only_side then
			break
		end
		target = i
	end
	local f = nodes[target]
	if not f or target == 1 then
		return -1
	elseif f[1] == "leaf" then
		return f[2]
	end
	-- a column of windows: a split below its bottom window joins the column
	local last = f[2][#f[2]]
	return last[1] == "leaf" and last[2] or -1
end

local function want_height()
	local h = height or M.opts.height
	if h < 1 then
		h = math.floor(vim.o.lines * h)
	end
	return math.max(h, 3)
end

local winbar = "%!v:lua.require'lazyvim-agent.terminal'.winbar()"

--- Show terminal `buf` in panel window `win`.
local function show(win, buf)
	if api.nvim_win_get_buf(win) ~= buf then
		api.nvim_win_set_buf(win, buf)
	end
	vim.w[win].lazyvim_agent_terminal = true
	local wo = {
		number = false,
		relativenumber = false,
		signcolumn = "no",
		statuscolumn = "",
		foldcolumn = "0",
		cursorline = false,
		spell = false,
		list = false,
		winfixheight = true,
		winbar = winbar,
	}
	for k, v in pairs(wo) do
		api.nvim_set_option_value(k, v, { scope = "local", win = win })
	end
	cur = buf
end

local function close_win(win)
	closing = true
	if not pcall(api.nvim_win_close, win, false) then
		-- the last window of the tab page: leave an empty editor window instead
		api.nvim_open_win(api.nvim_create_buf(true, false), false, { split = "above", win = win })
		pcall(api.nvim_win_close, win, false)
	end
	closing = false
end

local function focus(win)
	if api.nvim_get_current_win() ~= win then
		api.nvim_set_current_win(win)
	end
	if api.nvim_get_mode().mode ~= "t" then
		vim.cmd.startinsert()
	end
end

-- ── terminals ─────────────────────────────────────────────────────────────

--- Forget terminal `buf`: windows showing it move on to the next terminal, or
--- close when it was the last one.
local function remove(buf)
	local i = index(buf)
	if not i then
		return
	end
	table.remove(terms, i)
	local nxt = terms[math.min(i, #terms)]
	for _, w in ipairs(vim.fn.win_findbuf(buf)) do
		if nxt then
			show(w, nxt.buf)
		else
			close_win(w)
		end
	end
	if cur == buf then
		cur = nxt and nxt.buf
	end
	if api.nvim_buf_is_valid(buf) then
		pcall(api.nvim_buf_delete, buf, { force = true })
	end
end

local function keymaps(buf)
	local function map(mode, lhs, rhs, desc, expr)
		vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc, expr = expr, silent = true })
	end
	-- the same as LazyVim's terminals
	for dir, side in pairs({ h = "left", j = "below", k = "above", l = "right" }) do
		map("t", "<C-" .. dir .. ">", "<cmd>wincmd " .. dir .. "<cr>", "Go to the window " .. side)
	end
	local esc
	map("t", "<Esc>", function()
		esc = esc or assert(uv.new_timer())
		if esc:is_active() then
			esc:stop()
			vim.cmd("stopinsert")
			return ""
		end
		esc:start(200, 0, function() end)
		return "<Esc>"
	end, "Double <Esc>: normal mode", true)
	map("n", "q", M.hide, "Hide the terminal panel")
	-- stylua: ignore start
	map({ "n", "t" }, "<C-PageDown>", function() M.cycle(1) end, "Next terminal")
	map({ "n", "t" }, "<C-PageUp>", function() M.cycle(-1) end, "Previous terminal")
	-- stylua: ignore end
	-- type right away when you enter it; checked after the event, since
	-- switching the panel's tab from another window enters it for a moment
	api.nvim_create_autocmd("BufEnter", {
		group = group,
		buffer = buf,
		callback = function()
			vim.schedule(function()
				if api.nvim_get_current_buf() == buf and api.nvim_get_mode().mode == "nt" then
					vim.cmd.startinsert()
				end
			end)
		end,
	})
end

local function root()
	local ok, dir = pcall(function()
		return LazyVim.root()
	end)
	return ok and dir or vim.fn.getcwd()
end

--- Start a shell in panel window `win`, in a new buffer.
---@return lazyvim_agent.terminal.Term?
local function start(win, dir)
	local buf = api.nvim_create_buf(false, true)
	local t = { buf = buf, job = 0, cwd = dir } ---@type lazyvim_agent.terminal.Term
	terms[#terms + 1] = t -- before it is shown, so it counts as a panel buffer
	show(win, buf)
	local shell = vim.fn.executable(vim.o.shell) == 1 and { vim.o.shell } or vim.o.shell
	local ok, id = pcall(api.nvim_win_call, win, function()
		return vim.fn.jobstart(shell, {
			term = true,
			cwd = dir,
			on_exit = function()
				vim.schedule(function()
					remove(buf)
				end)
			end,
		})
	end)
	t.job = ok and id or 0
	if t.job <= 0 then
		vim.notify("Could not start " .. vim.o.shell, vim.log.levels.ERROR, { title = "Terminal" })
		return remove(buf)
	end
	t.pid = vim.fn.jobpid(t.job)
	vim.bo[buf].bufhidden = "hide"
	keymaps(buf)
	return t
end

local function read(path)
	local f = io.open(path)
	if f then
		local s = f:read("*l")
		f:close()
		return s
	end
end

--- The process group in the foreground of terminal `t` (Linux only).
---@return integer?
local function foreground(t)
	local stat = t.pid and read("/proc/" .. t.pid .. "/stat")
	return stat and tonumber(vim.split(stat:match(".*%) (.*)$") or "", " ")[6]) -- tpgid
end

--- A program other than the shell runs in terminal `t`.
local function busy(t)
	local fg = foreground(t)
	return fg ~= nil and fg > 0 and fg ~= t.pid
end

--- The program in the foreground of terminal `t`, like VS Code's tab names.
local function name(t)
	local fg = foreground(t)
	-- the command it was started as: `node`, where /proc/…/comm says node-MainThread
	local exe = fg and (read("/proc/" .. fg .. "/cmdline") or ""):match("^[^%z]+")
	if exe then
		return (vim.fs.basename(exe):gsub("^%-", ""))
	end
	return fg and read("/proc/" .. fg .. "/comm") or vim.b[t.buf].term_title or vim.fs.basename(vim.o.shell)
end

-- a program starting or ending in a terminal doesn't redraw the panel's top
-- bar: look once a second while the panel is open
local function rename_tabs()
	if not panel() then
		return timer and timer:stop()
	end
	local changed = false
	for _, t in ipairs(terms) do
		if api.nvim_buf_is_valid(t.buf) then
			local n, b = name(t), t.runner and busy(t) or false
			if n ~= t.name or b ~= t.busy then
				t.name, t.busy, changed = n, b, true
			end
		end
	end
	if changed then
		vim.cmd.redrawstatus({ bang = true })
	end
end

local function watch_names()
	timer = timer or assert(uv.new_timer())
	if not timer:is_active() then
		timer:start(0, 1000, vim.schedule_wrap(rename_tabs))
	end
end

-- ── panel ─────────────────────────────────────────────────────────────────

---@param n? integer terminal to show; past the last one starts a new terminal
---@param enter? boolean put the cursor in the panel
---@return lazyvim_agent.terminal.Term?
local function open(n, enter)
	local dir = root()
	local t = terms[n or index(cur) or 1] ---@type lazyvim_agent.terminal.Term?
	local win = panel()
	if not win then
		-- a split needs a buffer: the terminal's, or a placeholder until the shell starts
		local buf = t and t.buf or api.nvim_create_buf(false, true)
		win = api.nvim_open_win(buf, false, { split = "below", win = anchor(), height = want_height() })
	end
	if t then
		show(win, t.buf)
	else
		local placeholder = api.nvim_win_get_buf(win)
		t = start(win, dir)
		if not index(placeholder) then
			pcall(api.nvim_buf_delete, placeholder, { force = true })
		end
		if not t or not api.nvim_win_is_valid(win) then
			return
		end
	end
	watch_names()
	if enter then
		focus(win)
	end
	return t
end

--- Open the panel (if needed) and put the cursor in it.
---@param n? integer terminal to show; past the last one starts a new terminal
function M.open(n)
	open(n, true)
end

--- Hide the panel; its terminals keep running.
function M.hide()
	local win = panel()
	if win then
		if not vim.w[win].lazyvim_agent_terminal_max then
			height = api.nvim_win_get_height(win)
		end
		close_win(win)
	end
end

--- In the panel: hide it. Elsewhere: open it and go there.
--- With a count (2<A-t>), go to that terminal.
function M.toggle()
	-- v:count keeps the last Normal mode count, so in a terminal it is stale
	local n = api.nvim_get_mode().mode:sub(1, 1) == "n" and vim.v.count > 0 and vim.v.count or nil
	local win = panel()
	if win and win == api.nvim_get_current_win() and not n then
		return M.hide()
	end
	M.open(n)
end

--- Add a terminal to the panel.
function M.new()
	M.open(#terms + 1)
end

---@param n integer
function M.select(n)
	if terms[n] then
		M.open(n)
	end
end

--- Switch to the next (1) or previous (-1) terminal.
function M.cycle(dir)
	if #terms > 0 then
		M.open(((index(cur) or 1) - 1 + dir) % #terms + 1)
	end
end

--- Close a terminal (stops its shell): the one shown in the panel by default.
---@param buf? integer
function M.close(buf)
	remove(buf or cur)
end

--- Maximize the panel, or give it its size back.
function M.maximize()
	local win = panel()
	if not win then
		return
	end
	if vim.w[win].lazyvim_agent_terminal_max then
		vim.w[win].lazyvim_agent_terminal_max = nil
		api.nvim_win_set_height(win, want_height())
	else
		height = api.nvim_win_get_height(win)
		vim.w[win].lazyvim_agent_terminal_max = true
		api.nvim_win_set_height(win, vim.o.lines)
	end
end

function M.list()
	return terms
end

-- ── running the file you edit ─────────────────────────────────────────────

---@class lazyvim_agent.terminal.File
---@field path string
---@field dir string
---@field name string file name without extension
---@field root string

-- how to run a file, by filetype; M.opts.run adds to these and wins
---@type table<string, string|fun(f: lazyvim_agent.terminal.File): string?>
local runners = {
	python = function(f)
		if vim.fn.executable("uv") == 1 and vim.fs.root(f.path, "uv.lock") then
			return "uv run {file}"
		end
		-- the project's virtualenv, the way VS Code picks the interpreter
		local venv = vim.fs.root(f.path, { ".venv", "venv" })
		for _, v in ipairs(venv and { ".venv", "venv" } or {}) do
			local py = venv .. "/" .. v .. "/bin/python"
			if vim.fn.executable(py) == 1 then
				return vim.fn.shellescape(py) .. " {file}"
			end
		end
		return (vim.fn.executable("python3") == 1 and "python3" or "python") .. " {file}"
	end,
	javascript = "node {file}",
	typescript = "node {file}", -- Node 23.6+ runs TypeScript as it is
	lua = function()
		return vim.fn.executable("lua") == 1 and "lua {file}" or "nvim -l {file}"
	end,
	sh = "bash {file}",
	bash = "bash {file}",
	zsh = "zsh {file}",
	fish = "fish {file}",
	go = "go run {file}",
	rust = function(f)
		return vim.fs.root(f.path, "Cargo.toml") and "cargo run" or "rustc {file} -o /tmp/{name} && /tmp/{name}"
	end,
	c = "cc {file} -o /tmp/{name} && /tmp/{name}",
	cpp = "c++ {file} -o /tmp/{name} && /tmp/{name}",
	java = "java {file}",
	ruby = "ruby {file}",
	php = "php {file}",
	perl = "perl {file}",
	html = (vim.fn.has("mac") == 1 and "open" or "xdg-open") .. " {file}",
}

local function runner_for(buf, path)
	local ft = vim.bo[buf].filetype
	local r = M.opts.run[ft]
	if r == nil then
		r = runners[ft]
	end
	if r == nil and vim.fn.executable(path) == 1 then
		r = "{file}" -- a script with a #! line
	end
	return r or nil
end

--- The file ▶ Run runs: the one in the editor window.
---@return integer? buf, string? path
local function run_target()
	local buf = api.nvim_get_current_buf()
	if vim.bo[buf].buftype ~= "" then
		local ed = editor_win()
		buf = ed and api.nvim_win_get_buf(ed) or buf
	end
	local path = api.nvim_buf_get_name(buf)
	if path ~= "" and vim.bo[buf].buftype == "" then
		return buf, path
	end
end

--- The ▶ tab: a shell kept for running files.
local function runner()
	for _, t in ipairs(terms) do
		if t.runner and api.nvim_buf_is_valid(t.buf) then
			return t
		end
	end
end

-- quote only what needs it, so the command reads `python3 main.py`
local function quote(s)
	return s:find("[^%w%._/%-+=:@,]") and vim.fn.shellescape(s) or s
end

--- The command that runs `path`, typed into a shell that is in folder `cwd`.
---@return string?
local function command(buf, path, cwd)
	local r = runner_for(buf, path)
	local rel = cwd and path:sub(1, #cwd + 1) == cwd .. "/" and path:sub(#cwd + 2) or path
	local f = { path = path, dir = vim.fs.dirname(rel), name = vim.fn.fnamemodify(path, ":t:r"), root = root() }
	if type(r) == "function" then
		r = r(f)
	end
	if type(r) ~= "string" or r == "" then
		return
	end
	if r == "{file}" and not rel:find("/") then
		rel = "./" .. rel
	end
	f.file = rel
	return (r:gsub("{(%a+)}", function(k)
		return f[k] and quote(f[k]) or nil
	end))
end

function run_button()
	local t = runner()
	if t and t.busy then
		return "■ Stop", "LazyVimAgentTermButton", STOP
	end
	local buf, path = run_target()
	if buf and path and runner_for(buf, path) then
		return "▶ Run " .. vim.fs.basename(path), "LazyVimAgentTermRun", RUN
	end
end

--- Run the file you are editing in the ▶ tab of the panel, like VS Code's
--- Run button. It is saved first; a program still running there is stopped.
function M.run_file()
	local buf, path = run_target()
	if not (buf and path) then
		return vim.notify("Open the file you want to run", vim.log.levels.WARN, { title = "Run" })
	end
	if not runner_for(buf, path) then
		local ft = vim.bo[buf].filetype ~= "" and vim.bo[buf].filetype or "<filetype>"
		local how = ('opts = { terminal = { run = { %s = "command {file}" } } }'):format(ft)
		local msg = ("Don't know how to run %s. Tell it how in your config:\n%s"):format(vim.fs.basename(path), how)
		return vim.notify(msg, vim.log.levels.WARN, { title = "Run" })
	end
	if vim.bo[buf].modified then
		pcall(api.nvim_buf_call, buf, function()
			vim.cmd("silent write")
		end)
	end
	local t = runner() ---@type lazyvim_agent.terminal.Term?
	if t then
		open(index(t.buf), false)
	else
		t = open(#terms + 1, false)
		if not t then
			return
		end
		t.runner = true
		-- let the shell draw its prompt before typing into it
		vim.wait(2000, function()
			return vim.iter(api.nvim_buf_get_lines(t.buf, 0, -1, false)):any(function(l)
				return l ~= ""
			end)
		end, 20)
	end
	local cwd = t.pid and uv.fs_readlink("/proc/" .. t.pid .. "/cwd") or t.cwd
	local cmd = command(buf, path, cwd)
	if not cmd then
		return
	end
	local function send()
		if not api.nvim_buf_is_valid(t.buf) then
			return
		end
		vim.fn.chansend(t.job, cmd .. "\r")
		t.busy = true
		-- follow the output, even if you scrolled that tab up
		local win = panel()
		if win and api.nvim_win_get_buf(win) == t.buf and win ~= api.nvim_get_current_win() then
			pcall(api.nvim_win_set_cursor, win, { api.nvim_buf_line_count(t.buf), 0 })
		end
		vim.cmd.redrawstatus({ bang = true })
	end
	if not busy(t) then
		return send()
	end
	-- Ctrl-C stops the last run; type the command once the shell shows its prompt again
	vim.fn.chansend(t.job, "\3")
	vim.wait(1500, function()
		return not busy(t)
	end, 20)
	vim.defer_fn(send, 150)
end

--- Stop what runs in the ▶ tab (Ctrl-C).
function M.stop_run()
	local t = runner()
	if t and busy(t) then
		vim.fn.chansend(t.job, "\3")
	end
end

-- ── top bar ───────────────────────────────────────────────────────────────

function M.winbar()
	local win = vim.g.statusline_winid or api.nvim_get_current_win()
	local shown = api.nvim_win_get_buf(win)
	local function item(id, hl, text)
		return ("%%#%s#%%%d@v:lua.%s@ %s %%X"):format(hl, id, click, (text:gsub("%%", "%%%%")))
	end
	local parts = {}
	for i, t in ipairs(terms) do
		local hl = t.buf == shown and "LazyVimAgentTermTabActive" or "LazyVimAgentTermTab"
		parts[#parts + 1] = item(i, hl, i .. " " .. (t.runner and "▶ " or "") .. (t.name or name(t)))
	end
	parts[#parts + 1] = "%#LazyVimAgentTermFill#%="
	local label, hl, id = run_button()
	if label then
		parts[#parts + 1] = item(id, hl, label) .. "%#LazyVimAgentTermFill# "
	end
	parts[#parts + 1] = item(NEW, "LazyVimAgentTermButton", "+")
	parts[#parts + 1] = item(MAX, "LazyVimAgentTermButton", vim.w[win].lazyvim_agent_terminal_max and "▼" or "▲")
	parts[#parts + 1] = item(HIDE, "LazyVimAgentTermButton", "✕")
	return table.concat(parts)
end

-- clicks in the top bar; like in VS Code, they leave you typing in the panel
_G[click] = function(id, _, button)
	vim.schedule(function()
		if id == HIDE then
			return M.hide()
		elseif id == RUN then
			return M.run_file() -- the cursor stays where you are, as in VS Code
		elseif id == STOP then
			return M.stop_run()
		elseif id == NEW then
			M.new()
		elseif id == MAX then
			M.maximize()
		elseif terms[id] and button == "m" then
			M.close(terms[id].buf)
		elseif terms[id] then
			M.select(id)
		end
		-- after the button is let go: released outside the panel (it shrinks
		-- on ▼), it would end typing in the terminal again
		vim.defer_fn(function()
			local win = panel()
			if win then
				focus(win)
			end
		end, 100)
	end)
end

-- ── setup ─────────────────────────────────────────────────────────────────

local function set_hl()
	api.nvim_set_hl(0, "LazyVimAgentTermTab", { link = "TabLine", default = true })
	api.nvim_set_hl(0, "LazyVimAgentTermTabActive", { link = "TabLineSel", default = true })
	api.nvim_set_hl(0, "LazyVimAgentTermFill", { link = "TabLineFill", default = true })
	api.nvim_set_hl(0, "LazyVimAgentTermButton", { link = "TabLine", default = true })
	-- ▶ Run: the "ok" color on the bar
	local function color(hl_name, attr)
		local hl = api.nvim_get_hl(0, { name = hl_name, link = false })
		if hl.reverse then
			attr = attr == "fg" and "bg" or "fg"
		end
		return hl[attr]
	end
	api.nvim_set_hl(0, "LazyVimAgentTermRun", {
		fg = color("DiagnosticOk", "fg"),
		bg = color("TabLine", "bg"),
		bold = true,
		default = true,
	})
end

---@param opts? lazyvim_agent.terminal.Opts|{terminal?: lazyvim_agent.terminal.Opts}
function M.setup(opts)
	opts = opts and opts.terminal or opts -- the plugin's opts, or just these
	M.opts = vim.tbl_deep_extend("force", M.opts, opts or {})
end

-- your options: { "lazyvim-agent", opts = { terminal = { height = 0.4 } } }
local ok_opts, spec_opts = pcall(function()
	return LazyVim.opts("lazyvim-agent")
end)
M.setup(ok_opts and type(spec_opts) == "table" and spec_opts.terminal or nil)

set_hl()
api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_hl })

-- ▶ Run names the file you are in
api.nvim_create_autocmd({ "BufEnter", "BufFilePost", "FileType" }, {
	group = group,
	callback = vim.schedule_wrap(function()
		if panel() then
			vim.cmd.redrawstatus({ bang = true })
		end
	end),
})

-- a file opened in the panel (gf on a path, :e) goes to the editor window
api.nvim_create_autocmd("BufWinEnter", {
	group = group,
	callback = function(ev)
		local win = api.nvim_get_current_win()
		if not vim.w[win].lazyvim_agent_terminal or index(ev.buf) then
			return
		end
		vim.schedule(function()
			if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= ev.buf then
				return
			end
			local pos = api.nvim_win_get_cursor(win)
			local ed = editor_win()
			if not (cur and index(cur) and ed and ed ~= win) then
				vim.w[win].lazyvim_agent_terminal = nil
				vim.wo[win][0].winbar = ""
				return
			end
			api.nvim_win_set_buf(ed, ev.buf)
			pcall(api.nvim_win_set_cursor, ed, pos)
			api.nvim_set_current_win(ed)
			show(win, cur)
		end)
	end,
})

-- A panel window closes with its terminal when the shell exits (Neovim deletes
-- the buffer) or on :bd!. Open the panel again on the next terminal.
api.nvim_create_autocmd("WinClosed", {
	group = group,
	callback = function(ev)
		local win = tonumber(ev.match)
		if closing or not (win and api.nvim_win_is_valid(win) and vim.w[win].lazyvim_agent_terminal) then
			return
		end
		local buf = api.nvim_win_get_buf(win)
		if not index(buf) then
			return
		end
		if not vim.w[win].lazyvim_agent_terminal_max then
			height = api.nvim_win_get_height(win)
		end
		local tab, entered = api.nvim_win_get_tabpage(win), win == api.nvim_get_current_win()
		vim.schedule(function()
			if api.nvim_buf_is_valid(buf) and api.nvim_buf_is_loaded(buf) then
				return -- closed by hand (:q): the terminal keeps running, hidden
			end
			remove(buf)
			if #terms > 0 and tab == api.nvim_get_current_tabpage() and not panel() then
				open(nil, entered)
			end
		end)
	end,
})

-- on quit, close the panel so a saved session doesn't bring back an empty
-- window; if quitting is cancelled (unsaved files), the shells still run
api.nvim_create_autocmd("ExitPre", {
	group = group,
	callback = function()
		for _, w in ipairs(api.nvim_list_wins()) do
			if vim.w[w].lazyvim_agent_terminal and #api.nvim_tabpage_list_wins(api.nvim_win_get_tabpage(w)) > 1 then
				close_win(w)
			end
		end
	end,
})

return M
