" Tests with Vim's built-in assert functions (see :help testing)
" usage: vim -es -Nu NONE -S test/run.vim

let s:root = expand('<sfile>:p:h:h')
let s:dir = tempname()


" commit a file with the lines a to e, and open it from outside of the repository
function! s:open_committed_file()
    call mkdir(s:dir . '/sub dir', 'p')
    call writefile(split('abcde', '\zs'), s:dir . '/sub dir/file.txt')
    let output = system('cd ' . shellescape(s:dir) . ' && git init -q && git add . && '
        \ . 'git -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -qm test')
    call assert_equal(0, v:shell_error, output)

    exec 'cd ' . fnameescape(fnamemodify(s:dir, ':h'))
    exec 'edit ' . fnameescape(s:dir . '/sub dir/file.txt')
endfunction


" signs in the current buffer, like {'1': 'add'}
function! s:signs()
    let signs = {}
    for sign in sign_getplaced('%')[0].signs
        let signs[sign.lnum] = sign.name
    endfor
    return signs
endfunction


function! s:reload_file(lines)
    call writefile(a:lines, expand('%:p'))
    edit!
endfunction


" the plugin loads whichever background colors SignColumn has
function! Test_load_with_any_sign_column()
    let cases = [
        \ ['ctermbg=8 guibg=#112233', '8', '#112233'],
        \ ['ctermbg=8',               '8', ''],
        \ ['guibg=#112233',           '',  '#112233'],
        \ ['ctermfg=8',               '',  ''],
        \ ]
    for [colors, ctermbg, guibg] in cases
        highlight clear
        highlight clear SignColumn
        exec 'highlight SignColumn' colors
        call s:assert_load(colors, ctermbg, guibg)
    endfor

    highlight clear
    highlight Base ctermbg=8 guibg=#112233
    highlight! link SignColumn Base
    call s:assert_load('link', '8', '#112233')
    highlight! link SignColumn NONE
endfunction

function! s:assert_load(name, ctermbg, guibg)
    exec 'source' fnameescape(s:root . '/autoload/gitgutter.vim')
    for group in ['gitGutterAdd', 'gitGutterChange', 'gitGutterDelete']
        let id = hlID(group)
        call assert_equal(a:ctermbg, synIDattr(id, 'bg', 'cterm'), a:name . ' ' . group)
        call assert_equal(a:guibg, synIDattr(id, 'bg', 'gui'), a:name . ' ' . group)
    endfor
endfunction


" added, changed and deleted lines are marked when the file is read
function! Test_marks_on_read()
    call s:reload_file(split('abcde', '\zs'))
    call assert_equal({}, s:signs(), 'no change')

    call s:reload_file(split('abXcde', '\zs'))
    call assert_equal({'3': 'add'}, s:signs(), 'add')

    call s:reload_file(split('abXde', '\zs'))
    call assert_equal({'3': 'change'}, s:signs(), 'change')

    call s:reload_file(split('abde', '\zs'))
    call assert_equal({'2': 'delete_bottom', '3': 'delete_top'}, s:signs(), 'delete')
endfunction


" the marks are updated when the file is written
function! Test_marks_on_write()
    call s:reload_file(split('abcde', '\zs'))
    call setline(1, 'X')
    silent write
    call assert_equal({'1': 'change'}, s:signs())

    call setline(1, 'a')
    silent write
    call assert_equal({}, s:signs())
endfunction


" `cd -` prints the directory in some shells, which marked every line as added
function! Test_shells()
    let shell = &shell
    cd %:p:h
    for name in ['sh', 'bash', 'dash', 'zsh']
        if executable(name)
            let &shell = name
            call s:reload_file(split('abXde', '\zs'))
            call assert_equal({'3': 'change'}, s:signs(), name)
        endif
    endfor
    let &shell = shell
    cd -
endfunction


" run the tests, and exit with 1 when any of them fails
function! s:run()
    exec 'set runtimepath^=' . fnameescape(s:root)
    runtime plugin/gitgutter.vim
    call s:open_committed_file()

    let failed = 0
    for name in getcompletion('Test_', 'function')
        let v:errors = []
        try
            exec 'call ' . name
        catch
            call add(v:errors, v:throwpoint . ': ' . v:exception)
        endtry
        call writefile([(empty(v:errors) ? 'ok   ' : 'FAIL ') . name] + v:errors, '/dev/stdout', 'a')
        let failed += !empty(v:errors)
    endfor
    call delete(s:dir, 'rf')
    exec failed ? 'cquit' : 'qall!'
endfunction

call s:run()
