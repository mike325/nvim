local M = {}

local function filter_empty(tbl)
    return vim.tbl_filter(function(v)
        return v ~= ''
    end, tbl)
end

local function exec_sync_ghcmd(cmd, ghcmd)
    -- TODO: This is not a direct replacement, may need to use vim.system but need a cleanup first
    if vim.is_thread() then
        local gh = io.popen(table.concat(cmd, ' '), 'r')
        if not gh then
            return {}
        end
        local output = gh:read '*a'
        return vim.split(output, '\n', { trimempty = true })
    else
        local output = vim.F.npcall(vim.fn.systemlist, cmd)
        return output or error(debug.traceback('Failed to execute: ' .. ghcmd .. ', ' .. output))
    end
end

local function exec_ghcmd(ghcmd, args, callbacks)
    vim.validate {
        ghcmd = { ghcmd, 'string' },
        args = { args, { 'string', 'table' } },
        callbacks = { callbacks, 'function', true },
    }

    local cmd = { 'gh', ghcmd }
    if type(args) == 'string' then
        table.insert(args)
    else
        cmd = vim.list_extend(cmd, args)
    end

    if not callbacks then
        return filter_empty(exec_sync_ghcmd(cmd, ghcmd))
    end

    vim.system(
        cmd,
        { text = true },
        vim.schedule_wrap(function(job)
            require('async').push_output(job, cmd)
            if job.code == 0 and callbacks then
                local output = vim.split(job.stdout, '\n', { trimempty = true })
                callbacks(output)
            elseif job.code ~= 0 then
                local title = 'GH' .. ghcmd:sub(1, 1):upper() .. ghcmd:sub(2, #ghcmd)
                vim.notify(
                    string.format('Failed to execute gh %s\n%s', ghcmd, job.stderr),
                    vim.log.levels.ERROR,
                    { title = title }
                )
            end
        end)
    )
end

function M.get_pr_changes(opts, callback)
    vim.validate {
        opts = { opts, 'table', true },
        callback = { callback, 'function', true },
    }
    -- opts = opts or {}

    local ghcmd = 'pr'
    local args = { 'view', '--json', 'files,baseRefName' }

    if opts and opts.pr then
        table.insert(args, 2, opts.pr)
    end

    local function format_output(output)
        local json = vim.json.decode(table.concat(output, '\n'))
        local data = {
            revision = json.baseRefName,
            files = {},
        }
        for _, file in ipairs(json.files) do
            table.insert(data.files, file.path)
        end
        return data
    end

    if not callback then
        return format_output(exec_ghcmd(ghcmd, args))
    end

    exec_ghcmd(ghcmd, args, function(output)
        local files = format_output(output)
        callback(files)
    end)
end

function M.list_repo_pr(opts, callback)
    vim.validate {
        opts = { opts, 'table', true },
        callback = { callback, 'function', true },
    }
    opts = opts or {}

    local ghcmd = 'pr'
    local args = { 'list' }

    local json_fields = { '--json' }
    if opts.fields then
        local fields = opts.fields
        if type(fields) == type {} then
            fields = table.concat(fields, ',')
        end
        table.insert(json_fields, fields)
    else
        table.insert(json_fields, 'number,author,state,isDraft,title,url,baseRefName,headRefName')
    end
    args = vim.list_extend(args, json_fields)

    local filters = {}
    opts.filters = opts.filters or opts.filter
    if opts.filters and type(opts.filters) == type {} then
        local filter_args = {
            assignee = true,
            author = true,
            base = true,
            draft = true,
            head = true,
            label = true,
            limit = true,
            search = true,
            state = true,
        }

        for filter, value in pairs(opts.filters) do
            vim.validate {
                filter = { filter, 'string' },
                value = { value, { 'string', 'number', 'boolean' } },
            }
            if filter_args[filter] then
                table.insert(filters, '--' .. filter)
                if filter ~= 'draft' then
                    table.insert(filters, value)
                end
            end
        end
    end
    args = vim.list_extend(args, filters)

    local function format_output(output)
        return vim.json.decode(table.concat(output, '\n'))
    end

    if not callback then
        return format_output(exec_ghcmd(ghcmd, args))
    end

    exec_ghcmd(ghcmd, args, function(output)
        callback(format_output(output))
    end)
end

function M.get_pr_checks(opts, callback)
    vim.validate {
        opts = { opts, 'table', true },
        callback = { callback, 'function', true },
    }
    opts = opts or {}

    local ghcmd = 'pr'
    local args = { 'view', '--json', 'statusCheckRollup' }

    if opts.number or opts.url or opts.branch then
        table.insert(args, 2, opts.number or opts.url or opts.branch)
    end

    local function format_output(output)
        local json = vim.json.decode(table.concat(output, '\n'))
        local checks = {}
        for _, check in ipairs(json.statusCheckRollup) do
            local name = check.name or check.context
            checks[name] = {
                pass = (check.state or check.conclusion) == 'SUCCESS',
                running = check.state == 'PENDING',
                url = check.detailsUrl or check.targetUrl,
            }
        end
        return checks
    end

    if not callback then
        return format_output(exec_ghcmd(ghcmd, args))
    end

    exec_ghcmd(ghcmd, args, function(output)
        callback(format_output(output))
    end)
end

function M.create_pr(opts, callback)
    vim.validate {
        opts = { opts, 'table', true },
        callback = { callback, 'function', true },
    }
    opts = opts or {}

    local ghcmd = 'pr'
    local args = { 'create', '--assignee', '@me', '--fill' }
    vim.list_extend(args, opts.args or {})

    if not callback then
        return exec_ghcmd(ghcmd, args)
    end

    exec_ghcmd(ghcmd, args, function(output)
        callback(output)
    end)
end

-- TODO: Add an auto create option ?
function M.edit_pr(opts, callback)
    vim.validate {
        opts = { opts, 'table', true },
        callback = { callback, 'function', true },
    }
    opts = opts or {}

    local ghcmd = 'pr'
    local args = { 'edit', require('utils.git').get_branch() }
    vim.list_extend(args, opts.args or {})

    if not callback then
        return exec_ghcmd(ghcmd, args)
    end

    exec_ghcmd(ghcmd, args, function(output)
        callback(output)
    end)
end

-- TODO: Add an auto create option ?
function M.pr_ready(is_ready, callback)
    vim.validate {
        is_ready = { is_ready, 'boolean', true },
        callback = { callback, 'function', true },
    }

    local ghcmd = 'pr'
    local args = { 'ready' }

    if is_ready == false then
        table.insert(args, '--undo')
    end

    if not callback then
        return exec_ghcmd(ghcmd, args)
    end

    exec_ghcmd(ghcmd, args, function(output)
        callback(output)
    end)
end

function M.pr_review(approve, pr, comment, callback)
    vim.validate {
        approve = { approve, 'boolean' },
        pr = { pr, 'string', true },
        comment = { comment, 'string', true },
        callback = { callback, 'function', true },
    }

    local ghcmd = 'pr'
    local args = { 'review' }
    if pr then
        table.insert(args, pr)
    end

    if approve then
        table.insert(args, '--approve')
    else
        table.insert(args, '--request-changes')
    end

    if comment and comment ~= '' then
        table.insert(args, '-b')
        table.insert(args, comment)
    end

    if not callback then
        return exec_ghcmd(ghcmd, args)
    end
    exec_ghcmd(ghcmd, args, function(output)
        callback(output)
    end)
end

function M.get_repo_info(attr, callback)
    vim.validate {
        attr = { attr, { 'string', 'table' } },
        callback = { callback, 'function', true },
    }
    if type(attr) == type {} then
        attr = table.concat(attr, ',')
    end

    local ghcmd = 'repo'
    local args = { 'view', '--json', attr }
    if not callback then
        return vim.json.decode(table.concat(exec_ghcmd(ghcmd, args), '\n'))
    end
    exec_ghcmd(ghcmd, args, function(output)
        callback(vim.json.decode(table.concat(output, '\n')))
    end)
end

function M.get_pr_info(attr, pr, callback)
    vim.validate {
        attr = { attr, { 'string', 'table' } },
        pr = { pr, { 'string', 'number' }, true },
        callback = { callback, 'function', true },
    }
    if type(attr) == type {} then
        attr = table.concat(attr, ',')
    end
    local ghcmd = 'pr'
    local args = { 'view', '--json', attr, '-q', '.' .. attr }
    if pr then
        table.insert(args, 2, tostring(pr))
    end
    if not callback then
        return exec_ghcmd(ghcmd, args)
    end
    exec_ghcmd(ghcmd, args, function(output)
        callback(output)
    end)
end

function M.pr_checkout(pr, callback)
    vim.validate {
        pr = { pr, { 'string', 'number' } },
        callback = { callback, 'function', true },
    }
    local ghcmd = 'pr'
    local args = { 'checkout', tostring(pr) }
    if not callback then
        return exec_ghcmd(ghcmd, args)
    end
    exec_ghcmd(ghcmd, args, function(output)
        callback(output)
    end)
end

function M.open_pr(pr)
    M.get_pr_info('url', pr, function(output)
        vim.ui.open(output[1])
    end)
end

function M.get_pr_base_branch(pr, callback)
    if not callback then
        return M.get_pr_info('baseRefName', pr)[1]
    end
    M.get_pr_info('baseRefName', pr, function(output)
        callback(output[1])
    end)
end

function M.get_pr_id(pr, callback)
    if not callback then
        return M.get_pr_info('id', pr)[1]
    end
    M.get_pr_info('id', pr, function(output)
        callback(output[1])
    end)
end

function M.get_pr_num(pr, callback)
    if not callback then
        return M.get_pr_info('number', pr)[1]
    end
    M.get_pr_info('number', pr, function(output)
        callback(output[1])
    end)
end

function M.get_pr_head_sha(owner, repo_name, pr_num, callback)
    local ghcmd = 'api'

    if not callback then
        pr_num = pr_num and (tonumber(pr_num) and tostring(pr_num) or M.get_pr_num(pr_num)) or M.get_pr_num()
        if not owner or not repo_name then
            local repo = M.get_repo_info { 'owner', 'name' }
            owner = repo.owner.login
            repo_name = repo.name
        end
        local args = { string.format('repos/%s/%s/pulls/%s', owner, repo_name, pr_num), '-q', '.head.sha' }
        return exec_ghcmd(ghcmd, args)[1]
    end

    local function with_pr_num(pr)
        if owner and repo_name then
            local args = { string.format('repos/%s/%s/pulls/%s', owner, repo_name, pr), '-q', '.head.sha' }
            exec_ghcmd(ghcmd, args, function(output)
                callback(output[1])
            end)
        else
            M.get_repo_info({ 'owner', 'name' }, function(repo)
                local args = {
                    string.format('repos/%s/%s/pulls/%s', repo.owner.login, repo.name, pr),
                    '-q',
                    '.head.sha',
                }
                exec_ghcmd(ghcmd, args, function(output)
                    callback(output[1])
                end)
            end)
        end
    end

    if pr_num and tonumber(pr_num) then
        with_pr_num(tostring(pr_num))
    else
        M.get_pr_num(pr_num, function(pr)
            with_pr_num(pr)
        end)
    end
end

--- Add a PR review comment to a file, optionally anchored to a line range and/or
--- rendered as a GitHub suggested-change.
---@param file string path of the file to comment on (relative or virtual buffer name)
---@param comment string comment body text
---@param opts table? { range: table?, pr: (string|number)?, suggestion: string[]? }
---@param opts.range table? {line_start, line_end} line range to anchor the comment to (1-indexed, side=RIGHT)
---@param opts.pr (string|number)? PR number/id to comment on; defaults to the PR for the current branch
---@param opts.suggestion string[]? exact replacement lines for `opts.range`; requires `opts.range` to be set
---@param callback function? async callback receiving the gh command output
function M.add_file_comment(file, comment, opts, callback)
    opts = opts or {}
    vim.validate {
        file = { file, 'string' },
        comment = { comment, 'string' },
        range = { opts.range, 'table', true },
        pr = { opts.pr, { 'string', 'number' }, true },
        suggestion = { opts.suggestion, 'table', true },
        callback = { callback, 'function', true },
    }

    local pr = opts.pr
    local range = opts.range

    if opts.suggestion then
        assert(range, debug.traceback 'opts.range is required when opts.suggestion is provided')
        comment = '```suggestion\n' .. table.concat(opts.suggestion, '\n') .. '\n```' .. '\n\n' .. comment
    end

    local cwd = vim.fs.normalize(vim.uv.cwd() or '.')
    file = require('utils.buffers').convert_virtual_fname(file)
    file = vim.fs.normalize(file)
    file = (file:gsub(string.format('^%s/', vim.pesc(cwd)), ''))

    local ghcmd = 'api'

    local function build_args(owner, repo, pr_num, sha)
        local args = {
            string.format('repos/%s/%s/pulls/%s/comments', owner, repo, pr_num),
            '-f',
            'body=' .. comment,
            '-f',
            'commit_id=' .. sha,
            '-f',
            'path=' .. file,
        }

        if range then
            local line_start = range[1]
            local line_end = range[2] or line_start
            vim.list_extend(args, { '-F', 'line=' .. line_end, '-f', 'side=RIGHT' })
            if line_start ~= line_end then
                vim.list_extend(args, { '-F', 'start_line=' .. line_start, '-f', 'start_side=RIGHT' })
            end
        else
            vim.list_extend(args, { '-f', 'subject_type=file' })
        end

        return args
    end

    if not callback then
        local repo = M.get_repo_info { 'owner', 'name' }
        local pr_num = pr and (tonumber(pr) and tostring(pr) or M.get_pr_num(pr)) or M.get_pr_num()
        local sha = M.get_pr_head_sha(repo.owner.login, repo.name, pr_num)
        return exec_ghcmd(ghcmd, build_args(repo.owner.login, repo.name, pr_num, sha))
    end

    local function with_pr_num(pr_num)
        M.get_repo_info({ 'owner', 'name' }, function(repo)
            M.get_pr_head_sha(repo.owner.login, repo.name, pr_num, function(sha)
                exec_ghcmd(ghcmd, build_args(repo.owner.login, repo.name, pr_num, sha), function(output)
                    callback(output)
                end)
            end)
        end)
    end

    if pr and tonumber(pr) then
        with_pr_num(tostring(pr))
    else
        M.get_pr_num(pr, function(pr_num)
            with_pr_num(pr_num)
        end)
    end
end

function M.pr_mark_view(opts, callback)
    vim.validate {
        opts = { opts, 'table' },
        pr = { opts.pr, 'string', true },
        filename = { opts.filename, 'string', true },
        view = { opts.view, 'boolean', true },
        callback = { callback, 'function', true },
    }

    local pr = opts.pr
    local filename = opts.filename or vim.api.nvim_buf_get_name(0)
    local cwd = vim.fs.normalize(vim.uv.cwd() or '.')
    filename = require('utils.buffers').convert_virtual_fname(filename)
    filename = vim.fs.normalize(filename)
    filename = (filename:gsub(string.format('^%s/', vim.pesc(cwd)), ''))

    local query = 'mutation($pr:ID!,$path:String!){%s(input:{pullRequestId:$pr,path:$path}){clientMutationId}}'
    if opts.view == false then
        query = query:format 'unmarkFileAsViewed'
    else
        query = query:format 'markFileAsViewed'
    end

    local ghcmd = 'api'
    local args = {
        'graphql',
        '-f',
        'query=' .. query,
        '-f',
        'path=' .. filename,
    }

    if not callback then
        local pr_id = M.get_pr_id(pr)
        vim.list_extend(args, { '-f', 'pr=' .. pr_id })
        return exec_ghcmd(ghcmd, args)
    end
    M.get_pr_id(pr, function(pr_id)
        vim.list_extend(args, { '-f', 'pr=' .. pr_id })
        exec_ghcmd(ghcmd, args, function(output)
            callback(output)
        end)
    end)
end

function M.get_view_files(pr, callback)
    vim.validate {
        pr = { pr, 'string', true },
        callback = { callback, 'function', true },
    }

    -- luacheck: ignore 631
    local query = [[
        query($owner:String!,$repo:String!,$pr:Int!){
            repository(owner:$owner,name:$repo){
                pullRequest(number:$pr){
                    files(first:100){
                        nodes{path viewerViewedState},
                    },
                },
            },
        }
    ]]
    local ghcmd = 'api'
    local args = {
        'graphql',
        '-f',
        'query=' .. query,
    }

    local function transform_output(output)
        output = vim.json.decode(table.concat(output, '\n'))
        local files = output.data.repository.pullRequest.files.nodes
        local data = {}
        for _, f in ipairs(files) do
            data[f.path] = f.viewerViewedState
        end
        return data
    end

    if not callback then
        pr = (tonumber(pr) and pr or M.get_pr_num(pr))
        local repo = M.get_repo_info { 'owner', 'name' }
        vim.list_extend(args, {
            '-F',
            'pr=' .. pr,
            '-f',
            'owner=' .. repo.owner.login,
            '-f',
            'repo=' .. repo.name,
        })

        return transform_output(exec_ghcmd(ghcmd, args))
    end

    local function get_repo_fields(pr_num)
        vim.list_extend(args, { '-F', 'pr=' .. pr_num })
        M.get_repo_info({ 'owner', 'name' }, function(repo)
            vim.list_extend(args, { '-f', 'owner=' .. repo.owner.login, '-f', 'repo=' .. repo.name })
            exec_ghcmd(ghcmd, args, function(output)
                callback(transform_output(output))
            end)
        end)
    end

    if not pr or not tonumber(pr) then
        M.get_pr_num(pr, function(pr_num)
            get_repo_fields(pr_num)
        end)
    else
        get_repo_fields(pr)
    end
end

function M.get_pr_comments(pr, callback)
    vim.validate {
        pr = { pr, { 'string', 'number' }, true },
        callback = { callback, 'function', true },
    }

    local ghcmd = 'api'
    local issue_fields = { 'author_association', 'body', 'created_at', 'id', 'reactions', 'type', 'updated_at' }

    local function filter_fields(comment)
        local filtered = {}
        for _, field in ipairs(issue_fields) do
            filtered[field] = comment[field]
        end
        filtered.type = 'issue'
        return filtered
    end

    local function fetch_issue_comments(owner, repo, pr_num, cb)
        local args = { string.format('repos/%s/%s/issues/%s/comments', owner, repo, pr_num) }
        if not cb then
            local json = vim.json.decode(table.concat(exec_ghcmd(ghcmd, args), '\n'))
            return vim.tbl_map(filter_fields, json)
        end
        exec_ghcmd(ghcmd, args, function(output)
            local json = vim.json.decode(table.concat(output, '\n'))
            cb(vim.tbl_map(filter_fields, json))
        end)
    end

    local function tag_review(comments_by_path)
        local flat = {}
        for _, comments in pairs(comments_by_path) do
            for _, comment in ipairs(comments) do
                comment.type = 'review'
                table.insert(flat, comment)
            end
        end
        return flat
    end

    if not callback then
        local repo = M.get_repo_info { 'owner', 'name' }
        local pr_num = pr and (tonumber(pr) and tostring(pr) or M.get_pr_num(pr)) or M.get_pr_num()
        local comments = fetch_issue_comments(repo.owner.login, repo.name, pr_num)
        local review_comments = tag_review(M.get_pr_inline_comments(pr_num))
        return vim.list_extend(comments, review_comments)
    end

    local function with_pr_num(pr_num)
        M.get_repo_info({ 'owner', 'name' }, function(repo)
            fetch_issue_comments(repo.owner.login, repo.name, pr_num, function(comments)
                M.get_pr_inline_comments(pr_num, nil, function(review_comments)
                    callback(vim.list_extend(comments, tag_review(review_comments)))
                end)
            end)
        end)
    end

    if pr and tonumber(pr) then
        with_pr_num(tostring(pr))
    else
        M.get_pr_num(pr, function(pr_num)
            with_pr_num(pr_num)
        end)
    end
end

--- Get inline PR review comments grouped by file
---@param pr string|number|nil
---@param opts table? { resolved: boolean?, path: string? }
---@param callback function?
---@return table<string, table[]> comments_by_path comments keyed by file path
function M.get_pr_inline_comments(pr, opts, callback)
    vim.validate {
        pr = { pr, { 'string', 'number' }, true },
        opts = { opts, 'table', true },
        callback = { callback, 'function', true },
    }
    opts = opts or {}

    local query = [[
        query($owner:String!,$repo:String!,$pr:Int!){
            repository(owner:$owner,name:$repo){
                pullRequest(number:$pr){
                    reviewThreads(first:100){
                        nodes{id isResolved comments(first:100){
                            nodes{
                                id body path line originalLine startLine originalStartLine diffHunk url
                                createdAt author{login}
                            },
                        }},
                    },
                },
            },
        }
    ]]
    local ghcmd = 'api'
    local args = {
        'graphql',
        '-f',
        'query=' .. query,
    }

    local function transform_output(output)
        output = vim.json.decode(table.concat(output, '\n'), { luanil = { object = true, array = true } })
        local threads = output.data.repository.pullRequest.reviewThreads.nodes
        local comments = {}
        for _, thread in ipairs(threads) do
            for _, comment in ipairs(thread.comments.nodes) do
                comment.isResolved = thread.isResolved
                comment.threadId = thread.id
                table.insert(comments, comment)
            end
        end

        local filepath
        if opts.path then
            local io_utils = require 'utils.files'
            filepath = io_utils.remove_cwd_from_filepath(require('utils.buffers').convert_virtual_fname(opts.path))
        end
        comments = vim.iter(comments)
            :filter(function(comment)
                return opts.resolved or not comment.isResolved
            end)
            :filter(function(comment)
                return not filepath or comment.path == filepath
            end)
            :totable()

        return vim.iter(comments):fold({}, function(groups, comment)
            groups[comment.path] = groups[comment.path] or {}
            table.insert(groups[comment.path], comment)
            return groups
        end)
    end

    if not callback then
        pr = (tonumber(pr) and pr or M.get_pr_num(pr))
        local repo = M.get_repo_info { 'owner', 'name' }
        vim.list_extend(args, {
            '-F',
            'pr=' .. pr,
            '-f',
            'owner=' .. repo.owner.login,
            '-f',
            'repo=' .. repo.name,
        })

        return transform_output(exec_ghcmd(ghcmd, args))
    end

    local function get_repo_fields(pr_num)
        vim.list_extend(args, { '-F', 'pr=' .. pr_num })
        M.get_repo_info({ 'owner', 'name' }, function(repo)
            vim.list_extend(args, { '-f', 'owner=' .. repo.owner.login, '-f', 'repo=' .. repo.name })
            exec_ghcmd(ghcmd, args, function(output)
                callback(transform_output(output))
            end)
        end)
    end

    if not pr or not tonumber(pr) then
        M.get_pr_num(pr, function(pr_num)
            get_repo_fields(pr_num)
        end)
    else
        get_repo_fields(pr)
    end
end

--- Resolve (close) a PR review thread
---@param thread_id string
---@param pr string|number|nil
---@param opts table?
---@param callback function?
function M.resolve_comment_thread(thread_id, pr, opts, callback)
    vim.validate {
        thread_id = { thread_id, 'string' },
        pr = { pr, { 'string', 'number' }, true },
        opts = { opts, 'table', true },
        callback = { callback, 'function', true },
    }

    local query = 'mutation($thread:ID!){resolveReviewThread(input:{threadId:$thread}){thread{id isResolved}}}'
    local ghcmd = 'api'
    local args = {
        'graphql',
        '-f',
        'query=' .. query,
        '-f',
        'thread=' .. thread_id,
    }

    local function transform_output(output)
        output = vim.json.decode(table.concat(output, '\n'))
        return output.data.resolveReviewThread.thread
    end

    if not callback then
        if not pr then
            M.get_pr_num()
        end
        return transform_output(exec_ghcmd(ghcmd, args))
    end

    local function run()
        exec_ghcmd(ghcmd, args, function(output)
            callback(transform_output(output))
        end)
    end

    if pr then
        run()
    else
        M.get_pr_num(nil, function(_)
            run()
        end)
    end
end

--- Add a reply comment to a PR review thread
---@param thread_id string
---@param comment string
---@param pr string|number|nil
---@param opts table?
---@param callback function?
function M.add_comment_thread(thread_id, comment, pr, opts, callback)
    vim.validate {
        thread_id = { thread_id, 'string' },
        comment = { comment, 'string' },
        pr = { pr, { 'string', 'number' }, true },
        opts = { opts, 'table', true },
        callback = { callback, 'function', true },
    }

    local query = [[
        mutation($thread:ID!,$body:String!){
            addPullRequestReviewThreadReply(input:{pullRequestReviewThreadId:$thread,body:$body}){
                comment{id body url createdAt},
            },
        }
    ]]
    local ghcmd = 'api'
    local args = {
        'graphql',
        '-f',
        'query=' .. query,
        '-f',
        'thread=' .. thread_id,
        '-f',
        'body=' .. comment,
    }

    local function transform_output(output)
        output = vim.json.decode(table.concat(output, '\n'))
        return output.data.addPullRequestReviewThreadReply.comment
    end

    if not callback then
        if not pr then
            M.get_pr_num()
        end
        return transform_output(exec_ghcmd(ghcmd, args))
    end

    local function run()
        exec_ghcmd(ghcmd, args, function(output)
            callback(transform_output(output))
        end)
    end

    if pr then
        run()
    else
        M.get_pr_num(nil, function(_)
            run()
        end)
    end
end

function M.get_repo_reviewers(callback)
    vim.validate {
        callback = { callback, 'function', true },
    }

    local ghcmd = 'api'
    local args = {
        '--hostname',
        'HOSTNAME',
        '-H',
        'Accept: application/vnd.github+json',
        '-H',
        'X-GitHub-Api-Version: 2022-11-28',
        '/repos/%s/collaborators',
    }

    local reviewers = {}

    local function get_approvers(info)
        for _, user in ipairs(info) do
            if user.role_name == 'write' or user.role_name == 'admin' then
                reviewers[user.login] = user
            end
        end
        return reviewers
    end

    local function parse_api_collaborators(url, cb)
        local repo
        local hostname = (url:match 'https?://([%w%d_%-%.]+)')
        if hostname then
            repo = url:match 'https?://[%w%d_%-%.]+/(.+)'
        else
            hostname = (url:match '%w+@([%w%d_%-%.]+):')
            repo = url:match '%w+@[%w%d_%-%.]+:(.+)'
        end

        args[2] = (hostname:gsub('%.git$', ''))
        args[#args] = args[#args]:format((repo:gsub('%.git$', '')))
        if not cb then
            local json = table.concat(exec_ghcmd(ghcmd, args), '\n')
            return get_approvers(vim.json.decode(json))
        end
        exec_ghcmd(ghcmd, args, function(output)
            local info = vim.json.decode(table.concat(output, ''))
            callback(get_approvers(info))
        end)
    end

    if not callback then
        local url
        local remote = vim.F.npcall(require('utils.git').get_remote)
        if remote then
            url = remote.url
        else
            local remotes = require('utils.git').get_remotes()
            url = remotes.origin or next(remotes)
        end
        return parse_api_collaborators(url)
    end

    require('utils.git').get_remotes(function(remotes)
        local url = remotes.origin or next(remotes)
        parse_api_collaborators(url, callback)
    end)
end

function M.set_comment_diagnostics(bufnr, comments, reset)
    local comments_ns = vim.api.nvim_create_namespace 'github_comments'
    if reset then
        vim.diagnostic.reset(comments_ns, bufnr)
    end
    local diagnostics = {}
    for _, comment in ipairs(comments) do
        local line = comment.startLine or comment.originalStartLine or comment.line or comment.originalLine or 1
        table.insert(diagnostics, {
            lnum = line - 1,
            col = 0,
            severity = vim.diagnostic.severity.HINT,
            message = string.format('%s: %s', comment.author.login, comment.body),
            source = 'GitHub',
            user_data = {
                comment_id = comment.id,
                thread_id = comment.threadId,
            },
        })
    end
    vim.diagnostic.set(comments_ns, bufnr, diagnostics)
    return diagnostics
end

return M
