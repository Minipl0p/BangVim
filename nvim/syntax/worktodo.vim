" .work/todo.txt (SimplyClaudeWorkflow) : sections, marqueurs - ~ x, liens > nom, compteur 3/7.
if exists("b:current_syntax") | finish | endif

syn match worktodoSection /^\S.*$/
syn match worktodoOpen    /^\t\+\zs-\ze\s/
syn match worktodoDoing   /^\t\+\~\s.*$/ contains=worktodoLink,worktodoCount
syn match worktodoDone    /^\t\+x\s.*$/
syn match worktodoLink    />\s*[[:alnum:]_.-]\+/ contained containedin=ALLBUT,worktodoDone
syn match worktodoCount   /\<\d\+\/\d\+\>/ contained containedin=ALLBUT,worktodoDone

hi def link worktodoSection Title
hi def link worktodoOpen    Identifier
hi def link worktodoDoing   String
hi def link worktodoDone    Comment
hi def link worktodoLink    Underlined
hi def link worktodoCount   Number

let b:current_syntax = "worktodo"
