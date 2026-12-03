-- Ajoute à ~/.claude/settings.json ce dont BangVim a besoin, sans toucher au reste :
--   hooks avant/après modification (surlignage, formatage), hooks de resurrect
--   (reprise des sessions Claude par WezTerm), EDITOR (Ctrl+G : nvim dans un panneau WezTerm).
-- Lancé par les scripts d'installation : nvim -l claude-settings.lua <dossier du dépôt>
-- Idempotent ; la version d'origine est gardée dans settings.json.bak.
local repo = vim.fs.normalize(assert(arg[1], "dossier du dépôt manquant"))
local path = vim.fs.joinpath(vim.fn.expand("~"), ".claude", "settings.json")

local settings = {}
local f = io.open(path, "r")
if f then
	local text = f:read("a")
	f:close()
	settings = vim.json.decode(text)
	if not vim.uv.fs_stat(path .. ".bak") then -- garder la toute première version
		vim.fn.writefile(vim.split(text, "\n"), path .. ".bak")
	end
end

local hook = 'nvim -l "' .. repo .. '/claude/hook.lua" '
-- Même commande que le plugin resurrect.wezterm : il la reconnaît et n'en ajoute pas d'autre.
local sessions = vim.fs.normalize(vim.fs.joinpath(vim.fn.expand("~"), ".claude", "pane-sessions"))
vim.fn.mkdir(sessions, "p")
local resurrect = "bash -c '"
	.. 'pane_id="${WEZTERM_PANE:-unknown}"; '
	.. 'if [[ "$pane_id" =~ ^[0-9]+$ ]]; then '
	.. 'cat > "' .. sessions .. '/${pane_id}.json"; '
	.. "else echo \"resurrect: invalid WEZTERM_PANE: $pane_id\" >&2; cat > /dev/null; fi'"

local wanted = {
	PreToolUse = { matcher = "Write|Edit|MultiEdit", command = hook .. "avant" },
	PostToolUse = { matcher = "Write|Edit|MultiEdit", command = hook .. "apres" },
	SessionStart = { matcher = "", command = resurrect },
	Stop = { matcher = "", command = resurrect },
}

settings.hooks = settings.hooks or {}
for event, w in pairs(wanted) do
	local list = settings.hooks[event] or {}
	settings.hooks[event] = list
	local present = false
	for _, entry in ipairs(list) do
		for _, h in ipairs(entry.hooks or {}) do
			-- reconnu par son script (hook.lua) ou par le dossier pane-sessions
			if h.command == w.command or (h.command or ""):find(w.command:match("hook%.lua") and "claude/hook.lua" or "pane-sessions", 1, true) then
				h.command = w.command
				present = true
			end
		end
	end
	if not present then
		table.insert(list, { matcher = w.matcher, hooks = { { type = "command", command = w.command } } })
	end
end

settings.env = settings.env or {}
-- shortcut: chemin sans guillemets, non testé avec un dépôt dont le chemin a des espaces.
settings.env.EDITOR = "nvim -l " .. repo .. "/claude/editor.lua"

vim.fn.mkdir(vim.fs.dirname(path), "p")
vim.fn.writefile(vim.split(vim.json.encode(settings, { indent = "  " }), "\n"), path)
print("settings.json mis à jour : " .. path)
