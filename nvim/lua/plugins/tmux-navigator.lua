-- Tell tmux this pane is running nvim by setting the @pane-is-vim pane option,
-- so tmux's navigation bindings forward C-h/j/k/l to us instead of switching
-- panes. This replaces tmux's process-name sniffing, which breaks when nvim
-- isn't on the pane's tty (e.g. inside a devenv shell, which runs in its own pty).
local function setup_pane_is_vim()
    -- Skip outside tmux, and inside nvim's :terminal ($NVIM is set) so a nested
    -- nvim doesn't clear the flag while the outer one is still running.
    if not (vim.env.TMUX and vim.env.TMUX_PANE) or vim.env.NVIM then
        return
    end

    local function set_pane_is_vim(enabled)
        local cmd = { "tmux", "set-option", "-p", "-t", vim.env.TMUX_PANE }
        if enabled then
            vim.list_extend(cmd, { "@pane-is-vim", "1" })
        else
            vim.list_extend(cmd, { "-u", "@pane-is-vim" })
        end
        -- pcall: don't error if tmux isn't on PATH or the server is gone
        local ok, proc = pcall(vim.system, cmd, { text = true })
        return ok and proc or nil
    end

    -- Wait on these so the flag is cleared before nvim is stopped / exits
    local function clear_and_wait()
        local proc = set_pane_is_vim(false)
        if proc then
            proc:wait(500)
        end
    end

    local group = vim.api.nvim_create_augroup("tmux-pane-is-vim", { clear = true })
    vim.api.nvim_create_autocmd("VimResume", {
        callback = function()
            set_pane_is_vim(true)
        end,
        desc = "Mark tmux pane as running nvim",
        group = group,
    })
    vim.api.nvim_create_autocmd("VimSuspend", {
        callback = clear_and_wait,
        desc = "Unmark tmux pane while nvim is suspended",
        group = group,
    })
    vim.api.nvim_create_autocmd("VimLeavePre", {
        callback = clear_and_wait,
        desc = "Unmark tmux pane when nvim exits",
        group = group,
    })

    -- The plugin loads after VimEnter has already fired, so set it now
    set_pane_is_vim(true)
end

return {
    "vim-tmux-navigator",
    cmd = {
        "TmuxNavigateLeft",
        "TmuxNavigateDown",
        "TmuxNavigateUp",
        "TmuxNavigateRight",
        "TmuxNavigatePrevious",
    },
    keys = {
        { "<c-h>", "<cmd><C-U>TmuxNavigateLeft<cr>" },
        { "<c-j>", "<cmd><C-U>TmuxNavigateDown<cr>" },
        { "<c-k>", "<cmd><C-U>TmuxNavigateUp<cr>" },
        { "<c-l>", "<cmd><C-U>TmuxNavigateRight<cr>" },
        { "<c-\\>", "<cmd><C-U>TmuxNavigatePrevious<cr>" },
    },
    event = "DeferredUIEnter",
    after = setup_pane_is_vim,
}
