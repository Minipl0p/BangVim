-- WezTerm : un espace de travail par projet, yazi | yazi | Claude (voir espaces.lua).
-- Toutes les touches sont sur Alt (2 touches max), sauf Alt+Shift+Q.
local wezterm = require("wezterm")
local act = wezterm.action
local espaces = require("espaces")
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
-- Config yazi de BangVim (ouvrir dans nvim, ; pour un shell) ; le yazi de gauche a la sienne (espaces.lua).
local env = { YAZI_CONFIG_HOME = wezterm.config_dir .. "/yazi" }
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

-- Espaces de travail : barre du haut, sélecteur au démarrage, recalage des largeurs.
wezterm.on("update-status", espaces.update_status)
wezterm.on("window-resized", espaces.maybe_layout)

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
	local proc = espaces.process_name(middle)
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
			espaces.close_panes({ pane })
		end),
	},
	{ key = "z", mods = "ALT", action = act.TogglePaneZoomState },
	{ key = "H", mods = "ALT|SHIFT", action = act.AdjustPaneSize({ "Left", 3 }) },
	{ key = "J", mods = "ALT|SHIFT", action = act.AdjustPaneSize({ "Down", 2 }) },
	{ key = "K", mods = "ALT|SHIFT", action = act.AdjustPaneSize({ "Up", 2 }) },
	{ key = "L", mods = "ALT|SHIFT", action = act.AdjustPaneSize({ "Right", 3 }) },
	{ key = "=", mods = "ALT", action = espaces.relayout }, -- largeurs yazi | yazi | Claude rétablies
	-- Défilement : yazi, nvim et Claude prennent tout l'écran (pas d'historique WezTerm),
	-- on leur envoie Page préc./suiv.
	{ key = "u", mods = "ALT", action = scroll("PageUp", -0.5) },
	{ key = "n", mods = "ALT", action = scroll("PageDown", 0.5) },
	{ key = "x", mods = "ALT", action = act.ActivateCopyMode },
	-- Onglets
	{ key = "o", mods = "ALT", action = act.SpawnTab("CurrentPaneDomain") },
	-- Espaces de travail : aller, créer, renommer, supprimer
	{ key = "w", mods = "ALT", action = espaces.picker },
	{ key = "Q", mods = "ALT|SHIFT", action = espaces.close_current },
	{ key = "f", mods = "ALT", action = quick_open() },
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
	table.insert(config.keys, { key = "phys:" .. i, mods = "ALT", action = espaces.go_to(i) })
end

return config
