-- BangVim : nvim pour lire et retoucher le code que Claude écrit.
-- Touches : voir wezterm/favoris.md (Alt+A dans WezTerm).
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Options -------------------------------------------------------------------
local o = vim.opt
o.number = true
o.relativenumber = true
o.signcolumn = "yes"
o.cursorline = true
o.clipboard = "unnamedplus"
o.ignorecase = true
o.smartcase = true
o.undofile = true
o.splitright = true
o.splitbelow = true
o.scrolloff = 8
o.tabstop = 4
o.shiftwidth = 4
o.winborder = "rounded"
o.autoread = true
o.showmode = false
o.laststatus = 3
o.completeopt = { "menuone", "noselect", "popup", "fuzzy" }
o.updatetime = 250 -- CursorHold plus réactif (surlignage du mot sous le curseur)

-- Plugins (gestionnaire natif vim.pack) -----------------------------------------
local gh = function(repo)
	return "https://github.com/" .. repo
end
vim.pack.add({
	{ src = gh("catppuccin/nvim"), name = "catppuccin" },
	gh("nvim-tree/nvim-web-devicons"),
	gh("MunifTanjim/nui.nvim"),
	gh("nvim-lua/plenary.nvim"),
	gh("folke/snacks.nvim"),
	{ src = gh("akinsho/bufferline.nvim"), version = vim.version.range("*") },
	gh("nvim-lualine/lualine.nvim"),
	gh("folke/noice.nvim"),
	gh("nvim-zh/colorful-winsep.nvim"),
	gh("sphamba/smear-cursor.nvim"),
	gh("folke/flash.nvim"),
	{ src = gh("nvim-neo-tree/neo-tree.nvim"), version = "v3.x" },
	{ src = gh("nvim-treesitter/nvim-treesitter"), version = "main" },
	gh("mason-org/mason.nvim"),
	gh("neovim/nvim-lspconfig"),
	gh("seblyng/roslyn.nvim"),
}, { confirm = false })

-- Apparence -------------------------------------------------------------------
-- Fond transparent : le dégradé de WezTerm se voit derrière.
require("catppuccin").setup({ flavour = "mocha", transparent_background = true })
vim.cmd.colorscheme("catppuccin")

require("snacks").setup({
	picker = { enabled = true, ui_select = true },
	indent = { enabled = true },
	notifier = { enabled = true },
	input = { enabled = true },
	bigfile = { enabled = true },
})

-- Onglets inclinés des buffers.
require("bufferline").setup({
	options = {
		separator_style = "slant",
		always_show_bufferline = true,
		show_buffer_close_icons = false,
		show_close_icon = false,
		diagnostics = "nvim_lsp",
		close_command = function(n)
			Snacks.bufdelete(n)
		end,
		custom_filter = function(buf)
			return vim.bo[buf].buftype == ""
		end,
	},
})

require("lualine").setup({
	options = {
		theme = "auto",
		globalstatus = true,
		section_separators = { left = "", right = "" },
		component_separators = "",
		disabled_filetypes = { statusline = { "neo-tree" } },
	},
	sections = {
		lualine_a = { { "mode", separator = { left = "", right = "" } } },
		lualine_b = { "branch" },
		lualine_c = { { "filename", path = 1 }, "diagnostics" },
		lualine_x = { "filetype" },
		lualine_y = {},
		lualine_z = { { "location", separator = { left = "", right = "" } } },
	},
})

-- Ligne de commande et messages en flottant.
require("noice").setup({
	cmdline = { view = "cmdline_popup" },
	lsp = {
		hover = { enabled = false }, -- K natif, avec la bordure arrondie
		override = {
			["vim.lsp.util.convert_input_to_markdown_lines"] = true,
			["vim.lsp.util.stylize_markdown"] = true,
		},
	},
	presets = { command_palette = true, long_message_to_split = true, lsp_doc_border = true },
	routes = { { filter = { event = "msg_show", find = "%d+B written" }, opts = { skip = true } } },
})

-- Bordure colorée autour du split actif.
require("colorful-winsep").setup({ border = "single", excluded_ft = { "neo-tree", "snacks_picker_input" } })
local function winsep_color()
	vim.api.nvim_set_hl(0, "ColorfulWinSep", { fg = vim.api.nvim_get_hl(0, { name = "Function", link = false }).fg })
end
winsep_color()
vim.api.nvim_create_autocmd("ColorScheme", { callback = winsep_color })

-- Traînée animée du curseur.
require("smear_cursor").setup({ legacy_computing_symbols_support = false })

-- Saut rapide : s puis les lettres ; / et ? affichent aussi des étiquettes de saut.
require("flash").setup({ label = { uppercase = false }, modes = { search = { enabled = true } } })

-- Arbre flottant : h replie (ou remonte au parent), l ouvre.
require("neo-tree").setup({
	popup_border_style = "rounded",
	window = {
		position = "float",
		popup = { size = { width = 60, height = "75%" }, position = "50%" },
		mappings = {
			["l"] = "open",
			["h"] = function(state)
				local node = state.tree:get_node()
				local fs = require("neo-tree.sources.filesystem")
				if node.type == "directory" and node:is_expanded() then
					return fs.toggle_directory(state, node)
				end
				local parent_id = node:get_parent_id()
				if parent_id then
					require("neo-tree.ui.renderer").focus_node(state, parent_id)
					local parent = state.tree:get_node(parent_id)
					if parent and parent.type == "directory" and parent:is_expanded() then
						fs.toggle_directory(state, parent)
					end
				end
			end,
		},
	},
	filesystem = {
		hijack_netrw_behavior = "disabled",
		follow_current_file = { enabled = true },
		use_libuv_file_watcher = true,
		filtered_items = { visible = true, hide_dotfiles = false, hide_gitignored = false },
	},
	default_component_configs = { indent = { with_expanders = true } },
})

-- Outils : serveurs LSP, formateurs, Copilot, tree-sitter (installés par Mason) --
require("mason").setup({ ui = { border = "rounded" } })
local tools = {
	"clangd", "lua-language-server", "pyright", "rust-analyzer", "roslyn-language-server",
	"typescript-language-server", "html-lsp", "css-lsp", "jdtls", "copilot-language-server",
	"clang-format", "csharpier", "ruff", "stylua", "prettier", "tree-sitter-cli",
}
local registry = require("mason-registry")
registry.refresh(function()
	for _, name in ipairs(tools) do
		local ok, pkg = pcall(registry.get_package, name)
		if ok and not pkg:is_installed() then
			pkg:install()
		end
	end
end)

-- Treesitter : coloration. Les parseurs se compilent avec tree-sitter-cli (Mason) ;
-- au tout premier lancement il n'est pas encore là : ils s'installent au suivant.
local ts = require("nvim-treesitter")
ts.setup({})
if vim.fn.executable("tree-sitter") == 1 then
	ts.install({
		"c", "cpp", "c_sharp", "python", "rust", "lua", "java", "javascript", "typescript",
		"tsx", "html", "css", "json", "bash", "markdown", "markdown_inline", "vim", "vimdoc",
	})
end
vim.api.nvim_create_autocmd("FileType", {
	callback = function()
		pcall(vim.treesitter.start)
	end,
})

-- LSP ---------------------------------------------------------------------------
vim.lsp.config("clangd", {
	cmd = { "clangd", "--background-index", "--header-insertion=never", "--completion-style=detailed" },
})
vim.lsp.config("lua_ls", {
	settings = { Lua = { workspace = { checkThirdParty = false }, diagnostics = { globals = { "vim", "Snacks" } } } },
})
vim.lsp.enable({ "clangd", "lua_ls", "pyright", "rust_analyzer", "ts_ls", "html", "cssls", "jdtls", "copilot" })
require("roslyn").setup({ filewatching = "auto" }) -- C#

vim.diagnostic.config({ virtual_text = true, severity_sort = true })
-- Complétion native, qui s'ouvre toute seule ; Copilot en texte grisé (connexion : :LspCopilotSignIn).
vim.lsp.inline_completion.enable()
vim.api.nvim_create_autocmd("LspAttach", {
	callback = function(args)
		local client = vim.lsp.get_client_by_id(args.data.client_id)
		if client and client:supports_method("textDocument/completion") then
			vim.lsp.completion.enable(true, client.id, args.buf, { autotrigger = true })
		end
	end,
})

-- Comportements automatiques -----------------------------------------------------
require("bangvim.perforce")
local changes = require("bangvim.changes")
local shared = require("bangvim.shared")

-- Recharger les fichiers modifiés par Claude.
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "TermLeave" }, {
	callback = function()
		if vim.fn.getcmdwintype() == "" then
			vim.cmd("checktime")
		end
	end,
})
-- Surligner les changements de Claude.
vim.api.nvim_create_autocmd({ "BufWinEnter", "FileChangedShellPost", "TextChanged", "InsertLeave" }, {
	callback = function(args)
		changes.refresh(args.buf)
	end,
})
-- Formater à l'enregistrement (même règle que le hook Claude).
vim.api.nvim_create_autocmd("BufWritePost", {
	callback = function(args)
		if shared.format(args.file) then
			vim.cmd("checktime")
		end
		changes.refresh(args.buf)
	end,
})
-- Copie : la zone copiée clignote en orange.
-- Changements de Claude : fond vert (ajout) ou bleu (modif), nets sur le fond sombre ; DiffChange du thème s'y confond.
local function extra_hl()
	vim.api.nvim_set_hl(0, "YankFlash", { bg = "#fab387", fg = "#1e1e2e" })
	vim.api.nvim_set_hl(0, "SameWord", { underline = true, bg = "#45475a" })
	vim.api.nvim_set_hl(0, "ClaudeAdd", { bg = "#404f4b" })
	vim.api.nvim_set_hl(0, "ClaudeChange", { bg = "#394361" })
	vim.api.nvim_set_hl(0, "ClaudeAddSign", { fg = "#a6e3a1" })
	vim.api.nvim_set_hl(0, "ClaudeChangeSign", { fg = "#89b4fa" })
	vim.api.nvim_set_hl(0, "ClaudeDeleteSign", { fg = "#f38ba8" })
end
extra_hl()
vim.api.nvim_create_autocmd("ColorScheme", { callback = extra_hl })
vim.api.nvim_create_autocmd("TextYankPost", {
	callback = function()
		vim.hl.on_yank({ higroup = "YankFlash", timeout = 150 })
	end,
})
-- Les autres occurrences du mot sous le curseur, dans tout fichier (sans LSP).
vim.api.nvim_create_autocmd({ "CursorHold", "CursorMoved", "BufLeave" }, {
	callback = function(args)
		local word = args.event == "CursorHold" and vim.bo.buftype == "" and vim.fn.expand("<cword>") or ""
		if vim.w.same_word == word then
			return
		end
		if vim.w.same_word_id then
			pcall(vim.fn.matchdelete, vim.w.same_word_id)
			vim.w.same_word_id = nil
		end
		vim.w.same_word = word
		if word:match("^[%w_]+$") then
			vim.w.same_word_id = vim.fn.matchadd("SameWord", [[\V\<]] .. word .. [[\>]], -1)
		end
	end,
})
vim.filetype.add({ pattern = { [".*[/\\]%.work[/\\]todo%.txt"] = "worktodo" } })

-- Touches ---------------------------------------------------------------------
local map = vim.keymap.set
local claude = require("bangvim.claude")

-- Ctrl+Q ferme le buffer ; sur le dernier, il quitte nvim (retour à yazi).
local function close_buffer()
	local listed = vim.tbl_filter(function(b)
		return vim.bo[b].buflisted and vim.bo[b].buftype == ""
	end, vim.api.nvim_list_bufs())
	if #listed <= 1 then
		vim.cmd("confirm qall")
	else
		Snacks.bufdelete()
	end
end

map("n", "<S-h>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Buffer précédent" })
map("n", "<S-l>", "<cmd>BufferLineCycleNext<cr>", { desc = "Buffer suivant" })
map("n", "<C-q>", close_buffer, { desc = "Fermer le buffer" })
map({ "n", "i", "x" }, "<C-S-q>", "<cmd>confirm qall<cr>", { desc = "Quitter nvim" })
map({ "n", "i", "x" }, "<C-s>", "<cmd>write<cr>", { desc = "Enregistrer" })
map({ "n", "x", "o" }, "s", function()
	require("flash").jump()
end, { desc = "Saut rapide" })
map("n", "<leader>f", function()
	Snacks.picker.files()
end, { desc = "Chercher un fichier" })
map("n", "<leader>g", function()
	Snacks.picker.grep()
end, { desc = "Grep" })
map("n", "<leader>e", function()
	require("neo-tree.command").execute({
		source = "filesystem",
		position = "float",
		reveal = vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= "",
		toggle = true,
	})
end, { desc = "Arbre" })
map({ "n", "x" }, "<leader>c", claude.send, { desc = "Référence à Claude" })
map({ "n", "x" }, "<leader>a", claude.ask, { desc = "Chat temporaire" })
map("n", "<S-s>", changes.next, { desc = "Changement de Claude suivant" })
map("n", "<S-q>", changes.prev, { desc = "Changement de Claude précédent" })
map("n", "<leader>v", changes.seen, { desc = "Fichier vu" })
-- Tab accepte la suggestion Copilot ; sans suggestion, Tab reste Tab.
map("i", "<Tab>", function()
	if not vim.lsp.inline_completion.get() then
		vim.api.nvim_feedkeys(vim.keycode("<Tab>"), "n", false)
	end
end, { desc = "Accepter la suggestion IA" })
