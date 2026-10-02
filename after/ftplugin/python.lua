local bufnr = vim.api.nvim_get_current_buf()

if vim.b.python_ruff_on_save_configured then
    return
end

vim.b.python_ruff_on_save_configured = true

local group = vim.api.nvim_create_augroup("PythonRuffOnSave", { clear = false })
local uv = vim.uv or vim.loop

vim.g.python_ruff_on_save_state = vim.g.python_ruff_on_save_state or {}
local run_state = vim.g.python_ruff_on_save_state

local function find_project_root(buffer)
    local file = vim.api.nvim_buf_get_name(buffer)
    local start = file ~= "" and vim.fs.dirname(file) or uv.cwd()

    local project_markers = vim.fs.find({ "uv.lock", "pyproject.toml" }, {
        path = start,
        upward = true,
    })

    if #project_markers > 0 then
        return vim.fs.dirname(project_markers[1])
    end

    local ruff_markers = vim.fs.find({ "ruff.toml", ".ruff.toml", "setup.cfg" }, {
        path = start,
        upward = true,
    })

    if #ruff_markers > 0 then
        return vim.fs.dirname(ruff_markers[1])
    end

    return uv.cwd()
end

local function trim_output(output)
    output = (output or ""):gsub("%s+$", "")

    if #output > 800 then
        return output:sub(1, 800) .. "..."
    end

    return output
end

local function command_label(command)
    return table.concat(command, " ")
end

local function notify_failure(root, failures)
    if #failures == 0 then
        return
    end

    vim.notify(
        "Ruff failed in " .. root .. "\n\n" .. table.concat(failures, "\n\n"),
        vim.log.levels.WARN,
        { title = "Python Ruff on save" }
    )
end

local function refresh_changed_buffers()
    vim.cmd("silent! checktime")
end

local function run_ruff(buffer)
    if not vim.api.nvim_buf_is_valid(buffer) then
        return
    end

    if vim.fn.executable("ruff") ~= 1 then
        vim.notify_once(
            "ruff is not executable. Start Neovim with `uv run nvim .` from the project or install Ruff.",
            vim.log.levels.WARN,
            { title = "Python Ruff on save" }
        )
        return
    end

    local root = find_project_root(buffer)
    run_state[root] = run_state[root] or { running = false, pending = false }
    local root_state = run_state[root]

    if root_state.running then
        root_state.pending = true
        return
    end

    root_state.running = true

    local commands = {
        { "ruff", "check", ".", "--fix" },
        { "ruff", "format", "." },
    }
    local failures = {}

    local function run_command(index)
        if index > #commands then
            vim.schedule(function()
                root_state.running = false
                refresh_changed_buffers()
                notify_failure(root, failures)

                if root_state.pending then
                    root_state.pending = false
                    run_ruff(buffer)
                end
            end)
            return
        end

        local command = commands[index]

        vim.system(command, { cwd = root, text = true }, function(result)
            if result.code ~= 0 then
                local output = trim_output(result.stderr ~= "" and result.stderr or result.stdout)
                local message = command_label(command) .. " exited with code " .. result.code

                if output ~= "" then
                    message = message .. "\n" .. output
                end

                table.insert(failures, message)
            end

            vim.schedule(function()
                run_command(index + 1)
            end)
        end)
    end

    run_command(1)
end

vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    buffer = bufnr,
    desc = "Run Ruff check --fix and format for the current Python project",
    callback = function(args)
        run_ruff(args.buf)
    end,
})

local undo = "lua vim.api.nvim_clear_autocmds({ group = 'PythonRuffOnSave', buffer = " .. bufnr .. " })"
vim.b.undo_ftplugin = vim.b.undo_ftplugin and (vim.b.undo_ftplugin .. " | " .. undo) or undo
