local sidekick = vim.F.npcall(require, 'sidekick')
if not sidekick then
    return false
end

local function get_arglist(ctx)
    local prompt = 'From these files:\n%s\n'
    local files = table.concat(
        vim.iter(vim.fn.argv())
            :map(function(item)
                return '@' .. item
            end)
            :totable(),
        '\n'
    )
    return string.format(prompt, files)
end

sidekick.setup {
    -- add any options here
    cli = {
        mux = {
            backend = 'tmux',
            create = 'split', ---@type "terminal"|"window"|"split"
            enabled = false,
        },
        -- context = {},
        prompts = {
            -- luacheck: ignore 631
            committed_changes = 'Review the committed changes in this branch, use git log and patch to extract the changes, be as brief as possible',
            -- luacheck: ignore 631
            working_changes = 'Review the current git changes in this branch, use git diff to extract the changes, be as brief as possible',
            diagnostics = 'Fix the diagnostics in {file}\n{diagnostics}',
            document = 'Add documentation to {function|line}',
            explain = 'Explain {this}',
            -- simple context prompts
            buffers = '{buffers}',
            file = '{file}',
            line = '{line}',
            position = '{position}',
            quickfix = '{quickfix}',
            selection = '{selection}',
            ['function'] = '{function}',
            class = '{class}',
            -- custom function prompts
            arglist = get_arglist,
        },
    },
}

local mappings = {
    {
        '<C-Space>',
        function()
            -- if there is a next edit jump to it, otherwise apply it if any
            if not require('sidekick').nes_jump_or_apply() then
                return '<C-Space>' -- fallback to normal tab
            end
        end,
        expr = true,
        desc = 'Goto/Apply Next Edit Suggestion',
    },
    {
        [[<leader>ot]],
        function()
            local name
            if vim.fn.executable 'opencode' == 1 then
                name = 'opencode'
            end
            require('sidekick.cli').toggle { name = name, focus = true }
        end,
        desc = 'Sidekick Toggle CLI',
    },
    {
        [[<leader>or]],
        function()
            require('sidekick.nes').clear()
        end,
        desc = 'Clear NES suggestions',
    },
    {
        [[<leader>o\]],
        function()
            require('sidekick.cli').send { msg = '{this}' }
        end,
        mode = { 'x', 'n' },
        desc = 'Send {this} (buffer or selection)',
    },
    {
        [[<leader>os]],
        function()
            require('sidekick.cli').send { msg = '{selection}' }
        end,
        mode = { 'x' },
        desc = 'Send current selection',
    },
    {
        [[<leader>oq]],
        function()
            require('sidekick.cli').send { msg = '{quickfix}' }
        end,
        mode = { 'x', 'n' },
        desc = 'Send quickfix list',
    },
    {
        [[<leader>oa]],
        function()
            require('sidekick.cli').send { msg = get_arglist() }
        end,
        mode = { 'x', 'n' },
        desc = 'Send arglist',
    },
    {
        [[<leader>of]],
        function()
            require('sidekick.cli').send { msg = '{function}' }
        end,
        mode = { 'x', 'n' },
        desc = 'Send current function using TS',
    },
    {
        [[<leader>oc]],
        function()
            require('sidekick.cli').send { msg = '{class}' }
        end,
        mode = { 'x', 'n' },
        desc = 'Send current class using TS',
    },
    {
        [[<leader>od]],
        function()
            require('sidekick.cli').send { msg = '{diagnostics}' }
        end,
        mode = { 'x', 'n' },
        desc = 'Send current buffer diagnostics',
    },
    {
        [[<leader>ob]],
        function()
            require('sidekick.cli').send { msg = '{file}' }
        end,
        mode = { 'x', 'n' },
        desc = 'Send current file',
    },
    {
        [[<leader>op]],
        function()
            require('sidekick.cli').prompt()
        end,
        mode = { 'n', 'x' },
        desc = 'Sidekick Select Prompt',
    },
}

local function create_mapping(map)
    local mode = map.mode or 'n'
    local opts = { noremap = true, silent = true, desc = map.desc, expr = map.expr }
    vim.keymap.set(mode, map[1], map[2], opts)
end

vim.iter(mappings):each(create_mapping)
