local executable = require('utils.files').executable
if not executable 'gh' then
    return
end

local completions = require 'completions'
local comp_utils = require 'completions.utils'

local function pr_create(args, ready)
    if #args > 0 then
        args = vim.list_extend({ '--reviewer' }, { table.concat(args, ',') })
    end
    if not ready then
        table.insert(args, '--draft')
    end
    require('utils.gh').create_pr({ args = args }, function(_)
        vim.notify('PR created! ', vim.log.levels.INFO, { title = 'GH' })
    end)
end

local function select_pr(callback)
    local gh = require 'utils.gh'
    gh.list_repo_pr({}, function(list_pr)
        local titles = vim.tbl_map(function(pull_request)
            return string.format(
                '[%s] %d: %s',
                pull_request.isDraft and 'Draft' or 'Ready',
                pull_request.number,
                pull_request.title
            )
        end, vim.deepcopy(list_pr))
        vim.ui.select(
            titles,
            { prompt = 'Select PR: ' },
            vim.schedule_wrap(function(choice)
                if choice ~= '' then
                    local pr_id = vim.tbl_filter(function(pull_request)
                        return string.format(
                            '[%s] %d: %s',
                            pull_request.isDraft and 'Draft' or 'Ready',
                            pull_request.number,
                            pull_request.title
                        ) == choice
                    end, list_pr)[1]
                    if pr_id then
                        callback(pr_id.number)
                    end
                end
            end)
        )
    end)
end

local function pr_view(args, current)
    local gh = require 'utils.gh'
    local pr
    if tonumber(args) then
        pr = tonumber(args)
    elseif not current and args ~= 'current' then
        select_pr(gh.open_pr)
        return
    end

    gh.open_pr(pr)
end

local function pr_checkout(pr)
    local gh = require 'utils.gh'

    local function checkout(pr_num)
        gh.pr_checkout(pr_num, function(_)
            vim.notify('Checkout to PR: ' .. pr_num, vim.log.levels.INFO, { title = 'GH' })
        end)
    end

    if not pr then
        select_pr(function(pr_id)
            checkout(pr_id)
        end)
        return
    end

    gh.list_repo_pr({}, function(list_pr)
        local pr_id = vim.tbl_filter(function(pull_request)
            return pull_request.number == tonumber(pr) or pull_request.title == pr
        end, list_pr)[1]

        if not pr_id then
            vim.notify('PR not found: ' .. pr, vim.log.levels.ERROR, { title = 'GH' })
            return
        end

        checkout(pr_id.number)
    end)
end

local function pr_approve(is_approved, comment)
    local msg = 'PR ' .. (is_approved and 'approved' or 'disapproved')
    if comment and comment ~= '' then
        msg = msg .. ' with comment: ' .. comment
    end
    require('utils.gh').pr_review(is_approved, nil, comment, function()
        vim.notify(msg, vim.log.levels.INFO, { title = 'GH' })
    end)
end

local function gh_show_inline_comments(resolved)
    local gh = require 'utils.gh'

    local comments_ns = vim.api.nvim_create_namespace 'github_comments'
    vim.diagnostic.reset(comments_ns)

    local opts = {}
    if resolved then
        opts.resolved = true
    end

    gh.get_pr_inline_comments(nil, opts, function(pr_comments)
        local diagnostics = {}

        for path, comments in pairs(pr_comments) do
            local bufnr = vim.fn.bufadd(path)
            if not vim.api.nvim_buf_is_loaded(bufnr) then
                vim.fn.bufload(bufnr)
            end
            vim.list_extend(diagnostics, gh.set_comment_diagnostics(bufnr, comments))
        end

        if next(diagnostics) == nil then
            vim.notify('No inline comments found', vim.log.levels.INFO, { title = 'GH' })
            return
        end

        require('utils.qf').diagnostics_to_qf(diagnostics, {
            title = 'GithubComments',
            jump = false,
            open = false,
        })
    end)
end

--- @param opts Command.Opts
vim.api.nvim_create_user_command('PR', function(opts)
    local args = opts.fargs
    local subcmd = args[1]
    local gh = require 'utils.gh'

    if subcmd == 'create' or subcmd == 'open' then
        local ready = args[2] == 'ready'
        if ready then
            table.remove(args, 2)
        end
        if opts.bang then
            require('utils.git').create_remote_branch(nil, function(_)
                pr_create(vim.list_slice(args, 2), ready)
            end)
        else
            pr_create(vim.list_slice(args, 2), ready)
        end
    elseif subcmd == 'ready' or subcmd == 'draft' then
        local is_ready = subcmd == 'ready'
        gh.pr_ready(is_ready, function(_)
            local msg = ('PR move to %s'):format(subcmd)
            vim.notify(msg, vim.log.levels.INFO, { title = 'GH' })
        end)
    elseif subcmd == 'view' then
        pr_view(args[2], opts.bang)
    elseif subcmd == 'checkout' then
        pr_checkout(args[2])
    elseif subcmd == 'review' then
        local function start_review()
            require('utils.git').get_remote(function(info)
                gh.get_pr_base_branch(nil, function(base)
                    local remote = (info.remote:gsub('/.*', ''))
                    vim.g.pr_base_branch = string.format('%s/%s', remote, base)
                    vim.cmd.DiffviewOpen { args = { vim.g.pr_base_branch .. '...HEAD' } }
                end)
            end)
        end
        if opts.bang then
            select_pr(function(pr_id)
                gh.pr_checkout(pr_id, function()
                    start_review()
                end)
            end)
        else
            start_review()
        end
    elseif subcmd == 'approve' or subcmd == 'disapprove' then
        if opts.bang then
            pr_approve(subcmd == 'approve', nil)
            return
        end
        vim.ui.input({ prompt = 'Add comment: ' }, function(input)
            if input and input ~= '' then
                pr_approve(subcmd == 'approve', input)
            end
        end)
    elseif subcmd == 'markview' or subcmd == 'unmarkview' then
        local filename = vim.api.nvim_buf_get_name(0)
        filename =
            require('utils.files').remove_cwd_from_filepath(require('utils.buffers').convert_virtual_fname(filename))
        gh.pr_mark_view({
            filename = filename,
            view = subcmd == 'markview',
        }, function(_)
            vim.print(
                string.format('File marked as %s: %s', (subcmd == 'markview' and 'viewed' or 'unviewed'), filename)
            )
        end)
    elseif subcmd == 'comments' then
        gh_show_inline_comments(opts.bang)
    end
end, {
    nargs = '+',
    bang = true,
    complete = comp_utils.get_completion({
        'checkout',
        'review',
        'ready',
        'draft',
        'approve',
        'disapprove',
        'markview',
        'unmarkview',
        'comments',
        -- 'getchanges',
    }, {
        ['view'] = function(_)
            return { 'current' }
        end,
        ['create'] = function(_)
            return { 'ready' }
        end,
    }, true),
    desc = 'Administer GitHub PRs',
})

vim.keymap.set('n', '<leader>r', function()
    local bufnr = vim.api.nvim_get_current_buf()
    local lnum = vim.api.nvim_win_get_cursor(0)[1] - 1

    local comments_ns = vim.api.nvim_create_namespace 'github_comments'
    local diagnostics = vim.diagnostic.get(bufnr, { namespace = comments_ns, lnum = lnum })
    diagnostics = vim.tbl_filter(function(diagnostic)
        return diagnostic.user_data and diagnostic.user_data.thread_id
    end, diagnostics)

    if #diagnostics == 0 then
        vim.notify('No comment thread found under cursor', vim.log.levels.WARN, { title = 'GH' })
        return
    end

    local function resolve(diagnostic)
        local thread_id = diagnostic.user_data.thread_id
        require('utils.gh').resolve_comment_thread(thread_id, nil, nil, function(_)
            require('utils.diagnostics').remove_diagnostic(comments_ns, bufnr, function(d)
                return d.user_data.thread_id ~= thread_id
            end)
            vim.notify('Comment thread resolved', vim.log.levels.INFO, { title = 'GH' })
        end)
    end

    if #diagnostics == 1 then
        resolve(diagnostics[1])
        return
    end

    local titles = vim.tbl_map(function(diagnostic)
        return diagnostic.message
    end, diagnostics)

    vim.ui.select(titles, { prompt = 'Select comment to resolve:' }, function(_, idx)
        if idx then
            resolve(diagnostics[idx])
        end
    end)
end, { noremap = true, silent = true, desc = 'Resolve the comment thread under the cursor' })

--- Map a new-side (buffer) line number to its corresponding old/base-side line
--- number through a single diff hunk.
---@param hunk table {start_a, count_a, start_b, count_b}
---@param new_line integer
---@return integer old_line
local function map_new_to_old(hunk, new_line)
    local start_a, count_a, start_b = hunk[1], hunk[2], hunk[3]
    if count_a == 0 then
        -- Pure insertion relative to the old/base side: anchor on the nearest old line.
        return math.max(start_a, 1)
    end
    local offset = new_line - start_b
    offset = math.max(offset, 0)
    offset = math.min(offset, count_a - 1)
    return start_a + offset
end

--- Map a selected range in the current buffer to the diff hunk(s) it overlaps,
--- discarding every unrelated hunk elsewhere in the file, and return the anchor
--- range (old/base-side line numbers) plus the exact suggestion lines to send.
--- When the selection spans more than one hunk, the anchor range is merged from
--- the first to the last overlapping hunk so the whole selection is covered.
---@param hunks table vim.diff() result_type='indices' hunks
---@param new_lines string[] current buffer lines
---@param range table {line_start, line_end} selection in buffer/new-side coordinates
---@return table? anchor_range
---@return string[]? suggestion_lines
local function resolve_suggestion(hunks, new_lines, range)
    local sel_start, sel_end = range[1], range[2]

    local matches = {}
    for _, hunk in ipairs(hunks) do
        local start_b, count_b = hunk[3], hunk[4]
        local span_end = start_b + math.max(count_b, 1) - 1
        if start_b <= sel_end and span_end >= sel_start then
            table.insert(matches, hunk)
        end
    end

    if #matches == 0 then
        vim.notify('No changes detected in selection, posting plain comment', vim.log.levels.INFO, { title = 'GH' })
        return nil, nil
    end

    local anchor_start = map_new_to_old(matches[1], sel_start)
    local anchor_end = map_new_to_old(matches[#matches], sel_end)
    if anchor_end < anchor_start then
        anchor_end = anchor_start
    end

    local suggestion_lines = {}
    for i = sel_start, sel_end do
        table.insert(suggestion_lines, new_lines[i] or '')
    end

    return { anchor_start, anchor_end }, suggestion_lines
end

--- @param opts Command.Opts
vim.api.nvim_create_user_command('Comment', function(opts)
    local filename = vim.api.nvim_buf_get_name(0)
    filename = require('utils.buffers').convert_virtual_fname(filename)
    filename = require('utils.files').remove_cwd_from_filepath(filename)

    local range
    if opts.range > 0 then
        range = { opts.line1, opts.line2 }
    end

    if opts.bang and not range then
        vim.notify(
            'A visual/line range is required to build a suggested change',
            vim.log.levels.ERROR,
            { title = 'GH' }
        )
        return
    end

    local comment = vim.fn.input 'Add comment: '
    if not comment or comment == '' then
        return
    end

    local gh = require 'utils.gh'
    local bufnr = vim.api.nvim_get_current_buf()

    local function send_comment(anchor_range, suggestion_lines)
        gh.add_file_comment(
            filename,
            comment,
            { range = anchor_range or range, suggestion = suggestion_lines },
            function(_)
                vim.notify(string.format('Comment added to %s', filename), vim.log.levels.INFO, { title = 'GH' })
            end
        )
    end

    if not opts.bang then
        send_comment(nil, nil)
        return
    end

    gh.get_pr_head_sha(nil, nil, nil, function(sha)
        require('utils.git').get_content({ filename = filename, revision = sha }, function(old_lines)
            local new_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
            local hunks = vim.diff(
                table.concat(old_lines, '\n'),
                table.concat(new_lines, '\n'),
                { result_type = 'indices', algorithm = 'minimal', linematch = true }
            )
            send_comment(resolve_suggestion(hunks, new_lines, range))
        end)
    end)
end, {
    bang = true,
    range = true,
    desc = 'Add a PR review comment to the current file (optionally on a visual/line range,'
        .. ' or a suggested change with !)',
})

--- @param opts Command.Opts
vim.api.nvim_create_user_command('ReviewerEdit', function(opts)
    local reviewers = { table.concat(opts.fargs, ',') }
    local action = opts.fargs[1]:gsub('^%-+', '')
    local command = action == 'add' and '--add-reviewer' or '--remove-reviewer'
    opts.fargs = vim.list_extend({ command }, reviewers)
    opts.args = table.concat(opts.fargs, ' ')
    require('utils.gh').edit_pr({ args = opts.fargs }, function(_)
        local msg = ('Reviewers %s were %s'):format(action .. 'ed', table.concat(reviewers, ''))
        vim.notify(msg, vim.log.levels.INFO, { title = 'GH' })
    end)
end, {
    nargs = '+',
    complete = completions.gh_edit_reviewers,
    bang = true,
    desc = 'Add/Remove reviewers defined in reviewers.json or .github/teams.yml or .github/CODEOWNERS',
})
