return {
    {
        'github/copilot.vim',
        enabled = false,
    },
    {
        'folke/sidekick.nvim',
        lazy = false,
        config = function()
            require 'configs.sidekick'
        end,
    },
}
