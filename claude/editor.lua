-- Éditeur de Claude (Ctrl+G), lancé par : nvim -l <ce fichier> [+ligne] <fichier>
-- Sous Windows, un nvim lancé par Claude ne reçoit aucune touche (Claude garde le
-- clavier). On ouvre donc nvim dans un panneau WezTerm sous Claude, et on attend
-- qu'il se ferme : Claude relit alors le fichier.

local function cli(args)
	local r = vim.system(vim.list_extend({ "wezterm", "cli" }, args), { text = true }):wait()
	return r.code == 0 and vim.trim(r.stdout) or nil
end

if not vim.env.WEZTERM_PANE then
	io.stderr:write("Ctrl+G de BangVim : il faut lancer Claude dans WezTerm.\n")
	os.exit(1)
end
local pane = cli({ "split-pane", "--bottom", "--percent", "60", "--", "nvim", unpack(arg) })
if not pane then
	os.exit(1)
end
while true do
	local alive = false
	for _, p in ipairs(vim.json.decode(cli({ "list", "--format", "json" }) or "[]")) do
		alive = alive or tostring(p.pane_id) == pane
	end
	if not alive then
		break
	end
	vim.uv.sleep(300)
end
