-- Espaces de travail : un projet = un espace, disposition yazi | yazi | Claude.
-- Tout se gère par Alt+W : aller, créer, renommer, supprimer. Rien n'est sauvegardé :
-- un espace fermé se rouvre par son dossier, et Claude y reprend sa dernière conversation.
local wezterm = require("wezterm")
local act = wezterm.action
local M = {}

local is_windows = wezterm.target_triple:find("windows") ~= nil
local DEFAULT = "default" -- l'espace du démarrage de WezTerm : jamais affiché
local LEFT_RATIO = 0.15 -- largeur du yazi de gauche

function M.basename(path)
	return (path:gsub("[/\\]+$", ""):match("([^/\\]+)$")) or path
end

function M.process_name(pane)
	return (M.basename(pane:get_foreground_process_name() or ""):gsub("%.exe$", ""):lower())
end

-- Lancer une commande dans un shell, qui reste ouvert quand la commande se termine.
local function shell_then(cmd)
	if is_windows then
		return { "pwsh.exe", "-NoLogo", "-NoExit", "-Command", cmd }
	end
	local sh = os.getenv("SHELL") or "/bin/sh"
	return { sh, "-c", cmd .. "; exec " .. sh }
end

-- Le yazi de gauche (sans aperçu) : sa config passe dans la commande, car l'environnement
-- de la config WezTerm l'emporte sur celui donné au lancement d'un panneau.
local yazi_left_config = wezterm.config_dir .. "/yazi/gauche"
local left_yazi = is_windows and ("$env:YAZI_CONFIG_HOME = '" .. yazi_left_config .. "'; yazi")
	or ("YAZI_CONFIG_HOME='" .. yazi_left_config .. "' yazi")

-- Claude reprend la dernière conversation du dossier s'il y en a une
-- (Claude range les conversations dans ~/.claude/projects/<chemin, non-alphanumériques en ->).
local function claude_cmd(path)
	local dir = wezterm.home_dir .. "/.claude/projects/" .. path:gsub("[/\\]+$", ""):gsub("[^%w]", "-")
	local ok, files = pcall(wezterm.read_dir, dir)
	for _, f in ipairs(ok and files or {}) do
		if f:match("%.jsonl$") then
			return "claude --continue"
		end
	end
	return "claude"
end

-- État ----------------------------------------------------------------------
-- Gardé dans wezterm.GLOBAL pour survivre au rechargement de la config :
--   order : noms des espaces dans l'ordre d'ouverture (numéros de la barre) ;
--   tabs  : onglet BangVim -> panneau yazi de gauche (pour reconnaître la disposition).
local function load_state()
	local ok, st = pcall(wezterm.json_parse, wezterm.GLOBAL.bangvim_espaces or "")
	st = (ok and type(st) == "table") and st or {}
	st.order = st.order or {}
	st.tabs = st.tabs or {}
	return st
end

local function save_state(st)
	wezterm.GLOBAL.bangvim_espaces = wezterm.json_encode(st)
end

-- Espaces ouverts, dans l'ordre d'ouverture, sans « default ».
function M.ordered()
	local names = wezterm.mux.get_workspace_names()
	local live = {}
	for _, n in ipairs(names) do
		live[n] = true
	end
	local st = load_state()
	local out, seen = {}, {}
	local function add(n)
		if live[n] and not seen[n] and n ~= DEFAULT then
			seen[n] = true
			table.insert(out, n)
		end
	end
	for _, n in ipairs(st.order) do
		add(n)
	end
	for _, n in ipairs(names) do
		add(n) -- un espace ouvert autrement qu'ici (wezterm cli…) : à la fin
	end
	if table.concat(out, "\0") ~= table.concat(st.order, "\0") then
		st.order = out
		save_state(st)
	end
	return out
end

-- Disposition ---------------------------------------------------------------
-- WezTerm ne sait pas fixer la taille d'un panneau, seulement déplacer une séparation
-- (AdjustPaneSize, sur le panneau actif). On mesure, on déplace, on remesure.

-- Les colonnes de l'onglet s'il a la disposition BangVim (3 colonnes, yazi de gauche
-- seul dans la sienne), sinon nil : un onglet retouché à la main n'est pas forcé.
local function bangvim_columns(tab)
	local by_left = {}
	for _, info in ipairs(tab:panes_with_info()) do
		by_left[info.left] = by_left[info.left] or {}
		table.insert(by_left[info.left], info)
	end
	local cols = {}
	for left, infos in pairs(by_left) do
		table.insert(cols, { left = left, width = infos[1].width, panes = infos })
	end
	if #cols ~= 3 then
		return nil
	end
	table.sort(cols, function(a, b)
		return a.left < b.left
	end)
	local left_id = load_state().tabs[tostring(tab:tab_id())]
	if #cols[1].panes ~= 1 or cols[1].panes[1].pane:pane_id() ~= left_id then
		return nil
	end
	return cols
end

local busy = {} -- onglet -> recalage en cours

-- Recale l'onglet : gauche = 15 %, milieu et droite à parts égales.
function M.apply_layout(window, tab)
	local id = tab:tab_id()
	if busy[id] or not bangvim_columns(tab) then
		return
	end
	busy[id] = true
	local original
	for _, info in ipairs(tab:panes_with_info()) do
		if info.is_active then
			original = info.pane
		end
	end
	local function finish()
		if original then
			original:activate()
		end
		busy[id] = nil
	end
	local function step(tries)
		-- L'utilisateur a changé d'onglet entre-temps : AdjustPaneSize viserait le mauvais.
		local active = window:active_tab()
		local cols = bangvim_columns(tab)
		if tries == 0 or not cols or not active or active:tab_id() ~= id then
			return finish()
		end
		local total = tab:get_size().cols
		local left = math.floor(total * LEFT_RATIO + 0.5)
		local middle = math.floor((total - left - 2) / 2) -- 2 : les séparations
		local pane, delta
		if cols[1].width ~= left then
			pane, delta = cols[1].panes[1].pane, left - cols[1].width
		elseif cols[2].width ~= middle then
			pane, delta = cols[2].panes[1].pane, middle - cols[2].width
		else
			return finish()
		end
		pane:activate()
		window:perform_action(act.AdjustPaneSize({ delta > 0 and "Right" or "Left", math.abs(delta) }), pane)
		wezterm.time.call_after(0.05, function()
			step(tries - 1)
		end)
	end
	step(6)
end

-- Recale l'onglet courant quand sa largeur a changé (création, fenêtre agrandie,
-- plein écran, police, retour sur un espace affiché dans une fenêtre d'une autre taille).
local seen_cols = {}
function M.maybe_layout(window)
	local tab = window:active_tab()
	if not tab then
		return
	end
	local id, cols = tab:tab_id(), tab:get_size().cols
	if seen_cols[id] ~= cols and not busy[id] then
		seen_cols[id] = cols
		M.apply_layout(window, tab)
	end
end

-- Alt+= : recaler l'onglet courant tout de suite.
M.relayout = wezterm.action_callback(function(window)
	local tab = window:active_tab()
	if tab then
		M.apply_layout(window, tab)
	end
end)

-- Fermer ----------------------------------------------------------------------

-- Ferme des panneaux sans confirmation. Chaque nvim reçoit d'abord :confirm qa
-- (il ne demande que s'il y a des modifications) ; s'il est encore là après,
-- on ne ferme rien et on le montre : répondre, puis refaire la commande.
-- before_kill (facultatif) est appelé juste avant de fermer.
function M.close_panes(panes, before_kill)
	local cli = wezterm.executable_dir .. (is_windows and "\\wezterm.exe" or "/wezterm")
	local function kill_all()
		for _, p in ipairs(panes) do
			if M.process_name(p) == "nvim" then
				p:activate()
				return
			end
		end
		if before_kill then
			before_kill()
		end
		for _, p in ipairs(panes) do
			wezterm.run_child_process({ cli, "cli", "kill-pane", "--pane-id", tostring(p:pane_id()) })
		end
	end
	local has_nvim = false
	for _, p in ipairs(panes) do
		if M.process_name(p) == "nvim" then
			p:send_text("\28\14:confirm qa\r") -- Ctrl+\ Ctrl+N : quitter le mode courant
			has_nvim = true
		end
	end
	if has_nvim then
		wezterm.time.call_after(0.5, kill_all)
	else
		kill_all()
	end
end

-- Panneaux d'un espace (de tous si name est nil).
local function workspace_panes(name)
	local panes = {}
	for _, mux_win in ipairs(wezterm.mux.all_windows()) do
		if not name or mux_win:get_workspace() == name then
			for _, tab in ipairs(mux_win:tabs()) do
				for _, p in ipairs(tab:panes()) do
					table.insert(panes, p)
				end
			end
		end
	end
	return panes
end

-- Supprimer (fermer) un espace. Le courant : on passe au précédent dans la barre
-- (au suivant s'il est le premier) ; s'il est le dernier, WezTerm se ferme.
function M.delete_workspace(window, pane, name)
	if name ~= window:active_workspace() then
		return M.close_panes(workspace_panes(name))
	end
	local order = M.ordered()
	local other = order[1] ~= name and order[1] or nil -- « default » : le premier espace
	for i, n in ipairs(order) do
		if n == name then
			other = order[i - 1] or order[i + 1]
		end
	end
	if not other then
		return M.close_panes(workspace_panes(nil))
	end
	M.close_panes(workspace_panes(name), function()
		window:perform_action(act.SwitchToWorkspace({ name = other }), pane)
	end)
end

-- Alt+Shift+Q : supprimer l'espace courant.
M.close_current = wezterm.action_callback(function(window, pane)
	M.delete_workspace(window, pane, window:active_workspace())
end)

-- Aller, créer, renommer ------------------------------------------------------

-- Aller à un espace. Quitter « default » (l'accueil) le ferme.
local function switch_to(window, pane, name)
	local from = window:active_workspace()
	window:perform_action(act.SwitchToWorkspace({ name = name }), pane)
	if from == DEFAULT and name ~= DEFAULT then
		wezterm.time.call_after(0.3, function()
			M.close_panes(workspace_panes(DEFAULT))
		end)
	end
end

-- Alt+1..9 : n-ième espace de la barre.
function M.go_to(i)
	return wezterm.action_callback(function(window, pane)
		local name = M.ordered()[i]
		if name then
			switch_to(window, pane, name)
		end
	end)
end

-- Nouvel espace : yazi étroit sans aperçu | yazi | Claude. Les tailles exactes
-- viennent ensuite de apply_layout, une fois l'espace affiché.
local function create_workspace(name, path, size)
	local tab, left = wezterm.mux.spawn_window({
		workspace = name,
		cwd = path,
		args = shell_then(left_yazi),
		width = size.cols,
		height = size.rows,
	})
	local middle = left:split({ direction = "Right", size = 1 - LEFT_RATIO, cwd = path, args = shell_then("yazi") })
	middle:split({ direction = "Right", size = 0.5, cwd = path, args = shell_then(claude_cmd(path)) })
	local st = load_state()
	st.tabs[tostring(tab:tab_id())] = left:pane_id()
	table.insert(st.order, name)
	save_state(st)
end

local function open_dir(window, pane, path)
	local name = M.basename(path)
	for _, n in ipairs(wezterm.mux.get_workspace_names()) do
		if n == name then
			return switch_to(window, pane, name) -- déjà ouvert : pas de doublon
		end
	end
	create_workspace(name, path, window:active_tab():get_size())
	switch_to(window, pane, name)
end

local function rename(window, pane, old)
	window:perform_action(
		act.PromptInputLine({
			description = "Nouveau nom de « " .. old .. " » (Échap : annuler) :",
			action = wezterm.action_callback(function(win, _, line)
				local new = line and line:match("^%s*(.-)%s*$") or ""
				if new == "" or new == old then
					return
				end
				local taken = new == DEFAULT
				for _, n in ipairs(wezterm.mux.get_workspace_names()) do
					taken = taken or n == new
				end
				if taken then
					win:toast_notification("WezTerm", "« " .. new .. " » est déjà pris : rien n'a changé.", nil, 4000)
					return
				end
				wezterm.mux.rename_workspace(old, new)
				local st = load_state()
				for i, n in ipairs(st.order) do
					if n == old then
						st.order[i] = new
					end
				end
				save_state(st)
			end),
		}),
		pane
	)
end

-- Choisir un espace ouvert, puis appeler on_choice(window, pane, nom).
local function pick_workspace(window, pane, title, on_choice)
	local choices = {}
	for i, n in ipairs(M.ordered()) do
		table.insert(choices, { id = n, label = "● " .. i .. " " .. n })
	end
	if #choices == 0 then
		return
	end
	window:perform_action(
		act.InputSelector({
			title = title,
			fuzzy = true,
			choices = choices,
			action = wezterm.action_callback(function(win, p, id)
				if id then
					on_choice(win, p, id)
				end
			end),
		}),
		pane
	)
end

-- Alt+W : actions, espaces ouverts, puis dossiers zoxide.
M.picker = wezterm.action_callback(function(window, pane)
	local choices = {
		{ id = "rename", label = "✎ Renommer un espace…" },
		{ id = "delete", label = "✗ Supprimer un espace…" },
	}
	for i, n in ipairs(M.ordered()) do
		table.insert(choices, { id = "ws:" .. n, label = "● " .. i .. " " .. n })
	end
	local ok, out = wezterm.run_child_process({ "zoxide", "query", "-l" })
	if ok then
		for path in out:gmatch("[^\r\n]+") do
			table.insert(choices, { id = "dir:" .. path, label = "    " .. path })
		end
	end
	window:perform_action(
		act.InputSelector({
			title = "Espaces de travail",
			fuzzy = true,
			choices = choices,
			action = wezterm.action_callback(function(win, p, id)
				if not id then
					return
				elseif id == "rename" then
					pick_workspace(win, p, "Renommer quel espace ?", rename)
				elseif id == "delete" then
					pick_workspace(win, p, "Supprimer quel espace ?", M.delete_workspace)
				else
					local kind, value = id:match("^(%a+):(.*)$")
					if kind == "ws" then
						switch_to(win, p, value)
					else
						open_dir(win, p, value)
					end
				end
			end),
		}),
		pane
	)
end)

-- Barre du haut ---------------------------------------------------------------
-- Appelé par update-status (chaque seconde et à chaque changement de focus) :
-- sélecteur au démarrage, recalage de la disposition, liste des espaces.
function M.update_status(window)
	if not wezterm.GLOBAL.bangvim_accueil and window:active_workspace() == DEFAULT then
		wezterm.GLOBAL.bangvim_accueil = true
		window:perform_action(M.picker, window:active_pane())
	end
	M.maybe_layout(window)
	local active = window:active_workspace()
	local items = {}
	for i, name in ipairs(M.ordered()) do
		local on = name == active
		table.insert(items, { Background = { Color = on and "#cba6f7" or "#313244" } })
		table.insert(items, { Foreground = { Color = on and "#1e1e2e" or "#a6adc8" } })
		table.insert(items, { Attribute = { Intensity = on and "Bold" or "Normal" } })
		table.insert(items, { Text = "  " .. i .. " " .. name .. "  " })
	end
	window:set_left_status(wezterm.format(items))
end

return M
