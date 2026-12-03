-- WezTerm : un espace de travail par projet, yazi | yazi | Claude.
-- Toutes les touches sont sur Alt (2 touches max), sauf Alt+Shift+Q.
local wezterm = require("wezterm")
local act = wezterm.action
local config = wezterm.config_builder()
local is_windows = wezterm.target_triple:find("windows") ~= nil

-- Apparence -----------------------------------------------------------------
config.font = wezterm.font_with_fallback({ "JetBrainsMono Nerd Font", "JetBrains Mono" })
config.font_size = 12.5
config.color_scheme = "Catppuccin Mocha"
-- Léger dégradé bruité (nvim est transparent par-dessus).
config.window_background_gradient = {
	orientation = { Linear = { angle = -45.0 } },
	colors = { "#11111b", "#1e1e2e", "#181825", "#1e1e2e" },
	interpolation = "CatmullRom",
	blend = "Oklab",
	noise = 48,
}
config.window_decorations = "INTEGRATED_BUTTONS|RESIZE" -- réduire / agrandir / fermer dans la barre d'onglets
config.window_padding = { left = 6, right = 6, top = 4, bottom = 2 }
config.audible_bell = "Disabled"
config.adjust_window_size_when_changing_font_size = false
-- Panneaux sans le focus nettement assombris.
config.inactive_pane_hsb = { saturation = 0.6, brightness = 0.4 }

-- Shell et clavier ----------------------------------------------------------
-- Config yazi de BangVim (ouvrir dans nvim, ; pour un shell) ; celle du yazi de gauche n'a pas d'aperçu.
local yazi_config = wezterm.config_dir .. "/yazi"
local yazi_left_config = yazi_config .. "/gauche"
local env = { YAZI_CONFIG_HOME = yazi_config }
if is_windows then
	config.default_prog = { "pwsh.exe", "-NoLogo" }
	-- yazi a besoin de `file` pour reconnaître les fichiers (aperçu) : celui de Git.
	env.YAZI_FILE_ONE = "C:\\Program Files\\Git\\usr\\bin\\file.exe"
end
config.set_environment_variables = env
-- Fermer sans confirmation, sauf si nvim tourne (il peut avoir des modifications).
config.skip_close_confirmation_for_processes_named = {
	"bash", "sh", "zsh", "fish", "nu", "cmd.exe", "pwsh.exe", "powershell.exe",
	"yazi", "yazi.exe", "claude", "claude.exe",
}
-- Protocole clavier étendu : nvim distingue Ctrl+Shift+Q de Ctrl+Q.
-- Il n'est actif que pour les programmes qui le demandent.
config.enable_kitty_keyboard = true

-- Lancer une commande dans un shell, qui reste ouvert quand la commande se termine.
local function shell_then(cmd)
	if is_windows then
		return { "pwsh.exe", "-NoLogo", "-NoExit", "-Command", cmd }
	end
	local sh = os.getenv("SHELL") or "/bin/sh"
	return { sh, "-c", cmd .. "; exec " .. sh }
end

-- Sessions : sauvegarde et restauration (fork maintenu de resurrect), réglé en fin de fichier.
local resurrect = wezterm.plugin.require("https://github.com/YedPool/resurrect.wezterm")

-- Espaces de travail --------------------------------------------------------
local function basename(path)
	return (path:gsub("[/\\]+$", ""):match("([^/\\]+)$")) or path
end

-- Le yazi de gauche : sa config passe dans la commande, car l'environnement de
-- la config WezTerm l'emporte sur celui donné au lancement d'un panneau.
local left_yazi = is_windows and ("$env:YAZI_CONFIG_HOME = '" .. yazi_left_config .. "'; yazi")
	or ("YAZI_CONFIG_HOME='" .. yazi_left_config .. "' yazi")

-- Nouvel espace : yazi étroit sans aperçu | yazi | Claude (ces deux-là de même largeur).
-- La fenêtre naît à la taille de l'actuelle (size) : sinon WezTerm l'agrandit
-- ensuite en donnant toute la place gagnée au panneau de gauche.
local function create_workspace(name, path, size)
	local _, left = wezterm.mux.spawn_window({
		workspace = name,
		cwd = path,
		args = shell_then(left_yazi),
		width = size.cols,
		height = size.rows,
	})
	local middle = left:split({ direction = "Right", size = 0.9, cwd = path, args = shell_then("yazi") })
	middle:split({ direction = "Right", size = 0.5, cwd = path, args = shell_then("claude") })
end

-- Espaces sauvegardés (un fichier par espace, écrit par resurrect).
local workspace_dir = wezterm.home_dir .. "/.local/share/wezterm/resurrect/workspace/"

local function saved_workspaces()
	local names = {}
	local ok, files = pcall(wezterm.read_dir, workspace_dir)
	for _, f in ipairs(ok and files or {}) do
		local name = f:match("([^/\\]+)%.json$")
		if name and name ~= "default" then
			table.insert(names, name)
		end
	end
	return names
end

-- resurrect donne à chaque nouveau panneau la taille du seul voisin, pas de tout le bloc
-- qu'il va contenir : le panneau de gauche grossit à chaque reprise. On remplace la
-- taille de chaque voisin par celle de son bloc (en cellules, séparateurs compris).
local function block_sizes(node)
	local w, h = node.width, node.height
	if node.right then
		local rw = block_sizes(node.right)
		node.right.width = rw
		w = w + 1 + rw
	end
	if node.bottom then
		local _, bh = block_sizes(node.bottom)
		node.bottom.height = bh
		h = h + 1 + bh
	end
	return w, h
end

local function restore_workspace(win, p, name)
	local state = resurrect.state_manager.load_state(name, "workspace")
	if not state.window_states then
		return
	end
	for _, w in ipairs(state.window_states) do
		for _, t in ipairs(w.tabs) do
			block_sizes(t.pane_tree)
		end
	end
	resurrect.workspace_state.restore_workspace(state, {
		spawn_in_workspace = true,
		absolute = true, -- tailles en cellules : celles de block_sizes
		restore_text = true,
		on_pane_restore = resurrect.tab_state.default_on_pane_restore,
	})
	win:perform_action(act.SwitchToWorkspace({ name = state.workspace }), p)
end

-- Alt+W : espaces ouverts (●), sauvegardés (○), puis dossiers zoxide.
local function workspace_picker()
	return wezterm.action_callback(function(window, pane)
		local choices, open = {}, {}
		for _, name in ipairs(wezterm.mux.get_workspace_names()) do
			open[name] = true
			table.insert(choices, { id = "ws:" .. name, label = "● " .. name })
		end
		for _, name in ipairs(saved_workspaces()) do
			if not open[name] then
				table.insert(choices, { id = "saved:" .. name, label = "○ " .. name })
			end
		end
		local ok, out = wezterm.run_child_process({ "zoxide", "query", "-l" })
		if ok then
			for path in out:gmatch("[^\r\n]+") do
				table.insert(choices, { id = "dir:" .. path, label = "  " .. path })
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
					end
					local kind, value = id:match("^(%a+):(.*)$")
					if kind == "saved" then
						return restore_workspace(win, p, value)
					end
					local name = kind == "ws" and value or basename(value)
					if kind == "dir" and not open[name] then
						create_workspace(name, value, win:active_tab():get_size())
					end
					win:perform_action(act.SwitchToWorkspace({ name = name }), p)
				end),
			}),
			pane
		)
	end)
end

local function process_name(pane)
	return (basename(pane:get_foreground_process_name() or ""):gsub("%.exe$", ""):lower())
end

-- Ferme des panneaux sans confirmation. Chaque nvim reçoit d'abord :confirm qa
-- (il ne demande que s'il y a des modifications) ; s'il est encore là après,
-- on ne ferme rien et on le montre : répondre, puis refaire la touche.
-- before_kill (facultatif) est appelé juste avant de fermer.
local function close_panes(panes, before_kill)
	local cli = wezterm.executable_dir .. (is_windows and "\\wezterm.exe" or "/wezterm")
	local function kill_all()
		for _, p in ipairs(panes) do
			if process_name(p) == "nvim" then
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
		if process_name(p) == "nvim" then
			p:send_text("\28\14:confirm qa\r") -- Ctrl+\ Ctrl+N : voir open_location
			has_nvim = true
		end
	end
	if has_nvim then
		wezterm.time.call_after(0.5, kill_all)
	else
		kill_all()
	end
end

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

-- Alt+Shift+Q : fermer l'espace courant ; s'il n'en reste pas d'autre, toute l'application.
-- « default » (la fenêtre de démarrage) ne compte pas comme un espace.
-- before_kill (facultatif) : comme pour close_panes.
local function close_workspace(window, pane, before_kill)
	local name = window:active_workspace()
	local other
	for _, n in ipairs(wezterm.mux.get_workspace_names()) do
		if n ~= name and n ~= "default" then
			other = n
			break
		end
	end
	if not other then
		close_panes(workspace_panes(nil), before_kill)
		return
	end
	close_panes(workspace_panes(name), function()
		window:perform_action(act.SwitchToWorkspace({ name = other }), pane)
		if before_kill then
			before_kill()
		end
	end)
end

-- Alt+D : supprimer un espace, ouvert ou sauvegardé : il est fermé, puis sa sauvegarde effacée.
-- La sauvegarde n'est effacée qu'une fois l'espace quitté, sinon resurrect la réécrirait.
local function delete_workspace_picker()
	return wezterm.action_callback(function(window, pane)
		local choices, seen = {}, {}
		local function add(name, open)
			if name ~= "default" and not seen[name] then
				seen[name] = true
				table.insert(choices, { id = name, label = (open and "● " or "○ ") .. name })
			end
		end
		for _, name in ipairs(wezterm.mux.get_workspace_names()) do
			add(name, true)
		end
		for _, name in ipairs(saved_workspaces()) do
			add(name, false)
		end
		window:perform_action(
			act.InputSelector({
				title = "Supprimer un espace (fermé, et sauvegarde effacée)",
				fuzzy = true,
				choices = choices,
				action = wezterm.action_callback(function(win, p, name)
					if not name then
						return
					end
					local function forget()
						os.remove(workspace_dir .. name .. ".json")
						os.remove(workspace_dir .. name .. ".json.bak")
					end
					if name == win:active_workspace() then
						close_workspace(win, p, forget)
					elseif #workspace_panes(name) > 0 then
						close_panes(workspace_panes(name), forget)
					else
						forget()
					end
				end),
			}),
			pane
		)
	end)
end

-- Espaces ouverts à gauche de la barre d'onglets, le courant en couleur.
wezterm.on("update-status", function(window)
	local active = window:active_workspace()
	local items = {}
	for i, name in ipairs(wezterm.mux.get_workspace_names()) do
		local on = name == active
		table.insert(items, { Background = { Color = on and "#cba6f7" or "#313244" } })
		table.insert(items, { Foreground = { Color = on and "#1e1e2e" or "#a6adc8" } })
		table.insert(items, { Attribute = { Intensity = on and "Bold" or "Normal" } })
		table.insert(items, { Text = "  " .. i .. " " .. name .. "  " })
	end
	window:set_left_status(wezterm.format(items))
end)

-- Ctrl+clic sur fichier:ligne : ouvrir dans le panneau du milieu --------------
config.hyperlink_rules = wezterm.default_hyperlink_rules()
local location_regex = [[(?:[A-Za-z]:)?[\w./\\-]+\.\w+:\d+]]
table.insert(config.hyperlink_rules, {
	regex = location_regex,
	format = "bangvim:$0",
})

local function is_absolute(path)
	return path:match("^%a:[/\\]") or path:match("^/")
end

-- target : « fichier:ligne », relatif au dossier de pane.
local function open_location(window, pane, target)
	local file, line = target:match("^(.*):(%d+)$")
	if not file then
		return
	end
	if not is_absolute(file) then
		local cwd = pane:get_current_working_dir()
		if cwd then
			file = (cwd.file_path:gsub("^/(%a:)", "%1")) .. "/" .. file
		end
	end
	-- Le panneau du milieu : le 2e en partant de la gauche (le seul s'il n'y en a qu'un).
	local panes = window:active_tab():panes_with_info()
	table.sort(panes, function(a, b)
		return a.left < b.left
	end)
	local middle = (panes[2] or panes[1]).pane
	local proc = process_name(middle)
	local quoted = '"' .. file .. '"'
	if proc == "nvim" then
		-- Ctrl+\ Ctrl+N plutôt qu'Échap : avec le protocole clavier étendu, nvim lirait Échap+: comme Alt+:.
		middle:send_text("\28\14:e +" .. line .. " " .. file:gsub(" ", "\\ ") .. "\r")
	elseif proc == "yazi" then
		middle:send_text(":nvim +" .. line .. " " .. quoted .. "\r")
	else
		middle:send_text("nvim +" .. line .. " " .. quoted .. "\r")
	end
	middle:activate()
end

wezterm.on("open-uri", function(window, pane, uri)
	local target = uri:match("^bangvim:(.*)$")
	if not target then
		return -- les autres liens (http…) gardent le comportement par défaut
	end
	open_location(window, pane, target)
	return false
end)

-- Alt+F : même chose au clavier, en choisissant un fichier:ligne visible par sa lettre.
local function quick_open()
	return act.QuickSelectArgs({
		label = "ouvrir dans nvim",
		patterns = { location_regex },
		action = wezterm.action_callback(function(window, pane)
			open_location(window, pane, window:get_selection_text_for_pane(pane))
		end),
	})
end

-- Souris ----------------------------------------------------------------------
config.mouse_bindings = {
	-- Alt + glisser : déplacer la fenêtre.
	{ event = { Drag = { streak = 1, button = "Left" } }, mods = "ALT", action = act.StartWindowDrag },
	-- Un clic simple sélectionne sans ouvrir de lien ; Ctrl+clic ouvre.
	{ event = { Up = { streak = 1, button = "Left" } }, mods = "NONE", action = act.CompleteSelection("ClipboardAndPrimarySelection") },
	{ event = { Up = { streak = 1, button = "Left" } }, mods = "CTRL", action = act.OpenLinkAtMouseCursor },
	-- Même chose quand le programme capte la souris (Claude, nvim, yazi).
	{ event = { Up = { streak = 1, button = "Left" } }, mods = "CTRL", mouse_reporting = true, action = act.OpenLinkAtMouseCursor },
	{ event = { Down = { streak = 1, button = "Left" } }, mods = "CTRL", mouse_reporting = true, action = act.Nop },
}

-- Touches ---------------------------------------------------------------------
local function scroll(key, pages)
	return wezterm.action_callback(function(window, pane)
		if pane:is_alt_screen_active() then
			window:perform_action(act.SendKey({ key = key }), pane)
		else
			window:perform_action(act.ScrollByPage(pages), pane)
		end
	end)
end

config.keys = {
	-- Panneaux
	{ key = "h", mods = "ALT", action = act.ActivatePaneDirection("Left") },
	{ key = "j", mods = "ALT", action = act.ActivatePaneDirection("Down") },
	{ key = "k", mods = "ALT", action = act.ActivatePaneDirection("Up") },
	{ key = "l", mods = "ALT", action = act.ActivatePaneDirection("Right") },
	{ key = "s", mods = "ALT", action = act.SplitHorizontal({ domain = "CurrentPaneDomain" }) },
	{ key = "-", mods = "ALT", action = act.SplitVertical({ domain = "CurrentPaneDomain" }) },
	{
		key = "q",
		mods = "ALT",
		action = wezterm.action_callback(function(_, pane)
			close_panes({ pane })
		end),
	},
	{ key = "z", mods = "ALT", action = act.TogglePaneZoomState },
	{ key = "H", mods = "ALT|SHIFT", action = act.AdjustPaneSize({ "Left", 3 }) },
	{ key = "J", mods = "ALT|SHIFT", action = act.AdjustPaneSize({ "Down", 2 }) },
	{ key = "K", mods = "ALT|SHIFT", action = act.AdjustPaneSize({ "Up", 2 }) },
	{ key = "L", mods = "ALT|SHIFT", action = act.AdjustPaneSize({ "Right", 3 }) },
	-- Défilement : yazi, nvim et Claude prennent tout l'écran (pas d'historique WezTerm),
	-- on leur envoie Page préc./suiv.
	{ key = "u", mods = "ALT", action = scroll("PageUp", -0.5) },
	{ key = "n", mods = "ALT", action = scroll("PageDown", 0.5) },
	{ key = "x", mods = "ALT", action = act.ActivateCopyMode },
	-- Onglets
	{ key = "o", mods = "ALT", action = act.SpawnTab("CurrentPaneDomain") },
	-- Espaces de travail
	{ key = "w", mods = "ALT", action = workspace_picker() },
	{
		key = "e",
		mods = "ALT",
		action = act.PromptInputLine({
			description = "Nouveau nom de l'espace :",
			action = wezterm.action_callback(function(window, _, line)
				if line and line ~= "" then
					local old = window:active_workspace()
					wezterm.mux.rename_workspace(old, line)
					-- Sauvé tout de suite sous le nouveau nom ; l'ancienne sauvegarde disparaît d'Alt+W.
					resurrect.state_manager.save_workspace_full()
					os.remove(workspace_dir .. old .. ".json")
				end
			end),
		}),
	},
	{ key = "Q", mods = "ALT|SHIFT", action = wezterm.action_callback(close_workspace) },
	{ key = "f", mods = "ALT", action = quick_open() },
	{ key = "d", mods = "ALT", action = delete_workspace_picker() },
	-- Fiche des favoris (Ctrl+Q pour fermer)
	{
		key = "a",
		mods = "ALT",
		action = act.SpawnCommandInNewTab({ args = { "nvim", "-R", wezterm.config_dir .. "/favoris.md" } }),
	},
	-- Ctrl+Tab reste à nvim et Claude
	{ key = "Tab", mods = "CTRL", action = act.DisableDefaultAssignment },
	{ key = "Tab", mods = "CTRL|SHIFT", action = act.DisableDefaultAssignment },
}
-- Alt+1..9 : n-ième espace de la barre. Touche physique, pour marcher aussi en AZERTY (où 1 demande Shift).
for i = 1, 9 do
	table.insert(config.keys, {
		key = "phys:" .. i,
		mods = "ALT",
		action = wezterm.action_callback(function(window, pane)
			local name = wezterm.mux.get_workspace_names()[i]
			if name then
				window:perform_action(act.SwitchToWorkspace({ name = name }), pane)
			end
		end),
	})
end

-- Sessions : sauvegarde et restauration (fork maintenu de resurrect) -----------
resurrect.state_manager.change_state_save_dir(wezterm.home_dir .. "/.local/share/wezterm/resurrect/")
-- yazi n'est pas dans la liste des programmes relancés : on le déclare.
resurrect.process_handlers.register({
	name = "yazi",
	detect = function(info)
		return basename(info.name or ""):gsub("%.exe$", ""):lower() == "yazi"
	end,
	-- Le yazi de gauche (bord gauche, un voisin à droite) garde sa config sans aperçu.
	get_restore_cmd = function(_, pane_tree)
		return (pane_tree and pane_tree.left == 0 and pane_tree.right) and left_yazi or "yazi"
	end,
})
-- Sans aucun Claude lancé, il n'y a pas de fichier de contrôle et resurrect refuse
-- toute reprise par prudence : ici, aucun fichier veut bien dire aucune session en cours.
local get_snapshot = resurrect.restore_guard.get_snapshot
resurrect.restore_guard.get_snapshot = function(force)
	local snap = get_snapshot(force)
	if snap.error and snap.error:find("^no control files were found") then
		snap.error, snap.error_label = nil, nil
	end
	return snap
end
resurrect.setup(config, {
	keybindings = false, -- nos touches suffisent, la sauvegarde est automatique
	status_bar = false, -- la barre affiche le nom de l'espace
	claude_hooks = false, -- le hook Claude est posé par le script d'installation
	auto_restore_prompt = false, -- les espaces sauvegardés se rouvrent par Alt+W
})

return config
