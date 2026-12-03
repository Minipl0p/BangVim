-- Envoyer une référence à Claude (panneau WezTerm le plus à droite) et chat temporaire.
local M = {}

-- @chemin#L12 ou @chemin#L12-30 (sélection). Enregistre d'abord : Claude lit le disque.
local function reference()
	local file = vim.api.nvim_buf_get_name(0)
	if file == "" or vim.bo.buftype ~= "" then
		vim.notify("Pas de fichier ici", vim.log.levels.WARN)
		return nil
	end
	if vim.bo.modified then
		vim.cmd("silent write")
	end
	local l1, l2 = vim.fn.line("."), vim.fn.line(".")
	if vim.fn.mode():match("[vV\22]") then
		l1 = vim.fn.line("v")
		vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
	end
	if l1 > l2 then
		l1, l2 = l2, l1
	end
	local lines = l1 == l2 and ("#L" .. l1) or ("#L" .. l1 .. "-" .. l2)
	return "@" .. vim.fs.normalize(file) .. lines .. " "
end

local function wezterm(args, input)
	local out = vim.fn.system(vim.list_extend({ "wezterm", "cli" }, args), input)
	return vim.v.shell_error == 0 and vim.trim(out) or nil
end

-- Le panneau le plus à droite de l'onglet (Claude, dans la disposition standard).
local function claude_pane()
	local me = vim.env.WEZTERM_PANE
	if not me then
		return nil
	end
	local id = me
	for _ = 1, 10 do
		local right = wezterm({ "get-pane-direction", "--pane-id", id, "Right" })
		if not right or right == "" then
			break
		end
		id = right
	end
	return id ~= me and id or nil
end

function M.send()
	local ref = reference()
	local pane = ref and claude_pane()
	if not pane then
		return ref and vim.notify("Aucun panneau Claude à droite", vim.log.levels.WARN)
	end
	wezterm({ "send-text", "--pane-id", pane }, ref)
	wezterm({ "activate-pane", "--pane-id", pane })
end

local function uuid()
	math.randomseed(vim.uv.hrtime())
	local r = math.random
	return string.format("%08x-%04x-4%03x-%04x-%012x", r(0, 0xffffffff), r(0, 0xffff), r(0, 0xfff), r(0x8000, 0xbfff), r(0, 0xffffffffffff))
end

-- Chat temporaire : Claude (Haiku) en fenêtre flottante, la référence déjà collée.
-- Ctrl+Q ferme ; la conversation est alors effacée du disque.
function M.ask()
	local ref = reference()
	if not ref then
		return
	end
	local id = uuid()
	local term = Snacks.terminal.open({ "claude", "--model", "haiku", "--session-id", id }, {
		win = { position = "float", width = 0.8, height = 0.8, border = "rounded", title = " Question " },
		auto_close = false, -- sinon un arrêt par Ctrl+Q (code ≠ 0) affiche une erreur et laisse la fenêtre
	})
	local buf = term.buf
	-- shortcut: attente fixe le temps que Claude démarre ; à remplacer par un vrai signal si 2 s ne suffisent pas.
	vim.defer_fn(function()
		local job = vim.api.nvim_buf_is_valid(buf) and vim.b[buf].terminal_job_id
		if job then
			vim.api.nvim_chan_send(job, ref)
		end
	end, 2000)
	vim.keymap.set("t", "<C-q>", function()
		vim.fn.jobstop(vim.b[buf].terminal_job_id)
	end, { buffer = buf })
	vim.api.nvim_create_autocmd("TermClose", {
		buffer = buf,
		once = true,
		callback = function()
			local projects = vim.fs.joinpath(vim.fn.expand("~"), ".claude", "projects")
			for _, f in ipairs(vim.fn.glob(projects .. "/*/" .. id .. ".jsonl", false, true)) do
				os.remove(f)
			end
			vim.schedule(function()
				term:close()
			end)
		end,
	})
end

return M
