local nvim = require 'nvim'
local executable = require('utils.files').executable

if require('sys').name ~= 'windows' then
    local make_executable = vim.api.nvim_create_augroup('MakeExecutable', { clear = true })

    vim.api.nvim_create_autocmd({ 'BufReadPost' }, {
        desc = "Check if the file is executable and add autocmds to make it executable if it's not",
        group = make_executable,
        pattern = '*',
        callback = function()
            require('utils.files').make_executable()
        end,
    })

    vim.api.nvim_create_autocmd({ 'Filetype' }, {
        desc = "Check if the file is executable and add autocmds to make it executable if it's not",
        group = make_executable,
        pattern = 'python,lua,sh,bash,zsh,tcsh,csh,ruby,perl',
        callback = function()
            require('utils.files').make_executable()
        end,
    })
end

local clean_file = vim.api.nvim_create_augroup('CleanFile', { clear = true })
vim.api.nvim_create_autocmd({ 'BufNewFile', 'BufReadPre', 'BufEnter' }, {
    desc = 'Initialize trim variable',
    group = clean_file,
    pattern = '*',
    callback = function()
        if vim.b.trim == nil then
            vim.b.trim = true
        end
    end,
})
vim.api.nvim_create_autocmd({ 'BufWritePre' }, {
    desc = 'Remove trailing spaces and some other artifacts',
    group = clean_file,
    pattern = '*',
    callback = function()
        require('utils.files').clean_file()
    end,
})

vim.api.nvim_create_autocmd({ 'TermOpen' }, {
    desc = 'Initialize terminal buffer and disable certains local options',
    group = vim.api.nvim_create_augroup('TerminalAutocmds', { clear = true }),
    pattern = '*',
    callback = function()
        vim.bo.swapfile = false
        vim.bo.undofile = false
        vim.wo.relativenumber = false
        vim.wo.number = false
        vim.wo.cursorline = false
    end,
})

local abbreviations = vim.api.nvim_create_augroup('Abbreviations', { clear = true })
vim.api.nvim_create_autocmd({ 'OptionSet' }, {
    pattern = 'spelllang',
    desc = 'Set abbreviations',
    group = abbreviations,
    callback = function()
        require('utils.functions').set_abbrs(vim.v.option_old, vim.v.option_new)
    end,
})
vim.api.nvim_create_autocmd({ 'VimEnter', 'BufReadPost' }, {
    pattern = '*',
    desc = 'Set abbreviations',
    group = abbreviations,
    callback = function()
        require('utils.functions').set_abbrs('', vim.bo.spelllang)
    end,
})

vim.api.nvim_create_autocmd({ 'VimResized' }, {
    desc = 'Auto rezise windows to equalize sizes',
    group = vim.api.nvim_create_augroup('AutoResize', { clear = true }),
    pattern = '*',
    command = 'wincmd =',
})

vim.api.nvim_create_autocmd({ 'BufReadPost' }, {
    desc = 'Move the cursor to the last known location',
    group = vim.api.nvim_create_augroup('LastEditPosition', { clear = true }),
    pattern = '*',
    callback = function()
        require('utils.buffers').last_position()
    end,
})

vim.api.nvim_create_autocmd({ 'BufNewFile' }, {
    desc = 'Initialize buffer with skeleton template',
    group = vim.api.nvim_create_augroup('Skeletons', { clear = true }),
    pattern = '*',
    callback = function()
        require('utils.files').skeleton_filename()
    end,
})

vim.api.nvim_create_autocmd({ 'CmdwinEnter' }, {
    desc = 'Revert <CR> value to default behavior in command line window',
    group = vim.api.nvim_create_augroup('LocalCR', { clear = true }),
    pattern = '*',
    command = 'nnoremap <CR> <CR>',
})

local quickquit_au = vim.api.nvim_create_augroup('QuickQuit', { clear = true })
vim.api.nvim_create_autocmd({ 'TermOpen' }, {
    desc = 'Map q to quick exit terminal buffers',
    group = quickquit_au,
    pattern = '*',
    command = 'nnoremap <silent><nowait><buffer> q <cmd>q!<CR>',
})

vim.api.nvim_create_autocmd({ 'BufNewFile', 'BufReadPre', 'BufEnter' }, {
    desc = 'Disable swap, backup and undofiles on all buffers under /tmp/*',
    group = vim.api.nvim_create_augroup('DisableTemps', { clear = true }),
    pattern = '/tmp/*',
    command = 'setlocal noswapfile noundofile',
})

vim.api.nvim_create_autocmd({ 'BufNewFile', 'BufReadPre' }, {
    desc = 'Disable some options on bigfiles',
    group = vim.api.nvim_create_augroup('BigFile', { clear = true }),
    pattern = '*',
    callback = function(args)
        local buf = args.buf
        local file = args.file or vim.api.nvim_buf_get_name(buf)
        if vim.fn.getfsize(file) > (1024 * 1024) then -- 1MB
            vim.bo.swapfile = false
            vim.undofile = false
            vim.b.bigfile = true
            vim.b.minidiff_disable = true
            vim.b.minigit_disable = true
            vim.b.miniindentscope_disable = true
        end
    end,
})

vim.api.nvim_create_autocmd({ 'InsertLeave', 'CompleteDone' }, {
    desc = 'Auto close completion window',
    group = vim.api.nvim_create_augroup('CloseMenu', { clear = true }),
    pattern = '*',
    command = 'if pumvisible() == 0 | pclose | endif',
})

-- BufReadPost is triggered after FileType detection, TS may not be attach yet after
-- FileType event, but should be fine to use BufReadPost
vim.api.nvim_create_autocmd({ 'BufReadPost' }, {
    desc = 'Tries to detect indentation level of the newly opened buffer',
    group = vim.api.nvim_create_augroup('Indent', { clear = true }),
    pattern = '*',
    callback = function()
        if not vim.b.bigfile then
            require('utils.buffers').detect_indent()
        else
            -- vim.bo.expandtab = expandtab
            vim.bo.tabstop = 4
            vim.bo.softtabstop = -1
            vim.bo.shiftwidth = 0
        end
    end,
})

-- local import_fix = vim.api.nvim_create_augroup('ImportFix', { clear = true })
-- if executable 'goimports' then
--     vim.api.nvim_create_autocmd({ 'BufWritePre' }, {
--         desc = 'Fix go imports after saving',
--         group = import_fix,
--         pattern = '*.go',
--         callback = function(args)
--             require('utils.async').formatprg {
--                 cmd = { 'goimports', '-w', args.file },
--                 first = 0,
--                 last = -1,
--             }
--         end,
--     })
-- end
-- if executable 'isort' then
--     vim.api.nvim_create_autocmd({ 'BufWritePre' }, {
--         desc = 'Fix python imports before saving',
--         group = import_fix,
--         pattern = '*.{py,ipy}',
--         callback = function(args)
--             local cmd = { 'isort' }
--             local format_args = require('filetypes.python').formatprg.isort
--             table.insert(format_args, args.file)
--             vim.list_extend(cmd, format_args)
--             require('utils.async').formatprg {
--                 cmd = cmd,
--                 first = 0,
--                 last = -1,
--             }
--         end,
--     })
-- end

vim.api.nvim_create_autocmd('LspAttach', {
    desc = 'Setup LPS mappings and hint highlights',
    group = vim.api.nvim_create_augroup('LspMappings', { clear = true }),
    pattern = '*',
    callback = function(args)
        local bufnr = args.buf
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if not client then
            return
        end

        if not vim.g.fix_inlay_hl then
            local comment_hl = vim.api.nvim_get_hl(0, { name = 'Comment' })
            comment_hl.bold = true
            comment_hl.underline = nil
            comment_hl.italic = true
            comment_hl.fg = comment_hl.fg + 26 -- color #6C70a0
            comment_hl.cterm = comment_hl.cterm or {}
            comment_hl.cterm.bold = true
            comment_hl.cterm.italic = true
            vim.api.nvim_set_hl(0, 'LspInlayHint', comment_hl)
            vim.g.fix_inlay_hl = true
        end

        local has_telescope = nvim.plugins['telescope.nvim'] ~= nil
        local methods = vim.lsp.protocol.Methods
        local method_mappings = {
            [methods.textDocument_declaration] = {
                func = function()
                    vim.lsp.buf.declaration()
                end,
                keymap = 'grd',
                command = 'Declaration',
            },
            [methods.textDocument_implementation] = {
                func = function()
                    vim.lsp.buf.implementation()
                end,
                command = 'Implementation', -- default keymap gri
            },
            [methods.textDocument_references] = {
                func = function()
                    if has_telescope then
                        require('telescope.builtin').lsp_references()
                    else
                        vim.lsp.buf.references()
                    end
                end,
                command = 'References', -- default keymap grr
            },
            [methods.textDocument_hover] = {
                func = function()
                    vim.lsp.buf.hover()
                end,
                command = 'Hover',
            },
            [methods.textDocument_rename] = {
                func = function()
                    vim.lsp.buf.rename()
                end,
                command = 'Rename', -- default keymap grn
            },
            [methods.textDocument_codeAction] = {
                func = function()
                    vim.lsp.buf.code_action()
                end,
                command = 'CodeAction', -- default keymap gra
            },
            [methods.textDocument_signatureHelp] = {
                func = function()
                    vim.lsp.buf.signature_help()
                end,
                keymap = 'grs',
                command = 'Signature', -- default keymap C-s collide with custom tmux-leader
            },
            [methods.textDocument_definition] = {
                func = function()
                    if has_telescope then
                        require('telescope.builtin').lsp_definitions()
                    else
                        vim.lsp.buf.definition()
                    end
                end,
                command = 'Definition',
            },
            [methods.textDocument_documentSymbol] = {
                func = function()
                    if has_telescope then
                        require('telescope.builtin').lsp_document_symbols()
                    else
                        vim.lsp.buf.document_symbol {}
                    end
                end,
                command = 'DocSymbols',
            },
            [methods.workspace_symbol] = {
                func = function()
                    if has_telescope then
                        require('telescope.builtin').lsp_workspace_symbols()
                    else
                        vim.lsp.buf.workspace_symbol()
                    end
                end,
                command = 'WorkSymbols',
            },
            [methods.textDocument_typeDefinition] = {
                func = function()
                    vim.lsp.buf.type_definition()
                end,
                command = 'Type',
            },
            [methods.textDocument_inlayHint] = {
                func = function()
                    vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = bufnr }, { bufnr = bufnr })
                    vim.b.inlay_hints_enabled = vim.lsp.inlay_hint.is_enabled { bufnr = bufnr }
                end,
                keymap = 'grh',
                command = 'InlayHintsToggle',
            },
            [methods.textDocument_formatting] = {
                func = function()
                    require('utils.buffers').format()
                end,
                command = 'Format',
            },
            [methods.textDocument_rangeFormatting] = {
                func = function()
                    require('utils.buffers').format()
                end,
                command = 'RangeFormat',
            },
        }

        if client.name == 'clangd' then
            local tmpdir = client.config.cmd_env and client.config.cmd_env.TMPDIR or nil
            if tmpdir and not require('utils.files').is_dir(tmpdir) then
                require('utils.files').mkdir(tmpdir, true)
            end
        end

        local function add_extra_paths(extra_paths)
            if extra_paths and #extra_paths > 0 then
                local path = vim.opt_local.path:get()
                for _, extra in ipairs(extra_paths) do
                    table.insert(path, 1, extra)
                end
                vim.opt_local.path = path
            end
        end

        if client.name == 'pylsp' then
            local extra_paths = vim.tbl_get(client, 'config', 'settings', 'pylsp', 'plugins', 'jedi', 'extra_paths')
            add_extra_paths(extra_paths)
        elseif client.name == 'pyright' then
            local extra_paths = vim.tbl_get(client, 'config', 'settings', 'python', 'analysis', 'extraPaths')
            add_extra_paths(extra_paths)
            local include_paths = vim.tbl_get(client, 'config', 'settings', 'python', 'analysis', 'include')
            add_extra_paths(include_paths)
            -- elseif client.name == 'pylyzer' then
        end

        if client:supports_method(methods.textDocument_foldingRange) then
            vim.wo.foldmethod = 'expr'
            vim.wo.foldexpr = 'v:lua.vim.lsp.foldexpr()'
        end

        local cmd_opts = { buffer = true }

        local blacklist_format = {
            sumneko_lua = 'stylua',
            lua_ls = 'stylua',
            robotframework_ls = 'robotidy',
        }

        if blacklist_format[client.name] and executable(blacklist_format[client.name]) then
            client.server_capabilities.documentFormattingProvider = false
            client.server_capabilities.documentRangeFormattingProvider = false
        end

        -- NOTE: use HelpNeovim defined in after/ftplugin
        if vim.bo.filetype == 'lua' then
            client.server_capabilities.hoverProvider = false
        end

        if
            vim.version.ge(vim.version(), { 0, 12 })
            and client:supports_method(vim.lsp.protocol.Methods.textDocument_inlineCompletion, bufnr)
        then
            vim.lsp.inline_completion.enable(true, { bufnr = bufnr })
        end

        if vim.version.ge(vim.version(), { 0, 10 }) and client:supports_method(methods.textDocument_inlayHint) then
            -- -- Initial inlay hint display.
            -- vim.defer_fn(function()
            --     local mode = vim.api.nvim_get_mode().mode
            --     vim.lsp.inlay_hint.enable(mode == 'n' or mode == 'v', { bufnr = bufnr })
            -- end, 500)

            -- TODO(miochoa): Test enable on CursorHold?
            vim.b.inlay_hints_enabled = false
            local inlay_hints_group = vim.api.nvim_create_augroup('InlayHintsToggle', { clear = true })
            vim.api.nvim_create_autocmd('InsertEnter', {
                group = inlay_hints_group,
                desc = 'Enable inlay hints',
                buffer = bufnr,
                callback = function()
                    if vim.lsp.inlay_hint.is_enabled { bufnr = bufnr } then
                        vim.lsp.inlay_hint.enable(false, { bufnr = bufnr })
                    end
                end,
            })
            vim.api.nvim_create_autocmd('InsertLeave', {
                group = inlay_hints_group,
                desc = 'Disable inlay hints',
                buffer = bufnr,
                callback = function()
                    if vim.b.inlay_hints_enabled then
                        vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
                    end
                end,
            })
        end

        for method, map in pairs(method_mappings) do
            if client:supports_method(method) then
                if map.keymap then
                    vim.keymap.set('n', map.keymap, map.func, { silent = true, buffer = bufnr, noremap = true })
                end
                if map.command then
                    nvim.command.set(map.command, map.func, cmd_opts)
                end
            end
        end

        local has_mini = nvim.plugins['mini.nvim'] ~= nil
        if not has_mini then
            vim.lsp.completion.enable(true, client.id, bufnr, {
                autotrigger = true,
                convert = function(item)
                    return { abbr = (item.label:gsub('%b()', '')) }
                end,
            })

            -- vim.keymap.set('i', '<c-space>', function()
            --     vim.lsp.completion.get()
            -- end)
        end
    end,
})

vim.api.nvim_create_autocmd('FileType', {
    desc = 'Setup header/source alternate',
    group = vim.api.nvim_create_augroup('Alternate', { clear = true }),
    pattern = 'c,cpp',
    callback = function()
        local bufname = vim.api.nvim_buf_get_name(0)
        -- NOTE: should this look in the local path instead of the whole directory?
        if bufname ~= '' and not vim.g.alternates[bufname] then
            require('threads.related').async_lookup_alternate()
            require('threads.related').async_lookup_tests()
        end
    end,
})

vim.api.nvim_create_autocmd('WinClosed', {
    desc = 'Wipe all help files once there are no more help buffers assign to any window',
    group = vim.api.nvim_create_augroup('CleanHelps', { clear = true }),
    pattern = '*',
    callback = function(args)
        local filetypes = { help = true, vimdoc = true }
        if filetypes[vim.bo[args.buf].filetype] then
            local clean_helps = true
            for _, win in ipairs(vim.api.nvim_list_wins()) do
                local buf = vim.api.nvim_win_get_buf(win)
                if filetypes[vim.bo[args.buf].filetype] and args.buf ~= buf then
                    clean_helps = false
                    break
                end
            end
            if clean_helps then
                for _, buf in ipairs(vim.api.nvim_list_bufs()) do
                    if filetypes[vim.bo[buf].filetype] and vim.api.nvim_buf_is_valid(buf) then
                        vim.api.nvim_buf_delete(buf, { force = true })
                    end
                end
            end
        end
    end,
})

vim.api.nvim_create_autocmd('VimEnter', {
    desc = 'Apply colorscheme after all initialization',
    group = vim.api.nvim_create_augroup('ApplyColorscheme', { clear = true }),
    pattern = '*',
    callback = function()
        vim.o.background = 'dark'
        if not vim.g.bare and not vim.g.minimal then
            pcall(vim.cmd.colorscheme, 'catppuccin')
        else
            vim.cmd.colorscheme 'default'
        end
    end,
})

vim.api.nvim_create_autocmd('UIEnter', {
    desc = 'Overwrite <c-z> for firenvim',
    group = vim.api.nvim_create_augroup('CustomUI', { clear = true }),
    pattern = '*',
    callback = function(_)
        local client = vim.api.nvim_get_chan_info(vim.v.event.chan).client
        if client ~= nil and client.name == 'Firenvim' then
            vim.o.laststatus = 0
            vim.api.nvim_set_keymap('n', '<C-z>', '<cmd>call firenvim#hide_frame()<CR>', { noremap = true })
        end
    end,
})

if executable 'typos' then
    vim.api.nvim_create_autocmd({ 'BufWritePost', 'BufReadPost' }, {
        desc = 'Check for typos on safe',
        group = vim.api.nvim_create_augroup('TyposCheck', { clear = true }),
        pattern = '*',
        callback = function(args)
            local blacklist = {
                help = true,
                man = true,
            }
            local buf = args.buf
            local filename = args.file
            local ft = vim.filetype.match { buf = buf, filename = filename } or vim.bo.filetype
            if not blacklist[ft] and vim.bo.buftype == '' and not vim.b.bigfile then
                require('utils.functions').typos_check(buf)
            end
        end,
    })
end

local linters_au = vim.api.nvim_create_augroup('Linters', { clear = true })
vim.api.nvim_create_autocmd({ 'Filetype' }, {
    desc = 'Setup linters',
    group = linters_au,
    pattern = '*',
    callback = function(ft_args)
        local whitelist = {
            bash = 'shellcheck',
            sh = 'shellcheck',
            fish = 'shellcheck',
            -- lua = 'luacheck',
        }
        local buf = ft_args.buf
        local filename = ft_args.file
        local ft = vim.filetype.match { buf = buf, filename = filename } or vim.bo.filetype
        local exe = whitelist[ft]
        if vim.bo.buftype == '' and exe and executable(exe) then
            local real_ft = { bash = 'sh' }
            require('utils.async').lint(exe, { buf = buf, filetype = real_ft[ft] or ft, filename = filename })
            vim.api.nvim_create_autocmd({ 'BufWritePost' }, {
                desc = 'Lint code on save',
                group = linters_au,
                buffer = buf,
                callback = function(_)
                    require('utils.async').lint(exe, { buf = buf, filetype = real_ft[ft] or ft, filename = filename })
                end,
            })
        end
    end,
})

vim.api.nvim_create_autocmd({ 'TextYankPost' }, {
    desc = 'Highlight yanked text',
    group = vim.api.nvim_create_augroup('HighlightYank', { clear = true }),
    pattern = '*',
    callback = function()
        local on_yank = vim.hl and vim.hl.on_yank or vim.highlight.on_yank
        on_yank { higroup = 'IncSearch', timeout = 1000 }
    end,
})

-- NOTE: Default TMUX clipboard provider support setting system clipboard using OSC 52
-- TODO: Detect if the current terminal support OSC?
if vim.env.SSH_CONNECTION and not vim.env.TMUX then
    vim.api.nvim_create_autocmd('TextYankPost', {
        desc = 'Send yanked text to system clipboard using OSC 52 sequences',
        group = vim.api.nvim_create_augroup('OSCYank', { clear = true }),
        pattern = '*',
        callback = function(_)
            local clipboard_reg = {
                ['+'] = true,
                ['*'] = true,
                ['"'] = true,
            }
            local reg = vim.v.register
            if vim.v.event.operator == 'y' and (reg == '' or clipboard_reg[reg]) then
                require('utils.osc').send_osc52(vim.split(nvim.reg[reg], '\n'))
            end
        end,
    })
end

vim.api.nvim_create_autocmd({ 'User' }, {
    desc = 'Load debug keymaps',
    pattern = 'TermdebugStartPre',
    callback = function(_)
        vim.g.termdebug_session = true
        vim.keymap.set('n', '=c', '<cmd>Continue<CR>', { noremap = true, silent = true })

        vim.keymap.set('n', '<F4>', '<cmd>Stop<CR>', { noremap = true, silent = true })
        vim.keymap.set('n', '=C', '<cmd>Stop<CR>', { noremap = true, silent = true })

        vim.keymap.set('n', ']s', '<cmd>Over<CR>', { noremap = true, silent = true })
        vim.keymap.set('n', '[s', '<cmd>Finish<CR>', { noremap = true, silent = true })
        vim.keymap.set('n', ']S', '<cmd>Step<CR>', { noremap = true, silent = true })
        vim.keymap.set('n', '[S', '<cmd>Finish<CR>', { noremap = true, silent = true })

        vim.keymap.set('n', '=b', '<cmd>Break<CR>', { noremap = true, silent = true })
        vim.keymap.set('n', '=B', '<cmd>Clear<CR>', { noremap = true, silent = true })
    end,
})

vim.api.nvim_create_autocmd({ 'User' }, {
    desc = 'Cleanup debug keymaps',
    pattern = 'TermdebugStopPost',
    callback = function(_)
        vim.g.termdebug_session = false

        vim.keymap.del('n', '=c')

        vim.keymap.del('n', '<F4>')
        vim.keymap.del('n', '=C')

        vim.keymap.del('n', ']s')
        vim.keymap.del('n', '[s')
        vim.keymap.del('n', ']S')
        vim.keymap.del('n', '[S')

        vim.keymap.del('n', '=b')
        vim.keymap.del('n', '=B')
    end,
})

local watcher = vim.api.nvim_create_augroup('Watcher', { clear = true })
vim.api.nvim_create_autocmd({ 'User' }, {
    desc = 'Trigger ssh config reparse',
    group = watcher,
    pattern = 'ParseSSH',
    callback = function(event)
        local fname = event.data.fname
        local err = event.data.err
        local status = event.data.status

        if not err or err == '' then
            -- NOTE: Could be that the file got removed or move, verify it does exist
            if require('utils.files').is_file(fname) then
                require('threads.parse').ssh_hosts()
            end
        else
            vim.notify(
                string.format(
                    'fs_event failed!\n fname: %s\nErr: %s\nStatus: %s',
                    fname,
                    vim.inspect(err),
                    vim.inspect(status)
                ),
                vim.log.levels.ERROR,
                { title = event.match }
            )
        end
    end,
})

vim.api.nvim_create_autocmd({ 'User' }, {
    desc = 'Parse compiler flags and set C/C++ options based on them',
    group = watcher,
    pattern = 'ParseFlags',
    callback = function(event)
        local fname = event.data.fname
        local err = event.data.err
        local status = event.data.status

        if not err or err == '' then
            -- NOTE: Could be that the file got removed or move, verify it does exist
            if require('utils.files').is_file(fname) then
                require('threads.parse').compile_flags { flags_file = fname }
            end
        else
            vim.notify(
                string.format(
                    'fs_event failed!\n fname: %s\nErr: %s\nStatus: %s',
                    fname,
                    vim.inspect(err),
                    vim.inspect(status)
                ),
                vim.log.levels.ERROR,
                { title = event.match }
            )
        end
    end,
})

vim.api.nvim_create_autocmd({ 'User' }, {
    desc = 'Reload lua configs',
    group = watcher,
    pattern = 'ConfigReloader',
    callback = function(event)
        event = event or {}
        event.data = event.data or {}

        local fname = event.data.fname or event.fname
        local err = event.data.err or event.err
        local status = event.data.status or event.status

        if fname and (not err or err == '') then
            -- NOTE: Could be that the file got removed or move, verify it does exist
            if require('utils.files').is_file(fname) then
                require('mappings').reload_configs(fname)
            end
        else
            vim.notify(
                string.format(
                    'fs_event failed!\n fname: %s\nErr: %s\nStatus: %s',
                    vim.inspect(fname),
                    vim.inspect(err),
                    vim.inspect(status)
                ),
                vim.log.levels.ERROR,
                { title = event.match }
            )
        end
    end,
})

vim.api.nvim_create_autocmd({ 'User' }, {
    desc = 'Compile flags are already parsed, this autocmd sets/resets C/C++ options for all buffers',
    group = vim.api.nvim_create_augroup('ParseCompileFlags', { clear = true }),
    pattern = 'FlagsParsed',
    callback = function(event)
        local extensions = {
            c = true,
            h = true,
            cc = true,
            cpp = true,
            cxx = true,
            hpp = true,
            hxx = true,
        }

        local flags_file = event.data.flags_file
        local cpp = require 'filetypes.cpp'
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            local bufname = vim.api.nvim_buf_get_name(buf)
            local ext = vim.fn.fnamemodify(bufname, ':e')
            if extensions[ext] then
                cpp.set_file_opts(flags_file, buf)
            end
        end
    end,
})

vim.api.nvim_create_autocmd({ 'BufReadPost' }, {
    desc = 'Override gx URL on lua/plugin/* specs',
    group = vim.api.nvim_create_augroup('PluginOpen', { clear = true }),
    pattern = '*lua/plugins/*.lua',
    callback = function()
        vim.keymap.set('n', 'gx', function()
            local cfile = vim.fn.expand '<cfile>'
            local cword = vim.fn.expand '<cWORD>'
            local uri = cword:match '^[%w]+://' and cword or cfile
            if cfile:match '%w+/[%w%.%-]+' then
                uri = string.format('https://github.com/%s', cfile)
            end
            vim.ui.open(uri)
        end, { noremap = true, buffer = true, desc = 'Append github host to plugin spec' })
    end,
})

if
    executable 'plantuml'
    or (executable 'java' and require('utils.files').is_file(vim.fn.stdpath 'state' .. '/utils/plantuml.jar'))
then
    vim.api.nvim_create_autocmd({ 'BufWritePost' }, {
        desc = 'Auto Render plantuml',
        group = vim.api.nvim_create_augroup('AutoRenderUML', { clear = true }),
        pattern = '*.{pu,uml,puml,iuml,plantuml}',
        callback = function(args)
            local buf = args.buf or 0
            if vim.b[buf].auto_render_uml or vim.b[buf].auto_render_uml == nil then
                local filename = vim.api.nvim_buf_get_name(buf)
                require('utils.functions').render_uml(filename)
                vim.b[buf].auto_render_uml = true
            end
        end,
    })
end

local project_config = vim.api.nvim_create_augroup('ProjectConfig', { clear = true })
vim.api.nvim_create_autocmd({ 'DirChanged', 'TabNewEntered', 'VimEnter' }, {
    desc = 'Setup project specific configs',
    group = project_config,
    pattern = '*',
    callback = function()
        if vim.t.project_read == nil then
            local project = vim.fs.find({ '.project.lua', 'project.lua' }, { upward = true, type = 'file' })[1]
            vim.t.project_read = project ~= nil
            if project then
                vim.secure.read(project)
            end
        end
    end,
})

vim.api.nvim_create_autocmd({ 'VimEnter', 'BufNew', 'BufReadPre' }, {
    desc = 'Setup project specific configs for buffers',
    group = project_config,
    pattern = '*',
    callback = function()
        require('utils.functions').set_grep(vim.t.is_in_git, true)
    end,
})

if executable 'git' then
    local git_info = vim.api.nvim_create_augroup('GitInfo', { clear = true })
    vim.api.nvim_create_autocmd({ 'DirChanged', 'TabNewEntered', 'VimEnter' }, {
        desc = 'Async Project info Getter',
        group = git_info,
        pattern = '*',
        callback = function(data)
            -- TODO: should this be cache into a table?
            local cwd = vim.uv.cwd()
            if executable 'git' and require('utils.git').is_git_repo(cwd) then
                vim.t.is_in_git = true
                local is_git = not vim.t.lock_grep
                require('utils.functions').set_grep(is_git, true)
                require('utils.git').get_git_info(cwd, function(info)
                    vim.t.git_info = info
                    local head = info.git_dir .. '/HEAD'
                    if require('utils.files').is_file(head) then
                        local autocmd = 'RefreshGitInfo'
                        require('watcher.file'):new(head, autocmd):start()
                        vim.api.nvim_exec_autocmds('User', {
                            pattern = autocmd,
                            group = watcher,
                            data = {
                                err = nil,
                                fname = head,
                                status = true,
                            },
                        })
                    end
                end)
            else
                vim.t.is_in_git = false
            end
        end,
    })

    vim.api.nvim_create_autocmd({ 'User' }, {
        desc = 'Get Current git branch',
        group = watcher,
        pattern = 'RefreshGitInfo',
        callback = function(_)
            require('utils.git').branch(function(branch)
                local info = vim.t.git_info
                info.branch = branch
                vim.t.git_info = info
                require('utils.git').exec.sha(function(sha)
                    info = vim.t.git_info
                    info.sha = sha
                    vim.t.git_info = info
                end)
            end)
        end,
    })
end

vim.api.nvim_create_autocmd({ 'VimLeavePre' }, {
    desc = 'Write Simple DB tables to json files',
    group = vim.api.nvim_create_augroup('WriteDB', { clear = true }),
    pattern = '*',
    callback = function()
        for name, data in pairs(STORAGE.databases or {}) do
            local location = data.path
            local tables = data.tables
            local filename = ('%s/%s.json'):format(location, name)
            require('utils.files').dump_json(filename, tables)
        end
    end,
})

local focus_au = vim.api.nvim_create_augroup('FocusStatus', { clear = true })
vim.api.nvim_create_autocmd({ 'VimEnter', 'FocusGained' }, {
    desc = 'Update focus status',
    group = focus_au,
    pattern = '*',
    callback = function()
        vim.g.in_focus = true
    end,
})
vim.api.nvim_create_autocmd({ 'FocusLost' }, {
    desc = 'Update focus status',
    group = focus_au,
    pattern = '*',
    callback = function()
        vim.g.in_focus = false
    end,
})

vim.api.nvim_create_autocmd({ 'SessionLoadPost' }, {
    desc = 'Load Marks after session load',
    group = vim.api.nvim_create_augroup('LoadMarks', { clear = true }),
    pattern = '*',
    callback = function()
        if require('utils.files').is_file 'marks.json' then
            require('utils.marks').load_marks()
        end
        if vim.fn.argc() > 0 and vim.v.this_session ~= '' then
            local session_name = vim.fs.basename(vim.v.this_session)
            require('configs.mini.utils').add_file_to_label(session_name, vim.fn.argv())
        end
    end,
})

vim.api.nvim_create_autocmd({ 'SessionWritePost', 'VimLeavePre' }, {
    desc = 'Dump Marks after session write',
    group = vim.api.nvim_create_augroup('DumpMarks', { clear = true }),
    pattern = '*',
    callback = function(data)
        if data.event == 'SessionWritePost' or (data.event == 'VimLeavePre' and vim.v.this_session ~= '') then
            require('utils.marks').dump_marks()
        end
    end,
})

vim.api.nvim_create_autocmd({ 'QuickFixCmdPost' }, {
    desc = 'Load cfilter',
    group = vim.api.nvim_create_augroup('LoadCfilter', { clear = true }),
    pattern = '*',
    once = true,
    callback = function()
        vim.cmd.packadd 'cfilter'
    end,
})

vim.api.nvim_create_autocmd('LspTokenUpdate', {
    callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if not client or client.name ~= 'robotframework_ls' then
            return
        end
        local token = args.data.token

        local links = {
            header = '@lsp.type.class', --                      Identifiers that declare or reference a class type
            comment = '@lsp.type.comment', --                   Tokens that represent a comment
            -- luacheck: ignore 631
            -- @lsp.type.decorator                              Identifiers that declare or reference decorators and annotations
            -- luacheck: ignore 631
            -- @lsp.type.enum                                   Identifiers that declare or reference an enumeration type
            -- luacheck: ignore 631
            keywordNameDefinition = '@lsp.type.enumMember', --  Identifiers that declare or reference an enumeration property, constant, or member
            testCaseName = '@lsp.type.enumMember',
            -- @lsp.type.event                                  Identifiers that declare an event property
            keywordNameCall = '@lsp.type.function', --          Identifiers that declare a function
            name = '@lsp.type.interface', --                    Identifiers that declare or reference an interface type
            control = '@lsp.type.keyword', --                   Tokens that represent a language keyword
            -- @lsp.type.macro                                  Identifiers that declare a macro
            -- @lsp.type.method                                 Identifiers that declare a member function or method
            setting = '@lsp.type.modifier', --                  Tokens that represent a modifier
            -- luacheck: ignore 631
            -- @lsp.type.namespace                              Identifiers that declare or reference a namespace, module, or package
            -- @lsp.type.number                                 Tokens that represent a number literal
            -- @lsp.type.operator                               Tokens that represent an operator
            -- luacheck: ignore 631
            parameterName = '@lsp.type.parameter', --           Identifiers that declare or reference a function or method parameters
            -- luacheck: ignore 631
            -- @lsp.type.property                               Identifiers that declare or reference a member property, member field, or member variable
            -- @lsp.type.regexp                                 Tokens that represent a regular expression literal
            argumentValue = '@lsp.type.string', --              Tokens that represent a string literal
            documentation = '@lsp.type.string',
            -- @lsp.type.struct                                 Identifiers that declare or reference a struct type
            -- luacheck: ignore 631
            -- @lsp.type.type                                   Identifiers that declare or reference a type that is not covered above
            -- @lsp.type.typeParameter                          Identifiers that declare or reference a type parameter
            -- luacheck: ignore 631
            variable = '@lsp.type.variable', --                 Identifiers that declare or reference a local or global variable
        }

        -- tokenModifiers = {
        --     "declaration",
        --     "definition",
        --     "readonly",
        --     "static",
        --     "deprecated",
        --     "abstract",
        --     "async",
        --     "modification",
        --     "documentation",
        --     "defaultLibrary",
        -- },

        if links[token.type] and not token.modifiers.readonly then
            vim.lsp.semantic_tokens.highlight_token(token, args.buf, args.data.client_id, links[token.type])
        end
    end,
})

local langs = require('utils.treesitter').languages
local filetypes = vim.deepcopy(langs.builtin)
if vim.fn.executable 'tree-sitter' == 1 and (vim.fn.executable 'gcc' == 1 or vim.fn.executable 'clang' == 1) then
    filetypes = vim.list_extend(filetypes, langs.extras)
end
vim.api.nvim_create_autocmd({ 'FileType' }, {
    desc = 'Basic TS setup when nvim-treesitter is not install',
    group = vim.api.nvim_create_augroup('TreesitterSetup', { clear = true }),
    pattern = table.concat(filetypes, ','),
    callback = function(args)
        local ft_mapping = { sh = 'bash', help = 'vimdoc' }
        local filetype = vim.bo[args.buf].filetype
        vim.treesitter.start(args.buf, ft_mapping[filetype] or filetype)
        vim.wo.foldmethod = 'expr'
        vim.wo.foldexpr = 'v:lua.vim.treesitter.foldexpr()'
        -- if nvim.plugins['nvim-treesitter'] then
        --     vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        --     -- require 'configs.treesitter.textobjects'
        -- end
    end,
})
