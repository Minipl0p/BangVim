-- Surligne ce que Claude a changé depuis la dernière fois que le fichier a été marqué « vu ».
-- Référence : la copie faite par le hook juste avant la première modification de Claude.
local shared = require("bangvim.shared")
local M = {}
local ns = vim.api.nvim_create_namespace("bangvim_changes")
local hunks = {} -- buffer -> lignes de début des changements

local function read(path)
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local s = f:read("a")
	f:close()
	return (s:gsub("\r\n", "\n"))
end

function M.refresh(buf)
	buf = buf or vim.api.nvim_get_current_buf()
	if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
		return
	end
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	hunks[buf] = {}
	local name = vim.api.nvim_buf_get_name(buf)
	local ref = name ~= "" and read(shared.snapshot_path(name))
	if not ref then
		return
	end
	local cur = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
	local last = vim.api.nvim_buf_line_count(buf)
	for _, h in ipairs(vim.text.diff(ref, cur, { result_type = "indices" })) do
		local old_count, start, count = h[2], h[3], h[4]
		if count > 0 then
			local hl = old_count == 0 and "ClaudeAdd" or "ClaudeChange"
			for l = start, start + count - 1 do
				vim.api.nvim_buf_set_extmark(buf, ns, l - 1, 0, { line_hl_group = hl, sign_text = "▎", sign_hl_group = hl .. "Sign" })
			end
			table.insert(hunks[buf], start)
		else -- lignes supprimées : une marque dans la marge
			local l = math.min(math.max(start, 1), last)
			vim.api.nvim_buf_set_extmark(buf, ns, l - 1, 0, { sign_text = "▁", sign_hl_group = "ClaudeDeleteSign" })
			table.insert(hunks[buf], l)
		end
	end
end

local function jump(forward)
	local list = hunks[vim.api.nvim_get_current_buf()] or {}
	if #list == 0 then
		return vim.notify("Aucun changement de Claude ici")
	end
	local cur = vim.fn.line(".")
	local target = forward and list[1] or list[#list] -- on boucle
	for i = 1, #list do
		local l = forward and list[i] or list[#list + 1 - i]
		if (forward and l > cur) or (not forward and l < cur) then
			target = l
			break
		end
	end
	vim.api.nvim_win_set_cursor(0, { target, 0 })
end

function M.next()
	jump(true)
end

function M.prev()
	jump(false)
end

-- Tout le fichier est vu : on oublie la copie.
function M.seen()
	os.remove(shared.snapshot_path(vim.api.nvim_buf_get_name(0)))
	M.refresh()
end

return M
