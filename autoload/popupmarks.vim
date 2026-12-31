let s:save_cpo = &cpoptions
set cpoptions&vim

" ウィンドウの横幅
let s:popupmarks_win_width = float2nr(&columns * 2 / 3)

"---------------------------------------------------------------
" get_popupmarks_winnr
"---------------------------------------------------------------
function! s:get_popupmarks_winnr() abort
	return bufwinnr("-popupmarks-")
endfunction

"---------------------------------------------------------------
" ファイル名と行番号から一番近いマークの番号を返す（ない場合は0を返却）
"---------------------------------------------------------------
function! s:set_cursor(file, lnum) abort
	let closest_index = -1
	let closest_diff = -1

	for i in range(len(s:Marks))
		if a:file !=# s:Marks[i].file
			continue
		endif

		let diff = abs(a:lnum - s:Marks[i].lnum)
		if diff < closest_diff || closest_diff == -1
			let closest_diff= diff
			let closest_index = i
		endif
	endfor

	if closest_index != -1
		call s:update_cursor(closest_index)
	endif
endfunction

"---------------------------------------------------------------
" 選択行のマークを返す
"---------------------------------------------------------------
function! s:get_select_mark() abort
	let i = (line('.') - 1 - 3) / 4
	return [i, s:Marks[i]]
endfunction

"---------------------------------------------------------------
" get_markfile_dir
"---------------------------------------------------------------
function! s:get_markfile_dir() abort
	return $HOME . "/vimplugins/_data/popupmarks/"
endfunction

"---------------------------------------------------------------
" get_markfile_path
"---------------------------------------------------------------
function! s:get_markfile_path() abort
	if !exists("s:markfile")
		let s:markfile = s:get_markfile_dir() . "popupmarks.txt"
	endif
	return s:markfile
endfunction

"---------------------------------------------------------------
" マークファイルを用意
"---------------------------------------------------------------
function! s:ensure_markfile(markfile) abort
	let dir = fnamemodify(a:markfile, ":p:h")

	if filereadable(a:markfile)
		return
	endif

	if !isdirectory(dir) && mkdir(dir, "p") != 1 && !isdirectory(dir)
		throw "popupmarks: Failed to create directory: " . dir
	endif

	if writefile([], a:markfile) != 0
		throw "popupmarks: Failed to create markfile: " . a:markfile
	endif
endfunction

"---------------------------------------------------------------
" マークの読み込み
"---------------------------------------------------------------
function! s:load_marks(markfile) abort
	if !filereadable(a:markfile)
		call s:ensure_markfile(a:markfile)
	endif

	let lines = readfile(a:markfile)
	let marks = []
	for line in lines
		" タブで分割して辞書型で登録
	 	let parts = split(line, '\t')
		if len(parts) >= 5
			call add(marks, { 'file':parts[0], 'lnum':parts[1], 'func':parts[2], 'text':parts[3], 'depth':str2nr(parts[4]) })
		endif
	endfor

	return marks
endfunction

"---------------------------------------------------------------
" マークの保存
"---------------------------------------------------------------
function! s:save_markfile() abort
	let lines = []

	" 連想配列の各要素をタブ区切りのレコード形式に変換する
	for m in s:Marks
		call add(lines, m.file . "\t" . m.lnum . "\t" . m.func . "\t" . m.text . "\t" . m.depth)
	endfor

	" ファイル書き込み
	call writefile(lines, s:markfile)
endfunction

"---------------------------------------------------------------
" 名前を付けて保存
"---------------------------------------------------------------
function! s:save_as_markfile() abort
	execute "lcd " . s:get_markfile_dir()
	let name = input("Input markfile name: ", "", "file")
	execute "lcd -"
	if empty(name)
		redraw | echo "Cancelled."
		return
	endif

	let s:markfile = s:get_markfile_dir() . name
	call s:save_markfile()

	setlocal modifiable
	call setline(1, name)
	setlocal nomodifiable
endfunction

"---------------------------------------------------------------
" バッファ表示形式に変換
"---------------------------------------------------------------
function! s:build_lines_for_buffer() abort
	let lines = []
	let prefix = "   "

	for i in range(len(s:Marks) - 1, 0, -1)
		let m = s:Marks[i]

		" 1つ前のプレフィックスとその長さ
		let old_prefix  = prefix
		let old_prefix_len = len(old_prefix)

		" 現在のプレフィックスの長さ
		let prefix_len  = 3 * (m.depth + 1)

		if old_prefix_len < prefix_len
			" 階層が深くなった（プレフィックスを長くする）
			let prefix .= repeat(" ", prefix_len - old_prefix_len)
		elseif old_prefix_len > prefix_len 
			" 階層が浅くなった（プレフィックスを短くする）
			let prefix = prefix[:prefix_len-1]
		endif

		call insert(lines, prefix[:-4] . "+- " . fnamemodify(m.file, ":t") . ' (' . m.file . ')', 0)
		call insert(lines, prefix . m.func, 1)
		call insert(lines, prefix . printf("[%d] %s", m.lnum, m.text), 2)
		call insert(lines, old_prefix . "", 3)

		" 階層ツリー
		let n = 3 * m.depth
		if n == 0
			let head = ""
			let tail = prefix[1:]
		else
			let head = prefix[:n-1]
			let tail = prefix[n+1:]
		endif
		let prefix = head . '|' . tail
	endfor

	call insert(lines, "", 0)
	call insert(lines, "<CR>: jump  <c-h/l>: depth  <c-j/k>: up/down  rm:remove  sa: save as  <leader-l>: change markfile  q:exit", 0)
	call insert(lines, fnamemodify(s:markfile, ":t"), 0)

	return lines
endfunction

"---------------------------------------------------------------
" update_text
"---------------------------------------------------------------
function! s:update_text() abort
	setlocal modifiable
	silent! call deletebufline('%', 1, '$')
	silent! call setbufline('%', 1,  s:build_lines_for_buffer())
	setlocal nomodifiable
endfunction

"---------------------------------------------------------------
" update_cursor
"---------------------------------------------------------------
function! s:update_cursor(index) abort
	let lnum = a:index * 4 + 1 + 3
	call execute('call cursor(' . lnum . ', 1)')
	if &lines - 1 - 3 < lnum
	 	call execute('normal! jjkk')
	endif
endfunction

"---------------------------------------------------------------
" update_cursor_by_lnum
" 行番号から次のカーソル位置を設定する
"---------------------------------------------------------------
function! s:update_cursor_by_lnum(direction) abort
	let lnum = line('.')

	if lnum <= 4 && a:direction == -1
	 	call execute('normal! k')

	elseif lnum <= 3 && a:direction == 1
	 	call execute('normal! j')

	else 
		let index = ((line('.') - 3) / 4) + a:direction
		let index = empty(s:Marks) ? 0 : min([max([0, index]), len(s:Marks) - 1])
		call s:update_cursor(index)
	endif
endfunction

"---------------------------------------------------------------
" マークの追加
"---------------------------------------------------------------
function! s:add_mark() abort
	execute 'wincmd p'

	let text = substitute(getline('.'), '\t', ' ', 'g')
	let text = substitute(text, '\v^ +|\t', '', 'g')

	" 現在行のマーク作成
	let m = {}
	let m.file = expand('%:p')						" ファイル名
	let m.lnum = line('.')							" 行番号
	let m.func = func#GetCurrentFunctionName()		" 関数名
	let m.text = text								" 関数名
	let m.depth = 0									" 深さ

	execute 'wincmd w'

	" 同一箇所のマークが既に登録されている場合は一旦削除する
	call filter(s:Marks, { idx, val -> val.file !=# m.file || val.lnum !=# m.lnum })

	" マークリストに追加
	call add(s:Marks, m)

	" マークファイルを保存
	call s:save_markfile()

	" 表示とカーソルを更新
	call s:update_text()
	call s:update_cursor(len(s:Marks) - 1)
endfunction

"---------------------------------------------------------------
" マークの削除
"---------------------------------------------------------------
function! s:remove_mark() abort
	" 選択行のマークを取得
	let [i, m]= s:get_select_mark()

	" 選択マークを削除
	call remove(s:Marks, i)

	" マークを保存
	call s:save_markfile()

	" 表示とカーソルを更新
	call s:update_text()
	call s:update_cursor(max([0, i - 1]))
endfunction

"---------------------------------------------------------------
" マークの編集
"---------------------------------------------------------------
function! s:edit_mark() abort
	" 選択行のマークを取得
	let [i, m]= s:get_select_mark()

	" 新しい名前を入力
	let m.func = input('Function name: ', m.func)
	redraw | echo ""

	" 空白が入力またはキャンセルされた場合は終了
	if len(m.func) == 0 | return | endif

	" 選択マークを更新
	let s:Marks[i] = m

	" マークを保存
	call s:save_markfile()

	" 表示とカーソルを更新
	call s:update_text()
	call s:update_cursor(i)
endfunction

"---------------------------------------------------------------
" マークの移動
"---------------------------------------------------------------
function! s:move_mark(direction) abort
	" 選択行のマークを取得
	let [i, m]= s:get_select_mark()

	" 選択マークを一旦リストから外して、新しい場所に登録し直す
	let _ = remove(s:Marks, i)
	let i = min([max([0, (i + a:direction)]), len(s:Marks)])
	call insert(s:Marks, m, i)

	" マークを保存
	call s:save_markfile()

	" 表示とカーソルを更新
	call s:update_text()
	call s:update_cursor(i)
endfunction

"---------------------------------------------------------------
" インデントの指定
"---------------------------------------------------------------
function! s:depth_mark(depth) abort
	" 選択行のマークを取得
	let [i, m]= s:get_select_mark()

	" 深さを増減
	let n = m.depth + a:depth
	let m.depth = n < 0 ? 0 : n

	" マークを保存
	call s:save_markfile()

	" 表示とカーソルを更新
	call s:update_text()
	call s:update_cursor(i)
endfunction

"---------------------------------------------------------------
" ジャンプ
"---------------------------------------------------------------
function! s:jump() abort
	if line('.') <= 3
		return
	endif

	" 選択行のマークを取得
	let [i, m]= s:get_select_mark()

	execute "wincmd p"

	let winnum = bufwinnr('^' . m.file . '$')
	if winnum != -1
		exe winnum . 'wincmd w'
		execute m.lnum
	else
		execute 'edit ' . fnameescape(m.file)
		execute m.lnum
	endif
endfunction

"---------------------------------------------------------------
" ウィンドウのリサイズ
"---------------------------------------------------------------
function! s:resize_window(inout) abort
	if a:inout
		let size = s:popupmarks_win_width
	else
		let s:popupmarks_win_width = getwininfo(win_getid())[0].width
		let size = 40
	endif
	execute "vertical resize " . size
endfunction

"---------------------------------------------------------------
" マークファイルの切り替え
"---------------------------------------------------------------
function! s:change_markfile() abort
	let files = readdir(s:get_markfile_dir())
	for i in range(1, len(files))
		echo printf("%d. %s", i, files[i - 1])
	endfor

	let ret = input("Input markfile number: ")
	if ret <= 0 || ret > len(files)
		redraw | echo "Cancelled."
		return
	endif

	let s:markfile = s:get_markfile_dir() . "/" . files[ret - 1]
	let s:Marks = s:load_marks(s:markfile)

	call s:update_text()
	call s:update_cursor(0)
endfunction

"---------------------------------------------------------------
" open_popupmarks
"---------------------------------------------------------------
function! s:open_popupmarks() abort
	execute 'silent! botright vertical ' . s:popupmarks_win_width . ' split -popupmarks-'
	execute 'silent vertical resize ' . s:popupmarks_win_width

	setlocal buftype=nofile
	setlocal bufhidden=wipe
	setlocal noswapfile
	setlocal nobuflisted
	setlocal nowrap
	setlocal nonumber
	setlocal foldcolumn=0
	setlocal filetype=marks
	setlocal winfixheight winfixwidth

	return win_getid()
endfunction

"---------------------------------------------------------------
" set_keymap
"--------k-------------------------------------------------------
function! s:set_keymap() abort
	nnoremap <buffer> <silent> q    :close<CR>
	nnoremap <buffer> <silent> j    :call <SID>update_cursor_by_lnum(1)<CR>
	nnoremap <buffer> <silent> k    :call <SID>update_cursor_by_lnum(-1)<CR>
	nnoremap <buffer> <silent> sa   :call <SID>save_as_markfile()<CR>
	nnoremap <buffer> <silent> rm   :call <SID>remove_mark()<CR>
	nnoremap <buffer> <silent> e    :call <SID>edit_mark()<CR>
	nnoremap <buffer> <silent><c-j> :call <SID>move_mark(1)<CR>
	nnoremap <buffer> <silent><c-k> :call <SID>move_mark(-1)<CR>
	nnoremap <buffer> <silent><c-l> :call <SID>depth_mark(1)<CR>
	nnoremap <buffer> <silent><c-h> :call <SID>depth_mark(-1)<CR>
	nnoremap <buffer> <silent> <CR> :call <SID>jump()<CR>
	nnoremap <buffer> <silent><leader>l :call <SID>change_markfile()<CR>
endfunction

"---------------------------------------------------------------
" set_highlight
"---------------------------------------------------------------
function! s:set_highlight() abort
	syntax match PMMark	'^[a-zA-Z0-9_\.].*'
	highlight! default link PMMark Title

	syntax match PMHelp	'^<CR>:.*'
	highlight! default link PMHelp Comment

	syntax match PMFile	'+- \zs.*'
	highlight! default link PMFile String

	syntax match PMFunction	'  \+\zs[^\[|+ ].*'
 	highlight! default link PMFunction Function

	syntax match PMNumber '  \zs\[\d\+\]'
 	highlight! default link PMNumber Number
endfunction

"---------------------------------------------------------------
" set_autogrp
"---------------------------------------------------------------
function! s:set_autogrp() abort
	augroup PopupMarksInOut
		autocmd! * <buffer>
		autocmd WinLeave    <buffer> call <SID>resize_window(0)
		autocmd WinEnter    <buffer> call <SID>resize_window(1)
		autocmd CursorMoved <buffer> if line(".") < 4 | call cursor([4, 1]) | endif
	augroup END
endfunction

"---------------------------------------------------------------
" マークの表示
"---------------------------------------------------------------
function! popupmarks#open() abort
	let winnr = s:get_popupmarks_winnr()
	if winnr!= -1
		execute winnr.'wincmd w'
	else
		let s:markfile = get(s:, "markfile", s:get_markfile_dir() . "popupmarks.txt")
		let s:Marks = s:load_marks(s:get_markfile_path())
		call s:open_popupmarks()
		call s:update_text()
		call s:set_keymap()
		call s:set_highlight()
		call s:set_autogrp()
	endif

	call s:set_cursor(expand('%:p'), line("."))
endfunction

"---------------------------------------------------------------
" マークの追加、最終マークの名前の変更／削除
"---------------------------------------------------------------
function! popupmarks#edit(arg) abort
	" マークウィンドウにフォーカスがある状態での実行は無効
	if win_getid(s:get_popupmarks_winnr()) == win_getid()
		return
	endif

	" マークを読み込み
	let s:Marks = s:load_marks(s:get_markfile_path())

	if a:arg ==# "Edit"
		if empty(s:Marks) | return | endif

		" 最終のマークを取得
		let m = s:Marks[-1]

		" 新しい名前を入力
		let m.func = input('Function name: ', m.func)
		redraw | echo ""

		" 空白が入力またはキャンセルされた場合は終了
		if len(m.func) == 0 | return | endif

		" 選択マークを更新
		let s:Marks[-1] = m
		call s:save_markfile()
		echohl String | echomsg "Edited last mark." | echohl None

	elseif a:arg ==# "Del"
		" マークが未登録の場合は終了
		if empty(s:Marks) | return | endif

		" 最終マークを削除
		call remove(s:Marks, -1)
		call s:save_markfile()
		echohl String | echomsg "Removed last mark." | echohl None

	elseif a:arg ==# "Add"
		let text = substitute(getline('.'), '\t', ' ', 'g')
		let text = substitute(text, '\v^ +|\t', '', 'g')

		" 現在行のマーク作成
		let m = {}
		let m.file = expand('%:p')						" ファイル名
		let m.lnum = line('.')							" 行番号
		let m.func = func#GetCurrentFunctionName()		" 関数名
		let m.text = text								" 関数名
		let m.depth = 0									" 階層

		" 同一箇所のマークが既に登録されている場合は一旦削除してから登録
		call filter(s:Marks, { idx, val -> val.file !=# m.file || val.lnum !=# m.lnum })
		call add(s:Marks, m)
		call s:save_markfile()
		echohl String | echomsg printf('Added mark to "%s"', s:markfile) | echohl None

	endif

	" マークバッファを開いている場合は表示更新
	let winnr = s:get_popupmarks_winnr()
	if winnr != -1
		execute winnr.'wincmd w'
		call s:update_text()
		execute 'wincmd p'
	endif
endfunction

let &cpoptions = s:save_cpo
unlet s:save_cpo
