-- Hook Claude Code, lancé par : nvim -l <ce fichier> avant|apres
--   avant (PreToolUse)  : copie le fichier pour surligner ensuite les changements dans nvim
--   apres (PostToolUse) : formate le fichier si le projet a une config de formateur
local input = vim.json.decode(io.read("a"))
local file = input.tool_input and input.tool_input.file_path
if not file then
	return
end
local here = vim.fs.dirname(vim.fs.normalize(debug.getinfo(1, "S").source:sub(2)))
local shared = dofile(vim.fs.joinpath(here, "..", "nvim", "lua", "bangvim", "shared.lua"))
if arg[1] == "avant" then
	shared.snapshot(file)
else
	shared.format(file)
end
