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

-- Shell et clavier ----------------------------------------------------------
if is_windows then
	config.default_prog = { "pwsh.exe", "-NoLogo" }
	-- yazi a besoin de `file` pour reconnaître les fichiers (aperçu) : celui de Git.
	config.set_environment_variables = { YAZI_FILE_ONE = "C:\\Program Files\\Git\\usr\\bin\\file.exe" }
end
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

-- Espaces de travail --------------------------------------------------------
local function basename(path)
	return (path:gsub("[/\\]+$", ""):match("([^/\\]+)$")) or path
end

-- Nouvel espace : yazi étroit | yazi | Claude.
local function create_workspace(name, path)
	local _, left = wezterm.mux.spawn_window({ workspace = name, cwd = path, args = shell_then("yazi") })
	local middle = left:split({ direction = "Right", size = 0.8, cwd = path, args = shell_then("yazi") })
	middle:split({ direction = "Right", size = 0.45, cwd = path, args = shell_then("claude") })
end

-- Alt+W : espaces ouverts + dossiers zoxide.
local function workspace_picker()
	return wezterm.action_callback(function(window, pane)
		local choices, open = {}, {}
		for _, name in ipairs(wezterm.mux.get_workspace_names()) do
			open[name] = true
			table.insert(choices, { id = "ws:" .. name, label = "● " .. name })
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
					local name = kind == "ws" and value or basename(value)
					if kind == "dir" and not open[name] then
						create_workspace(name, value)
					end
					win:perform_action(act.SwitchToWorkspace({ name = name }), p)
				end),
			}),
			pane
		)
	end)
end

-- Alt+Shift+Q : fermer l'espace courant (tous ses panneaux), après confirmation.
local function close_workspace()
	return act.InputSelector({
		title = "Fermer cet espace de travail ?",
		choices = { { id = "non", label = "Non" }, { id = "oui", label = "Oui, tout fermer" } },
		action = wezterm.action_callback(function(window, pane, id)
			if id ~= "oui" then
				return
			end
			local name = window:active_workspace()
			for _, other in ipairs(wezterm.mux.get_workspace_names()) do
				if other ~= name then
					window:perform_action(act.SwitchToWorkspace({ name = other }), pane)
					break
				end
			end
			local cli = wezterm.executable_dir .. (is_windows and "\\wezterm.exe" or "/wezterm")
			for _, mux_win in ipairs(wezterm.mux.all_windows()) do
				if mux_win:get_workspace() == name then
					for _, tab in ipairs(mux_win:tabs()) do
						for _, p in ipairs(tab:panes()) do
							wezterm.run_child_process({ cli, "cli", "kill-pane", "--pane-id", tostring(p:pane_id()) })
						end
					end
				end
			end
		end),
	})
end

-- Nom de l'espace en couleur à gauche de la barre d'onglets.
wezterm.on("update-status", function(window)
	window:set_left_status(wezterm.format({
		{ Background = { Color = "#cba6f7" } },
		{ Foreground = { Color = "#1e1e2e" } },
		{ Attribute = { Intensity = "Bold" } },
		{ Text = "  " .. window:active_workspace() .. "  " },
	}))
end)

-- Ctrl+clic sur fichier:ligne : ouvrir dans le panneau du milieu --------------
config.hyperlink_rules = wezterm.default_hyperlink_rules()
table.insert(config.hyperlink_rules, {
	regex = [[(?:[A-Za-z]:)?[\w./\\-]+\.\w+:\d+]],
	format = "bangvim:$0",
})

local function is_absolute(path)
	return path:match("^%a:[/\\]") or path:match("^/")
end

wezterm.on("open-uri", function(window, pane, uri)
	local target = uri:match("^bangvim:(.*)$")
	if not target then
		return -- les autres liens (http…) gardent le comportement par défaut
	end
	local file, line = target:match("^(.*):(%d+)$")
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
	local proc = basename(middle:get_foreground_process_name() or ""):gsub("%.exe$", ""):lower()
	local quoted = '"' .. file .. '"'
	if proc == "nvim" then
		middle:send_text("\27:e +" .. line .. " " .. file:gsub(" ", "\\ ") .. "\r")
	elseif proc == "yazi" then
		middle:send_text(":nvim +" .. line .. " " .. quoted .. "\r")
	else
		middle:send_text("nvim +" .. line .. " " .. quoted .. "\r")
	end
	middle:activate()
	return false
end)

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
config.keys = {
	-- Panneaux
	{ key = "h", mods = "ALT", action = act.ActivatePaneDirection("Left") },
	{ key = "j", mods = "ALT", action = act.ActivatePaneDirection("Down") },
	{ key = "k", mods = "ALT", action = act.ActivatePaneDirection("Up") },
	{ key = "l", mods = "ALT", action = act.ActivatePaneDirection("Right") },
	{ key = "s", mods = "ALT", action = act.SplitHorizontal({ domain = "CurrentPaneDomain" }) },
	{ key = "-", mods = "ALT", action = act.SplitVertical({ domain = "CurrentPaneDomain" }) },
	{ key = "q", mods = "ALT", action = act.CloseCurrentPane({ confirm = true }) },
	{ key = "z", mods = "ALT", action = act.TogglePaneZoomState },
	{ key = "r", mods = "ALT", action = act.ActivateKeyTable({ name = "resize", one_shot = false }) },
	-- Défilement
	{ key = "u", mods = "ALT", action = act.ScrollByPage(-0.5) },
	{ key = "n", mods = "ALT", action = act.ScrollByPage(0.5) },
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
					wezterm.mux.rename_workspace(window:active_workspace(), line)
				end
			end),
		}),
	},
	{ key = "Q", mods = "ALT|SHIFT", action = close_workspace() },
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
-- Alt+1..9 : touche physique, pour marcher aussi en AZERTY (où 1 demande Shift).
for i = 1, 9 do
	table.insert(config.keys, { key = "phys:" .. i, mods = "ALT", action = act.ActivateTab(i - 1) })
end

config.key_tables = {
	resize = {
		{ key = "h", action = act.AdjustPaneSize({ "Left", 3 }) },
		{ key = "j", action = act.AdjustPaneSize({ "Down", 2 }) },
		{ key = "k", action = act.AdjustPaneSize({ "Up", 2 }) },
		{ key = "l", action = act.AdjustPaneSize({ "Right", 3 }) },
		{ key = "Escape", action = act.PopKeyTable },
	},
}

-- Sessions : sauvegarde et restauration (fork maintenu de resurrect) -----------
local resurrect = wezterm.plugin.require("https://github.com/YedPool/resurrect.wezterm")
resurrect.state_manager.change_state_save_dir(wezterm.home_dir .. "/.local/share/wezterm/resurrect/")
-- yazi n'est pas dans la liste des programmes relancés : on le déclare.
resurrect.process_handlers.register({
	name = "yazi",
	detect = function(info)
		return basename(info.name or ""):gsub("%.exe$", ""):lower() == "yazi"
	end,
	get_restore_cmd = function()
		return "yazi"
	end,
})
resurrect.setup(config, {
	keybindings = false, -- nos touches suffisent, la sauvegarde est automatique
	status_bar = false, -- la barre affiche le nom de l'espace
	claude_hooks = false, -- le hook Claude est posé par le script d'installation
})

return config
