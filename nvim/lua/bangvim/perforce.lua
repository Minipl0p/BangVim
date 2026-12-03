-- Extraction Perforce automatique (comme Rider) : dès qu'on commence à modifier un
-- fichier en lecture seule d'un projet Perforce, `p4 edit` l'ouvre dans la changelist par défaut.
-- Les projets git ne sont pas concernés.
local roots = { "c:/perforce/", "b:/perforce/" } -- racines Perforce connues (en minuscules)

local function in_perforce(file)
	local f = vim.fs.normalize(file):lower()
	for _, r in ipairs(roots) do
		if f:sub(1, #r) == r then
			return true
		end
	end
	return vim.fs.root(file, { vim.env.P4CONFIG or ".p4config" }) ~= nil
end

vim.api.nvim_create_autocmd("FileChangedRO", {
	callback = function(args)
		local file = vim.fn.fnamemodify(args.file, ":p")
		if not in_perforce(file) then
			return
		end
		local out = vim.fn.system({ "p4", "edit", file })
		if vim.v.shell_error == 0 then
			vim.bo[args.buf].readonly = false
			vim.notify("Perforce : " .. vim.fn.fnamemodify(file, ":t") .. " extrait")
		else
			vim.notify("Perforce : échec de p4 edit\n" .. out, vim.log.levels.ERROR)
		end
	end,
})
