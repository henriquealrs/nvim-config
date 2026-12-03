-- Sole Rust LSP client; Mason installs rust-analyzer but must not :h vim.lsp.enable
-- it (see after/plugin/lsp.lua automatic_enable.exclude).
return {
    "mrcjkb/rustaceanvim",
    version = "^5",
    ft = { "rust" },
    dependencies = { "saghen/blink.cmp" },
    init = function()
        local caps = vim.lsp.protocol.make_client_capabilities()
        local blink_ok, blink = pcall(require, "blink.cmp")
        if blink_ok and blink.get_lsp_capabilities then
            caps = blink.get_lsp_capabilities(caps)
        end
        caps.offsetEncoding = { "utf-16" }
        -- Run rust-analyzer in its own memory-capped cgroup so a runaway index of a
        -- big workspace gets OOM-killed alone instead of freezing the whole machine.
        local ra = vim.fn.stdpath("data") .. "/mason/bin/rust-analyzer"
        if vim.fn.executable(ra) ~= 1 then
            ra = "rust-analyzer"
        end
        local cmd = { ra }
        if vim.fn.executable("systemd-run") == 1 then
            cmd = {
                "systemd-run", "--user", "--scope", "--quiet",
                "-p", "MemoryMax=6G", "-p", "MemorySwapMax=1G",
                ra,
            }
        end
        vim.g.rustaceanvim = {
            server = {
                cmd = cmd,
                capabilities = caps,
                default_settings = {
                    ["rust-analyzer"] = {
                        cachePriming = { numThreads = 4 },
                        numThreads = 4,
                    },
                },
            },
        }
    end,
}
