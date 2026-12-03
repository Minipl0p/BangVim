-- Partagé entre nvim et le hook Claude (claude/hook.lua, lancé par `nvim -l`).
--   snapshot : copie d'un fichier juste avant que Claude le modifie
--   format   : formate un fichier si son projet a une config de formateur
local M = {}

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "bangvim", "avant")

-- Chemin de la copie « avant » d'un fichier.
function M.snapshot_path(file)
	local p = vim.fs.normalize(vim.fn.fnamemodify(file, ":p"))
	if vim.fn.has("win32") == 1 then
		p = p:lower()
	end
	return vim.fs.joinpath(dir, vim.fn.sha256(p))
end

-- Garde la version d'avant Claude, sauf si une copie existe déjà (pas encore « vue »).
-- Un fichier qui n'existe pas encore donne une copie vide : tout sera surligné.
function M.snapshot(file)
	local snap = M.snapshot_path(file)
	if vim.uv.fs_stat(snap) then
		return
	end
	vim.fn.mkdir(dir, "p")
	if vim.uv.fs_stat(file) then
		vim.uv.fs_copyfile(file, snap)
	else
		local f = io.open(snap, "w")
		if f then
			f:close()
		end
	end
end

-- Pas de fichier de config dans le projet = pas de formatage.
local prettier = {
	".prettierrc", ".prettierrc.json", ".prettierrc.yaml", ".prettierrc.yml", ".prettierrc.js",
	".prettierrc.cjs", ".prettierrc.mjs", "prettier.config.js", "prettier.config.cjs", "prettier.config.mjs",
}
local formatters = {
	{ ext = { "c", "h", "cpp", "hpp", "cc", "inl" }, markers = { ".clang-format", "_clang-format" }, cmd = { "clang-format", "-i" } },
	{ ext = { "cs" }, markers = { ".csharpierrc", ".csharpierrc.json", ".csharpierrc.yaml" }, cmd = { "csharpier", "format" } },
	{ ext = { "py" }, markers = { "ruff.toml", ".ruff.toml" }, cmd = { "ruff", "format" } },
	{ ext = { "rs" }, markers = { "rustfmt.toml", ".rustfmt.toml" }, cmd = { "rustfmt" } },
	{ ext = { "lua" }, markers = { "stylua.toml", ".stylua.toml" }, cmd = { "stylua" } },
	{ ext = { "js", "jsx", "ts", "tsx", "css", "scss", "html", "json" }, markers = prettier, cmd = { "prettier", "--write" } },
	-- Java : pas de fichier de config standard pour google-java-format, donc rien.
}

-- Renvoie true si le fichier a été formaté.
function M.format(file)
	local ext = vim.fn.fnamemodify(file, ":e"):lower()
	for _, f in ipairs(formatters) do
		if vim.tbl_contains(f.ext, ext) then
			if not vim.fs.find(f.markers, { upward = true, path = vim.fs.dirname(file), limit = 1 })[1] then
				return false
			end
			-- Les formateurs viennent de Mason.
			local mason_bin = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin")
			if not vim.env.PATH:find(mason_bin, 1, true) then
				vim.env.PATH = mason_bin .. (vim.fn.has("win32") == 1 and ";" or ":") .. vim.env.PATH
			end
			local exe = vim.fn.exepath(f.cmd[1])
			if exe == "" then
				return false
			end
			local args = { exe, unpack(f.cmd, 2) }
			table.insert(args, file)
			vim.fn.system(args)
			return vim.v.shell_error == 0
		end
	end
	return false
end

return M
